import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:active/core/config/voice_config.dart';
import 'package:active/features/voice/domain/entities/transcript_entity.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:http/http.dart' as http;
import 'package:record/record.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

// Conditional import: on web → dart:html MediaRecorder; on native → stub.
// dart.library.io is available on native but NOT on Flutter Web, so the
// condition effectively selects the right file on each platform.
import 'platform/recorder_web.dart'
    if (dart.library.io) 'platform/recorder_stub.dart';
import 'platform/native_websocket_stub.dart'
    if (dart.library.io) 'platform/native_websocket_io.dart';

/// Handles voice capture and transcription via two platform-specific paths:
///
/// ## Web (Chrome) — HTTP batch
///   1. [startRecording]     — MediaRecorder accumulates `webm/opus` chunks.
///   2. [stopAndTranscribe]  — stops recorder, POSTs bytes to Deepgram REST
///                             (`/v1/listen`), returns a [TranscriptEntity].
///
/// ## Native (Android / iOS) — WebSocket streaming
///   1. [startStreaming]     — record AudioRecorder + Deepgram WebSocket.
///   2. [transcriptStream]  — broadcast [Stream] of live [TranscriptEntity].
///   3. [stopStreaming]      — mic off, socket closed.
class DeepgramRealtimeDataSource {
  DeepgramRealtimeDataSource({AudioRecorder? recorder})
      // AudioRecorder is unused on web; null avoids platform-channel init.
      : _recorder = kIsWeb ? null : (recorder ?? AudioRecorder()),
        _platformRecorder = PlatformRecorder();

  final AudioRecorder? _recorder;
  final PlatformRecorder _platformRecorder;

  // Native WebSocket streaming state
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _socketSub;
  StreamSubscription<List<int>>? _audioSub;

  final _transcriptController =
      StreamController<TranscriptEntity>.broadcast();

  /// Broadcast stream of live transcript events (native WebSocket path only).
  Stream<TranscriptEntity> get transcriptStream =>
      _transcriptController.stream;

  // ---------------------------------------------------------------------------
  // Web batch path
  // ---------------------------------------------------------------------------

  /// Starts microphone recording (web only).
  ///
  /// Triggers the browser mic-permission dialog on first use.
  /// Throws on denial or if the browser does not support webm/opus.
  Future<void> startRecording() => _platformRecorder.start();

  /// Stops recording, sends audio to Deepgram REST API, returns transcript.
  ///
  /// Throws on HTTP error or empty transcript.
  Future<TranscriptEntity> stopAndTranscribe() async {
    final apiKey = _requireApiKey();
    final bytes = await _platformRecorder.stop();
    return _postToDeepgram(bytes, apiKey);
  }

  // ---------------------------------------------------------------------------
  // Native WebSocket streaming path
  // ---------------------------------------------------------------------------

  /// Opens mic + Deepgram WebSocket (native only).
  Future<void> startStreaming() async {
    final apiKey = _requireApiKey();
    await _startStreamingNative(apiKey);
  }

  /// Stops mic and closes the Deepgram WebSocket gracefully (native only).
  Future<void> stopStreaming() async {
    await _stopNative();

    if (_channel != null) {
      try {
        _channel!.sink.add(jsonEncode({'type': 'CloseStream'}));
        await _channel!.sink.close();
      } catch (_) {}
      _channel = null;
    }

    await _socketSub?.cancel();
    _socketSub = null;
  }

  // ---------------------------------------------------------------------------
  // Lifecycle
  // ---------------------------------------------------------------------------

  Future<void> dispose() async {
    _platformRecorder.dispose();
    await stopStreaming();
    await _transcriptController.close();
    _recorder?.dispose();
  }

  // ---------------------------------------------------------------------------
  // HTTP REST helper (web path)
  // ---------------------------------------------------------------------------

  Future<TranscriptEntity> _postToDeepgram(
    Uint8List bytes,
    String apiKey,
  ) async {
    final uri = Uri.parse(
      'https://api.deepgram.com/v1/listen'
      '?model=nova-3'
      '&language=en-US'
      '&smart_format=true',
    );

    final response = await http.post(
      uri,
      headers: {
        'Authorization': 'Token $apiKey',
        'Content-Type': 'audio/webm',
      },
      body: bytes,
    );

    if (response.statusCode != 200) {
      throw Exception(
        'Deepgram API error ${response.statusCode}: ${response.body}',
      );
    }

    return _parseRestResponse(response.body);
  }

