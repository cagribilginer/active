import 'dart:convert';

import 'package:active/core/config/app_env.dart';
import 'package:active/features/voice/domain/models/gemini_voice.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Calls the Gemini 2.5 Flash TTS API to synthesize speech from text.
///
/// The Gemini TTS endpoint returns raw signed 16-bit PCM audio at 24 000 Hz,
/// mono channel, encoded as a base64 string inside the JSON response.
/// This class converts that payload to a standard RIFF/WAV container so
/// [just_audio] can play it on both native and web without any temp-file I/O.
///
/// API key is read via [resolveTtsGeminiApiKey] (`.env` → `TTS_GEMINI_API_KEY`,
/// falls back to `GEMINI_API_KEY`).
/// When the key is absent, [synthesize] returns `null` silently — TTS is
/// considered optional and must never crash the app.
class GeminiTtsDatasource {
  GeminiTtsDatasource({http.Client? client})
      : _client = client ?? http.Client();

  final http.Client _client;

  // Gemini 2.5 Flash TTS model identifiers.
  static const _model    = 'gemini-2.5-flash-preview-tts';
  static const _endpoint =
      'https://generativelanguage.googleapis.com/v1beta'
      '/models/$_model:generateContent';

  // PCM parameters returned by the Gemini TTS API.
  static const _sampleRate    = 24000;
  static const _channels      = 1;
  static const _bitsPerSample = 16;

  /// Synthesizes [text] into speech and returns a WAV-formatted [Uint8List].
  ///
  /// [voice] selects the Gemini pre-built voice; defaults to
  /// [GeminiVoice.defaultVoice] when omitted.
  ///
  /// Returns `null` when:
  /// - [TTS_GEMINI_API_KEY] (or fallback `GEMINI_API_KEY`) is not configured.
  /// - [text] is blank after trimming.
  ///
  /// Throws [GeminiTtsException] on any API-level error (non-200 HTTP status
  /// or unexpected JSON structure) so callers can surface the error cleanly.
  Future<Uint8List?> synthesize(
    String text, {
    GeminiVoice voice = GeminiVoice.defaultVoice,
  }) async {
    final apiKey = resolveTtsGeminiApiKey();
    if (apiKey.isEmpty) {
      debugPrint('[GeminiTTS] TTS_GEMINI_API_KEY not configured — skipping TTS.');
      return null;
    }

    final trimmed = text.trim();
    if (trimmed.isEmpty) return null;

    debugPrint(
      '[GeminiTTS] Requesting audio for ${trimmed.length} chars '
      'with voice ${voice.apiName}…',
    );

    final http.Response response;
    try {
      response = await _client
          .post(
            Uri.parse('$_endpoint?key=$apiKey'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'contents': [
                {
                  'parts': [
                    {'text': trimmed},
                  ],
                },
              ],
              'generationConfig': {
                'responseModalities': ['AUDIO'],
                'speechConfig': {
                  'voiceConfig': {
                    'prebuiltVoiceConfig': {'voiceName': voice.apiName},
                  },
                },
              },
            }),
          )
          .timeout(const Duration(seconds: 30));
    } catch (e) {
      throw GeminiTtsException('Network error contacting Gemini TTS: $e');
    }

    debugPrint('[GeminiTTS] HTTP ${response.statusCode}');

    if (response.statusCode != 200) {
      throw GeminiTtsException(
        'Gemini TTS API error ${response.statusCode}: ${response.body}',
      );
    }

    final json   = jsonDecode(response.body) as Map<String, dynamic>;
    final base64 = _extractBase64Audio(json);
    final pcm    = const Base64Decoder().convert(base64);

    debugPrint('[GeminiTTS] PCM received: ${pcm.length} bytes');

