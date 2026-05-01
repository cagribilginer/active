import 'dart:async';
import 'dart:convert';

import 'package:active/core/config/app_env.dart';
import 'package:active/core/config/voice_config.dart';
import 'package:active/features/voice/domain/entities/transcript_entity.dart';
import 'package:flutter/foundation.dart' show Uint8List, kIsWeb;
import 'package:http/http.dart' as http;
import 'package:record/record.dart';

// Conditional import: on web → dart:html MediaRecorder; on native → stub.
import 'platform/recorder_web.dart'
    if (dart.library.io) 'platform/recorder_stub.dart';

/// Sends recorded microphone audio to the Google Cloud Speech-to-Text v1
/// REST API and returns a [TranscriptEntity].
///
/// ## Platform paths
///
/// ### Web (batch)
///   1. [startRecording]     — MediaRecorder accumulates `webm/opus` chunks.
///   2. [stopAndTranscribe]  — stops recorder, POSTs bytes to Google Cloud STT
///                             with `encoding: WEBM_OPUS`, returns transcript.
///
/// ### Native (collect-and-post)
///   1. [startStreaming]     — AudioRecorder streams PCM16 chunks into an
///                             in-memory buffer.
///   2. [stopStreaming]      — mic off, collected PCM is POSTed to Google
///                             Cloud STT with `encoding: LINEAR16`, and the
///                             resulting [TranscriptEntity] is emitted on
///                             [transcriptStream] **synchronously** (the
///                             stream uses `sync: true`) so the
///                             [VoiceControllerNotifier] state is updated
///                             before [stopStreaming] returns.
///   3. [transcriptStream]  — broadcast stream of final [TranscriptEntity].
///
/// ## API key
/// Read via [resolveGoogleCloudSttApiKey] (`.env` → `GOOGLE_CLOUD_STT_API_KEY`
/// or `--dart-define=GOOGLE_CLOUD_STT_API_KEY=...`).
/// Throws when the key is absent so callers surface the error in the UI.
class GoogleCloudSttDatasource {
  GoogleCloudSttDatasource({
    http.Client? client,
    AudioRecorder? recorder,
    this.languageCode            = 'tr-TR',
    this.alternativeLanguageCodes = const ['en-US'],
  })  : _client           = client ?? http.Client(),
        _recorder         = kIsWeb ? null : (recorder ?? AudioRecorder()),
        _platformRecorder = PlatformRecorder();

  final http.Client     _client;
  final AudioRecorder?  _recorder;
  final PlatformRecorder _platformRecorder;

  /// BCP-47 language code sent as the primary language to Google Cloud STT.
  final String languageCode;

  /// Optional secondary languages sent as `alternativeLanguageCodes`.
  final List<String> alternativeLanguageCodes;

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

  static const _endpoint = 'https://speech.googleapis.com/v1/speech:recognize';

  // ─── Web batch path ──────────────────────────────────────────────────────────

  /// Starts microphone recording (web only).
  Future<void> startRecording() => _platformRecorder.start();

  /// Stops recording, sends audio to Google Cloud STT, returns transcript.
  Future<TranscriptEntity> stopAndTranscribe() async {
    final bytes = await _platformRecorder.stop();
    return _callStt(
      audioContent:    base64.encode(bytes),
      encoding:        'WEBM_OPUS',
      sampleRateHertz: null, // self-describing container — omit the field
    );
  }

  // ─── Native collect-and-post path ────────────────────────────────────────────

  /// Opens the microphone and begins buffering PCM16 audio (native only).
  Future<void> startStreaming() async {
    final recorder = _recorder;
    if (recorder == null) {
      throw StateError('AudioRecorder is unavailable on this platform.');
    }

    final hasPerm = await recorder.hasPermission();
    if (!hasPerm) throw Exception('Microphone permission denied.');

    _audioBuffer.clear();

    final audioStream = await recorder.startStream(
      const RecordConfig(
        encoder:     AudioEncoder.pcm16bits,
        sampleRate:  VoiceConfig.nativeSampleRate,
        numChannels: VoiceConfig.channels,
      ),
    );

    _audioSub = audioStream.listen(
      (chunk) => _audioBuffer.addAll(chunk),
      onError: (Object e) => _transcriptController.addError(e),
      cancelOnError: false,
    );
  }

