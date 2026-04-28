// StreamAudioSource and StreamAudioResponse are marked @experimental by
// just_audio but have been stable across all 0.9.x releases. The annotation
// reflects API-evolution risk, not instability — we suppress the warning here
// rather than fall back to a temp-file approach that breaks on web.
// ignore_for_file: experimental_member_use

import 'package:active/features/voice/data/datasources/gemini_tts_datasource.dart';
import 'package:active/features/voice/domain/models/gemini_voice.dart';
import 'package:active/features/voice/domain/repositories/tts_repository.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

/// Concrete [TtsRepository] that synthesises speech via [GeminiTtsDatasource]
/// and plays the resulting WAV audio through [just_audio].
///
/// Audio flow:
///   1. [GeminiTtsDatasource.synthesize] → signed 16-bit PCM wrapped in WAV.
///   2. [_BytesAudioSource] feeds the bytes directly into [AudioPlayer].
///   3. Playback starts without any temp-file I/O (works on web + native).
///
/// Error handling:
///   • [GeminiTtsException]s are re-thrown so [TtsNotifier] can set an error
///     state and optionally surface a message in the UI.
///   • Unexpected playback errors are caught and logged — TTS is optional and
///     must never crash the application.
class GeminiTtsRepositoryImpl implements TtsRepository {
  GeminiTtsRepositoryImpl({required GeminiTtsDatasource datasource})
      : _datasource = datasource,
        _player     = AudioPlayer();

  final GeminiTtsDatasource _datasource;
  final AudioPlayer         _player;

  // isConfigured is always true: speak() is self-guarded via the datasource.
  @override
  bool get isConfigured => true;

  @override
  Future<void> speak(
    String text, {
    GeminiVoice voice = GeminiVoice.defaultVoice,
  }) async {
    // GeminiTtsException is intentionally NOT caught here so TtsNotifier can
    // show an error state.  Unknown errors (e.g. AudioPlayer failures) are
    // swallowed because playback problems should never break the UI.
    Uint8List? wavBytes;
    try {
      wavBytes = await _datasource.synthesize(text, voice: voice);
    } on GeminiTtsException {
      rethrow; // propagate to TtsNotifier → TtsStateError
    } catch (e) {
      debugPrint('[GeminiTTS] Unexpected error during synthesis: $e');
      return;
    }

    if (wavBytes == null) return; // key absent or empty text

    try {
      await _player.stop();
      await _player.setAudioSource(_BytesAudioSource(wavBytes));
      await _player.play();
      debugPrint('[GeminiTTS] Playback started (${wavBytes.length} bytes).');
    } catch (e) {
      debugPrint('[GeminiTTS] Playback error: $e');
    }
  }

  @override
  Future<void> setPlaybackVolume(double volume) async {
    try {
      await _player.setVolume(volume.clamp(0.0, 1.0));
    } catch (e) {
      debugPrint('[GeminiTTS] setPlaybackVolume error: $e');
    }
  }

  @override
  Future<void> stop() async {
    try {
      await _player.stop();
    } catch (e) {
      debugPrint('[GeminiTTS] Error stopping playback: $e');
    }
  }

  @override
  Future<void> dispose() => _player.dispose();
}

/// In-memory [StreamAudioSource] that serves pre-fetched audio bytes directly
/// to [AudioPlayer] without writing a temporary file.
///
/// Works identically on Android, iOS, and web — just_audio uses a local HTTP
/// proxy on native and a base64 data URI on web, both transparent to this class.
class _BytesAudioSource extends StreamAudioSource {
  _BytesAudioSource(Uint8List bytes) : _bytes = bytes;

  final Uint8List _bytes;

  @override
  Future<StreamAudioResponse> request([int? start, int? end]) async {
    start ??= 0;
    end   ??= _bytes.length;
    return StreamAudioResponse(
      sourceLength:  _bytes.length,
      contentLength: end - start,
      offset:        start,
      stream:        Stream.value(_bytes.sublist(start, end)),
      contentType:   'audio/wav',
    );
  }
}
