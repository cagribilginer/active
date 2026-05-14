import 'dart:convert';

import 'package:active/features/voice/data/gemini_tts_exception.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:googleapis_auth/auth_io.dart';
import 'package:http/http.dart' as http;

/// REST client for Google Cloud TTS Chirp 3 HD voices.
///
/// Uses the same service-account OAuth token as Google Cloud STT
/// (loaded from `assets/keys/gcp_credentials.json`). This is the fallback
/// when Gemini TTS is rate-limited (429).
///
/// Chirp 3 HD voices share the **same names** as Gemini prebuilt voices
/// (Callirrhoe, Puck, Kore, etc.) so the user's voice selection is preserved.
/// However, Chirp HD does not render emotion tags (`[laughs]`, `[sighs]`) as
/// audio cues — the caller must strip them before passing text here.
class ChirpHdTtsApiService {
  ChirpHdTtsApiService({http.Client? client})
      : _client = client ?? http.Client();

  final http.Client _client;
  AccessCredentials? _credentials;

  static const _endpoint =
      'https://texttospeech.googleapis.com/v1/text:synthesize';
  static const _serviceAccountAssetPath = 'assets/keys/gcp_credentials.json';
  static const _cloudPlatformScope =
      'https://www.googleapis.com/auth/cloud-platform';

  /// Synthesizes [text] using Chirp 3 HD and returns raw LINEAR16 PCM bytes
  /// (24 kHz, mono, 16-bit) without a WAV header — the caller wraps it.
  ///
  /// [speaker] is the voice name (e.g. "Callirrhoe") matching the Gemini set.
  /// [languageCode] defaults to "en-US".
  Future<Uint8List> synthesizePcm({
    required String text,
    required String speaker,
    String languageCode = 'en-US',
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      throw const GeminiTtsException('Cannot synthesize empty text.');
    }

    final token = await _getBearerToken();

    final body = jsonEncode({
      'input': {'text': trimmed},
      'voice': {
        'languageCode': languageCode,
        'name': 'en-US-Chirp3-HD-$speaker',
      },
      'audioConfig': {
        'audioEncoding': 'LINEAR16',
        'sampleRateHertz': 24000,
      },
    });

    debugPrint(
      '[Chirp HD TTS] POST voice=en-US-Chirp3-HD-$speaker '
      'text=${trimmed.length} chars…',
    );

    final http.Response response;
    try {
      response = await _client
          .post(
            Uri.parse(_endpoint),
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            },
            body: body,
          )
          .timeout(const Duration(seconds: 30));
    } catch (e) {
      throw GeminiTtsException('Network error contacting Chirp HD TTS: $e');
    }

    debugPrint('[Chirp HD TTS] HTTP ${response.statusCode}');

    if (response.statusCode != 200) {
      throw GeminiTtsException(
        'Chirp HD TTS API error ${response.statusCode}: ${response.body}',
        statusCode: response.statusCode,
      );
    }

    final json = jsonDecode(response.body) as Map<String, dynamic>;
    final audioContent = json['audioContent'] as String?;
    if (audioContent == null || audioContent.isEmpty) {
      throw const GeminiTtsException(
        'Chirp HD TTS response has no audioContent.',
      );
    }

    // Cloud TTS returns LINEAR16 with a WAV header. Strip the 44-byte header
    // so the caller can wrap it uniformly with the Gemini PCM path.
    final fullBytes = base64Decode(audioContent);
    if (fullBytes.length > 44) {
      return Uint8List.sublistView(fullBytes, 44);
    }
    return fullBytes;
  }

  Future<String> _getBearerToken() async {
    final cached = _credentials;
    final threshold = DateTime.now().toUtc().add(const Duration(minutes: 5));

    if (cached != null && cached.accessToken.expiry.isAfter(threshold)) {
      return cached.accessToken.data;
    }

    final credentialsSource = await rootBundle.loadString(
      _serviceAccountAssetPath,
    );
    final credentialsJson = jsonDecode(credentialsSource);
    if (credentialsJson is! Map<String, dynamic> || credentialsJson.isEmpty) {
      throw const GeminiTtsException(
        'GCP service account credentials are not configured for Chirp HD TTS.',
      );
    }

    final serviceAccountCredentials = ServiceAccountCredentials.fromJson(
      credentialsJson,
    );
    final credentials = await obtainAccessCredentialsViaServiceAccount(
      serviceAccountCredentials,
      const [_cloudPlatformScope],
      _client,
    );

    _credentials = credentials;
    return credentials.accessToken.data;
  }
}
