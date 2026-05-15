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

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../../../core/constants/ar_constants.dart';

class AnchorResult {
  final String anchorId;
  const AnchorResult({required this.anchorId});
}

/// VPS status event pushed from native when the pre-session check resolves.
class VpsStatusEvent {
  final bool isAvailable;
  final String reason;
  const VpsStatusEvent({required this.isAvailable, required this.reason});
}

class ARGeospatialController {
  static const _channel = MethodChannel('com.ku.activeapp/ar_geospatial');

  final _vpsStatusController = StreamController<VpsStatusEvent>.broadcast();
  final _nodeTapController   = StreamController<String>.broadcast();

  /// Stream of VPS status events pushed from the native pre-session check.
  Stream<VpsStatusEvent> get vpsStatusStream => _vpsStatusController.stream;

  /// Emits the node name every time the user taps a sphere in the AR scene.
  Stream<String> get nodeTapStream => _nodeTapController.stream;

  ARGeospatialController() {
    _channel.setMethodCallHandler(_handleNativeCall);
  }

  Future<dynamic> _handleNativeCall(MethodCall call) async {
    switch (call.method) {
      case 'vpsStatusChanged':
        final args = Map<String, dynamic>.from(call.arguments as Map);
        final event = VpsStatusEvent(
          isAvailable: args['isAvailable'] as bool? ?? false,
          reason: args['reason'] as String? ?? '',
        );
        debugPrint(
          '[ARGeospatialController] vpsStatusChanged: '
          'available=${event.isAvailable} reason=${event.reason}',
        );
        if (!_vpsStatusController.isClosed) _vpsStatusController.add(event);

      case 'nodeTapped':
        final args = Map<String, dynamic>.from(call.arguments as Map);
        final nodeId = args['nodeId'] as String? ?? 'unknown';
        debugPrint('[ARGeospatialController] nodeTapped: $nodeId');
        if (!_nodeTapController.isClosed) _nodeTapController.add(nodeId);
    }
  }

  // ── Session lifecycle ──────────────────────────────────────────────────────

  /// Starts the ARKit session inside the native platform view.
  ///
  /// Uses ARGeoTrackingConfiguration when the device supports it (iPhone 12+),
  /// otherwise falls back to ARWorldTrackingConfiguration + gravityAndHeading.
  /// Must be called after the UiKitView's onPlatformViewCreated fires.
  ///
  /// Pass [skipVpsCheck] = true to suppress the native 10-second VPS
  /// pre-session timer (useful for local/offline testing at home).
  Future<void> initSession({bool skipVpsCheck = false}) async {
    try {
      await _channel.invokeMethod<void>('initSession', {
        if (skipVpsCheck) 'skipVpsCheck': true,
      });
      debugPrint('[ARGeospatialController] initSession OK (skipVpsCheck=$skipVpsCheck)');
    } on PlatformException catch (e) {
      debugPrint('[ARGeospatialController] initSession failed: ${e.message}');
      rethrow;
    }
  }

  /// Pauses the native ARKit session and stops camera capture.
  /// This is a FULL teardown - use pauseCamera() for lightweight pause.
  Future<void> pauseSession() async {
    try {
      await _channel.invokeMethod<void>('pauseSession');
      debugPrint('[ARGeospatialController] pauseSession OK');
    } on MissingPluginException {
      // Native iOS changes require a full rebuild; during hot-reload/hot-restart
      // the running binary may not yet expose this method. Treat as a no-op.
      debugPrint('[ARGeospatialController] pauseSession not implemented (rebuild iOS app)');
    } on PlatformException catch (e) {
      debugPrint('[ARGeospatialController] pauseSession failed: ${e.message}');
    }
  }

  /// Lightweight pause - stops camera capture but keeps session state.
  /// Used for power saver mode. Much faster to resume than full pauseSession().
  Future<void> pauseCamera() async {
    try {
      await _channel.invokeMethod<void>('pauseCamera');
      debugPrint('[ARGeospatialController] pauseCamera OK');
    } on MissingPluginException {
      debugPrint('[ARGeospatialController] pauseCamera not implemented (rebuild iOS app)');
    } on PlatformException catch (e) {
      debugPrint('[ARGeospatialController] pauseCamera failed: ${e.message}');
    }
  }

  /// Resumes a paused camera - restarts capture without re-initialization.
  Future<void> resumeCamera() async {
    try {
      await _channel.invokeMethod<void>('resumeCamera');
      debugPrint('[ARGeospatialController] resumeCamera OK');
    } on MissingPluginException {
      debugPrint('[ARGeospatialController] resumeCamera not implemented (rebuild iOS app)');
    } on PlatformException catch (e) {
      debugPrint('[ARGeospatialController] resumeCamera failed: ${e.message}');
    }
  }

