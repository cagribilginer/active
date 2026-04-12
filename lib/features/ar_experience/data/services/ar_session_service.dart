// lib/features/ar_experience/data/services/ar_session_service.dart
//
// AR session service — native bridge edition.
//
// Replaces the ar_flutter_plugin-based implementation with ARGeospatialController,
// which drives the native ARSCNView + GARSession directly through a FlutterPlatformView.
//
// Public interface is intentionally kept identical to the old service so that
// ArExperiencePage, ArPoiCompassOverlay, and GeospatialProvider require no
// logic changes — only the ARView widget → ARGeospatialView widget swap.
//
// Key architectural changes vs. the old implementation:
//   • No ARSessionManager / ARObjectManager / ARAnchorManager.
//   • onArViewCreated(…) → onControllerReady(ARGeospatialController).
//   • Sphere nodes are rendered natively (ARSCNViewDelegate) — no GLB loading,
//     no scale management, no sync-to-anchor polling on the Dart side.
//   • Accuracy is polled via getGeospatialAccuracy() on the MethodChannel.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'package:active/core/constants/ar_constants.dart';
import 'package:active/features/ar_experience/data/services/ar_geospatial_controller.dart';
import 'package:active/features/ar_experience/data/services/poi_service.dart';

// ── Geospatial confidence ──────────────────────────────────────────────────────
//
// Kept in this file because GeospatialProvider, ArExperiencePage, and
// ArPoiCompassOverlay all import it from here.

enum GeospatialConfidence { none, low, ready }

extension GeospatialConfidenceX on GeospatialConfidence {
  static GeospatialConfidence fromAccuracy(double hAcc) {
    if (hAcc <= kPlacementHAccThreshold) return GeospatialConfidence.ready;
    if (hAcc <= 25.0)                    return GeospatialConfidence.low;
    return GeospatialConfidence.none;
  }

  bool get canPlaceBeacon => this == GeospatialConfidence.ready;

  String get label => switch (this) {
    GeospatialConfidence.ready => 'Ready',
    GeospatialConfidence.low   => 'Low',
    GeospatialConfidence.none  => 'None',
  };
}

// ── Location update ────────────────────────────────────────────────────────────

class ArLocationUpdate {
  final double? latitude;
  final double? longitude;
  final double? smoothedHeading;
  final double  horizontalAccuracy;
  final GeospatialConfidence confidence;

  const ArLocationUpdate({
    this.latitude,
    this.longitude,
    this.smoothedHeading,
    this.horizontalAccuracy = double.infinity,
    this.confidence = GeospatialConfidence.none,
  });
}

// ── Anchor info ────────────────────────────────────────────────────────────────

class ArAnchorInfo {
  final String id;
  final bool   isActive;
  const ArAnchorInfo({required this.id, required this.isActive});
}

// ── Service ────────────────────────────────────────────────────────────────────

class ArSessionService {

  // ── Target POI ──────────────────────────────────────────────────────────────
  static const double _kMutluLat = 41.08467562554491;
  static const double _kMutluLng = 29.00239606279868;
  static const String _kMutluId  = 'poi_mutlu_mini_market';

  // ── Controller (injected when UiKitView is ready) ────────────────────────────
  ARGeospatialController? _controller;

  // ── Session state ────────────────────────────────────────────────────────────
  bool   _isInitialized   = false;
  bool   _beaconPlaced    = false;
  bool   _placingBeacon   = false;
  String _trackingState   = 'notAvailable';

  // ── Accuracy state ───────────────────────────────────────────────────────────
  double  _horizontalAccuracy = double.infinity;
  double? _deviceLat;
  double? _deviceLng;
  double? _smoothedHeading;
  double  _placementHAcc = double.infinity;

  GeospatialConfidence _confidence = GeospatialConfidence.none;
  GeospatialConfidence get confidence => _confidence;

  // EMA factor for heading smoothing (α = 0.15 suppresses magnetometer noise).
  static const double _headingAlpha = 0.15;

  // ── Public state accessors ───────────────────────────────────────────────────
  bool get isInitialized => _isInitialized;
  bool get isBeaconPlaced => _beaconPlaced;

  /// True when the session is running and the power-saver wrapper hasn't paused it.
  bool get isReadyForNodePlacement =>
      _isInitialized && _trackingState == 'normal';

  // ── Streams ──────────────────────────────────────────────────────────────────

  final _confidenceController  = StreamController<GeospatialConfidence>.broadcast();
  final _nodeTapController     = StreamController<String>.broadcast();
  final _planeTapController    = StreamController<GeospatialConfidence>.broadcast();
  final _firstAnchorController = StreamController<String>.broadcast();
  final _anchorUpdateController= StreamController<List<ArAnchorInfo>>.broadcast();
  final _locationController    = StreamController<ArLocationUpdate>.broadcast();

