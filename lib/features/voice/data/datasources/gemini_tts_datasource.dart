import 'package:active/core/config/app_env.dart';
import 'package:active/features/voice/data/gemini_tts_exception.dart';
import 'package:active/features/voice/data/services/gemini_flash_tts_api_service.dart';
import 'package:active/features/voice/domain/models/gemini_voice.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Converts Gemini 3.1 Flash TTS PCM output into WAV for [just_audio].
///
/// API key: [resolveLatestGeminiTtsApiKey] (`.env` → `LATEST_GEMINI_TTS_API_KEY`,
/// with CI / legacy fallbacks). When the key is absent, [synthesize] returns
/// `null` — TTS is optional and must never crash the app.
class GeminiTtsDatasource {
  GeminiTtsDatasource({http.Client? client})
      : _api = GeminiFlashTtsApiService(client: client);

  final GeminiFlashTtsApiService _api;

  static const _sampleRate = 24000;
  static const _channels = 1;
  static const _bitsPerSample = 16;

  /// Synthesizes [text] into speech and returns a WAV-formatted [Uint8List].
  ///
  /// [performancePrompt] maps to the API "prompt" (tone / character); [text]
  /// is the transcript, including tags like `[laughs]` or `[sigh]`. [voice]
  /// selects the prebuilt speaker (default [GeminiVoice.defaultVoice]).
  ///
  /// Returns `null` when the API key is not configured or [text] is blank.
  /// Throws [GeminiTtsException] on API errors.
  Future<Uint8List?> synthesize(
    String text, {
    GeminiVoice voice = GeminiVoice.defaultVoice,
    String performancePrompt = kDefaultGeminiTtsPerformancePrompt,
  }) async {
    if (resolveLatestGeminiTtsApiKey().isEmpty) {
      debugPrint(
        '[Gemini TTS] LATEST_GEMINI_TTS_API_KEY not configured — skipping TTS.',
      );
      return null;
    }

    final trimmed = text.trim();
    if (trimmed.isEmpty) return null;

    final pcm = await _api.synthesizePcm(
      model: GeminiFlashTtsApiService.defaultModel,
      prompt: performancePrompt,
      text: trimmed,
      speaker: voice.apiName,
    );

    debugPrint('[Gemini TTS] PCM received: ${pcm.length} bytes');
    return _pcmToWav(pcm);
  }

  Uint8List _pcmToWav(Uint8List pcm) {
    const headerSize = 44;
    const byteRate = _sampleRate * _channels * (_bitsPerSample ~/ 8);
    const blockAlign = _channels * (_bitsPerSample ~/ 8);
    final dataSize = pcm.length;
    final chunkSize = 36 + dataSize;

    final hdr = ByteData(headerSize);

    hdr.setUint8(0, 0x52);
    hdr.setUint8(1, 0x49);
    hdr.setUint8(2, 0x46);
    hdr.setUint8(3, 0x46);
    hdr.setUint32(4, chunkSize, Endian.little);
    hdr.setUint8(8, 0x57);
    hdr.setUint8(9, 0x41);
    hdr.setUint8(10, 0x56);
    hdr.setUint8(11, 0x45);

    hdr.setUint8(12, 0x66);
    hdr.setUint8(13, 0x6d);
    hdr.setUint8(14, 0x74);
    hdr.setUint8(15, 0x20);
    hdr.setUint32(16, 16, Endian.little);
    hdr.setUint16(20, 1, Endian.little);
    hdr.setUint16(22, _channels, Endian.little);
    hdr.setUint32(24, _sampleRate, Endian.little);
    hdr.setUint32(28, byteRate, Endian.little);
    hdr.setUint16(32, blockAlign, Endian.little);
    hdr.setUint16(34, _bitsPerSample, Endian.little);

    hdr.setUint8(36, 0x64);
    hdr.setUint8(37, 0x61);
    hdr.setUint8(38, 0x74);
    hdr.setUint8(39, 0x61);
    hdr.setUint32(40, dataSize, Endian.little);

    final wav = Uint8List(headerSize + dataSize);
    wav.setRange(0, headerSize, hdr.buffer.asUint8List());
    wav.setRange(headerSize, wav.length, pcm);
    return wav;
  }
}
