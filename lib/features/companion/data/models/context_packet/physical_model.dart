import 'package:freezed_annotation/freezed_annotation.dart';

import 'weather_model.dart';

part 'physical_model.freezed.dart';
part 'physical_model.g.dart';

/// Physical / sensor context about the user's current state.
@freezed
class PhysicalModel with _$PhysicalModel {
  @JsonSerializable(explicitToJson: true)
  const factory PhysicalModel({
    /// Pedometer step count since last reset.
    /// CRITICAL: defaults to 0 to bypass backend validation when
    /// pedometer data is unavailable.
    @JsonKey(name: 'step_count') @Default(0) int stepCount,

    /// Local time of day in HH:MM format (24-hour clock).
    @JsonKey(name: 'time_of_day') required String timeOfDay,

    /// Current weather at the user's location.
    required WeatherModel weather,

    /// Device battery level as a fraction 0.0 (empty) to 1.0 (full).
    @JsonKey(name: 'battery_level') required double batteryLevel,
  }) = _PhysicalModel;

  factory PhysicalModel.fromJson(Map<String, dynamic> json) =>
      _$PhysicalModelFromJson(json);
}