  /// Emits when GPS/VPS confidence changes — used to gate beacon placement.
  Stream<GeospatialConfidence> get confidenceStream =>
      _confidenceController.stream;

  /// Emits the POI ID when a native sphere node is tapped.
  ///
  /// NOTE: tap detection on native spheres requires an EventChannel wired to
  /// ARSCNView hit-testing — not yet implemented.  Subscribe now, connect later.
  Stream<String> get nodeTaps => _nodeTapController.stream;

  /// Emits while calibrating and the user taps the world plane.
  ///
  /// NOTE: plane-tap events also require native hit-test forwarding.
  Stream<GeospatialConfidence> get planeTaps => _planeTapController.stream;

  /// Fires exactly once when the first beacon enters the scene.
  Stream<String> get firstAnchorPlaced => _firstAnchorController.stream;

  /// Emits the anchor list after each placement or removal.
  Stream<List<ArAnchorInfo>> get anchorUpdates => _anchorUpdateController.stream;

  /// Emits every accuracy-poll cycle — consumed by ArPoiCompassOverlay.
  Stream<ArLocationUpdate> get locationStream => _locationController.stream;

  ArLocationUpdate? _latestLocation;

  /// Latest location snapshot — seeds the compass overlay on first build.
  ArLocationUpdate? get latestLocation => _latestLocation;

  // ── Timer ─────────────────────────────────────────────────────────────────────
  Timer? _accuracyPollTimer;

  // ── Entry point ───────────────────────────────────────────────────────────────

  /// Called by [ARGeospatialView.onViewCreated] once the native UiKitView is
  /// embedded and the MethodChannel is live.
  ///
  /// Replaces the old [onArViewCreated(ARSessionManager, ...)] signature.
  Future<void> onControllerReady(ARGeospatialController controller) async {
    _controller    = controller;
    _isInitialized = true;
    _trackingState = 'normal';

    // Start ARKit session inside the native view.
    await controller.initSession().catchError((dynamic e) {
      debugPrint('[AR] initSession (non-fatal): $e');
    });

    // Begin accuracy polling — mirrors the old periodic timer.
    _accuracyPollTimer?.cancel();
    _accuracyPollTimer = Timer.periodic(
      kAccuracyPollInterval,
      (_) => _pollGeospatialAccuracy(),
    );
    _pollGeospatialAccuracy(); // immediate first poll
  }

  // ── Accuracy polling ──────────────────────────────────────────────────────────

  Future<void> _pollGeospatialAccuracy() async {
    if (!_isInitialized || _controller == null) return;
    try {
      final raw = await _controller!.getGeospatialAccuracy();
      if (raw.isEmpty) return;

      final hAcc = (raw['horizontalAccuracy'] as num?)?.toDouble()
          ?? double.infinity;
      _horizontalAccuracy = hAcc;

      final lat = (raw['latitude']  as num?)?.toDouble();
      final lng  = (raw['longitude'] as num?)?.toDouble();
      if (lat != null && lng != null) {
        _deviceLat = lat;
        _deviceLng = lng;
      }

      // ── Home Test Mode: override with mock position ────────────────────────
      if (kHomeTestMode) {
        _deviceLat = kMockDeviceLat;
        _deviceLng = kMockDeviceLng;
      }

      final rawHdg = (raw['heading'] as num?)?.toDouble();
      if (rawHdg != null) _smoothedHeading = _applyHeadingEma(rawHdg);

      // Broadcast for ArPoiCompassOverlay.
      final update = ArLocationUpdate(
        latitude:           _deviceLat,
        longitude:          _deviceLng,
        smoothedHeading:    _smoothedHeading,
        horizontalAccuracy: _horizontalAccuracy,
        confidence:         _confidence,
      );
      _latestLocation = update;
      if (!_locationController.isClosed) _locationController.add(update);

      // Update confidence and notify observers.
      final newConf = GeospatialConfidenceX.fromAccuracy(hAcc);
      if (newConf != _confidence) {
        _confidence = newConf;
        if (!_confidenceController.isClosed) _confidenceController.add(_confidence);
        debugPrint('[AR] Confidence → ${_confidence.label}  '
            'hAcc=${hAcc.toStringAsFixed(1)} m');
      }

      // ── Home Test Mode: bypass accuracy gate ──────────────────────────────
      if (kHomeTestMode && _confidence != GeospatialConfidence.ready) {
        _confidence = GeospatialConfidence.ready;
        if (!_confidenceController.isClosed) _confidenceController.add(_confidence);
        debugPrint('[AR] HomeTestMode: confidence forced to ready '
            '(real hAcc=${hAcc.toStringAsFixed(1)} m)');
      }

      // Gate: place beacon exactly once when accuracy is sufficient.
      if (_confidence.canPlaceBeacon && !_beaconPlaced && !_placingBeacon) {
        await _placeBeacon();
      }

      // Re-anchor if accuracy improves significantly after placement.
      if (_beaconPlaced && hAcc < _placementHAcc - kReanchorImprovementThreshold) {
        debugPrint('[AR] Re-anchor: hAcc improved '
            '${_placementHAcc.toStringAsFixed(1)} → ${hAcc.toStringAsFixed(1)} m');
        _beaconPlaced     = false;
        _placementHAcc    = double.infinity;
        // Next poll cycle will re-trigger _placeBeacon().
      }
    } catch (e) {
      debugPrint('[AR] accuracy poll (non-fatal): $e');
    }
  }

