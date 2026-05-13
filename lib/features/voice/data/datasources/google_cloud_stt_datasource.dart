import 'dart:async';
import 'dart:convert';

import 'package:active/core/config/app_env.dart';
import 'package:active/core/config/voice_config.dart';
import 'package:active/features/voice/data/audio/voice_recording_audio_session.dart';
import 'package:active/features/voice/domain/entities/transcript_entity.dart';
import 'package:flutter/foundation.dart' show Uint8List, debugPrint, kIsWeb;
import 'package:http/http.dart' as http;
import 'package:record/record.dart';

// Conditional import: on web → dart:html MediaRecorder; on native → stub.
import 'platform/recorder_web.dart'
    if (dart.library.io) 'platform/recorder_stub.dart';

/// Sends recorded microphone audio to the Google Cloud Speech-to-Text **v2**
/// REST API using the **Chirp 2** multilingual model and returns a
/// [TranscriptEntity].
///
/// ## Why v2 + Chirp 2
/// - Dramatically higher word-error-rate on Turkish, English, and TR/EN
///   code-switched speech compared to the v1 base model.
/// - `language_codes: ["auto"]` lets Chirp 2 detect the spoken language
///   per-utterance — no per-user language config needed on the client.
/// - Word-level confidence is available; automatic punctuation is on by default.
///
/// ## Authentication
/// Uses a plain REST **API key** (`GOOGLE_CLOUD_STT_API_KEY`) **and** a GCP
/// project ID (`GOOGLE_CLOUD_PROJECT_ID`), both read from the `.env` asset or
/// `--dart-define`. No service-account JSON is required; the v2 inline
/// recognizer endpoint (`recognizers/_:recognize`) accepts API-key auth.
///
/// ## Platform paths
///
/// ### Web (batch)
///   1. [startRecording]    — MediaRecorder accumulates `webm/opus` chunks.
///   2. [stopAndTranscribe] — stops recorder, POSTs bytes to Google Cloud STT
///                            with `auto_decoding_config` (self-describing
///                            container), returns transcript.
///
/// ### Native (collect-and-post)
///   1. [startStreaming]    — validates the API key and project ID (throws
///                            immediately if absent), then streams PCM16 chunks
///                            into an in-memory buffer via the `record` package.
///   2. [stopStreaming]     — mic off, collected PCM is POSTed with
///                            `explicit_decoding_config` (LINEAR16, 16 kHz,
///                            mono), returns the [TranscriptEntity] directly
///                            (or `null` if the buffer was empty). Throws on
///                            HTTP errors.
class GoogleCloudSttDatasource {
  GoogleCloudSttDatasource({
    http.Client? client,
    AudioRecorder? recorder,
  })  : _client = client ?? http.Client(),
        _recorder = kIsWeb ? null : (recorder ?? AudioRecorder()),
        _platformRecorder = PlatformRecorder();

  final http.Client _client;
  final AudioRecorder? _recorder;
  final PlatformRecorder _platformRecorder;

  // Native streaming state
  final List<int> _audioBuffer = [];
  StreamSubscription<List<int>>? _audioSub;

  // sync: true — add() fires listeners synchronously so the VoiceControllerNotifier
  // _onTranscript callback updates state BEFORE stopStreaming() returns and the
  // subscription is cancelled.
  final _transcriptController =
      StreamController<TranscriptEntity>.broadcast(sync: true);

  /// Broadcast stream of final transcript events (native path).
  Stream<TranscriptEntity> get transcriptStream =>
      _transcriptController.stream;

  static const _sttHost = 'https://speech.googleapis.com';

  /// Builds the v2 inline-recognizer URL for the given [projectId] and
  /// [apiKey].  Location is `global`; Chirp 2 is available globally.
  String _buildUrl(String projectId, String apiKey) =>
      '$_sttHost/v2/projects/$projectId/locations/global'
      '/recognizers/_:recognize?key=$apiKey';

  // ─── Web batch path ──────────────────────────────────────────────────────────

  /// Starts microphone recording (web only).
  Future<void> startRecording() => _platformRecorder.start();

  /// Stops recording, sends audio to Google Cloud STT v2, returns transcript.
  Future<TranscriptEntity> stopAndTranscribe() async {
    final bytes = await _platformRecorder.stop();
    return _callStt(
      audioContent: base64.encode(bytes),
      isNative: false,
    );
  }

  // ─── Native collect-and-post path ────────────────────────────────────────────

