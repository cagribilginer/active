// lib/features/ar_experience/data/services/ar_session_service.dart
//
// Core AR session service — production-ready single-placement logic.
//
// Flow:
//   1. [onArViewCreated] wires up ar_flutter_plugin managers and starts a
//      periodic accuracy poll against the native GeospatialPlugin.
//   2. [_pollGeospatialAccuracy] reads hAcc + heading/position every
//      [kAccuracyPollInterval] and broadcasts an [ArLocationUpdate] so the
//      compass overlay stays live.
//   3. When hAcc drops below [kPlacementHAccThreshold] (10 m) and no beacon
//      has been placed yet, [_placeBeacon] is called exactly once.
//   4. [_placeBeacon] registers a native ARGeoAnchor and places the
//      [ArBeaconGenerator] GLB at the GPS-computed AR world-space offset.

import 'dart:async';
import 'dart:math' as math;

import 'package:ar_flutter_plugin/datatypes/node_types.dart';
import 'package:ar_flutter_plugin/managers/ar_anchor_manager.dart';
import 'package:ar_flutter_plugin/managers/ar_location_manager.dart';
import 'package:ar_flutter_plugin/managers/ar_object_manager.dart';
import 'package:ar_flutter_plugin/managers/ar_session_manager.dart';
import 'package:ar_flutter_plugin/models/ar_anchor.dart';
import 'package:ar_flutter_plugin/models/ar_node.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:vector_math/vector_math_64.dart' as vector;

import 'package:active/core/constants/ar_constants.dart';
import 'package:active/features/ar_experience/data/services/ar_sphere_generator.dart';
import 'package:active/features/ar_experience/data/services/poi_service.dart';

// ── Geospatial confidence ─────────────────────────────────────────────────────

/// GPS accuracy confidence level used to gate beacon placement and guide UI.
enum GeospatialConfidence { none, low, ready }

extension GeospatialConfidenceX on GeospatialConfidence {
  /// Maps a horizontal accuracy value (metres) to a confidence level.
  static GeospatialConfidence fromAccuracy(double hAcc) {
    if (hAcc <= kPlacementHAccThreshold) return GeospatialConfidence.ready;
    if (hAcc <= 25.0)                    return GeospatialConfidence.low;
    return GeospatialConfidence.none;
  }

  /// True when GPS accuracy is sufficient to place the beacon.
  bool get canPlaceBeacon => this == GeospatialConfidence.ready;

  String get label => switch (this) {
    GeospatialConfidence.ready => 'Ready',
    GeospatialConfidence.low   => 'Low',
    GeospatialConfidence.none  => 'None',
  };
}

// ── Location update ───────────────────────────────────────────────────────────

/// Lightweight snapshot emitted every accuracy-poll cycle.
///
/// Used by [ArPoiCompassOverlay] to display live bearing / distance to the POI.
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

// ── Anchor info ───────────────────────────────────────────────────────────────

/// Lightweight summary of a placed AR anchor, used by [anchorUpdates].
class ArAnchorInfo {
  final String id;
  final bool   isActive;
  const ArAnchorInfo({required this.id, required this.isActive});
}

// ── Service ───────────────────────────────────────────────────────────────────

/// Manages the AR session lifecycle and Mutlu Market beacon placement.
///
/// Singleton-safe: the same instance survives pause/resume cycles.
/// Call [onArViewCreated] when the ARView initialises and [pause] when it
/// unmounts; call [dispose] only when the feature is fully torn down.
class ArSessionService {
  static const MethodChannel _channel = MethodChannel(kArGeospatialChannel);

  // ── Target POI ────────────────────────────────────────────────────────────
  static const double _kMutluLat      = 41.08467;
  static const double _kMutluLng      = 29.00239;
  static const double _kMutluAltitude = 125.0;

  /// Node name and POI ID — must match [PoiData.id] in poi_service.dart so
  /// the compass overlay and anchor banner resolve the display name.
  static const String _kMutluId = 'poi_mutlu_mini_market';

  // ── ar_flutter_plugin managers ────────────────────────────────────────────
  ARSessionManager? _sessionManager;
  ARObjectManager?  _objectManager;
  ARAnchorManager?  _anchorManager;

