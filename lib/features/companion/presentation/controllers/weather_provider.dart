import 'package:active/features/companion/data/models/context_packet/weather_model.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

// ---------------------------------------------------------------------------
// WeatherNotifier
// ---------------------------------------------------------------------------

/// Fetches current weather from the Open-Meteo public API (no key required)
/// and maps the response to a [WeatherModel] for inclusion in
/// [ContextPacketModel.physical.weather].
///
/// ## API
/// ```
/// GET https://api.open-meteo.com/v1/forecast
///     ?latitude=41.0&longitude=29.0
///     &current=temperature_2m,relative_humidity_2m,weather_code
/// ```
///
/// ## Usage
/// ```dart
/// // Fire-and-forget with built-in null fallback:
/// final weather = await ref
///     .read(weatherNotifierProvider.notifier)
///     .fetchWeather(location.latitude, location.longitude);
///
/// final effective = weather ?? WeatherModel(
///   condition: 'unknown', temperatureC: 0.0, humidityPct: 0.0,
/// );
/// ```
class WeatherNotifier extends StateNotifier<AsyncValue<WeatherModel?>> {
  WeatherNotifier({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: 'https://api.open-meteo.com',
                connectTimeout: const Duration(seconds: 10),
                receiveTimeout: const Duration(seconds: 10),
              ),
            ),
        super(const AsyncValue.data(null));

  final Dio _dio;

  // -------------------------------------------------------------------------
  // Public API
  // -------------------------------------------------------------------------

  /// Calls Open-Meteo for [lat]/[lon], updates provider state, and returns the
  /// parsed [WeatherModel] — or `null` on any network/parse failure.
  ///
  /// The return value lets callers decide their own fallback without having to
  /// `ref.read` the provider state again after awaiting this method.
  Future<WeatherModel?> fetchWeather(double lat, double lon) async {
    state = const AsyncValue.loading();
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/v1/forecast',
        queryParameters: {
          'latitude': lat,
          'longitude': lon,
          'current': 'temperature_2m,relative_humidity_2m,weather_code',
        },
      );

      final body = response.data ?? {};
      final current = (body['current'] as Map<String, dynamic>?) ?? {};

      final tempC =
          (current['temperature_2m'] as num?)?.toDouble() ?? 0.0;
      final humidityPct =
          (current['relative_humidity_2m'] as num?)?.toDouble() ?? 0.0;
      final weatherCode =
          (current['weather_code'] as num?)?.toInt() ?? -1;

      final condition = _wmoCondition(weatherCode);

      final model = WeatherModel(
        condition: condition,
        temperatureC: tempC,
        humidityPct: humidityPct,
      );

      state = AsyncValue.data(model);
      debugPrint(
        '[Weather] $condition  '
        '${tempC.toStringAsFixed(1)}°C  '
        '${humidityPct.toStringAsFixed(0)}% RH  '
        '(WMO code $weatherCode)',
      );
      return model;
    } on DioException catch (e, st) {
      debugPrint('[Weather] Dio error: ${e.message}');
      state = AsyncValue.error(e, st);
      return null;
    } catch (e, st) {
      debugPrint('[Weather] Unexpected error: $e');
      state = AsyncValue.error(e, st);
      return null;
    }
  }

  // -------------------------------------------------------------------------
  // WMO weather code → human-readable condition string
  // -------------------------------------------------------------------------

  /// Maps a WMO Weather Interpretation Code to a simple English condition label.
  ///
  /// Full WMO code table:
  /// https://open-meteo.com/en/docs#weathervariables
  ///
  /// | Code(s)  | Condition     |
  /// |----------|---------------|
  /// | 0        | Clear         |
  /// | 1–3      | Cloudy        |
  /// | 45–48    | Fog           |
  /// | 51–67    | Rain          |
  /// | 71–77    | Snow          |
  /// | 80–82    | Rain          | (rain showers)
  /// | 85–86    | Snow          | (snow showers)
  /// | 95–99    | Thunderstorm  |
  /// | other    | Unknown       |
  static String _wmoCondition(int code) {
    if (code == 0) return 'Clear';
    if (code >= 1 && code <= 3) return 'Cloudy';
    if (code >= 45 && code <= 48) return 'Fog';
    if (code >= 51 && code <= 67) return 'Rain';
    if (code >= 71 && code <= 77) return 'Snow';
    if (code >= 80 && code <= 82) return 'Rain';
    if (code >= 85 && code <= 86) return 'Snow';
    if (code >= 95 && code <= 99) return 'Thunderstorm';
    return 'Unknown';
  }
}

// ---------------------------------------------------------------------------
// Provider
// ---------------------------------------------------------------------------

final weatherNotifierProvider =
    StateNotifierProvider<WeatherNotifier, AsyncValue<WeatherModel?>>(
  (ref) => WeatherNotifier(),
);
