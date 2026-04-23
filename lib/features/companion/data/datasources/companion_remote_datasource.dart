import 'dart:convert';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:http/http.dart' as http;

// ── Resolver helpers (module-level, called during singleton construction) ─────

String _resolveCompanionBaseUrl(String? explicit) {
  final trimmed = explicit?.trim();
  if (trimmed != null && trimmed.isNotEmpty) return _normalizeUrl(trimmed);
  if (dotenv.isInitialized) {
    final fromEnv = dotenv.env['BASE_URL']?.trim();
    if (fromEnv != null && fromEnv.isNotEmpty) return _normalizeUrl(fromEnv);
  }
  const fromDefine = String.fromEnvironment('BASE_URL');
  if (fromDefine.isNotEmpty) return _normalizeUrl(fromDefine);
  return '';
}

String _resolveGeminiKey() {
  if (dotenv.isInitialized) {
    final key = dotenv.env['GEMINI_API_KEY']?.trim();
    if (key != null && key.isNotEmpty) return key;
  }
  const fromDefine = String.fromEnvironment('GEMINI_API_KEY');
  return fromDefine;
}

/// Adds `http://` if the URL has no scheme and strips trailing slashes.
/// Emulator `.env` entries often omit the scheme (e.g. `172.17.234.213:8000`).
String _normalizeUrl(String raw) {
  var url = raw.trim();
  if (url.isEmpty) return url;
  if (!url.startsWith('http://') && !url.startsWith('https://')) {
    url = 'http://$url';
  }
  return url.replaceAll(RegExp(r'/+$'), '');
}

// ── Abstract interface ────────────────────────────────────────────────────────

abstract class CompanionRemoteDataSource {
  Future<Map<String, dynamic>> sendChatMessage(
    String message, {
    Map<String, dynamic>? context,
  });

  Stream<String> sendChatMessageStream(
    String message, {
    Map<String, dynamic>? context,
  });
}

// ── Implementation ────────────────────────────────────────────────────────────

class CompanionRemoteDataSourceImpl implements CompanionRemoteDataSource {
  final String baseUrl;
  final http.Client client;
  final String _geminiApiKey;

  static const _geminiEndpoint =
      'https://generativelanguage.googleapis.com/v1beta/models/'
      'gemini-2.5-flash-lite:generateContent';

  CompanionRemoteDataSourceImpl({
    required this.client,
    String? baseUrl,
  })  : baseUrl = _resolveCompanionBaseUrl(baseUrl),
        _geminiApiKey = _resolveGeminiKey();

  /// True when a Gemini API key is available — direct call takes priority
  /// over the backend proxy so the app works without a running server.
  bool get _useDirectGemini => _geminiApiKey.isNotEmpty;

  void _ensureBackend() {
    if (baseUrl.isEmpty) {
      throw Exception(
        'No AI backend configured. Add GEMINI_API_KEY to .env for direct '
        'Gemini access, or set BASE_URL=http://<host>:<port> to use a '
        'backend proxy. See .env.example and README.',
      );
    }
  }

  // ── Public API ──────────────────────────────────────────────────────────────

  @override
  Future<Map<String, dynamic>> sendChatMessage(
    String message, {
    Map<String, dynamic>? context,
  }) async {
    if (_useDirectGemini) {
      final text = await _callGeminiDirect(message, context: context);
      return {'response': text};
    }
    _ensureBackend();
    return _sendViaBackend(message, context: context);
  }

  @override
  Stream<String> sendChatMessageStream(
    String message, {
    Map<String, dynamic>? context,
  }) async* {
    if (_useDirectGemini) {
      yield* _streamViaGemini(message, context: context);
      return;
    }
    _ensureBackend();
    yield* _streamViaBackend(message, context: context);
  }

  // ── Direct Gemini ───────────────────────────────────────────────────────────

  /// Builds the combined system + user prompt, mirroring
  /// `build_full_prompt()` in `ai-backend/server.py`.
  String _buildFullPrompt(String message, {Map<String, dynamic>? context}) {
    final contextStr = context != null ? jsonEncode(context) : '{}';
    return '''You are a travel companion assistant inside a Flutter app.

Your job:
- Give practical, relevant, travel-related help.
- Be concise, clear, and natural.
- Do not be overly enthusiastic, dramatic, or repetitive.
- Avoid long introductions, greetings, and filler sentences.
- Answer directly.

Location rules:
- Distinguish between the user's current location and the destination mentioned in the message.
- If the user explicitly mentions a city or destination, use that destination for the answer.
- Do not ask for the user's current location if the question is clearly about a named destination.
- Only ask for location when the request depends on the user's actual current position and no destination was provided.
- If additional_metadata.location_is_mock is true, do not rely on the provided coordinates for destination-specific answers.
- Do not guess the user's city or country unless explicitly provided.

Style rules:
- Default to short answers: 2 to 5 sentences unless the user asks for more detail.
- Prefer bullet points only for steps, itineraries, or option lists.
- If preferred_tone is "concise", keep the answer especially brief.

Context:
$contextStr

Current user message:
$message

Now write the assistant response.''';
  }

  Future<String> _callGeminiDirect(
    String message, {
    Map<String, dynamic>? context,
  }) async {
    final fullPrompt = _buildFullPrompt(message, context: context);

    final response = await client
        .post(
          Uri.parse('$_geminiEndpoint?key=$_geminiApiKey'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'contents': [
              {
                'role': 'user',
                'parts': [
                  {'text': fullPrompt}
                ],
              }
            ],
            'generationConfig': {
              'temperature': 0.7,
              'maxOutputTokens': 1024,
            },
          }),
        )
        .timeout(const Duration(seconds: 60));

    if (response.statusCode != 200) {
      throw Exception(
          'Gemini API error ${response.statusCode}: ${response.body}');
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    try {
      return data['candidates'][0]['content']['parts'][0]['text'] as String;
    } catch (_) {
      throw Exception('Unexpected Gemini response format: $data');
    }
  }

  /// Simulates word-by-word streaming to match the behaviour of
  /// `generate()` in `ai-backend/server.py`.
  Stream<String> _streamViaGemini(
    String message, {
    Map<String, dynamic>? context,
  }) async* {
    final text = await _callGeminiDirect(message, context: context);
    for (final word in text.split(' ')) {
      if (word.isNotEmpty) {
        yield '$word ';
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    }
  }

  // ── Backend proxy ───────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> _sendViaBackend(
    String message, {
    Map<String, dynamic>? context,
  }) async {
    try {
      final response = await client
          .post(
            Uri.parse('$baseUrl/chat'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'prompt': message,
              if (context != null) 'context': context,
            }),
          )
          .timeout(const Duration(seconds: 60));

      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      throw Exception(
          'AI backend error ${response.statusCode}: ${response.body}');
    } catch (e) {
      throw Exception('Network error: $e');
    }
  }

  Stream<String> _streamViaBackend(
    String message, {
    Map<String, dynamic>? context,
  }) async* {
    final request = http.Request('POST', Uri.parse('$baseUrl/chat/stream'));
    request.headers['Content-Type'] = 'application/json';
    request.body = jsonEncode({
      'prompt': message,
      if (context != null) 'context': context,
    });

    final streamedResponse = await client.send(request);
    if (streamedResponse.statusCode != 200) {
      final errorBody = await streamedResponse.stream.bytesToString();
      throw Exception(
          'Streaming failed ${streamedResponse.statusCode}: $errorBody');
    }

    await for (final chunk
        in streamedResponse.stream.transform(utf8.decoder)) {
      if (chunk.isNotEmpty) yield chunk;
    }
  }
}
