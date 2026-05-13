/// Represents speech-to-text transcription result
class TranscriptEntity {
  final String id;
  final String text;
  final double confidence;
  final bool isFinal;
  final Duration timestamp;
  final List<String>? alternativeTexts;
  final Duration processingTime;

  /// BCP-47 language code detected by the STT model (e.g. `"tr-TR"`, `"en-US"`).
  ///
  /// Populated from the per-result `language_code` field in the Google Cloud
  /// Speech v2 response when `language_codes: ["auto"]` is used. `null` on
  /// the web batch path or when the API does not return a language code.
  final String? detectedLanguage;

  TranscriptEntity({
    required this.id,
    required this.text,
    required this.confidence,
    required this.isFinal,
    required this.timestamp,
    this.alternativeTexts,
    required this.processingTime,
    this.detectedLanguage,
  });
}
