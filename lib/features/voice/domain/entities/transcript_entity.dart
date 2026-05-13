/// Represents speech-to-text transcription result
class TranscriptEntity {
  final String id;
  final String text;
  final double confidence;
  final bool isFinal;
  final Duration timestamp;
  final List<String>? alternativeTexts;
  final Duration processingTime;

  TranscriptEntity({
    required this.id,
    required this.text,
    required this.confidence,
    required this.isFinal,
    required this.timestamp,
    this.alternativeTexts,
    required this.processingTime,
  });
}