  bool _isInitialized   = false;
  bool _beaconPlaced    = false;
  bool _placingBeacon   = false;

  // ── Placed node ───────────────────────────────────────────────────────────
  ARNode?  _beaconNode;
  String?  _cachedBeaconUri;

  /// AR world-space position of the placed beacon.  Read by the compass overlay
  /// via [activeNodePositions] to compute the vertical look-at hint.
  final Map<String, vector.Vector3> _activeNodePositions = {};
  Map<String, vector.Vector3> get activeNodePositions =>
      Map.unmodifiable(_activeNodePositions);

  // ── Accuracy state ────────────────────────────────────────────────────────
  double  _horizontalAccuracy = double.infinity;
  double? _deviceLat;
  double? _deviceLng;
  double? _smoothedHeading;
  String  _trackingState      = 'notAvailable';

  GeospatialConfidence _confidence = GeospatialConfidence.none;
  GeospatialConfidence get confidence => _confidence;

  // EMA factor for heading smoothing (α = 0.15 suppresses magnetometer noise).
  static const double _headingAlpha = 0.15;

  // ── Public state accessors ────────────────────────────────────────────────
  bool get isInitialized => _isInitialized;
  bool get isBeaconPlaced => _beaconPlaced;

  bool get isReadyForNodePlacement =>
      _isInitialized &&
      _objectManager != null &&
      _trackingState == 'normal';

  // ── Streams ───────────────────────────────────────────────────────────────

  final _confidenceController =
      StreamController<GeospatialConfidence>.broadcast();
  final _nodeTapController =
      StreamController<String>.broadcast();
  final _planeTapController =
      StreamController<GeospatialConfidence>.broadcast();
  final _firstAnchorController =
      StreamController<String>.broadcast();
  final _anchorUpdateController =
      StreamController<List<ArAnchorInfo>>.broadcast();
  final _locationController =
      StreamController<ArLocationUpdate>.broadcast();

  /// Emits when [GeospatialConfidence] changes — gates beacon placement in UI.
  Stream<GeospatialConfidence> get confidenceStream =>
      _confidenceController.stream;

  /// Emits the tapped node's name/ID when the user taps an AR object.
  Stream<String> get nodeTaps => _nodeTapController.stream;

  /// Emits when the user taps the world before the accuracy gate opens.
  Stream<GeospatialConfidence> get planeTaps => _planeTapController.stream;

  /// Fires exactly once when the beacon enters the scene.
  Stream<String> get firstAnchorPlaced => _firstAnchorController.stream;

  /// Emits the current anchor list after each placement / removal.
  Stream<List<ArAnchorInfo>> get anchorUpdates => _anchorUpdateController.stream;

  /// Emits every accuracy-poll cycle with the latest heading + position.
  /// Consumed by [ArPoiCompassOverlay].
  Stream<ArLocationUpdate> get locationStream => _locationController.stream;

  ArLocationUpdate? _latestLocation;

  /// Latest location snapshot — seeds the compass overlay on first build.
  ArLocationUpdate? get latestLocation => _latestLocation;

  // ── Timer ─────────────────────────────────────────────────────────────────
  Timer? _accuracyPollTimer;

  // ── AR view lifecycle ─────────────────────────────────────────────────────

