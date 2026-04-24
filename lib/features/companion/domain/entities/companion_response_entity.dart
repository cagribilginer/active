import 'map_pin_entity.dart';

/// Represents AI companion response with metadata.
///
/// Fields [mode], [ttsText], and [mapPins] are populated by the
/// `/v1/process` backend path; legacy Gemini/chat-proxy callers may leave
/// them at their defaults.
class CompanionResponseEntity {
  final String id;
  final String messageText;
  final String? suggestedAudioUrl;
  final List<String>? suggestions;
  final Map<String, dynamic>? contextMetadata;
  final double? confidenceScore;
  final Duration responseTime;
  final DateTime timestamp;

  /// Backend response mode: "informational" | "companion". Null for legacy.
  final String? mode;

  /// Markdown-stripped, TTS-safe version of [messageText]. Empty for legacy
  /// callers that rely on client-side TTS cleaning (or no TTS at all).
  final String ttsText;

  /// Places the agent referenced — destined for the map layer.
  final List<MapPinEntity> mapPins;

  CompanionResponseEntity({
    required this.id,
    required this.messageText,
    this.suggestedAudioUrl,
    this.suggestions,
    this.contextMetadata,
    this.confidenceScore,
    required this.responseTime,
    required this.timestamp,
    this.mode,
    this.ttsText = '',
    this.mapPins = const [],
  });
}
