import 'package:active/features/navigation/data/models/safe_navigate_response.dart';

import 'map_pin_entity.dart';

/// Represents AI companion response with metadata.
///
/// Populated by the `/v1/process` backend (Claude on Bedrock). Fields
/// [mode], [ttsText], and [mapPins] come straight from the backend's
/// `AgentResponse`.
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

  /// Optional backend-selected TTS voice name (e.g. "Kore", "Puck").
  final String? voice;

  /// Optional natural-language tone instruction for Gemini TTS, derived
  /// per-turn server-side from mode + context signals + user preference.
  final String? performancePrompt;

  /// Places the agent referenced — destined for the map layer.
  final List<MapPinEntity> mapPins;

  /// Safety-scored route data from the agent, when the response includes navigation.
  final SafeNavigateResponse? routeData;

  /// Destination captured from a chat route request that bypassed safety
  /// scoring (toggle OFF). Frontend uses this to draw a plain Google route
  /// on the minimap without involving the backend.
  final RouteIntent? routeIntent;

  /// When true, the monitor agent decided there is nothing worth saying.
  /// The controller must treat the response as a no-op.
  final bool suppress;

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
    this.voice,
    this.performancePrompt,
    this.mapPins = const [],
    this.routeData,
    this.routeIntent,
    this.suppress = false,
  });
}