  /// Called by ARView's [onARViewCreated] callback to inject managers.
  ///
  /// Initialises the native AR session (worldAlignment = .gravityAndHeading
  /// on iOS, GeospatialMode.ENABLED on Android) and starts accuracy polling.
  void onArViewCreated(
    ARSessionManager  sessionManager,
    ARObjectManager   objectManager,
    ARAnchorManager   anchorManager,
    ARLocationManager locationManager,
  ) {
    _sessionManager = sessionManager;
    _objectManager  = objectManager;
    _anchorManager  = anchorManager;

    _sessionManager!.onInitialize(
      showFeaturePoints: false,
      showPlanes:        false,
      showWorldOrigin:   false,
      handleTaps:        true,
      handlePans:        false,
      handleRotation:    false,
    );

    // Assign the tap handler BEFORE any native callback can fire.
    // The plugin declares onPlaneOrPointTap as `late`; accessing it before
    // assignment — even for a null-check — throws LateInitializationError.
    _sessionManager!.onPlaneOrPointTap = (hits) {
      if (_planeTapController.isClosed) return;
      if (!_confidence.canPlaceBeacon) {
        _planeTapController.add(_confidence);
      }
    };

    _objectManager!.onInitialize();
    _objectManager!.onNodeTap = (tappedNames) {
      if (tappedNames.isEmpty || _nodeTapController.isClosed) return;
      _nodeTapController.add(tappedNames.first);
    };

    _isInitialized = true;
    _trackingState = 'normal';

    _channel.invokeMethod<void>(kMethodInitSession).catchError((dynamic e) {
      debugPrint('[AR] initArSession (non-fatal): $e');
    });

    _accuracyPollTimer?.cancel();
    _accuracyPollTimer = Timer.periodic(
      kAccuracyPollInterval,
      (_) => _pollGeospatialAccuracy(),
    );
    _pollGeospatialAccuracy();
  }

  // ── Accuracy polling ──────────────────────────────────────────────────────

  Future<void> _pollGeospatialAccuracy() async {
    if (!_isInitialized) return;
    try {
      final raw = await _channel.invokeMethod<Map>(kMethodGetGeospatialAccuracy);
      if (raw == null || raw.isEmpty) return;

      final hAcc = (raw['horizontalAccuracy'] as num?)?.toDouble()
          ?? double.infinity;
      _horizontalAccuracy = hAcc;

      final lat = (raw['latitude']  as num?)?.toDouble();
      final lng = (raw['longitude'] as num?)?.toDouble();
      if (lat != null && lng != null) {
        _deviceLat = lat;
        _deviceLng = lng;
      }

      final rawHdg = (raw['heading'] as num?)?.toDouble();
      if (rawHdg != null) {
        _smoothedHeading = _applyHeadingEma(rawHdg);
      }

      // Broadcast location update for the compass overlay.
      final update = ArLocationUpdate(
        latitude:           _deviceLat,
        longitude:          _deviceLng,
        smoothedHeading:    _smoothedHeading,
        horizontalAccuracy: _horizontalAccuracy,
        confidence:         _confidence,
      );
      _latestLocation = update;
      if (!_locationController.isClosed) _locationController.add(update);

      // Gate: place beacon once when accuracy is sufficient.
      final newConf = GeospatialConfidenceX.fromAccuracy(hAcc);
      if (newConf != _confidence) {
        _confidence = newConf;
        if (!_confidenceController.isClosed) {
          _confidenceController.add(_confidence);
        }
        debugPrint('[AR] Confidence → ${_confidence.label}  '
            'hAcc=${hAcc.toStringAsFixed(1)} m');
      }

      if (_confidence.canPlaceBeacon && !_beaconPlaced && !_placingBeacon) {
        _placeBeacon();
      }
    } catch (e) {
      debugPrint('[AR] accuracy poll (non-fatal): $e');
    }
  }

  // ── Heading EMA ───────────────────────────────────────────────────────────

  /// Exponential Moving Average with wraparound handling.
  ///
  /// α = 0.15 suppresses Istanbul magnetometer noise while still tracking
  /// genuine heading changes quickly enough for the compass overlay.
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

  // ── Beacon placement ──────────────────────────────────────────────────────

