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
  static const double _kMutluLat = 41.084629417946054;
  static const double _kMutluLng = 29.002422718427887;
  // Note: WGS84 altitude is not used — terrain anchor snaps to ground level.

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
  bool _scalingBeacon   = false;

  // ── Placed node ───────────────────────────────────────────────────────────
  ARNode?  _beaconNode;
  String?  _cachedBeaconUri;

  // ── Terrain anchor tracking ───────────────────────────────────────────────
  /// ID of the native terrain anchor currently tracking Mutlu Market.
  String? _activeAnchorId;

  /// Horizontal accuracy (metres) at the moment the beacon was last placed.
  /// Used to decide whether re-anchoring would improve precision.
  double _placementHAcc = double.infinity;

  /// Last known AR world-space position of the active anchor.
  /// Updated by [_syncBeaconToAnchor] each poll cycle.
  vector.Vector3? _lastAnchorPosition;

  /// True once the native terrain anchor has reached TRACKING state and the
  /// beacon has been snapped from GPS-fallback to VPS-locked coordinates.
  bool _isVpsLocked = false;

  /// Scale applied to the beacon node in the previous rebuild.
  /// Compared against the freshly computed scale each poll cycle; the node is
  /// only rebuilt when the change exceeds 5 % to avoid unnecessary flicker.
  double _lastComputedScale = kMinBeaconScale;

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
      debugPrint('[AR] onNodeTap fired: $tappedNames');
      if (tappedNames.isEmpty || _nodeTapController.isClosed) return;
      // The iOS plugin filters by the [# prefix (UniqueKey format).  We let
      // ARNode auto-name itself so the filter passes, then remap back to our
      // stable POI ID here so the rest of the app still receives _kMutluId.
      final tapped = tappedNames.first;
      final poiId  = _beaconNode?.name == tapped ? _kMutluId : tapped;
      _nodeTapController.add(poiId);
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

      // ── Home Test Mode: override with mock position regardless of GPS ─────
      if (kHomeTestMode) {
        _deviceLat = kMockDeviceLat;
        _deviceLng = kMockDeviceLng;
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

      // ── Home Test Mode: bypass accuracy gate ─────────────────────────────
      if (kHomeTestMode && _confidence != GeospatialConfidence.ready) {
        _confidence = GeospatialConfidence.ready;
        if (!_confidenceController.isClosed) {
          _confidenceController.add(_confidence);
        }
        debugPrint('[AR] HomeTestMode: confidence forced to ready '
            '(real hAcc=${hAcc.toStringAsFixed(1)} m)');
      }

      if (_confidence.canPlaceBeacon && !_beaconPlaced && !_placingBeacon) {
        _placeBeacon();
      }

      // ── Post-placement: sync or re-anchor ─────────────────────────────────
      if (_beaconPlaced && _activeAnchorId != null) {
        if (hAcc < _placementHAcc - kReanchorImprovementThreshold) {
          // Accuracy improved significantly — tear down and re-resolve.
          debugPrint('[AR] Re-anchor: hAcc '
              '${_placementHAcc.toStringAsFixed(1)} → ${hAcc.toStringAsFixed(1)} m');
          if (_beaconNode != null) {
            await _objectManager?.removeNode(_beaconNode!);
            _beaconNode = null;
          }
          _activeNodePositions.remove(_kMutluId);
          _activeAnchorId     = null;
          _lastAnchorPosition = null;
          _beaconPlaced       = false;
          // Next poll cycle will re-trigger _placeBeacon().
        } else {
          _syncBeaconToAnchor();
        }
      }

      // ── Constant visual size — update beacon scale every poll cycle ────────
      // Suppressed in HomeTestMode: scale is locked at 0.5 for visual verification.
      if (_beaconPlaced && !kHomeTestMode) _updateBeaconScale();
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

  /// Places the Neon Beacon at Mutlu Market using a Terrain Anchor.
  ///
  /// Flow:
  ///   1. Calls [kMethodPlaceGeospatialAnchor] with `useTerrain: true` and
  ///      `altitudeAboveTerrain: 0.0` so ARCore uses [resolveAnchorOnTerrainAsync]
  ///      — the anchor snaps to the physical pavement, no WGS84 altitude needed.
  ///   2. Places the ARNode at the GPS-offset position immediately (so the user
  ///      sees a beacon right away).
  ///   3. [_syncBeaconToAnchor] corrects the position each poll cycle once the
  ///      native anchor reaches TrackingState.TRACKING.
  Future<void> _placeBeacon() async {
    if (_beaconPlaced || _placingBeacon || !isReadyForNodePlacement) return;
    if (_deviceLat == null || _deviceLng == null) return;

    _placingBeacon = true;
    try {
      // ── 1. Terrain anchor — skipped in Home Test Mode ─────────────────────
      if (!kHomeTestMode) {
        // useTerrain: true forces resolveAnchorOnTerrainAsync even when
        // altitudeAboveTerrain == 0.0 (the Kotlin gate is "> 0.0" by default).
        try {
          final result = await _channel.invokeMethod<Map>(
            kMethodPlaceGeospatialAnchor,
            {
              'latitude':             _kMutluLat,
              'longitude':            _kMutluLng,
              'altitude':             0.0,   // ignored in terrain mode
              'heading':              _smoothedHeading ?? 0.0,
              'altitudeAboveTerrain': 2.5,   // clearly above ground — jury demo
              'useTerrain':           true,  // forces resolveAnchorOnTerrainAsync
              'label':                _kMutluId,
            },
          );
          _activeAnchorId = result?['anchorId'] as String?;
          _placementHAcc  = _horizontalAccuracy;
          debugPrint('[AR] Terrain anchor resolved id=$_activeAnchorId');
        } catch (e) {
          debugPrint('[AR] Native anchor (non-fatal): $e');
        }
      } else {
        debugPrint('[AR] HomeTestMode: native anchor skipped — GPS-fallback only');
      }

      // ── 2. GPS-offset position (immediate; anchor sync corrects later) ─────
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
        debugPrint('[AR] Beacon: market ${distance.toStringAsFixed(0)} m — outside 500 m radius');
        return;
      }

      // ── HomeTestMode: verify math gives ≈5.0 m; fall back if off ─────────
      vector.Vector3 position;
      if (kHomeTestMode) {
        const kExpectedDist = 5.0;
        if ((distance - kExpectedDist).abs() < 0.5) {
          position = vector.Vector3(dx, 0.0, dz);
          debugPrint('[AR] HomeTestMode ✓ GPS math  '
              'dist=${distance.toStringAsFixed(3)} m  '
              'pos=(${dx.toStringAsFixed(3)}, 0.0, ${dz.toStringAsFixed(3)})');
        } else {
          position = vector.Vector3(0.0, 1.2, -5.0);
          debugPrint('[AR] HomeTestMode ⚠ GPS math mismatch  '
              'dist=${distance.toStringAsFixed(3)} m (expected ≈$kExpectedDist) '
              '— using fallback pos=(0, 1.2, -5.0)');
        }
      } else {
        position = vector.Vector3(dx, 0.0, dz);
      }
      _lastAnchorPosition = position;

      // ── 3. Determine position + scale for this placement ─────────────────
      // Home Test Mode: lock to 2 m dead-ahead with a large fixed scale so
      // we can verify rendering immediately without GPS or VPS.
      final nodePosition = kHomeTestMode ? vector.Vector3(0.0, 0.0, -1.0) : position;
      final nodeScale    = kHomeTestMode
          ? 5.0
          : math.max(distance * kConstantScaleFactor, kMinBeaconScale);
      _lastComputedScale = nodeScale;

      // ── 4. Primary: static bundled asset ──────────────────────────────────
      // NodeType.localGLTF2 loads from the Flutter asset folder (pubspec.yaml).
      // NOTE: ARNode has no depthTest field — depth behaviour is configured at
      // the native layer (GeospatialPlugin.swift setCameraZFar: zNear=0.01,
      // zFar=1000.0).
      //
      // TODO: swap 'assets/models/pin.glb' → 'assets/models/beacon.glb'
      //       once you have dropped the final model into assets/models/.
      final assetNode = ARNode(
        type:     NodeType.localGLTF2,
        uri:      'assets/models/pin.glb', // ← swap to beacon.glb when ready
        // name intentionally omitted — auto-generates a [#…] key so the iOS
        // plugin's [# prefix filter in handleTap() recognises this node.
        scale:    vector.Vector3.all(nodeScale),
        position: nodePosition,
      );

      final placed = await _objectManager!.addNode(assetNode) == true;
      if (placed) {
        _beaconNode = assetNode;
        debugPrint('[AR] ✓ Static asset beacon placed  '
            'pos=${nodePosition}  scale=$nodeScale');
      } else {
        // ── 5. Fallback: procedural GLB ──────────────────────────────────────
        // ArCoreSphere (arcore_flutter_plugin) cannot be used here — this
        // service drives an ar_flutter_plugin ARView session which has no
        // ArCoreController.  The procedural GLB from ArBeaconGenerator is the
        // equivalent "guaranteed-visible" fallback.
        debugPrint('[AR] ⚠ Static asset rejected — trying procedural GLB fallback');
        final fallbackUri = await ArBeaconGenerator.generateAndSave();
        final fallbackNode = ARNode(
          type:     NodeType.fileSystemAppFolderGLTF2,
          uri:      fallbackUri,
          // name intentionally omitted — see assetNode comment above.
          scale:    vector.Vector3.all(nodeScale),
          position: nodePosition,
        );
        if (await _objectManager!.addNode(fallbackNode) == true) {
          _beaconNode = fallbackNode;
          debugPrint('[AR] ✓ Procedural GLB fallback placed  '
              'pos=${nodePosition}  scale=$nodeScale');
        } else {
          debugPrint('[AR] ✗ Both asset and fallback rejected — nothing visible');
        }
      }

      if (_beaconNode != null) {
        _activeNodePositions[_kMutluId] = nodePosition;
        _beaconPlaced = true;
        _emitAnchorUpdate();
        if (!_firstAnchorController.isClosed) {
          _firstAnchorController.add(_kMutluId);
        }
        debugPrint('[AR] Beacon placed  '
            'dist=${distance.toStringAsFixed(1)} m  '
            'hAcc=${_horizontalAccuracy.toStringAsFixed(1)} m');
        debugPrint('[AR] Mode: GPS-fallback  '
            '(lat=$_kMutluLat, lng=$_kMutluLng)');
      }
    } finally {
      _placingBeacon = false;
    }
  }

  // ── Anchor pose sync ──────────────────────────────────────────────────────

  /// Polls the native anchor's current AR world-space pose and repositions the
  /// beacon node if it has moved more than 0.5 m since last sync.
  ///
  /// Hybrid positioning strategy:
  ///   - While VPS has not locked (NOT_FOUND / non-TRACKING), the node stays at
  ///     its GPS-offset position.  The node is NEVER removed on failure.
  ///   - Once the anchor reaches TRACKING, the node snaps to the VPS-refined
  ///     position ("The Snap") and [_isVpsLocked] is set to true.
  Future<void> _syncBeaconToAnchor() async {
    final id = _activeAnchorId;
    if (id == null || _objectManager == null || _beaconNode == null) return;
    try {
      final Map? raw;
      try {
        raw = await _channel.invokeMethod<Map>(
          kMethodGetAnchorPose,
          {'anchorId': id},
        );
      } on PlatformException catch (e) {
        // NOT_FOUND or anchor still being resolved by VPS — keep the node at
        // its current GPS-fallback position and wait for the next poll cycle.
        if (!_isVpsLocked) {
          debugPrint('[AR] Mode: GPS-fallback  '
              '(anchor pending: ${e.code}: ${e.message})');
        }
        return;
      }
      if (raw == null) return;

      // Anchor present but ARCore hasn't resolved it to a world pose yet.
      // Keep beacon at GPS-fallback position — do NOT remove the node.
      if (raw['trackingState'] != 'TRACKING') {
        if (!_isVpsLocked) {
          debugPrint('[AR] Mode: GPS-fallback  '
              '(trackingState=${raw['trackingState']})');
        }
        return;
      }

      final x = (raw['x'] as num?)?.toDouble();
      final y = (raw['y'] as num?)?.toDouble();
      final z = (raw['z'] as num?)?.toDouble();
      if (x == null || y == null || z == null) return;

      final newPos = vector.Vector3(x, y, z);
      final prev   = _lastAnchorPosition;

      // Skip rebuild if anchor hasn't moved meaningfully.
      if (prev != null && (newPos - prev).length < 0.5) {
        // VPS is locked and stable — log mode only on first lock.
        if (!_isVpsLocked) {
          _isVpsLocked = true;
          debugPrint('[AR] Mode: VPS-Locked  '
              'pos=(${x.toStringAsFixed(2)}, ${y.toStringAsFixed(2)}, ${z.toStringAsFixed(2)})');
        }
        return;
      }

      debugPrint('[AR] Anchor sync  '
          'Δ=${prev == null ? "?" : (newPos - prev).length.toStringAsFixed(2)} m  '
          'pos=(${x.toStringAsFixed(2)}, ${y.toStringAsFixed(2)}, ${z.toStringAsFixed(2)})');

      // ── The Snap: remove GPS-fallback node, re-add at VPS anchor position ──
      await _objectManager!.removeNode(_beaconNode!);
      _beaconNode = null;
      _activeNodePositions.remove(_kMutluId);

      final beaconUri = await _ensureBeaconGenerated();
      final node = ARNode(
        type:     NodeType.fileSystemAppFolderGLTF2,
        uri:      beaconUri,
        // name intentionally omitted — see _placeBeacon assetNode comment.
        scale:    vector.Vector3.all(_lastComputedScale),
        position: newPos,
      );

      if (await _objectManager!.addNode(node) == true) {
        _beaconNode = node;
        _lastAnchorPosition = newPos;
        _activeNodePositions[_kMutluId] = newPos;

        if (!_isVpsLocked) {
          _isVpsLocked = true;
          debugPrint('[AR] Mode: VPS-Locked  '
              '(snapped from GPS-fallback, '
              'Δ=${prev == null ? "?" : (newPos - prev).length.toStringAsFixed(2)} m)');
        }
      }
    } catch (e) {
      debugPrint('[AR] _syncBeaconToAnchor (non-fatal): $e');
    }
  }

  Future<String> _ensureBeaconGenerated() async {
    _cachedBeaconUri ??= await ArBeaconGenerator.generateAndSave();
    return _cachedBeaconUri!;
  }

  // ── Constant visual size ──────────────────────────────────────────────────

  /// Recomputes the beacon scale each poll cycle so the pillar maintains a
  /// constant apparent size as the user walks toward or away from the POI.
  ///
  /// Formula: `scale = max(distance × kConstantScaleFactor, kMinBeaconScale)`
  ///
  /// The node is only rebuilt when the scale has changed by more than 5 % since
  /// the last rebuild — this prevents unnecessary flicker at steady distances.
  Future<void> _updateBeaconScale() async {
    if (_scalingBeacon || _beaconNode == null || _objectManager == null) return;
    if (_deviceLat == null || _deviceLng == null) return;

    // GPS distance from device to POI.
    final offset = gpsOffsetToArPosition(
      deviceLat:    _deviceLat!,
      deviceLng:    _deviceLng!,
      poiLat:       _kMutluLat,
      poiLng:       _kMutluLng,
      heightMeters: 0.0,
    );
    final distance = math.sqrt(offset['x']! * offset['x']! + offset['z']! * offset['z']!);
    final newScale = math.max(distance * kConstantScaleFactor, kMinBeaconScale);

    // Skip rebuild if scale hasn't changed meaningfully (< 5 % delta).
    final delta = (newScale - _lastComputedScale).abs();
    if (delta < _lastComputedScale * 0.05) return;

    _scalingBeacon = true;
    debugPrint('[AR] Scale update  '
        'dist=${distance.toStringAsFixed(1)} m  '
        'scale ${_lastComputedScale.toStringAsFixed(3)} → ${newScale.toStringAsFixed(3)}');
    _lastComputedScale = newScale;

    try {
      final currentPos = _lastAnchorPosition ?? _activeNodePositions[_kMutluId];
      if (currentPos == null) return;

      await _objectManager!.removeNode(_beaconNode!);
      _beaconNode = null;

      final beaconUri = await _ensureBeaconGenerated();
      final node = ARNode(
        type:     NodeType.fileSystemAppFolderGLTF2,
        uri:      beaconUri,
        // name intentionally omitted — see _placeBeacon assetNode comment.
        scale:    vector.Vector3.all(newScale),
        position: currentPos,
      );

      if (await _objectManager!.addNode(node) == true) {
        _beaconNode = node;
        _activeNodePositions[_kMutluId] = currentPos;
      }
    } catch (e) {
      debugPrint('[AR] _updateBeaconScale (non-fatal): $e');
    } finally {
      _scalingBeacon = false;
    }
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
    _isInitialized      = false;
    _trackingState      = 'notAvailable';
    _confidence         = GeospatialConfidence.none;
    _beaconPlaced       = false;
    _placingBeacon      = false;
    _scalingBeacon      = false;
    _cachedBeaconUri    = null;
    _activeAnchorId     = null;
    _placementHAcc      = double.infinity;
    _lastAnchorPosition = null;
    _lastComputedScale  = kMinBeaconScale;
    _isVpsLocked        = false;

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
