import 'package:freezed_annotation/freezed_annotation.dart';

import 'history_turn_model.dart';
import 'input_model.dart';
import 'location_model.dart';
import 'physical_model.dart';
import 'preferences_model.dart';

part 'context_packet_model.freezed.dart';
part 'context_packet_model.g.dart';

/// Full context payload sent to the FastAPI companion backend.
///
/// All nested objects must be serialized with `explicitToJson: true` so that
/// their fields are expanded into plain JSON maps rather than left as Dart
/// objects.  This is handled at the factory level below.
///
/// Typical construction:
/// ```dart
/// final packet = ContextPacketModel(
///   userId:    currentUser.id,
///   sessionId: session.id,
///   requestId: const Uuid().v4(),
///   timestamp: DateTime.now().toUtc().toIso8601String(),
///   input:     InputModel(modality: 'voice', text: transcript),
///   location:  LocationModel(...),
///   physical:  PhysicalModel(timeOfDay: '14:30', weather: weather, batteryLevel: 0.85),
///   history:   chatHistory.map(HistoryTurnModel.fromChatMessage).toList(),
///   preferences: PreferencesModel(interests: [...], avoidances: [...], pace: 'moderate'),
/// );
///
/// final json = packet.toJson(); // ready to POST
/// ```
@freezed
class ContextPacketModel with _$ContextPacketModel {
  @JsonSerializable(explicitToJson: true)
  const factory ContextPacketModel({
    /// Stable user identifier (UUID or equivalent).
    @JsonKey(name: 'user_id') required String userId,

    /// Groups related requests into a single conversation session.
    @JsonKey(name: 'session_id') required String sessionId,

    /// Unique ID for this individual request (used for de-duplication).
    @JsonKey(name: 'request_id') required String requestId,

    /// ISO 8601 UTC timestamp, e.g. "2025-04-20T14:30:00.000Z".
    required String timestamp,

    /// How the user sent this message and the raw text content.
    required InputModel input,

    /// User's GPS position and movement state.
    required LocationModel location,

    /// Physical / sensor context (steps, time, weather, battery).
    required PhysicalModel physical,

    /// Prior turns in the conversation for multi-turn context.
    required List<HistoryTurnModel> history,

    /// User-declared travel preferences.
    required PreferencesModel preferences,
  }) = _ContextPacketModel;

  factory ContextPacketModel.fromJson(Map<String, dynamic> json) =>
      _$ContextPacketModelFromJson(json);
}
