import 'package:http/http.dart' as http;
import 'dart:convert';

/// Remote data source for AI companion operations
/// Communicates with the Python backend running Ollama
abstract class CompanionRemoteDataSource {
  /// Send a chat message to the AI companion
  /// Returns the AI response
  Future<Map<String, dynamic>> sendChatMessage(String message, {Map<String, dynamic>? context});
}

/// Implementation of CompanionRemoteDataSource
class CompanionRemoteDataSourceImpl implements CompanionRemoteDataSource {
  final String baseUrl;
  final http.Client client;

  CompanionRemoteDataSourceImpl({
    required this.client,
    this.baseUrl = 'http://localhost:8000', // Default to local backend
  });

  @override
  Future<Map<String, dynamic>> sendChatMessage(String message, {Map<String, dynamic>? context}) async {
    try {
      final requestBody = {
        'prompt': message,
        if (context != null) 'context': context,
      };

      final response = await client.post(
        Uri.parse('$baseUrl/chat'),
        headers: {
          'Content-Type': 'application/json',
        },
        body: jsonEncode(requestBody),
      );

      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      } else {
        throw Exception('Failed to get response from AI companion: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Network error: $e');
    }
  }
}