    return _pcmToWav(pcm);
  }

  // ─── Private helpers ────────────────────────────────────────────────────────

  /// Extracts the base64-encoded PCM string from the Gemini JSON response.
  String _extractBase64Audio(Map<String, dynamic> json) {
    final candidates = json['candidates'] as List<dynamic>?;
    if (candidates == null || candidates.isEmpty) {
      throw const GeminiTtsException('Gemini response has no candidates.');
    }

    final content = (candidates.first as Map<String, dynamic>)['content']
        as Map<String, dynamic>?;
    final parts = content?['parts'] as List<dynamic>?;
    if (parts == null || parts.isEmpty) {
      throw const GeminiTtsException('Gemini response has no parts.');
    }

    final inlineData = (parts.first as Map<String, dynamic>)['inlineData']
        as Map<String, dynamic>?;
    if (inlineData == null) {
      throw const GeminiTtsException('Gemini response is missing inlineData.');
    }

    final data = inlineData['data'] as String?;
    if (data == null || data.isEmpty) {
      throw const GeminiTtsException('Gemini response contains empty audio data.');
    }

    return data;
  }

  /// Prepends a 44-byte RIFF/WAV header to raw signed 16-bit PCM [pcm] bytes.
  ///
  /// WAV header layout:
  ///   Offset 0   (4 B) : "RIFF"
  ///   Offset 4   (4 B) : ChunkSize = 36 + dataSize  (little-endian uint32)
  ///   Offset 8   (4 B) : "WAVE"
  ///   Offset 12  (4 B) : "fmt "
  ///   Offset 16  (4 B) : Subchunk1Size = 16          (little-endian uint32)
  ///   Offset 20  (2 B) : AudioFormat  = 1 (PCM)      (little-endian uint16)
  ///   Offset 22  (2 B) : NumChannels                 (little-endian uint16)
  ///   Offset 24  (4 B) : SampleRate                  (little-endian uint32)
  ///   Offset 28  (4 B) : ByteRate                    (little-endian uint32)
  ///   Offset 32  (2 B) : BlockAlign                  (little-endian uint16)
  ///   Offset 34  (2 B) : BitsPerSample               (little-endian uint16)
  ///   Offset 36  (4 B) : "data"
  ///   Offset 40  (4 B) : Subchunk2Size = dataSize    (little-endian uint32)
  ///   Offset 44+ (N B) : PCM samples
  Uint8List _pcmToWav(Uint8List pcm) {
    const headerSize  = 44;
    const byteRate    = _sampleRate * _channels * (_bitsPerSample ~/ 8);
    const blockAlign  = _channels * (_bitsPerSample ~/ 8);
    final  dataSize   = pcm.length;
    final  chunkSize  = 36 + dataSize; // total file size − 8

    final hdr = ByteData(headerSize);

    // RIFF descriptor
    hdr.setUint8(0,  0x52); // 'R'
    hdr.setUint8(1,  0x49); // 'I'
    hdr.setUint8(2,  0x46); // 'F'
    hdr.setUint8(3,  0x46); // 'F'
    hdr.setUint32(4, chunkSize, Endian.little);
    hdr.setUint8(8,  0x57); // 'W'
    hdr.setUint8(9,  0x41); // 'A'
    hdr.setUint8(10, 0x56); // 'V'
    hdr.setUint8(11, 0x45); // 'E'

    // fmt sub-chunk
    hdr.setUint8(12, 0x66); // 'f'
    hdr.setUint8(13, 0x6D); // 'm'
    hdr.setUint8(14, 0x74); // 't'
    hdr.setUint8(15, 0x20); // ' '
    hdr.setUint32(16, 16, Endian.little);             // Subchunk1Size (PCM)
    hdr.setUint16(20, 1,  Endian.little);             // AudioFormat   (PCM=1)
    hdr.setUint16(22, _channels,      Endian.little);
    hdr.setUint32(24, _sampleRate,    Endian.little);
    hdr.setUint32(28, byteRate,       Endian.little);
    hdr.setUint16(32, blockAlign,     Endian.little);
    hdr.setUint16(34, _bitsPerSample, Endian.little);

    // data sub-chunk
    hdr.setUint8(36, 0x64); // 'd'
    hdr.setUint8(37, 0x61); // 'a'
    hdr.setUint8(38, 0x74); // 't'
    hdr.setUint8(39, 0x61); // 'a'
    hdr.setUint32(40, dataSize, Endian.little);

    final wav = Uint8List(headerSize + dataSize);
    wav.setRange(0,          headerSize,       hdr.buffer.asUint8List());
    wav.setRange(headerSize, wav.length, pcm);
    return wav;
  }
}

/// Thrown when the Gemini TTS API returns an error or an unexpected response.
class GeminiTtsException implements Exception {
  final String message;
  const GeminiTtsException(this.message);

  @override
  String toString() => 'GeminiTtsException: $message';
}
