import 'dart:async';
import 'dart:math' as math;
import 'package:active/features/ar_experience/data/datasources/ar_datasource.dart';
import 'package:active/features/ar_experience/data/services/ar_session_service.dart';

/// Real ARCore/ARKit datasource implementation using ar_flutter_plugin.
///
/// Delegates AR operations to [ArSessionService] which manages
/// the native AR session lifecycle and 3D object placement.
class ArCoreDatasource implements ArDatasource {
  final ArSessionService _sessionService;

  /// In-memory store of placed anchors for streaming
  final List<Map<String, dynamic>> _placedAnchors = [];

  /// Stream controller for anchor updates
  final _anchorsStreamController =
      StreamController<List<Map<String, dynamic>>>.broadcast();

  ArCoreDatasource({required ArSessionService sessionService})
      : _sessionService = sessionService;

  @override
  Future<List<Map<String, dynamic>>> getNearbyArAnchors({
    required double latitude,
    required double longitude,
    required double radiusMeters,
  }) async {
    // Filter placed anchors by distance (simplified Euclidean check)
    // In production, use Haversine formula for accurate geo-distance
    return _placedAnchors.where((anchor) {
      final distMeters = _haversineDistance(
          latitude, longitude, anchor['latitude'] as double, anchor['longitude'] as double);
      return distMeters <= radiusMeters;
    }).toList();
  }

  @override
  Future<String> placeArAnchor({
    required double latitude,
    required double longitude,
    double? altitude,
    required Map<String, dynamic> anchorData,
  }) async {
    // Anchor placement is managed internally by ArSessionService.
    throw UnimplementedError(
      'Direct anchor placement via ArCoreDatasource is no longer supported. '
      'Use ArSessionService directly.',
    );
  }

  @override
  Future<bool> updateUserLocation({
    required double latitude,
    required double longitude,
    required double heading,
    required double accuracy,
  }) async {
    // Location updates are handled by the AR session's built-in
    // world tracking. We store the latest for distance calculations.
    return _sessionService.isInitialized;
  }

  @override
  Future<Map<String, dynamic>> getArAnchorDetails(String anchorId) async {
    final anchor = _placedAnchors.firstWhere(
      (a) => a['id'] == anchorId,
      orElse: () => throw Exception('Anchor not found: $anchorId'),
    );
    return anchor;
  }

  @override
  Future<bool> deleteArAnchor(String anchorId) async {
    // Anchor removal is managed internally by ArSessionService.
    throw UnimplementedError(
      'Direct anchor removal via ArCoreDatasource is no longer supported. '
      'Use ArSessionService directly.',
    );
  }

  @override
  Stream<List<Map<String, dynamic>>> streamArAnchors() {
    return _anchorsStreamController.stream;
  }

  /// Haversine distance in meters between two lat/lon points
  double _haversineDistance(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const earthRadius = 6371000.0; // meters
    final dLat = _toRadians(lat2 - lat1);
    final dLon = _toRadians(lon2 - lon1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_toRadians(lat1)) *
            math.cos(_toRadians(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return earthRadius * c;
  }

  double _toRadians(double degrees) => degrees * 3.141592653589793 / 180.0;

  /// Clean up resources
  void dispose() {
    _anchorsStreamController.close();
  }
}
