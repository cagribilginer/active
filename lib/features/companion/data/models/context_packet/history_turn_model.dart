import 'package:freezed_annotation/freezed_annotation.dart';

part 'history_turn_model.freezed.dart';
part 'history_turn_model.g.dart';

/// A single turn in the prior conversation history.
@freezed
class HistoryTurnModel with _$HistoryTurnModel {
  const factory HistoryTurnModel({
    /// Speaker role: "user" or "assistant".
    required String role,

    /// Message content for this turn.
    required String text,
  }) = _HistoryTurnModel;

  factory HistoryTurnModel.fromJson(Map<String, dynamic> json) =>
      _$HistoryTurnModelFromJson(json);
}
