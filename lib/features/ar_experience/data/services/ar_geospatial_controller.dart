// lib/features/ar_experience/data/services/ar_geospatial_controller.dart
//
// Thin MethodChannel wrapper for the native ARPlatformView bridge.
//
// Channel: "com.ku.activeapp/ar_geospatial"
// View type: "ar_geospatial_view"
//
// This replaces the channel calls that were scattered across ArSessionService
// (which was tightly coupled to ar_flutter_plugin).  Instantiate one controller
// per AR screen and call dispose() when the screen unmounts.

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class AnchorResult {
  final String anchorId;
  const AnchorResult({required this.anchorId});
}

class ARGeospatialController {
  static const _channel = MethodChannel('com.ku.activeapp/ar_geospatial');

  // ── Session lifecycle ──────────────────────────────────────────────────────

  /// Starts the ARKit session inside the native platform view.
  ///
  /// Uses ARGeoTrackingConfiguration when the device supports it (iPhone 12+),
  /// otherwise falls back to ARWorldTrackingConfiguration + gravityAndHeading.
  /// Must be called after the UiKitView's onPlatformViewCreated fires.
  Future<void> initSession() async {
    try {
      await _channel.invokeMethod<void>('initSession');
      debugPrint('[ARGeospatialController] initSession OK');
    } on PlatformException catch (e) {
      debugPrint('[ARGeospatialController] initSession failed: ${e.message}');
      rethrow;
    }
  }

  // ── Anchor placement ───────────────────────────────────────────────────────

  /// Places a billboard sphere at [latitude] / [longitude].
  ///
  /// [altitude] — WGS-84 altitude in metres.  Omit (null) to use
  ///   terrain-relative mode, where ARKit resolves the ground elevation
  ///   automatically via Apple Maps.
  ///
  /// Returns an [AnchorResult] containing the native anchor ID.  Keep this
  /// ID to call [removeAnchor] later.
  Future<AnchorResult> placeAnchor({
    required double latitude,
    required double longitude,
    double? altitude,
  }) async {
    final raw = await _channel.invokeMethod<Map<Object?, Object?>>('placeAnchor', {
      'latitude':  latitude,
      'longitude': longitude,
      if (altitude != null) 'altitude': altitude,
    });

    final anchorId = raw?['anchorId'] as String?;
    if (anchorId == null) {
      throw PlatformException(
        code: 'NULL_RESULT',
        message: 'Native placeAnchor returned no anchorId',
      );
    }

    debugPrint('[ARGeospatialController] placed anchor $anchorId '
        'lat=$latitude lng=$longitude alt=${altitude ?? "terrain"}');
    return AnchorResult(anchorId: anchorId);
  }

  // ── Anchor removal ─────────────────────────────────────────────────────────

  /// Removes the anchor and its sphere node from the scene.
  Future<void> removeAnchor(String anchorId) async {
    try {
      await _channel.invokeMethod<void>('removeAnchor', {'anchorId': anchorId});
      debugPrint('[ARGeospatialController] removed anchor $anchorId');
    } on PlatformException catch (e) {
      debugPrint('[ARGeospatialController] removeAnchor ($anchorId) failed: ${e.message}');
      rethrow;
    }
  }

  // ── Accuracy polling ───────────────────────────────────────────────────────

  /// Polls the native AR session for the current geospatial accuracy snapshot.
  ///
  /// Returns an empty map while GPS has not yet acquired a fix.
  /// Keys: horizontalAccuracy, verticalAccuracy, headingAccuracy, heading,
  ///       latitude, longitude, altitude, trackingMode, sessionState.
  Future<Map<String, dynamic>> getGeospatialAccuracy() async {
    try {
      final raw = await _channel.invokeMethod<Map<Object?, Object?>>(
          'getGeospatialAccuracy');
      if (raw == null) return {};
      return raw.map((k, v) => MapEntry(k.toString(), v));
    } on PlatformException catch (e) {
      debugPrint('[ARGeospatialController] getGeospatialAccuracy: ${e.message}');
      return {};
    }
  }

  // ── VPS availability ──────────────────────────────────────────────────────

  /// Asks the native GARSession whether VPS is available at the current GPS
  /// location.  Returns one of `"Available"`, `"Unavailable"`, or `"Unknown"`.
  Future<String> checkVpsAvailability() async {
    try {
      final raw = await _channel.invokeMethod<Map<Object?, Object?>>(
          'checkVpsAvailability');
      return (raw?['vpsAvailability'] as String?) ?? 'Unknown';
    } on PlatformException catch (e) {
      debugPrint('[ARGeospatialController] checkVpsAvailability: ${e.message}');
      return 'Unknown';
    }
  }

  // ── Feature-point debug visualisation ────────────────────────────────────

  /// Toggles ARKit `.showFeaturePoints` debug overlay.
  Future<void> setShowFeaturePoints(bool enabled) async {
    try {
      await _channel.invokeMethod<void>(
          'setShowFeaturePoints', {'enabled': enabled});
    } on PlatformException catch (e) {
      debugPrint('[ARGeospatialController] setShowFeaturePoints: ${e.message}');
    }
  }

  // ── Dispose ────────────────────────────────────────────────────────────────

  /// No-op for now — the native view tears down its own timer when deallocated.
  /// Kept as a hook for future stream subscriptions or accuracy polling.
  void dispose() {}
}
