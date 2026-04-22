import 'package:freezed_annotation/freezed_annotation.dart';

part 'preferences_model.freezed.dart';
part 'preferences_model.g.dart';

/// User-declared travel preferences that shape assistant responses.
@freezed
class PreferencesModel with _$PreferencesModel {
  const factory PreferencesModel({
    /// Topics or place types the user enjoys, e.g. ["history", "food"].
    required List<String> interests,

    /// Topics or place types the user wants to avoid, e.g. ["crowds"].
    required List<String> avoidances,

    /// Desired travel tempo: "slow" | "moderate" | "fast".
    required String pace,
  }) = _PreferencesModel;

  factory PreferencesModel.fromJson(Map<String, dynamic> json) =>
      _$PreferencesModelFromJson(json);
}
