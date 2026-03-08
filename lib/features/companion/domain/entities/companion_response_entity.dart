/// Represents AI companion response with metadata
class CompanionResponseEntity {
  final String id;
  final String messageText;
  final String? suggestedAudioUrl;
  final List<String>? suggestions;
  final Map<String, dynamic>? contextMetadata;
  final double? confidenceScore;
  final Duration responseTime;
  final DateTime timestamp;

  CompanionResponseEntity({
    required this.id,
    required this.messageText,
    this.suggestedAudioUrl,
    this.suggestions,
    this.contextMetadata,
    this.confidenceScore,
    required this.responseTime,
    required this.timestamp,
  });
}
