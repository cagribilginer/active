// ignore_for_file: experimental_member_use
// StreamAudioSource / StreamAudioResponse are marked @experimental by just_audio
// but have been stable across all 0.9.x releases. The annotation reflects
// API-evolution risk, not instability — suppressed here instead of falling back
// to temp-file I/O that adds unnecessary disk latency.

import 'dart:async';
import 'dart:typed_data';

import 'package:active/features/voice/data/audio/tts_audio_session.dart';
import 'package:active/features/voice/data/audio/tts_input_sanitizer.dart';
import 'package:active/features/voice/data/grpc_generated/google/cloud/texttospeech/v1/cloud_tts.pb.dart'
    as tts;
import 'package:active/features/voice/data/grpc_generated/google/cloud/texttospeech/v1/cloud_tts.pbenum.dart'
    as tts_enum;
import 'package:active/features/voice/data/grpc_generated/google/cloud/texttospeech/v1/cloud_tts.pbgrpc.dart';
import 'package:active/features/voice/domain/models/gemini_voice.dart';
import 'package:active/features/voice/domain/repositories/tts_repository.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:googleapis_auth/auth_io.dart' as auth_io;
import 'package:googleapis_auth/googleapis_auth.dart';
import 'package:grpc/grpc.dart';
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';

const _gcpCredentialsAsset = 'assets/keys/gcp_credentials.json';

/// Thrown when Google Cloud TTS synthesis fails.
class GoogleCloudTtsException implements Exception {
  GoogleCloudTtsException(this.message);
  final String message;

  @override
  String toString() => 'GoogleCloudTtsException: $message';
}

/// Text-to-speech via **Google Cloud** gRPC (unary `SynthesizeSpeech`, MP3).
///
/// ### Pipelined Chunked Synthesis
///
/// [streamTextToSpeech] implements a low-latency pipeline to minimise
/// Time-to-First-Audio (TTFA):
///
/// 1. The incoming text is split into sentences at punctuation boundaries.
/// 2. All sentences are submitted to the Google Cloud gRPC endpoint **in
///    parallel** — HTTP/2 multiplexing means a single [ClientChannel] handles
///    them without extra connections.
/// 3. Results are consumed **in order**: as soon as sentence 0's audio bytes
///    arrive, an [AudioPlayer] backed by a [ConcatenatingAudioSource] starts
///    playing while sentences 1…n are still being synthesised in the
///    background.
/// 4. Each subsequent chunk is appended to the [ConcatenatingAudioSource];
///    [AudioPlayer] seamlessly transitions between items with no gap.
///
/// [speak] wraps a single-element stream so it flows through the same path.
class GoogleCloudTtsRepositoryImpl implements TtsRepository {
  GoogleCloudTtsRepositoryImpl({required http.Client httpClient})
      : _httpClient = httpClient,
        _player = AudioPlayer();

  final http.Client _httpClient;
  final AudioPlayer _player;

  static ServiceAccountCredentials? _cachedCreds;

  @override
  bool get isConfigured => true;

  /// Google Cloud **Gemini TTS** model.
  ///
  /// See: https://cloud.google.com/text-to-speech/docs/gemini-tts
  static const String _geminiTtsModelName = 'gemini-3.1-flash-tts-preview';

  static tts.VoiceSelectionParams _voiceForGemini(GeminiVoice voice) {
    return tts.VoiceSelectionParams(
      languageCode: 'en-US',
      name: voice.apiName,
      modelName: _geminiTtsModelName,
    );
  }

  static Future<ServiceAccountCredentials> _loadCredentials() async {
    if (_cachedCreds != null) return _cachedCreds!;
    final raw = await rootBundle.loadString(_gcpCredentialsAsset);
    _cachedCreds = ServiceAccountCredentials.fromJson(raw);
    return _cachedCreds!;
  }

  Future<String> _collectSanitizedText(Stream<String> textChunks) async {
    final parts = <String>[];
    await for (final t in textChunks) {
      final s = sanitizeTextForCloudTts(t);
      if (s.isNotEmpty) parts.add(s);
    }
    return parts.join(' ');
  }