  // ── Heading EMA ───────────────────────────────────────────────────────────────

  double _applyHeadingEma(double rawDeg) {
    if (_smoothedHeading == null) {
      _smoothedHeading = rawDeg;
      return rawDeg;
    }
    var delta = rawDeg - _smoothedHeading!;
    while (delta >  180) delta -= 360;
    while (delta < -180) delta += 360;
    _smoothedHeading = (_smoothedHeading! + _headingAlpha * delta + 360) % 360;
    return _smoothedHeading!;
  }

  // ── Beacon placement ──────────────────────────────────────────────────────────

  /// Places an ARGeoAnchor at Mutlu Market.  The native ARSCNViewDelegate
  /// renders a billboard sphere automatically when the anchor is added.
  ///
  /// No GLB loading, no scale management — all handled in ARPlatformView.swift.
  Future<void> _placeBeacon() async {
    if (_beaconPlaced || _placingBeacon || !isReadyForNodePlacement) return;
    if (_deviceLat == null || _deviceLng == null)                     return;
    if (_controller == null)                                           return;

    // 500 m distance guard — skip POIs in other cities.
    final distance = haversineDistance(
        _deviceLat!, _deviceLng!, _kMutluLat, _kMutluLng);
    if (!kHomeTestMode && distance > 500.0) {
      debugPrint('[AR] Beacon skipped — '
          '${distance.toStringAsFixed(0)} m from target (> 500 m radius)');
      return;
    }

    _placingBeacon = true;
    try {
      // terrain-relative mode: omit altitude so ARKit resolves ground elevation.
      final result = await _controller!.placeAnchor(
        latitude:  _kMutluLat,
        longitude: _kMutluLng,
        altitude:  null,        // terrain-relative
      );

      _beaconPlaced  = true;
      _placementHAcc = _horizontalAccuracy;
      debugPrint('[AR] ✅ Beacon placed  '
          'dist=${distance.toStringAsFixed(1)} m  '
          'hAcc=${_horizontalAccuracy.toStringAsFixed(1)} m  '
          'anchor=${result.anchorId}');

      _emitAnchorUpdate();
      if (!_firstAnchorController.isClosed) {
        _firstAnchorController.add(_kMutluId);
      }
    } catch (e) {
      debugPrint('[AR] _placeBeacon error: $e');
    } finally {
      _placingBeacon = false;
    }
  }

  // ── Anchor update emission ────────────────────────────────────────────────────

  void _emitAnchorUpdate() {
    if (_anchorUpdateController.isClosed) return;
    _anchorUpdateController.add(
      _beaconPlaced ? [ArAnchorInfo(id: _kMutluId, isActive: true)] : [],
    );
  }

  // ── External hooks ────────────────────────────────────────────────────────────

  /// Called by [ArPowerSaverWrapper] to pause / resume tracking.
  ///
  /// When [state] == 'paused', [isReadyForNodePlacement] returns false so the
  /// accuracy poll won't attempt to place the beacon while the camera is idle.
  void updateTrackingState(String state, {String? failureReason}) {
    _trackingState = state;
    debugPrint('[AR] trackingState → $state');
  }

  // ── Pause ─────────────────────────────────────────────────────────────────────

  /// Stops polling and releases the controller reference.
  ///
  /// Streams are left open so re-attaching a new controller via
  /// [onControllerReady] resumes without rebuilding subscribers.
  Future<void> pause() async {
    _accuracyPollTimer?.cancel();
    _accuracyPollTimer = null;
    _controller?.dispose();
    _controller = null;

    _isInitialized   = false;
    _trackingState   = 'notAvailable';
    _confidence      = GeospatialConfidence.none;
    _beaconPlaced    = false;
    _placingBeacon   = false;
    _placementHAcc   = double.infinity;

    debugPrint('[AR] Session paused');
  }

  // ── Dispose ───────────────────────────────────────────────────────────────────

  Future<void> dispose() async {
    _accuracyPollTimer?.cancel();
    _controller?.dispose();
    _isInitialized = false;

    await _confidenceController.close();
    await _nodeTapController.close();
    await _planeTapController.close();
    await _firstAnchorController.close();
    await _anchorUpdateController.close();
    await _locationController.close();
  }
}
