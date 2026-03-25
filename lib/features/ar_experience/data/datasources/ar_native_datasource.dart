// lib/features/ar_experience/data/datasources/ar_native_datasource.dart
import 'package:flutter/services.dart';
import 'package:active/core/constants/ar_constants.dart';
import 'package:active/features/ar_experience/data/models/geospatial_pose_model.dart';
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
  });
  Future<void> removeAnchor(String anchorId);
  Future<void> initArSession();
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
      return VpsAvailabilityModel.fromMap(raw!);
    } on PlatformException catch (e) {
      throw Exception('[${e.code}] ${e.message}');
    } on MissingPluginException {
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
  }) async {
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        kMethodPlaceGeospatialAnchor,
        {
          'latitude':  latitude,
          'longitude': longitude,
          'altitude':  altitude,
          'heading':   heading,
          if (label != null) 'label': label,
        },
      );
      return Map<String, dynamic>.from(raw!);
    } on PlatformException catch (e) {
      throw Exception('[${e.code}] ${e.message}');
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