  /// Places the Neon Beacon at Mutlu Market's coordinates.
  ///
  /// Called automatically when [confidence] reaches [GeospatialConfidence.ready].
  /// Runs exactly once per session.
  Future<void> _placeBeacon() async {
    if (_beaconPlaced || _placingBeacon || !isReadyForNodePlacement) return;
    if (_deviceLat == null || _deviceLng == null) return;

    _placingBeacon = true;
    try {
      // Register native ARGeoAnchor for hardware-level tracking.
      // Non-fatal: if the native call fails we still place via GPS offset.
      try {
        await _channel.invokeMethod<Map>(kMethodPlaceGeospatialAnchor, {
          'latitude':             _kMutluLat,
          'longitude':            _kMutluLng,
          'altitude':             _kMutluAltitude,
          'heading':              _smoothedHeading ?? 0.0,
          'altitudeAboveTerrain': 0.0,
          'label':                _kMutluId,
        });
        debugPrint('[AR] Native ARGeoAnchor registered');
      } catch (e) {
        debugPrint('[AR] Native anchor (non-fatal): $e');
      }

      // Compute AR world-space offset from device GPS → market GPS.
      final offset = gpsOffsetToArPosition(
        deviceLat:    _deviceLat!,
        deviceLng:    _deviceLng!,
        poiLat:       _kMutluLat,
        poiLng:       _kMutluLng,
        heightMeters: 0.0,
      );
      final dx       = offset['x']!;
      final dz       = offset['z']!;
      final distance = math.sqrt(dx * dx + dz * dz);

      if (distance > 500.0) {
        debugPrint('[AR] Beacon: market is ${distance.toStringAsFixed(0)} m away '
            '— outside 500 m safety radius');
        return;
      }

      // Centre the pillar at camera eye level (y = 0).
      // The cylinder spans ±5 m so altitude drift is irrelevant.
      final beaconUri = await _ensureBeaconGenerated();
      final position  = vector.Vector3(dx, 0.0, dz);
      final node = ARNode(
        type:     NodeType.fileSystemAppFolderGLTF2,
        uri:      beaconUri,
        name:     _kMutluId,
        scale:    vector.Vector3.all(1.0),
        position: position,
      );

      if (await _objectManager!.addNode(node) == true) {
        _beaconNode = node;
        _activeNodePositions[_kMutluId] = position;
        _beaconPlaced = true;
        _emitAnchorUpdate();
        if (!_firstAnchorController.isClosed) {
          _firstAnchorController.add(_kMutluId);
        }
        debugPrint('[AR] ✓ Beacon placed  '
            'dist=${distance.toStringAsFixed(1)} m  '
            'hAcc=${_horizontalAccuracy.toStringAsFixed(1)} m');
      } else {
        debugPrint('[AR] Beacon rejected by objectManager');
      }
    } finally {
      _placingBeacon = false;
    }
  }

  Future<String> _ensureBeaconGenerated() async {
    _cachedBeaconUri ??= await ArBeaconGenerator.generateAndSave();
    return _cachedBeaconUri!;
  }

  // ── Anchor update emission ────────────────────────────────────────────────

  void _emitAnchorUpdate() {
    if (_anchorUpdateController.isClosed) return;
    _anchorUpdateController.add(
      _beaconPlaced
          ? [ArAnchorInfo(id: _kMutluId, isActive: true)]
          : [],
    );
  }

  // ── External state hooks ──────────────────────────────────────────────────

  /// Called by [ArPowerSaverWrapper] to pause/resume the AR tracking state.
  void updateTrackingState(String state, {String? failureReason}) {
    _trackingState = state;
  }

  // ── Pause ─────────────────────────────────────────────────────────────────

  /// Releases the AR camera and timers without closing streams.
  ///
  /// The singleton stays alive so a new [onArViewCreated] call can resume
  /// the session without re-creating the service.
  Future<void> pause() async {
    _accuracyPollTimer?.cancel();
    _accuracyPollTimer = null;

    if (_beaconNode != null) {
      await _objectManager?.removeNode(_beaconNode!);
      _beaconNode = null;
    }
    _activeNodePositions.clear();

    _sessionManager?.dispose();
    _sessionManager  = null;
    _objectManager   = null;
    _anchorManager   = null;
    _isInitialized   = false;
    _trackingState   = 'notAvailable';
    _confidence      = GeospatialConfidence.none;
    _beaconPlaced    = false;
    _placingBeacon   = false;
    _cachedBeaconUri = null;

    debugPrint('[AR] Session paused — camera released');
  }

  // ── Dispose ───────────────────────────────────────────────────────────────

  Future<void> dispose() async {
    _accuracyPollTimer?.cancel();

    if (_beaconNode != null) {
      await _objectManager?.removeNode(_beaconNode!);
    }
    _sessionManager?.dispose();
    _isInitialized = false;

    await _confidenceController.close();
    await _nodeTapController.close();
    await _planeTapController.close();
    await _firstAnchorController.close();
    await _anchorUpdateController.close();
    await _locationController.close();
  }
}
