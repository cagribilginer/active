// StreamAudioSource and StreamAudioResponse are marked @experimental by
// just_audio but have been stable across all 0.9.x releases. The annotation
// reflects API-evolution risk, not instability. We suppress the warning here
// rather than fall back to a temp-file approach that breaks on web.
// ignore_for_file: experimental_member_use

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';

/// Thin Google Cloud Text-to-Speech wrapper that calls the synchronous REST
/// endpoint and plays the returned MP3 via just_audio.
///
/// Design constraints:
/// • No-op when [_apiKey] is absent — the app works without a key.
/// • Skips responses over [_maxChars] to protect free-tier quota.
/// • All network / playback errors are caught silently — TTS is optional.
/// • Uses [_BytesAudioSource] (in-memory StreamAudioSource) so the same
///   code path works on Android, iOS, and web — no temp-file I/O needed.
///
/// Google Cloud TTS free tier:
/// • Neural2 voices: 1 million characters/month free.
/// • Auth: API key passed as `key` query parameter (no OAuth needed).
/// • Response: JSON { "audioContent": "<base64 MP3>" }.
class TtsService {
  static const _voiceName = 'en-US-Neural2-F';
  static const _languageCode = 'en-US';
  static const _maxChars = 1000;
  static const _endpoint =
      'https://texttospeech.googleapis.com/v1/text:synthesize';

  final http.Client _client;
  final AudioPlayer _player;
  final String _apiKey;

  TtsService({required http.Client client, required String apiKey})
      : _client = client,
        _player = AudioPlayer(),
        _apiKey = apiKey;

  bool get isConfigured => _apiKey.isNotEmpty;

  /// Speaks [text] aloud via Google Cloud TTS.
  ///
  /// Returns immediately (no-op) when:
  /// • [_apiKey] is empty
  /// • [text] is blank or exceeds [_maxChars]
  ///
  /// All other errors (network, playback) are caught silently.
  Future<void> speak(String text) async {
    debugPrint('[TTS] speak() called with text length: ${text.length}');

    if (!isConfigured) {
      debugPrint('[TTS] API key not configured, skipping.');
      return;
    }

    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      debugPrint('[TTS] Text is empty after trim, skipping.');
      return;
    }

    if (trimmed.length > _maxChars) {
      debugPrint(
          '[TTS] Text length ${trimmed.length} exceeds max $_maxChars, skipping.');
      return;
    }

    debugPrint('[TTS] Requesting MP3 from Google Cloud TTS...');
    try {
      final response = await _client
          .post(
            Uri.parse('$_endpoint?key=$_apiKey'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'input': {'text': trimmed},
              'voice': {
                'languageCode': _languageCode,
                'name': _voiceName,
              },
              'audioConfig': {'audioEncoding': 'MP3'},
            }),
          )
          .timeout(const Duration(seconds: 15));

      debugPrint('[TTS] HTTP response status: ${response.statusCode}');

      if (response.statusCode != 200) {
        debugPrint(
            '[TTS] Failed: received status ${response.statusCode}, response: ${response.body}');
        return;
      }

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      final audioBytes = base64.decode(json['audioContent'] as String);

      debugPrint('[TTS] Received MP3, size: ${audioBytes.length} bytes');

      await _player.stop();
      await _player.setAudioSource(_BytesAudioSource(audioBytes));
      debugPrint('[TTS] Audio source set, starting playback...');
      await _player.play();
      debugPrint('[TTS] Playback started.');
    } catch (e) {
      debugPrint('[TTS] Error: $e');
      // Network / playback errors must never surface to the UI.
    }
  }

  Future<void> stop() => _player.stop();

  Future<void> dispose() => _player.dispose();
}

/// In-memory [StreamAudioSource] that serves pre-fetched MP3 bytes.
///
/// Works identically on Android, iOS, and web — just_audio internally
/// uses a local HTTP proxy on native and a base64 data URI on web.
/// Marked [@experimental] by just_audio but stable across all 0.9.x
/// releases and widely used in production.
class _BytesAudioSource extends StreamAudioSource {
  final List<int> _bytes;

  _BytesAudioSource(List<int> bytes) : _bytes = bytes;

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
