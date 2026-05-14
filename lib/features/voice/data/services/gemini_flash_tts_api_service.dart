import 'dart:convert';

import 'package:active/core/config/app_env.dart';
import 'package:active/features/voice/data/gemini_tts_exception.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// REST client for Gemini 3.1 Flash TTS on the Google AI Studio endpoint
/// (`generativelanguage.googleapis.com`, API key auth).
///
/// Callers supply logical fields [model], [prompt], [text], and [speaker]; this
/// service maps them to the `generateContent` JSON shape required by the API.
class GeminiFlashTtsApiService {
  GeminiFlashTtsApiService({http.Client? client})
      : _client = client ?? http.Client();

  final http.Client _client;

  static const String defaultModel = 'gemini-3.1-flash-tts-preview';

  static Uri endpointForModel(String model) => Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta'
        '/models/$model:generateContent',
      );

  /// POSTs to `:generateContent` and returns raw **PCM** bytes (s16le, 24 kHz,
  /// mono) as returned by the API (decoded from base64).
  Future<Uint8List> synthesizePcm({
    String model = defaultModel,
    required String prompt,
    required String text,
    required String speaker,
  }) async {
    final apiKey = resolveLatestGeminiTtsApiKey();
    if (apiKey.isEmpty) {
      throw const GeminiTtsException(
        'LATEST_GEMINI_TTS_API_KEY not configured — cannot call Gemini TTS.',
      );
    }

    final p = prompt.trim();
    final t = text.trim();
    if (t.isEmpty) {
      throw const GeminiTtsException('Cannot synthesize empty text.');
    }

    final mergedText = p.isEmpty ? t : '$p\n\n$t';

    final body = <String, dynamic>{
      'model': model,
      'contents': [
        {
          'parts': [
            {'text': mergedText},
          ],
        },
      ],
      'generationConfig': {
        'responseModalities': ['AUDIO'],
        'speechConfig': {
          'voiceConfig': {
            'prebuiltVoiceConfig': {'voiceName': speaker},
          },
        },
      },
    };

    debugPrint(
      '[Gemini TTS] POST $model voice=$speaker text=${t.length} chars…',
    );

    final http.Response response;
    try {
      response = await _client
          .post(
            endpointForModel(model),
            headers: {
              'Content-Type': 'application/json',
              'x-goog-api-key': apiKey,
            },
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 30));
    } catch (e) {
      throw GeminiTtsException('Network error contacting Gemini TTS: $e');
    }

    debugPrint('[Gemini TTS] HTTP ${response.statusCode}');

    if (response.statusCode != 200) {
      throw GeminiTtsException(
        'Gemini TTS API error ${response.statusCode}: ${response.body}',
        statusCode: response.statusCode,
      );
    }

    final json = jsonDecode(response.body) as Map<String, dynamic>;
    final base64 = _extractBase64Audio(json);
    return const Base64Decoder().convert(base64);
  }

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

    for (final raw in parts) {
      final part = raw as Map<String, dynamic>;
      final inline = part['inlineData'] as Map<String, dynamic>? ??
          part['inline_data'] as Map<String, dynamic>?;
      final data = inline?['data'] as String?;
      if (data != null && data.isNotEmpty) return data;
    }

    throw const GeminiTtsException(
      'Gemini response has no inline audio data.',
    );
  }
}
