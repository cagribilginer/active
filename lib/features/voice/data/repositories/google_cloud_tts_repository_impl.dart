import 'dart:async';
import 'dart:io';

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
import 'package:path_provider/path_provider.dart';

const _gcpCredentialsAsset = 'assets/keys/gcp_credentials.json';

/// Thrown when Google Cloud streaming TTS fails.
class GoogleCloudTtsException implements Exception {
  GoogleCloudTtsException(this.message);
  final String message;

  @override
  String toString() => 'GoogleCloudTtsException: $message';
}

/// Text-to-speech via **Google Cloud** gRPC.
///
/// [StreamingSynthesize] only supports PCM-family encodings in this API
/// revision; **MP3** is requested via unary [TextToSpeechClient.synthesizeSpeech],
/// written to [tts_temp.mp3], then played with [just_audio] (stable on iOS).
///
/// [streamTextToSpeech] drains [textChunks], concatenates sanitized segments,
/// then synthesizes once. [speak] passes a single-element stream.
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

  /// Drains [textChunks], runs **SynthesizeSpeech** with **MP3**, writes
  /// `tts_temp.mp3` under the app temp dir, then plays via [AudioPlayer].
  Future<void> streamTextToSpeech(
    Stream<String> textChunks, {
    GeminiVoice voice = GeminiVoice.defaultVoice,
  }) async {
    AutoRefreshingAuthClient? authClient;
    ClientChannel? channel;

    try {
      // ignore: avoid_print — TTS pipeline diagnostics (hang hunting)
      print('🛠️ 1. Loading JSON from assets...');
      final creds = await _loadCredentials();
      // ignore: avoid_print
      print('🛠️ 2. JSON loaded. Requesting auth token from Google...');

      authClient = await auth_io.clientViaServiceAccount(
        creds,
        TextToSpeechClient.oauthScopes,
        baseClient: _httpClient,
      );

      await authClient.get(
        Uri.parse('https://texttospeech.googleapis.com/v1/voices?pageSize=1'),
      );

      var token = authClient.credentials.accessToken.data;

      // ignore: avoid_print
      print('🛠️ 3. Auth token received. Creating gRPC client...');
      channel = ClientChannel(
        TextToSpeechClient.defaultHost,
        port: 443,
        options: const ChannelOptions(credentials: ChannelCredentials.secure()),
      );

      final grpcClient = TextToSpeechClient(channel);

      Future<void> refreshTokenIfNeeded() async {
        if (authClient!.credentials.accessToken.hasExpired) {
          await authClient.get(
            Uri.parse(
              'https://texttospeech.googleapis.com/v1/voices?pageSize=1',
            ),
          );
          token = authClient.credentials.accessToken.data;
        }
      }

      await refreshTokenIfNeeded();

      // ignore: avoid_print
      print('🛠️ 4. gRPC client ready. Collecting text for MP3 synthesis...');
      final text = await _collectSanitizedText(textChunks);
      if (text.isEmpty) {
        throw GoogleCloudTtsException(
          'No text to synthesize after sanitization.',
        );
      }

      await refreshTokenIfNeeded();

      // ignore: avoid_print — unary MP3 (StreamingSynthesize does not allow MP3).
      print('☁️ gRPC SynthesizeSpeech (MP3) starting...');

      final synthReq = tts.SynthesizeSpeechRequest(
        input: tts.SynthesisInput()..text = text,
        voice: _voiceForGemini(voice),
        audioConfig: tts.AudioConfig(
          audioEncoding: tts_enum.AudioEncoding.MP3,
          sampleRateHertz: 24000,
        ),
      );

      final response = await grpcClient.synthesizeSpeech(
        synthReq,
        options: CallOptions(metadata: <String, String>{
          'authorization': 'Bearer $token',
        }),
      );

      if (response.audioContent.isEmpty) {
        throw GoogleCloudTtsException('Empty MP3 payload from API.');
      }

      // ignore: avoid_print
      print(
        '🔊 MP3 received from Google (${response.audioContent.length} bytes)',
      );

      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/tts_temp.mp3');
      await file.writeAsBytes(response.audioContent, flush: true);

      await _player.stop();
      await ensureTtsPlaybackThroughSilentSwitch();
      await _player.setFilePath(file.path);
      await _player.play();

      debugPrint(
        '[CloudTTS] MP3 playback started (${response.audioContent.length} bytes).',
      );
    } catch (e, stackTrace) {
      // ignore: avoid_print
      print('🚨 CRITICAL TTS HANG ERROR: $e\n$stackTrace');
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
