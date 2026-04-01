import 'package:flutter/foundation.dart' show kIsWeb;

/// Deepgram real-time streaming configuration.
///
/// ## Web vs native audio strategy
///
/// | Platform | Capture              | Encoding                     |
/// |----------|----------------------|------------------------------|
/// | Web      | dart:html MediaRecorder | webm/opus (self-describing) |
/// | Native   | record AudioRecorder | linear16 raw PCM @ 16 kHz    |
///
/// On web we omit encoding/sample_rate params from the Deepgram URL because
/// the webm/opus container produced by MediaRecorder is self-describing — Deepgram
/// auto-detects format, channels, and sample-rate from its headers.
///
/// On native we send raw PCM so we must explicitly declare encoding and rate.
///
/// ## WebSocket authentication
/// Browsers forbid custom WebSocket headers, so web auth uses `?token=`.
/// Native platforms use the `Authorization` header instead, so the token must
/// not be duplicated in the query string there.
class VoiceConfig {
  VoiceConfig._();

  // ---------------------------------------------------------------------------
  // Audio capture
  // ---------------------------------------------------------------------------

  /// PCM sample rate for native platforms (Android / iOS / desktop).
  static const int nativeSampleRate = 16000;

  /// MediaRecorder default sample rate for Chrome / Edge.
  static const int webSampleRate = 48000;

  /// Mono channel — used for native PCM config.
  static const int channels = 1;

  // ---------------------------------------------------------------------------
  // Deepgram WebSocket
  // ---------------------------------------------------------------------------

  static const String _baseUrl = 'wss://api.deepgram.com/v1/listen';

  /// Best accuracy/latency trade-off as of 2025.
  static const String model = 'nova-3';
  static const String language = 'en-US';

  /// Builds the full Deepgram WebSocket URL for the current platform.
  ///
  /// On web the [apiKey] is embedded as `?token=` because browsers cannot set
  /// custom WebSocket headers. On native the URL omits `token` and auth is sent
  /// via the `Authorization` handshake header instead.
  static String buildWsUrl({required String apiKey}) {
    // params applied on every platform
    const common =
        'model=$model'
        '&language=$language'
        '&interim_results=true'
        '&endpointing=300';

    // On web: webm/opus container is self-describing → no encoding/rate needed.
    // On native: raw PCM has no container → must declare encoding and rate.
    final platformParams = kIsWeb
        ? ''
        : '&encoding=linear16&sample_rate=$nativeSampleRate&channels=$channels';

    final authParams = kIsWeb ? 'token=$apiKey&' : '';
    return '$_baseUrl?$authParams$common$platformParams';
  }
}
