import 'package:dio/dio.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:active/features/navigation/data/models/route_result.dart';
import 'package:active/features/navigation/data/models/safe_navigate_response.dart';
import 'package:active/features/navigation/data/services/routing_service.dart';

/// Routing service that calls the backend /v1/navigate endpoint.
/// Routes are safety-scored by the backend SafetyAgent before returning.
class SafeRoutingService implements RoutingService {
  SafeRoutingService({required Dio dio}) : _dio = dio;

  final Dio _dio;

  @override
  Future<RouteResult> getRoute({
    required double originLat,
    required double originLng,
    required double destLat,
    required double destLng,
  }) async {
    final response = await getRouteWithSafety(
      originLat: originLat,
      originLng: originLng,
      destLat: destLat,
      destLng: destLng,
    );
    final label = response.destinationName.trim();
    return response.primaryRoute.toRouteResult(
      origin: LatLng(originLat, originLng),
      destination: LatLng(destLat, destLng),
      destinationName: label.isEmpty ? null : label,
    );
  }

  /// Full response including safety scores and alternatives.
  Future<SafeNavigateResponse> getRouteWithSafety({
    required double originLat,
    required double originLng,
    required double destLat,
    required double destLng,
    String destinationName = '',
    String mode = 'walk',
  }) async {
    final session = Supabase.instance.client.auth.currentSession;
    final response = await _dio.post<Map<String, dynamic>>(
      '/v1/navigate',
      data: {
        'origin': [originLat, originLng],
        'destination_coords': [destLat, destLng],
        'destination_name': destinationName,
        'mode': mode,
        'time_of_day': _currentTimeOfDay(),
      },
      options: Options(
        headers: {
          if (session?.accessToken != null)
            'Authorization': 'Bearer ${session!.accessToken}',
        },
      ),
    );
    return SafeNavigateResponse.fromJson(response.data!);
  }
}

/// Format the device's current local time as HH:MM (24h) for the backend
/// safety scorer. Stays in the user's timezone so day/night context lines up
/// with where the user actually is.
String _currentTimeOfDay() {
  final now = DateTime.now();
  final hh = now.hour.toString().padLeft(2, '0');
  final mm = now.minute.toString().padLeft(2, '0');
  return '$hh:$mm';
}
