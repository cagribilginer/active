/// Thrown when a TTS API returns an error or an unexpected response.
class GeminiTtsException implements Exception {
  final String message;
  final int? statusCode;
  const GeminiTtsException(this.message, {this.statusCode});

  bool get isRateLimited => statusCode == 429;

  @override
  String toString() => statusCode != null
      ? 'GeminiTtsException($statusCode): $message'
      : 'GeminiTtsException: $message';
}
