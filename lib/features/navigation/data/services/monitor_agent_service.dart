import 'package:active/models/safety_assessment.dart';
import 'package:active/features/navigation/data/models/route_result.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

class MonitorAgentService {
  MonitorAgentService(this._dio);

  final Dio _dio;

  /// Sends candidate routes to the monitor agent and returns the safest one
  /// with its assessment.
  ///
  /// Throws [MonitorAgentException] on network / server failure so the caller
  /// can surface a snackbar with [exception.message].
  Future<RouteWithSafety> evaluateRoutes(List<RouteResult> routes) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/api/monitor/evaluate-routes',
        data: {
          'routes': routes.map((r) => {
            'encodedPolyline': r.encodedPolyline,
            'distanceMeters': r.distanceMeters,
            'durationSeconds': r.durationSeconds,
          }).toList(),
        },
      );

      final data = response.data;
      if (data == null) {
        throw const MonitorAgentException('Monitor agent returned an empty response.');
      }

      return RouteWithSafety.fromJson(data);
    } on DioException catch (e, st) {
      final msg = _friendlyDioError(e);
      debugPrint('[MonitorAgent] evaluateRoutes ❌ $msg\n$st');
      throw MonitorAgentException(msg, statusCode: e.response?.statusCode);
    }
  }

  /// Checks whether the user's current position is safe given the route type.
  ///
  /// Returns `SafetyAlert(alert: false, ...)` on any error so navigation is
  /// never blocked by a monitoring failure.
  Future<SafetyAlert> checkCurrentLocation(
    LatLng location,
    String routeType,
  ) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/api/monitor/check-location',
        data: {
          'location': [location.latitude, location.longitude],
          'context': {'route_type': routeType},
        },
      );

      final data = response.data;
      if (data == null) {
        debugPrint('[MonitorAgent] checkCurrentLocation: empty response body');
        return _noAlert;
      }

      return SafetyAlert.fromJson(data);
    } on DioException catch (e, st) {
      debugPrint(
        '[MonitorAgent] checkCurrentLocation ❌ ${_friendlyDioError(e)}\n$st',
      );
      return _noAlert;
    }
  }

  static const _noAlert = SafetyAlert(
    alert: false,
    message: '',
    severity: 'medium',
    safetyScore: 100,
  );

  String _friendlyDioError(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return 'Safety check timed out — check your connection and try again.';
      case DioExceptionType.connectionError:
        return 'Cannot reach the safety monitor. Is the server running?';
      case DioExceptionType.badResponse:
        final code = e.response?.statusCode ?? 0;
        final body = e.response?.data?.toString() ?? '(empty body)';
        return 'Safety monitor responded with $code: $body';
      default:
        return e.message ?? 'An unknown network error occurred.';
    }
  }
}

/// Thrown by [MonitorAgentService.evaluateRoutes] when the backend call fails.
///
/// Callers should catch this and surface [message] via a snackbar.
class MonitorAgentException implements Exception {
  const MonitorAgentException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => statusCode != null
      ? 'MonitorAgentException($statusCode): $message'
      : 'MonitorAgentException: $message';
}