  /// Spawns a 2-D billboard sphere 1.5 m in front of the camera for local
  /// session testing.  Retries automatically if the camera is not yet tracking.
  Future<void> spawnLocalSphere() async {
    try {
      await _channel.invokeMethod<void>('spawnLocalSphere');
      debugPrint('[ARGeospatialController] spawnLocalSphere OK');
    } on PlatformException catch (e) {
      debugPrint('[ARGeospatialController] spawnLocalSphere failed: ${e.message}');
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
    final raw = await _channel
        .invokeMethod<Map<Object?, Object?>>('placeAnchor', {
          'latitude': latitude,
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

    debugPrint(
      '[ARGeospatialController] placed anchor $anchorId '
      'lat=$latitude lng=$longitude alt=${altitude ?? "terrain"}',
    );
    return AnchorResult(anchorId: anchorId);
  }

  /// Places a billboard at the given WGS-84 coordinate using ARCore's
  /// terrain-relative anchor API (`GARSession.createAnchorOnTerrain`).
  ///
  /// Unlike [placeAnchor] (which uses ARKit's `ARGeoAnchor`, limited to
  /// Apple's location-anchor metros), this works globally wherever the
  /// Google Geospatial API is available.
  ///
  /// [placeId] — Google Place ID.  Used as the anchor ID **and** as the
  ///   SceneKit node name so tap events flow back through
  ///   [nodeTapStream] with the real Place ID.
  /// [name] — Human-readable POI name.  When provided, the native side
  ///   renders a labeled billboard (circle + text) instead of a plain circle.
  /// [altitudeAboveTerrain] — vertical offset above the resolved ground
  ///   elevation (metres).  Defaults to 1.5 m (eye level).
  /// [colorHex] — `#RRGGBB` tint for the billboard disc (Category-Driven
  ///   Discovery pillar colour).
  /// [iconCodePoint] / [iconFontFamily] — Material Icon to draw on top of
  ///   the disc. Pass `PlaceCategory.icon.codePoint` /
  ///   `PlaceCategory.icon.fontFamily` so the native bridge can render the
  ///   pillar glyph via Core Text. Nil-safe — omitting both falls back to a
  ///   plain tinted circle.
  ///
  /// Returns the [placeId] as an [AnchorResult] so the caller can later
  /// [removeAnchor] it.  The native side resolves terrain asynchronously —
  /// the billboard may remain hidden for a few frames while Google's
  /// terrain data is fetched.
  Future<AnchorResult> placeTerrainAnchor({
    required String placeId,
    required double latitude,
    required double longitude,
    String? name,
    double altitudeAboveTerrain = 2.5,
    String? colorHex,
    int? iconCodePoint,
    String? iconFontFamily,
  }) async {
    final raw = await _channel
        .invokeMethod<Map<Object?, Object?>>('placeTerrainAnchor', {
          'placeId': placeId,
          'latitude': latitude,
          'longitude': longitude,
          'altitudeAboveTerrain': altitudeAboveTerrain,
          if (name != null) 'name': name,
          if (colorHex != null) 'colorHex': colorHex,
          if (iconCodePoint != null) 'iconCodePoint': iconCodePoint,
          if (iconFontFamily != null) 'iconFontFamily': iconFontFamily,
        });

    final anchorId = raw?['anchorId'] as String?;
    if (anchorId == null) {
      throw PlatformException(
        code: 'NULL_RESULT',
        message: 'Native placeTerrainAnchor returned no anchorId',
      );
    }

    debugPrint(
      '[ARGeospatialController] placed terrain anchor $anchorId '
      'lat=$latitude lng=$longitude altAboveTerrain=$altitudeAboveTerrain',
    );
    return AnchorResult(anchorId: anchorId);
  }

  // ── Anchor removal ─────────────────────────────────────────────────────────

  /// Removes the anchor and its sphere node from the scene.
  Future<void> removeAnchor(String anchorId) async {
    try {
      await _channel.invokeMethod<void>('removeAnchor', {'anchorId': anchorId});
      debugPrint('[ARGeospatialController] removed anchor $anchorId');
    } on PlatformException catch (e) {
      debugPrint(
        '[ARGeospatialController] removeAnchor ($anchorId) failed: ${e.message}',
      );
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
        'getGeospatialAccuracy',
      );
      if (raw == null) return {};
      return raw.map((k, v) => MapEntry(k.toString(), v));
    } on PlatformException catch (e) {
      debugPrint(
        '[ARGeospatialController] getGeospatialAccuracy: ${e.message}',
      );
      return {};
    }
  }

  // ── VPS availability ──────────────────────────────────────────────────────

  /// Asks the native GARSession whether VPS is available at the current GPS
  /// location.  Returns one of `"Available"`, `"Unavailable"`, or `"Unknown"`.
  Future<String> checkVpsAvailability() async {
    try {
      final raw = await _channel.invokeMethod<Map<Object?, Object?>>(
        'checkVpsAvailability',
      );
      return (raw?['vpsAvailability'] as String?) ?? 'Unknown';
    } on PlatformException catch (e) {
      debugPrint('[ARGeospatialController] checkVpsAvailability: ${e.message}');
      return 'Unknown';
    }
  }

  // ── Feature-point debug visualisation ────────────────────────────────────

  Future<void> setSceneDepthOcclusion(bool enabled) async {
    try {
      await _channel.invokeMethod<void>(kMethodSetSceneDepthOcclusion, {'enabled': enabled});
    } on PlatformException catch (e) {
      debugPrint('[ARGeospatialController] setSceneDepthOcclusion: ${e.message}');
    }
  }

  /// Toggles ARKit `.showFeaturePoints` debug overlay.
  Future<void> setShowFeaturePoints(bool enabled) async {
    try {
      await _channel.invokeMethod<void>('setShowFeaturePoints', {
        'enabled': enabled,
      });
    } on PlatformException catch (e) {
      debugPrint('[ARGeospatialController] setShowFeaturePoints: ${e.message}');
    }
  }

  // ── Dispose ────────────────────────────────────────────────────────────────

  /// Closes streams and clears the native call handler.
  void dispose() {
    _channel.setMethodCallHandler(null);
    _vpsStatusController.close();
    _nodeTapController.close();
  }
}
