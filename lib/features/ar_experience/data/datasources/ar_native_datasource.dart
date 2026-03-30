// lib/features/ar_experience/data/datasources/ar_native_datasource.dart
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:active/core/constants/ar_constants.dart';
import 'package:active/features/ar_experience/data/models/vps_availability_model.dart';

/// Datasource that communicates with native ARCore (Android) and
/// ARKit (iOS) via a [MethodChannel] for Geospatial-specific APIs.
///
/// VPS availability and world-locked Geospatial anchor creation are
/// not exposed by ar_flutter_plugin, so we call the native SDKs directly.
abstract interface class IArNativeDatasource {
  Future<bool> checkGeospatialSupport();
  Future<VpsAvailabilityModel> checkVpsAvailability(double lat, double lng);
  Future<Map<String, dynamic>> placeGeospatialAnchor({
    required double latitude,
    required double longitude,
    required double altitude,
    required double heading,
    String? label,
    /// When > 0 the native plugin uses terrain-relative anchoring:
    /// ARCore `resolveAnchorOnTerrainAsync` on Android,
    /// `ARGeoAnchor(coordinate:)` (no explicit altitude) on iOS.
    double altitudeAboveTerrain = 0.0,
  });
  Future<void> removeAnchor(String anchorId);
  Future<void> initArSession();
  /// Returns the latest ARCore/ARKit geospatial pose accuracy values.
  /// Keys: horizontalAccuracy (m), verticalAccuracy (m), headingAccuracy (°).
  /// Returns an empty map if the session is not tracking yet.
  Future<Map<String, double>> getGeospatialAccuracy();
}

class ArNativeDatasource implements IArNativeDatasource {
  ArNativeDatasource()
      : _channel = const MethodChannel(kArGeospatialChannel);

  final MethodChannel _channel;

  @override
  Future<void> initArSession() async {
    try {
      await _channel.invokeMethod<void>(kMethodInitSession);
    } on PlatformException catch (e) {
      throw Exception('[${e.code}] ${e.message}');
    } on MissingPluginException {
      // Plugin not available on this platform – silently ignore.
    }
  }

  @override
  Future<bool> checkGeospatialSupport() async {
    try {
      final result =
          await _channel.invokeMethod<bool>(kMethodCheckGeospatialSupport);
      return result ?? false;
    } on PlatformException catch (e) {
      throw Exception('[${e.code}] ${e.message}');
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<VpsAvailabilityModel> checkVpsAvailability(
      double lat, double lng) async {
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        kMethodCheckVpsAvailability,
        {'latitude': lat, 'longitude': lng},
      );
      final model = VpsAvailabilityModel.fromMap(raw!);
      final earthState    = raw['earthState']    ?? 'N/A';
      final trackingState = raw['trackingState'] ?? 'N/A';
      debugPrint('[VPS] status=${model.status.name}  '
          'earthState=$earthState  '
          'trackingState=$trackingState  '
          '(lat=$lat, lng=$lng)');
      return model;
    } on PlatformException catch (e) {
      debugPrint('[VPS] PlatformException [${e.code}]: ${e.message}');
      throw Exception('[${e.code}] ${e.message}');
    } on MissingPluginException {
      debugPrint('[VPS] MissingPluginException — plugin not available on this platform');
      return VpsAvailabilityModel.fromMap({
        'status': 'UNKNOWN',
        'latitude': lat,
        'longitude': lng,
      });
    }
  }

  @override
  Future<Map<String, dynamic>> placeGeospatialAnchor({
    required double latitude,
    required double longitude,
    required double altitude,
    required double heading,
    String? label,
    double altitudeAboveTerrain = 0.0,
  }) async {
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        kMethodPlaceGeospatialAnchor,
        {
          'latitude':             latitude,
          'longitude':            longitude,
          'altitude':             altitude,
          'heading':              heading,
          'altitudeAboveTerrain': altitudeAboveTerrain,
          if (label != null) 'label': label,
        },
      );
      return Map<String, dynamic>.from(raw!);
    } on PlatformException catch (e) {
      throw Exception('[${e.code}] ${e.message}');
    }
  }

  @override
  Future<Map<String, double>> getGeospatialAccuracy() async {
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'getGeospatialAccuracy',
      );
      if (raw == null) return {};
      return {
        'horizontalAccuracy': (raw['horizontalAccuracy'] as num?)?.toDouble() ?? 0.0,
        'verticalAccuracy':   (raw['verticalAccuracy']   as num?)?.toDouble() ?? 0.0,
        'headingAccuracy':    (raw['headingAccuracy']    as num?)?.toDouble() ?? 0.0,
      };
    } on PlatformException {
      return {};
    } on MissingPluginException {
      return {};
    }
  }

  @override
  Future<void> removeAnchor(String anchorId) async {
    try {
      await _channel.invokeMethod<void>(
          kMethodRemoveAnchor, {'anchorId': anchorId});
    } on PlatformException catch (e) {
      throw Exception('[${e.code}] ${e.message}');
    } on MissingPluginException {
      // Plugin not available – silently ignore.
    }
  }
}
