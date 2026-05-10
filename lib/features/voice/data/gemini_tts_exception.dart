/// Thrown when the Gemini TTS API returns an error or an unexpected response.
class GeminiTtsException implements Exception {
  final String message;
  const GeminiTtsException(this.message);

  @override
  String toString() => 'GeminiTtsException: $message';
}
