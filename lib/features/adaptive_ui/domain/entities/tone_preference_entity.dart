/// Enum for voice tone styles
enum EmotionalTone {
  calm('calm'),
  energetic('energetic'),
  empathetic('empathetic'),
  informative('informative');

  final String value;
  const EmotionalTone(this.value);
}

/// Represents tone preference for AI companion responses
class TonePreferenceEntity {
  final EmotionalTone emotionalTone;
  final double verbosityLevel; // 0.0 (minimal) to 1.0 (verbose)
  final int detailLevel; // 1 (minimal) to 5 (maximum)
  final bool useEmojis;
  final String? voiceId; // ElevenLabs voice ID
  final double speechRate; // 0.5 to 2.0
  final DateTime timestamp;

  TonePreferenceEntity({
    required this.emotionalTone,
    required this.verbosityLevel,
    required this.detailLevel,
    required this.useEmojis,
    this.voiceId,
    required this.speechRate,
    required this.timestamp,
  });
}