  /// Splits [text] into sentences on punctuation boundaries.
  ///
  /// Splits after `.`, `!`, or `?` when followed by whitespace, and on runs of
  /// newlines. Fragments shorter than 4 characters are discarded to avoid
  /// sending stray tokens (e.g. `"Ok."`) as isolated API requests.
  ///
  /// The positive-lookbehind keeps the sentence-ending punctuation with the
  /// preceding sentence, which preserves natural prosody in TTS output.
  static List<String> _splitIntoSentences(String text) {
    return text
        .split(RegExp(r'(?<=[.!?])\s+|\n+'))
        .map((s) => s.trim())
        .where((s) => s.length >= 4)
        .toList();
  }

  /// Calls the unary `SynthesizeSpeech` gRPC endpoint for a single [text]
  /// fragment and returns the raw MP3 bytes, or `null` on empty response.
  Future<Uint8List?> _synthesizeOne(
    String text,
    TextToSpeechClient grpcClient,
    String token,
    GeminiVoice voice,
  ) async {
    final req = tts.SynthesizeSpeechRequest(
      input: tts.SynthesisInput()..text = text,
      voice: _voiceForGemini(voice),
      audioConfig: tts.AudioConfig(
        audioEncoding: tts_enum.AudioEncoding.MP3,
        sampleRateHertz: 24000,
      ),
    );
    final resp = await grpcClient.synthesizeSpeech(
      req,
      options: CallOptions(
        metadata: <String, String>{'authorization': 'Bearer $token'},
      ),
    );
    if (resp.audioContent.isEmpty) return null;
    return Uint8List.fromList(resp.audioContent);
  }

  /// Drains [textChunks], splits into sentences, synthesises all in parallel,
  /// and plays them via [ConcatenatingAudioSource] — starting playback as
  /// soon as the first sentence's audio is ready.
  ///
  /// The public interface (signature, return type, exception types) is
  /// unchanged so [TtsNotifier] and [speak] require no modification.
  Future<void> streamTextToSpeech(
    Stream<String> textChunks, {
    GeminiVoice voice = GeminiVoice.defaultVoice,
  }) async {
    AutoRefreshingAuthClient? authClient;
    ClientChannel? channel;

    try {
      // ── 1. Credentials & token ──────────────────────────────────────────────
      // ignore: avoid_print
      print('🛠️ 1. Loading credentials...');
      final creds = await _loadCredentials();

      // ignore: avoid_print
      print('🛠️ 2. Requesting auth token...');
      authClient = await auth_io.clientViaServiceAccount(
        creds,
        TextToSpeechClient.oauthScopes,
        baseClient: _httpClient,
      );
      // Warm the token before the parallel synthesis burst.
      await authClient.get(
        Uri.parse('https://texttospeech.googleapis.com/v1/voices?pageSize=1'),
      );
      final token = authClient.credentials.accessToken.data;

      // ── 2. gRPC channel (single channel, HTTP/2 multiplexes all chunks) ────
      // ignore: avoid_print
      print('🛠️ 3. Creating gRPC channel...');
      channel = ClientChannel(
        TextToSpeechClient.defaultHost,
        port: 443,
        options: const ChannelOptions(credentials: ChannelCredentials.secure()),
      );
      final grpcClient = TextToSpeechClient(channel);

      // ── 3. Collect full text and split into sentences ───────────────────────
      // ignore: avoid_print
      print('🛠️ 4. Collecting & splitting text...');
      final fullText = await _collectSanitizedText(textChunks);
      if (fullText.isEmpty) {
        throw GoogleCloudTtsException(
          'No text to synthesize after sanitization.',
        );
      }
      final sentences = _splitIntoSentences(fullText);
      // Fall back to the full text as a single chunk if splitting yields nothing.
      final toSynthesize = sentences.isEmpty ? [fullText] : sentences;

      // ignore: avoid_print
      print('🛠️ 5. Synthesizing ${toSynthesize.length} chunk(s) in parallel...');

      // ── 4. Launch ALL synthesis requests concurrently ───────────────────────
      // HTTP/2 multiplexes every call on the same channel — no extra connections.
      // Futures are stored in order so we consume results in sentence order below.
      final futures = toSynthesize
          .map((s) => _synthesizeOne(s, grpcClient, token, voice))
          .toList();

      // ── 5. Ordered queue playback ───────────────────────────────────────────
      await _player.stop();
      await ensureTtsPlaybackThroughSilentSwitch();

      ConcatenatingAudioSource? queue;
      Future<void>? playFuture;

      for (int i = 0; i < futures.length; i++) {
        Uint8List? bytes;
        try {
          bytes = await futures[i];
        } catch (e) {
          debugPrint('[CloudTTS] ⚠ Chunk $i synthesis failed, skipping: $e');
          continue;
        }
        if (bytes == null || bytes.isEmpty) {
          debugPrint('[CloudTTS] ⚠ Chunk $i returned empty audio, skipping.');
          continue;
        }

        final src = _Mp3BytesAudioSource(bytes);

        if (queue == null) {
          // First valid chunk: wire up the player and start playback immediately.
          queue = ConcatenatingAudioSource(children: [src]);
          await _player.setAudioSource(queue);
          playFuture = _player.play();
          // ignore: avoid_print
          print(
            '🔊 [CloudTTS] ▶ Playback started — chunk 0/${futures.length} '
            '(${bytes.length} bytes)',
          );
        } else {
          await queue.add(src);
          // Edge case: if a very short first sentence finished playing before
          // this chunk was appended, the player will be in ProcessingState.completed
          // and won't auto-advance. Seek to the new tail item and resume.
          if (_player.processingState == ProcessingState.completed) {
            unawaited(_player.seek(Duration.zero, index: queue.length - 1));
            playFuture = _player.play();
            debugPrint(
              '[CloudTTS] ↩ Player had already completed; resumed for chunk $i.',
            );
          }
          debugPrint('[CloudTTS] + Appended chunk $i (${bytes.length} bytes)');
        }
      }

      if (queue == null) {
        throw GoogleCloudTtsException(
          'All synthesis chunks returned empty audio.',
        );
      }

      // Block until the queue drains so TtsNotifier only transitions to Idle
      // after the last sentence finishes playing (not after synthesis completes).
      // playFuture resolves when stop() is called externally OR playback ends.
      await playFuture;
      debugPrint('[CloudTTS] ✅ Full queue played.');
    } catch (e, stackTrace) {
      // ignore: avoid_print
      print('🚨 CRITICAL TTS ERROR: $e\n$stackTrace');
      if (e is GrpcError) {
        throw GoogleCloudTtsException('gRPC ${e.code}: ${e.message}');
      }
      rethrow;
    } finally {
      await channel?.shutdown();
      authClient?.close();
    }
  }