  /// Opens the microphone and begins buffering PCM16 audio (native only).
  ///
  /// Validates [GOOGLE_CLOUD_STT_API_KEY] and [GOOGLE_CLOUD_PROJECT_ID]
  /// **before** opening the mic so that misconfigured credentials surface as an
  /// immediate [VoiceStateError] rather than a silent failure discovered only
  /// when the user finishes speaking.
  Future<void> startStreaming() async {
    final recorder = _recorder;
    if (recorder == null) {
      throw StateError('AudioRecorder is unavailable on this platform.');
    }

    // Fail-fast: check credentials before touching the microphone.
    final apiKey = resolveGoogleCloudSttApiKey();
    if (apiKey.isEmpty) {
      debugPrint(
        '🚨 CRITICAL STT ERROR: GOOGLE_CLOUD_STT_API_KEY is not set. '
        'Add it to your .env file or pass --dart-define=GOOGLE_CLOUD_STT_API_KEY=<key>.',
      );
      throw Exception(
        'GOOGLE_CLOUD_STT_API_KEY is not configured. '
        'Add it to .env or pass it via --dart-define.',
      );
    }

    final projectId = resolveGoogleCloudProjectId();
    if (projectId.isEmpty) {
      debugPrint(
        '🚨 CRITICAL STT ERROR: GOOGLE_CLOUD_PROJECT_ID is not set. '
        'Add it to your .env file or pass --dart-define=GOOGLE_CLOUD_PROJECT_ID=<id>.',
      );
      throw Exception(
        'GOOGLE_CLOUD_PROJECT_ID is not configured. '
        'Add it to .env or pass it via --dart-define.',
      );
    }

    final hasPerm = await recorder.hasPermission();
    if (!hasPerm) throw Exception('Microphone permission denied.');

    // Reconfigure the iOS AVAudioSession for capture before opening the mic.
    // TTS playback leaves the session in a speech-playback preset; without this
    // call the audio route stays in playback-only mode and the record package
    // receives no data, leaving _audioBuffer empty after the user speaks.
    await ensureVoiceRecordingAudioSession();

    _audioBuffer.clear();

    final audioStream = await recorder.startStream(
      const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: VoiceConfig.nativeSampleRate,
        numChannels: VoiceConfig.channels,
      ),
    );

    debugPrint(
        '[STT] startStreaming: mic open — buffering PCM at ${VoiceConfig.nativeSampleRate} Hz');

