import 'package:freezed_annotation/freezed_annotation.dart';

part 'weather_model.freezed.dart';
part 'weather_model.g.dart';

/// Current weather conditions at the user's location.
@freezed
class WeatherModel with _$WeatherModel {
  const factory WeatherModel({
    /// Short condition string, e.g. "clear", "rain", "cloudy".
    required String condition,

    /// Temperature in degrees Celsius.
    @JsonKey(name: 'temperature_c') required double temperatureC,

    /// Relative humidity as a percentage (0–100).
    @JsonKey(name: 'humidity_pct') required double humidityPct,
  }) = _WeatherModel;

  factory WeatherModel.fromJson(Map<String, dynamic> json) =>
      _$WeatherModelFromJson(json);
}
