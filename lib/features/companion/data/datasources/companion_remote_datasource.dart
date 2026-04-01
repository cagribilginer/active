import 'dart:convert';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:http/http.dart' as http;

String _resolveCompanionBaseUrl(String? explicit) {
  final trimmed = explicit?.trim();
  if (trimmed != null && trimmed.isNotEmpty) return trimmed;
  if (dotenv.isInitialized) {
    final fromEnv = dotenv.env['BASE_URL']?.trim();
    if (fromEnv != null && fromEnv.isNotEmpty) return fromEnv;
  }
  const fromDefine = String.fromEnvironment('BASE_URL');
  if (fromDefine.isNotEmpty) return fromDefine;
  return '';
}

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

class CompanionRemoteDataSourceImpl implements CompanionRemoteDataSource {
  final String baseUrl;
  final http.Client client;

  CompanionRemoteDataSourceImpl({
    required this.client,
    String? baseUrl,
  }) : baseUrl = _resolveCompanionBaseUrl(baseUrl);

  void _ensureBaseUrl() {
    if (baseUrl.isEmpty) {
      throw Exception(
        'BASE_URL is not set. Add BASE_URL to .env (see .env.example) '
        'or pass --dart-define=BASE_URL=https://your-api.example.com',
      );
    }
  }

  @override
  Future<Map<String, dynamic>> sendChatMessage(
    String message, {
    Map<String, dynamic>? context,
  }) async {
    _ensureBaseUrl();
    try {
      final requestBody = {
        'prompt': message,
        if (context != null) 'context': context,
      };

      final response = await client
          .post(
            Uri.parse('$baseUrl/chat'),
            headers: {
              'Content-Type': 'application/json',
            },
            body: jsonEncode(requestBody),
          )
          .timeout(const Duration(seconds: 60));

      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      } else {
        throw Exception(
          'Failed to get response from AI companion: ${response.statusCode} ${response.body}',
        );
      }
    } catch (e) {
      throw Exception('Network error: $e');
    }
  }

  @override
  Stream<String> sendChatMessageStream(
    String message, {
    Map<String, dynamic>? context,
  }) async* {
    _ensureBaseUrl();
    final requestBody = {
      'prompt': message,
      if (context != null) 'context': context,
    };

    final request = http.Request(
      'POST',
      Uri.parse('$baseUrl/chat/stream'),
    );

    request.headers['Content-Type'] = 'application/json';
    request.body = jsonEncode(requestBody);

    final streamedResponse = await client.send(request);

    if (streamedResponse.statusCode != 200) {
      final errorBody = await streamedResponse.stream.bytesToString();
      throw Exception(
        'Streaming failed: ${streamedResponse.statusCode} $errorBody',
      );
    }

    await for (final chunk in streamedResponse.stream.transform(utf8.decoder)) {
      if (chunk.isNotEmpty) {
        yield chunk;
      }
    }
  }
}