  TranscriptEntity _parseRestResponse(String body) {
    final json = jsonDecode(body) as Map<String, dynamic>;
    final results = json['results'] as Map<String, dynamic>? ?? {};
    final channels = results['channels'] as List<dynamic>? ?? [];

    if (channels.isEmpty) {
      throw Exception('Deepgram returned no channels. Check your API key.');
    }

    final alternatives =
        (channels[0] as Map<String, dynamic>)['alternatives'] as List<dynamic>? ?? [];

    if (alternatives.isEmpty) {
      throw Exception('Deepgram returned no alternatives.');
    }

    final best = alternatives[0] as Map<String, dynamic>;
    final text = (best['transcript'] as String?) ?? '';
    final confidence = (best['confidence'] as num?)?.toDouble() ?? 0.0;

    return TranscriptEntity(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      text: text,
      confidence: confidence,
      isFinal: true,
      timestamp: Duration.zero,
      processingTime: Duration.zero,
    );
  }

  // ---------------------------------------------------------------------------
  // Native streaming helpers
  // ---------------------------------------------------------------------------

  Future<void> _startStreamingNative(String apiKey) async {
    final recorder = _recorder;
    if (recorder == null) {
      throw StateError('AudioRecorder is unavailable on this platform.');
    }

    final hasPerm = await recorder.hasPermission();
    if (!hasPerm) throw Exception('Microphone permission denied.');

    final audioStream = await recorder.startStream(
      const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: VoiceConfig.nativeSampleRate,
        numChannels: VoiceConfig.channels,
      ),
    );

    _channel = connectNativeWebSocket(
      Uri.parse(VoiceConfig.buildWsUrl(apiKey: apiKey)),
      apiKey,
    );
    try {
      await _channel!.ready;
    } catch (e) {
      await recorder.stop();
      throw Exception('Deepgram WebSocket failed to connect: $e');
    }

    _socketSub = _channel!.stream.listen(
      _onSocketMessage,
      onError: (Object e) => _transcriptController.addError(e),
      onDone: () {},
      cancelOnError: false,
    );

    _audioSub = audioStream.listen(
      (chunk) => _channel?.sink.add(chunk),
      onError: (Object e) => _transcriptController.addError(e),
      cancelOnError: false,
    );
  }

  Future<void> _stopNative() async {
    await _audioSub?.cancel();
    _audioSub = null;

    final recorder = _recorder;
    if (recorder != null && await recorder.isRecording()) {
      await recorder.stop();
    }
  }

  // ---------------------------------------------------------------------------
  // WebSocket message parser (native path)
  // ---------------------------------------------------------------------------

  void _onSocketMessage(dynamic data) {
    if (data is! String) return;

    final Map<String, dynamic> envelope;
    try {
      envelope = jsonDecode(data) as Map<String, dynamic>;
    } catch (_) {
      return;
    }

    if (envelope['type'] != 'Results') return;

    final channel = envelope['channel'] as Map<String, dynamic>?;
    final alternatives = channel?['alternatives'] as List<dynamic>?;
    if (alternatives == null || alternatives.isEmpty) return;

    final best = alternatives.first as Map<String, dynamic>;
    final text = (best['transcript'] as String?) ?? '';
    if (text.isEmpty) return;

    _transcriptController.add(
      TranscriptEntity(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        text: text,
        confidence: (best['confidence'] as num?)?.toDouble() ?? 0.0,
        isFinal: (envelope['is_final'] as bool?) ?? false,
        timestamp: Duration.zero,
        processingTime: Duration.zero,
      ),
    );
  }

  // ---------------------------------------------------------------------------

  String _requireApiKey() {
    final key = dotenv.env['DEEPGRAM_API_KEY'] ?? '';
    if (key.isEmpty) {
      throw Exception('DEEPGRAM_API_KEY is not set. Add it to your .env file.');
    }
    return key;
  }
}
