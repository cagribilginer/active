import 'package:freezed_annotation/freezed_annotation.dart';

import 'map_pin_model.dart';

part 'process_response_model.freezed.dart';
part 'process_response_model.g.dart';

/// Response payload returned by `POST /v1/process`.
///
/// Mirrors the backend `AgentResponse` model in
/// `app/models/agent_response.py`. The three UI-bound payloads are:
/// - [replyText] → chat bubble
/// - [ttsText] → TTS playback
/// - [mapPins] → map markers
@freezed
class ProcessResponseModel with _$ProcessResponseModel {
  @JsonSerializable(explicitToJson: true)
  const factory ProcessResponseModel({
    @JsonKey(name: 'request_id') required String requestId,

    /// Either "informational" or "companion".
    required String mode,

    /// Full reply text (may include markdown) — for chat display.
    @JsonKey(name: 'reply_text') required String replyText,

    /// Markdown-stripped, TTS-safe version of the reply.
    @JsonKey(name: 'tts_text') required String ttsText,

    /// Optional backend-selected voice preset for TTS.
    @JsonKey(name: 'voice') String? voice,

    /// Optional natural-language tone instruction for Gemini TTS, derived
    /// per-turn from mode + ContextRulesTool signals + user preference.
    @JsonKey(name: 'performance_prompt') String? performancePrompt,

    /// Places the agent mentioned or discovered; destined for the map.
    @JsonKey(name: 'map_pins') @Default(<MapPinModel>[]) List<MapPinModel> mapPins,

    /// When true, the monitor agent decided there is nothing worth saying.
    /// The client must treat this as a no-op: no chat bubble, no TTS.
    @Default(false) bool suppress,

    @JsonKey(name: 'processing_time_ms') required int processingTimeMs,

    /// ISO 8601 UTC timestamp generated server-side.
    required String timestamp,
  }) = _ProcessResponseModel;

  factory ProcessResponseModel.fromJson(Map<String, dynamic> json) =>
      _$ProcessResponseModelFromJson(json);
}