  /// Stops mic, POSTs collected PCM to Google Cloud STT, emits result on
  /// [transcriptStream] (native only).
  ///
  /// Because the stream controller uses `sync: true`, the [TranscriptEntity]
  /// is delivered to all listeners **before** this method returns — ensuring
  /// the [VoiceControllerNotifier] state is updated while the subscription is
  /// still active.
  Future<void> stopStreaming() async {
    await _audioSub?.cancel();
    _audioSub = null;

    final recorder = _recorder;
    if (recorder != null && await recorder.isRecording()) {
      await recorder.stop();
    }

    if (_audioBuffer.isEmpty) return;

    final bytes = Uint8List.fromList(_audioBuffer);
    _audioBuffer.clear();

    try {
      final transcript = await _callStt(
        audioContent:    base64.encode(bytes),
        encoding:        'LINEAR16',
        sampleRateHertz: VoiceConfig.nativeSampleRate,
      );
      // sync stream — fires _onTranscript synchronously before we return
      _transcriptController.add(transcript);
    } catch (e) {
      _transcriptController.addError(e);
    }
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

  // ─── Google Cloud STT REST helper ────────────────────────────────────────────

  Future<TranscriptEntity> _callStt({
    required String audioContent,
    required String encoding,
    int? sampleRateHertz,
  }) async {
    final apiKey = resolveGoogleCloudSttApiKey();
    if (apiKey.isEmpty) {
      throw Exception(
        'GOOGLE_CLOUD_STT_API_KEY is not set. Add it to your .env file.',
      );
    }

    final config = <String, dynamic>{
      'encoding':     encoding,
      'languageCode': languageCode,
      if (sampleRateHertz != null) 'sampleRateHertz': sampleRateHertz,
      if (alternativeLanguageCodes.isNotEmpty)
        'alternativeLanguageCodes': alternativeLanguageCodes,
    };

    final response = await _client
        .post(
          Uri.parse('$_endpoint?key=$apiKey'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'config': config,
            'audio': {'content': audioContent},
          }),
        )
        .timeout(const Duration(seconds: 30));

    if (response.statusCode != 200) {
      throw Exception(
        'Google Cloud STT error ${response.statusCode}: ${response.body}',
      );
    }

    return _parseResponse(response.body);
  }

  TranscriptEntity _parseResponse(String body) {
    final json = jsonDecode(body) as Map<String, dynamic>;
    final results = json['results'] as List<dynamic>?;

    if (results == null || results.isEmpty) {
      // Silence / no speech detected — return empty transcript gracefully.
      return TranscriptEntity(
        id:             DateTime.now().millisecondsSinceEpoch.toString(),
        text:           '',
        confidence:     0.0,
        isFinal:        true,
        timestamp:      Duration.zero,
        processingTime: Duration.zero,
      );
    }

    // Google Cloud STT may return multiple result segments (e.g. for long audio
    // with natural pauses). Concatenate all best-alternative transcripts.
    final textBuffer  = StringBuffer();
    double totalConf  = 0.0;
    int    resultCount = 0;

    for (final result in results) {
      final alternatives =
          (result as Map<String, dynamic>)['alternatives'] as List<dynamic>?;
      if (alternatives == null || alternatives.isEmpty) continue;

      final best = alternatives.first as Map<String, dynamic>;
      final text = (best['transcript'] as String?) ?? '';
      if (text.isNotEmpty) {
        if (textBuffer.isNotEmpty) textBuffer.write(' ');
        textBuffer.write(text);
        totalConf += (best['confidence'] as num?)?.toDouble() ?? 0.0;
        resultCount++;
      }
    }

    return TranscriptEntity(
      id:             DateTime.now().millisecondsSinceEpoch.toString(),
      text:           textBuffer.toString(),
      confidence:     resultCount > 0 ? totalConf / resultCount : 0.0,
      isFinal:        true,
      timestamp:      Duration.zero,
      processingTime: Duration.zero,
    );
  }
}