  @override
  Future<void> speak(
    String text, {
    GeminiVoice voice = GeminiVoice.defaultVoice,
  }) =>
      streamTextToSpeech(Stream<String>.value(text), voice: voice);

  @override
  Future<void> setPlaybackVolume(double volume) async {
    try {
      await _player.setVolume(volume.clamp(0.0, 1.0));
    } catch (e) {
      debugPrint('[CloudTTS] setPlaybackVolume error: $e');
    }
  }

  @override
  Future<void> stop() async {
    try {
      await _player.stop();
    } catch (e) {
      debugPrint('[CloudTTS] stop error: $e');
    }
  }

  @override
  Future<void> dispose() => _player.dispose();
}

/// In-memory [StreamAudioSource] that serves pre-fetched MP3 bytes to
/// [AudioPlayer] without any temp-file I/O.
///
/// Works on Android, iOS, and (via base64 data URI) web. just_audio's local
/// HTTP proxy makes the byte serving transparent to the player on native.
///
/// The [StreamAudioSource] API is `@experimental` in just_audio but has been
/// stable across every 0.9.x release; the file-level ignore at the top of
/// this file suppresses the annotation warning.
class _Mp3BytesAudioSource extends StreamAudioSource {
  _Mp3BytesAudioSource(this._bytes);
  final Uint8List _bytes;

  @override
  Future<StreamAudioResponse> request([int? start, int? end]) async {
    start ??= 0;
    end ??= _bytes.length;
    return StreamAudioResponse(
      sourceLength: _bytes.length,
      contentLength: end - start,
      offset: start,
      stream: Stream.value(_bytes.sublist(start, end)),
      contentType: 'audio/mpeg',
    );
  }
}