    var firstChunk = true;
    _audioSub = audioStream.listen(
      (chunk) {
        if (firstChunk) {
          debugPrint('[STT] first audio chunk received: ${chunk.length} bytes');
          firstChunk = false;
        }
        _audioBuffer.addAll(chunk);
      },
      onError: (Object e) => _transcriptController.addError(e),
      cancelOnError: false,
    );
  }

  /// Stops the mic, POSTs collected PCM to Google Cloud STT v2, and returns
  /// the [TranscriptEntity] (native only).
  ///
  /// Returns `null` when no audio was captured (empty buffer).
  /// Throws on HTTP / API errors so the caller can surface them in the UI.
  Future<TranscriptEntity?> stopStreaming() async {
    await _audioSub?.cancel();
    _audioSub = null;

    final recorder = _recorder;
    if (recorder != null && await recorder.isRecording()) {
      await recorder.stop();
    }

    if (_audioBuffer.isEmpty) {
      debugPrint('[STT] stopStreaming: buffer empty — no audio captured');
      return null;
    }

    final bytes = Uint8List.fromList(_audioBuffer);
    _audioBuffer.clear();

    debugPrint(
        '[STT] stopStreaming: ${bytes.length} bytes buffered — POSTing to Google Cloud STT v2 (Chirp 2)…');

    final transcript = await _callStt(
      audioContent: base64.encode(bytes),
      isNative: true,
    ); // throws on HTTP / API error

    debugPrint(
      '[STT] stopStreaming: transcript="${transcript.text}" '
      '(confidence=${transcript.confidence.toStringAsFixed(2)}, '
      'detectedLanguage=${transcript.detectedLanguage ?? "n/a"})',
    );
    return transcript;
  }

  // ─── Amplitude ───────────────────────────────────────────────────────────────

  /// Returns the current microphone amplitude in dBFS while recording
  /// (native only).  Returns `null` on web or when not recording.
  ///
  /// Typical dBFS range: –160 (silence) … 0 (clip).  A value above –40 dBFS
  /// is generally considered audible speech.
  Future<double?> getAmplitude() async {
    final recorder = _recorder;
    if (recorder == null) return null;
    if (!await recorder.isRecording()) return null;
    final a = await recorder.getAmplitude();
    return a.current;
  }

  // ─── Lifecycle ───────────────────────────────────────────────────────────────

  Future<void> dispose() async {
    _platformRecorder.dispose();
    await stopStreaming();
    await _transcriptController.close();
    _recorder?.dispose();
  }

  // ─── Google Cloud STT v2 REST helper ─────────────────────────────────────────

  /// Posts [audioContent] (base64) to the STT v2 inline-recognizer endpoint.
  ///
  /// [isNative] selects the decoding config:
  ///   - `true`  → `explicit_decoding_config` (LINEAR16, 16 kHz, 1 channel).
  ///   - `false` → `auto_decoding_config` (self-describing WebM/Opus from the
  ///               browser's MediaRecorder; no extra params needed).
  Future<TranscriptEntity> _callStt({
    required String audioContent,
    required bool isNative,
  }) async {
    final apiKey = resolveGoogleCloudSttApiKey();
    if (apiKey.isEmpty) {
      debugPrint(
        '🚨 CRITICAL STT ERROR: GOOGLE_CLOUD_STT_API_KEY is not set. '
        'Add it to your .env file or pass --dart-define=GOOGLE_CLOUD_STT_API_KEY=<key>.',
      );
      throw Exception(
        'GOOGLE_CLOUD_STT_API_KEY is not configured. '
        'Add it to .env or pass it via --dart-define.',
      );
    }

    final projectId = resolveGoogleCloudProjectId();
    if (projectId.isEmpty) {
      debugPrint(
        '🚨 CRITICAL STT ERROR: GOOGLE_CLOUD_PROJECT_ID is not set. '
        'Add it to your .env file or pass --dart-define=GOOGLE_CLOUD_PROJECT_ID=<id>.',
      );
      throw Exception(
        'GOOGLE_CLOUD_PROJECT_ID is not configured. '
        'Add it to .env or pass it via --dart-define.',
      );
    }

    final decodingConfig = isNative
        ? {
            'explicit_decoding_config': {
              'encoding': 'LINEAR16',
              'sample_rate_hertz': VoiceConfig.nativeSampleRate,
              'audio_channel_count': VoiceConfig.channels,
            }
          }
        : {'auto_decoding_config': <String, dynamic>{}};

    final body = jsonEncode({
      'config': {
        ...decodingConfig,
        'language_codes': ['auto'],
        'model': 'chirp_2',
        'features': {
          'enable_automatic_punctuation': true,
          'enable_word_confidence': true,
        },
      },
      'content': audioContent,
    });

    final response = await _client
        .post(
          Uri.parse(_buildUrl(projectId, apiKey)),
          headers: {'Content-Type': 'application/json'},
          body: body,
        )
        .timeout(const Duration(seconds: 30));

    if (response.statusCode != 200) {
      throw Exception(
        'Google Cloud STT v2 error ${response.statusCode}: ${response.body}',
      );
    }

    return _parseResponse(response.body);
  }

  TranscriptEntity _parseResponse(String body) {
    final json = jsonDecode(body) as Map<String, dynamic>;
    final results = json['results'] as List<dynamic>?;

    if (results == null || results.isEmpty) {
      debugPrint(
        '[STT] _parseResponse: no results returned — Google heard no recognisable speech. '
        'Check microphone level, language, and audio quality.',
      );
      return TranscriptEntity(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        text: '',
        confidence: 0.0,
        isFinal: true,
        timestamp: Duration.zero,
        processingTime: Duration.zero,
      );
    }

    // Google Cloud STT v2 may return multiple result segments (e.g. for audio
    // with natural pauses). Concatenate all best-alternative transcripts and
    // compute a length-weighted confidence across segments.
    //
    // Chirp 2 may omit `confidence` on some segments (per Google docs: "may
    // not be set"). When a segment has no confidence we treat it as 1.0 so
    // high-quality segments don't pull the average down.
    final textBuffer = StringBuffer();
    double weightedConfSum = 0.0;
    int totalChars = 0;
    String? detectedLanguage; // take the language from the first segment

    for (final result in results) {
      final map = result as Map<String, dynamic>;

      final alternatives = map['alternatives'] as List<dynamic>?;
      if (alternatives == null || alternatives.isEmpty) continue;

      final best = alternatives.first as Map<String, dynamic>;
      final text = (best['transcript'] as String?) ?? '';
      if (text.isEmpty) continue;

      if (textBuffer.isNotEmpty) textBuffer.write(' ');
      textBuffer.write(text);

      final segConf = (best['confidence'] as num?)?.toDouble() ?? 1.0;
      weightedConfSum += segConf * text.length;
      totalChars += text.length;

      // v2 exposes detected language per result
      detectedLanguage ??= map['language_code'] as String?;
    }

    final finalConf =
        totalChars > 0 ? weightedConfSum / totalChars : 0.0;

    return TranscriptEntity(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      text: textBuffer.toString(),
      confidence: finalConf,
      isFinal: true,
      timestamp: Duration.zero,
      processingTime: Duration.zero,
      detectedLanguage: detectedLanguage,
    );
  }
}
