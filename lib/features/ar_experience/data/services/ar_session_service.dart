import 'dart:async';
import 'dart:math' show pi, sqrt, tan;
import 'package:ar_flutter_plugin/datatypes/node_types.dart';
import 'package:ar_flutter_plugin/managers/ar_anchor_manager.dart';
import 'package:ar_flutter_plugin/managers/ar_location_manager.dart';
import 'package:ar_flutter_plugin/managers/ar_object_manager.dart';
import 'package:ar_flutter_plugin/managers/ar_session_manager.dart';
import 'package:ar_flutter_plugin/models/ar_anchor.dart';
import 'package:ar_flutter_plugin/models/ar_node.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:vector_math/vector_math_64.dart' as vector;
import 'package:active/core/constants/ar_constants.dart';
import 'package:active/features/ar_experience/data/services/ar_sphere_generator.dart';
import 'package:active/features/ar_experience/data/services/poi_service.dart';

// ── Geospatial confidence ─────────────────────────────────────────────────────

/// Confidence level derived from horizontal GPS accuracy.
///
/// Confidence gates node rendering so no node is shown until GPS has
/// converged to a useful precision.  Only [medium] and [high] allow rendering.
enum GeospatialConfidence { none, low, medium, high }

extension GeospatialConfidenceX on GeospatialConfidence {
  /// Maps a horizontal accuracy value (metres) to a confidence level.
  static GeospatialConfidence fromAccuracy(double hAcc) {
    if (hAcc <= 5.0) return GeospatialConfidence.high;
    if (hAcc <= kConfidenceGateMaxHorizontalAccuracyMeters)
      return GeospatialConfidence.medium;
    if (hAcc <= 25.0) return GeospatialConfidence.low;
    return GeospatialConfidence.none;
  }

  /// Human-readable label used by the status overlay.
  String get label {
    switch (this) {
      case GeospatialConfidence.high:
        return 'High';
      case GeospatialConfidence.medium:
        return 'Medium';
      case GeospatialConfidence.low:
        return 'Low';
      case GeospatialConfidence.none:
        return 'None';
    }
  }

  /// Only Medium and High confidence permit node rendering.
  bool get canRenderNodes =>
      this == GeospatialConfidence.high || this == GeospatialConfidence.medium;
}

// ── Debug data snapshot ───────────────────────────────────────────────────────

/// Raw debug data snapshot from the ARCore/ARKit session.
class ArDebugData {
  final String trackingState;
  final String? trackingFailureReason;
  final int detectedPlaneCount;
  final int featurePointCount;
  final Map<String, double> cameraPosition;
  final Map<String, double> cameraRotation;
  final double? ambientIntensity;
  final double? colorTemperature;
  final List<double>? colorCorrection;

  /// Geospatial API — live data from native accuracy poll.
  final double? geospatialLatitude;
  final double? geospatialLongitude;
  final double? geospatialAltitude;
  final double? geospatialHeading;
  final double? geospatialHorizontalAccuracy;
  final double? geospatialVerticalAccuracy;
  final double? geospatialHeadingAccuracy;

  /// Smoothed heading after low-pass filter.
  final double? smoothedHeading;

  /// Tracking technology in use.
  ///
  /// "VPS"      — Visual Positioning System active (ARGeoTracking .localized
  ///              on iOS, or ARCore Earth TRACKING on Android).
  /// "INERTIAL" — Relying on gyro/accel/compass only (VPS still acquiring).
  /// "UNKNOWN"  — Not yet determined.
  final String trackingMode;
  final String vpsAvailability;
  final bool showVpsWarning;

  final GeospatialConfidence confidence;
  final double geospatialConfidencePercent;
  final bool isVpsMatchLocked;
  final bool localizationSequenceActive;
  final bool anchorsUnstable;
  final String debugPointColorHex;
  final bool hasResolvedGeospatialAnchor;
  final Map<String, double>? debugAnchorScreenPoint;
  final List<Map<String, dynamic>> activeAnchors;
  final List<Map<String, dynamic>> detectedPlanes;
  final double sessionUptimeSeconds;
  final double estimatedFps;
  final DateTime timestamp;

  const ArDebugData({
    required this.trackingState,
    this.trackingFailureReason,
    required this.detectedPlaneCount,
    required this.featurePointCount,
    required this.cameraPosition,
    required this.cameraRotation,
    this.ambientIntensity,
    this.colorTemperature,
    this.colorCorrection,
    this.geospatialLatitude,
    this.geospatialLongitude,
    this.geospatialAltitude,
    this.geospatialHeading,
    this.geospatialHorizontalAccuracy,
    this.geospatialVerticalAccuracy,
    this.geospatialHeadingAccuracy,
    this.smoothedHeading,
    this.trackingMode = 'UNKNOWN',
    this.vpsAvailability = 'UNKNOWN',
    this.showVpsWarning = false,
    this.confidence = GeospatialConfidence.none,
    this.geospatialConfidencePercent = 0.0,
    this.isVpsMatchLocked = false,
    this.localizationSequenceActive = false,
    this.anchorsUnstable = false,
    this.debugPointColorHex = '#FFD54F',
    this.hasResolvedGeospatialAnchor = false,
    this.debugAnchorScreenPoint,
    required this.activeAnchors,
    required this.detectedPlanes,
    required this.sessionUptimeSeconds,
    required this.estimatedFps,
    required this.timestamp,
  });

  Map<String, String> toDisplayMap() {
    final map = <String, String>{};
    map['Tracking State'] = trackingState;
    if (trackingFailureReason != null) {
      map['Failure Reason'] = trackingFailureReason!;
    }
    map['Session Uptime'] = '${sessionUptimeSeconds.toStringAsFixed(1)}s';
    map['Est. FPS'] = estimatedFps.toStringAsFixed(1);
    map['Detected Planes'] = '$detectedPlaneCount';
    map['Feature Points'] = '$featurePointCount';
    map['Camera X'] = '${cameraPosition['x']?.toStringAsFixed(3)}m';
    map['Camera Y'] = '${cameraPosition['y']?.toStringAsFixed(3)}m';
    map['Camera Z'] = '${cameraPosition['z']?.toStringAsFixed(3)}m';

    if (geospatialLatitude != null) {
      map['Geo Latitude'] = geospatialLatitude!.toStringAsFixed(7);
      map['Geo Longitude'] = geospatialLongitude?.toStringAsFixed(7) ?? 'n/a';
      map['Geo Altitude'] =
          '${geospatialAltitude?.toStringAsFixed(2) ?? 'n/a'}m';
      map['Geo Heading'] = '${geospatialHeading?.toStringAsFixed(1) ?? 'n/a'}°';
      map['Smoothed Hdg'] = '${smoothedHeading?.toStringAsFixed(1) ?? 'n/a'}°';
      map['H-Accuracy'] =
          '±${geospatialHorizontalAccuracy?.toStringAsFixed(1) ?? 'n/a'}m';
      map['V-Accuracy'] =
          '±${geospatialVerticalAccuracy?.toStringAsFixed(1) ?? 'n/a'}m';
      map['Hdg-Accuracy'] =
          '±${geospatialHeadingAccuracy?.toStringAsFixed(1) ?? 'n/a'}°';
    } else {
      map['Geospatial'] = 'Waiting…';
    }
    map['Tracking Mode'] = trackingMode;
    map['VPS Availability'] = vpsAvailability;
    if (showVpsWarning) {
      map['VPS Warning'] = 'VPS coverage is unknown/unsupported';
    }
    map['Confidence'] = confidence.label;
    map['Geo Confidence'] =
        '${geospatialConfidencePercent.toStringAsFixed(0)}%';
    map['VPS Match'] = isVpsMatchLocked ? 'LOCKED' : 'SEARCHING';
    map['Localization Seq'] = localizationSequenceActive ? 'ACTIVE' : 'IDLE';
    map['Point Color'] = debugPointColorHex;
    map['Anchors'] = anchorsUnstable ? 'UNSTABLE' : 'STABLE';
    map['Render Gate'] = confidence.canRenderNodes ? 'OPEN' : 'BLOCKED';
    map['Geo Anchor Link'] = hasResolvedGeospatialAnchor ? 'ACTIVE' : 'NONE';
    map['Active Anchors'] = '${activeAnchors.length}';

    for (var i = 0; i < activeAnchors.length; i++) {
      final a = activeAnchors[i];
      map['  Anchor[$i]'] = '${a['id']} (${a['trackingState'] ?? 'tracking'})';
    }
    return map;
  }
}

// ── Service ───────────────────────────────────────────────────────────────────

/// Manages the AR session lifecycle, geospatial confidence gating, heading
/// smoothing, and POI node placement.
///
/// Architecture summary:
///   1. [onArViewCreated] wires up the ar_flutter_plugin managers and starts
///      a periodic accuracy poll against the native GeospatialPlugin.
///   2. [_pollGeospatialAccuracy] reads accuracy from the native layer every
///      [kAccuracyPollInterval] and updates [confidence].
///   3. [_applyHeadingLowPassFilter] runs an EMA (α = 0.15) over the raw
///      magnetometer heading to suppress Istanbul magnetometer noise.
///   4. [placeGeospatialNode] is guarded by the confidence gate:
///      nodes are only placed when horizontalAccuracy ≤ 15 m.
///   5. Node names are set to the exact POI ID so [onNodeTap] can resolve
///      the POI without any string sanitisation.
class ArSessionService {
  static const MethodChannel _channel = MethodChannel(kArGeospatialChannel);
  static const double _kVpsMatchHorizontalAccuracyMeters = 10.0;
  static const double _kVpsMatchVerticalAccuracyMeters = 10.0;

  // ── ar_flutter_plugin managers ────────────────────────────────────────────
  ARSessionManager? _sessionManager;
  ARObjectManager? _objectManager;
  ARAnchorManager? _anchorManager;

  bool _isInitialized = false;

  // ── Active scene objects ──────────────────────────────────────────────────
  /// node.name (= POI ID) → ARNode reference for cleanup.
  final Map<String, ARNode> _activeNodes = {};

  /// node.name (= POI ID) → ARAnchor reference (used for cleanup only).
  final Map<String, ARAnchor> _activeAnchors = {};

  // ── Device location (updated from ARLocationManager) ──────────────────────
  double? _deviceLat;
  double? _deviceLng;

  // ── Geospatial accuracy state ─────────────────────────────────────────────
  double _horizontalAccuracy = double.infinity;
  double _verticalAccuracy = double.infinity;
  double _headingAccuracy = double.infinity;

  /// Raw heading from native layer (before smoothing).
  double? _rawHeading;

  /// Smoothed heading after the low-pass filter.
  double? _smoothedHeading;

  /// Device altitude in metres (from CLLocation / GeospatialPose).
  double? _deviceAltitude;

  /// Current VIO/VPS tracking technology ("VPS", "INERTIAL", "UNKNOWN").
  String _trackingMode = 'UNKNOWN';

  /// Current VPS availability from native geospatial APIs.
  String _vpsAvailability = 'UNKNOWN';

  /// Warning should surface when VPS status is unknown/unsupported.
  bool _showVpsWarning = false;

  /// True while native reports we are in the VPS-localization sequence.
  bool _localizationSequenceActive = false;

  /// True when VPS lock criteria are met (visual match).
  bool _isVpsMatchLocked = false;

  /// Set to true when lock is lost, while preserving already placed anchors.
  bool _anchorsUnstable = false;

  /// Visual indicator metadata for point-cloud lock state.
  String _debugPointColorHex = '#FFD54F';

  /// Remembers previous tracking mode for transition-based haptics.
  String _previousTrackingMode = 'UNKNOWN';

  // ── Visual debug state ───────────────────────────────────────────────────
  bool _debugVisualsEnabled = false;

  /// 0..100 confidence score derived from GeospatialPose horizontal accuracy.
  double _geospatialConfidencePercent = 0.0;

  Timer? _localizationSequenceTimer;

  /// POI IDs for which the native geospatial anchor call succeeded.
  final Set<String> _resolvedGeospatialNodeIds = <String>{};

  // ── Giant mode ────────────────────────────────────────────────────────────
  bool _giantModeActive = false;
  Timer? _giantModeTimer;

  // ── Node-position cache (for vertical-finder in compass overlay) ──────────
  /// Stores the AR world-space position of every placed node.
  /// Key = node name (= POI ID).  Used by [ArPoiCompassOverlay] to compute
  /// whether the user needs to tilt the phone up or down to see the node.
  final Map<String, vector.Vector3> _activeNodePositions = {};
  Map<String, vector.Vector3> get activeNodePositions =>
      Map.unmodifiable(_activeNodePositions);

  // ── Public accessors ──────────────────────────────────────────────────────
  double? get deviceLat => _deviceLat;
  double? get deviceLng => _deviceLng;
  double? get deviceAltitude => _deviceAltitude;
  double? get smoothedHeading => _smoothedHeading;
  bool get debugVisualsEnabled => _debugVisualsEnabled;

  /// EMA factor for heading low-pass filter.
  /// Lower = smoother but slower to track real movement.
  /// 0.15 balances Istanbul's noisy magnetometer against responsiveness.
  static const double _headingAlpha = 0.15;

  // ── Confidence gate ───────────────────────────────────────────────────────
  GeospatialConfidence _confidence = GeospatialConfidence.none;

  GeospatialConfidence get confidence => _confidence;

  /// True when GPS accuracy is sufficient to render nodes.
  bool get canRenderNodes => _confidence.canRenderNodes;

  // ── Tracking state ────────────────────────────────────────────────────────
  String _trackingState = 'notAvailable';
  String? _trackingFailureReason;
  int _detectedPlaneCount = 0;
  int _featurePointCount = 0;

  // ── Timing & FPS ─────────────────────────────────────────────────────────
  DateTime? _sessionStartTime;
  int _frameCount = 0;
  DateTime _lastFpsCheck = DateTime.now();
  double _currentFps = 0.0;

  // ── Timers ────────────────────────────────────────────────────────────────
  Timer? _debugTimer;
  Timer? _accuracyPollTimer;

  // ── Streams ───────────────────────────────────────────────────────────────
  final _anchorUpdateController =
      StreamController<List<ArAnchorInfo>>.broadcast();
  final _debugDataController = StreamController<ArDebugData>.broadcast();
  final _nodeTapController = StreamController<String>.broadcast();

  /// Emits every time [confidence] changes so the UI can gate node placement.
  final _confidenceController =
      StreamController<GeospatialConfidence>.broadcast();

  Stream<String> get nodeTaps => _nodeTapController.stream;
  Stream<List<ArAnchorInfo>> get anchorUpdates =>
      _anchorUpdateController.stream;
  Stream<ArDebugData> get debugDataStream => _debugDataController.stream;
  Stream<GeospatialConfidence> get confidenceStream =>
      _confidenceController.stream;

  ArDebugData? _latestDebugData;
  ArDebugData? get latestDebugData => _latestDebugData;

  bool get isInitialized => _isInitialized;

  bool get isReadyForNodePlacement =>
      _isInitialized &&
      _sessionManager != null &&
      _objectManager != null &&
      _trackingState == 'normal';

  // ── AR view lifecycle ─────────────────────────────────────────────────────

  /// Called by ARView's onARViewCreated callback to inject managers.
  ///
  /// Immediately calls [initArSession] on the native side to apply
  /// worldAlignment = .gravityAndHeading (iOS) / GeospatialMode.ENABLED
  /// (Android), then starts accuracy polling.
  void onArViewCreated(
    ARSessionManager sessionManager,
    ARObjectManager objectManager,
    ARAnchorManager anchorManager,
    ARLocationManager locationManager,
  ) {
    _sessionManager = sessionManager;
    _objectManager = objectManager;
    _anchorManager = anchorManager;

    _sessionManager!.onInitialize(
      showFeaturePoints: _debugVisualsEnabled,
      showPlanes: false,
      showWorldOrigin: false,
      handleTaps: true,
      handlePans: false,
      handleRotation: false,
    );

    _objectManager!.onInitialize();
    _objectManager!.onNodeTap = (tappedNames) {
      if (tappedNames.isEmpty || _nodeTapController.isClosed) return;
      // Node name is set to the exact POI ID — emit as-is.
      _nodeTapController.add(tappedNames.first);
    };

    _sessionStartTime = DateTime.now();
    _isInitialized = true;
    _trackingState = 'normal';

    // Apply worldAlignment: .gravityAndHeading on iOS (no-op on Android).
    // Must be called after the ARView is created so the native session exists.
    _channel.invokeMethod<void>(kMethodInitSession).catchError((dynamic e) {
      debugPrint('[AR] initArSession native call failed (non-fatal): $e');
    });

    // Debug data — 2 Hz
    _debugTimer?.cancel();
    _debugTimer = Timer.periodic(
      const Duration(milliseconds: 500),
      (_) => _emitDebugData(),
    );

    // Accuracy polling — every kAccuracyPollInterval
    _accuracyPollTimer?.cancel();
    _accuracyPollTimer = Timer.periodic(
      kAccuracyPollInterval,
      (_) => _pollGeospatialAccuracy(),
    );
    _pollGeospatialAccuracy(); // immediate first poll
  }

  /// Enables/disables visual debugging in the live AR view.
  ///
  /// This toggles native feature-point rendering so raw ARCore/ARKit points
  /// appear as on-screen dots only while debug visuals are active.
  void setDebugVisualsEnabled(bool enabled) {
    _debugVisualsEnabled = enabled;
    if (_sessionManager == null) return;
    _sessionManager!.onInitialize(
      showFeaturePoints: enabled,
      showPlanes: false,
      showWorldOrigin: false,
      handleTaps: true,
      handlePans: false,
      handleRotation: false,
    );
  }

  // ── Accuracy polling ──────────────────────────────────────────────────────

  /// Polls the native GeospatialPlugin for current GPS accuracy.
  ///
  /// On Android the values come from [GeospatialPose]; on iOS they are
  /// approximated from ARGeoTrackingStatus and a CLLocationManager.
  /// Updates [_confidence] and emits on [confidenceStream] on changes.
  Future<void> _pollGeospatialAccuracy() async {
    if (!_isInitialized) return;
    try {
      final raw = await _channel.invokeMethod<Map>(
        kMethodGetGeospatialAccuracy,
      );
      if (raw == null || raw.isEmpty) return;

      final hAcc =
          (raw['horizontalAccuracy'] as num?)?.toDouble() ?? double.infinity;
      final vAcc =
          (raw['verticalAccuracy'] as num?)?.toDouble() ?? double.infinity;
      final hdgAcc =
          (raw['headingAccuracy'] as num?)?.toDouble() ?? double.infinity;

      _horizontalAccuracy = hAcc;
      _verticalAccuracy = vAcc;
      _headingAccuracy = hdgAcc;

      // Device coordinates — provided by native layer when available.
      final lat = (raw['latitude'] as num?)?.toDouble();
      final lng = (raw['longitude'] as num?)?.toDouble();
      final alt = (raw['altitude'] as num?)?.toDouble();
      if (lat != null && lng != null) {
        _deviceLat = lat;
        _deviceLng = lng;
      }
      if (alt != null) _deviceAltitude = alt;

      // Heading smoothing
      final rawHdg = (raw['heading'] as num?)?.toDouble();
      if (rawHdg != null) {
        _rawHeading = rawHdg;
        _smoothedHeading = _applyHeadingLowPassFilter(rawHdg);
      }

      // VIO vs VPS tracking mode
      final nextTrackingMode = ((raw['trackingMode'] as String?) ?? 'INERTIAL')
          .toUpperCase();
      final nextVpsAvailability = _normalizeVpsAvailability(
        raw['vpsAvailability'] as String?,
      );

      final nativeConfidence = (raw['geospatialConfidence'] as num?)
          ?.toDouble();
      final normalizedConfidence = _normalizeNativeConfidence(
        nativeConfidence,
        hAcc: hAcc,
        vAcc: vAcc,
      );
      _geospatialConfidencePercent = normalizedConfidence * 100.0;

      if (nextVpsAvailability != _vpsAvailability) {
        _vpsAvailability = nextVpsAvailability;
        _onVpsAvailabilityChanged(nextVpsAvailability);
      }
      _showVpsWarning =
          nextVpsAvailability == 'UNKNOWN' ||
          nextVpsAvailability == 'UNSUPPORTED';

      final hasVpsAccuracyLock =
          hAcc < _kVpsMatchHorizontalAccuracyMeters &&
          vAcc < _kVpsMatchVerticalAccuracyMeters;
      _isVpsMatchLocked = nextTrackingMode == 'VPS' && hasVpsAccuracyLock;
      _debugPointColorHex = _isVpsMatchLocked ? '#00E5FF' : '#FFD54F';

      _previousTrackingMode = _trackingMode;
      _trackingMode = nextTrackingMode;

      if (_previousTrackingMode != 'VPS' && _trackingMode == 'VPS') {
        HapticFeedback.lightImpact();
        _anchorsUnstable = false;
      } else if (_previousTrackingMode == 'VPS' && _trackingMode != 'VPS') {
        _anchorsUnstable = _activeNodes.isNotEmpty;
      }

      final newConfidence = GeospatialConfidenceX.fromAccuracy(hAcc);
      if (newConfidence != _confidence) {
        _confidence = newConfidence;
        if (!_confidenceController.isClosed) {
          _confidenceController.add(_confidence);
        }
        debugPrint(
          '[AR] Confidence → ${_confidence.label} '
          '(hAcc=${hAcc.toStringAsFixed(1)}m '
          'canRender=${_confidence.canRenderNodes})',
        );
      }
    } catch (e) {
      // Native session not yet ready — expected during warm-up.
      debugPrint('[AR] accuracy poll (non-fatal): $e');
    }
  }

  // ── Heading low-pass filter ───────────────────────────────────────────────

  /// Exponential Moving Average for compass heading with wraparound handling.
  ///
  /// Istanbul's dense urban canyon creates magnetometer noise that causes
  /// nodes to 'dance' as the raw heading fluctuates.  An α = 0.15 EMA
  /// smooths rapid noise while still tracking genuine heading changes.
  double _applyHeadingLowPassFilter(double rawDeg) {
    if (_smoothedHeading == null) {
      _smoothedHeading = rawDeg;
      return rawDeg;
    }
    // Unwrap delta to [-180, +180] so we always interpolate the short way.
    var delta = rawDeg - _smoothedHeading!;
    while (delta > 180) delta -= 360;
    while (delta < -180) delta += 360;
    _smoothedHeading = (_smoothedHeading! + _headingAlpha * delta + 360) % 360;
    return _smoothedHeading!;
  }

  // ── Geospatial node placement ─────────────────────────────────────────────

  /// Places a GPS-anchored sphere node for [poiId].
  ///
  /// Workflow:
  ///   1. Confidence gate — returns null if accuracy > 15 m.
  ///   2. Registers a GeospatialAnchor via the native plugin (terrain mode,
  ///      +[kPoiTerrainVerticalOffsetMeters] m above terrain surface).
  ///   3. Computes the AR world-space offset from the device GPS position
  ///      to the POI coordinates using an equirectangular approximation.
  ///   4. Creates an [ARNode] with:
  ///        • name = exact [poiId] (used for O(1) tap resolution)
  ///        • scale = [kPoiSphereNodeScale] (2.0 for outdoor visibility)
  ///        • position = GPS-derived offset + terrain height on Y axis
  ///
  /// Returns [poiId] on success, null on failure or gate block.
  Future<String?> placeGeospatialNode({
    required String poiId,
    required double poiLat,
    required double poiLng,
    required double poiAltitude,
    double altitudeAboveTerrain = kPoiTerrainVerticalOffsetMeters,
  }) async {
    if (!isReadyForNodePlacement) return null;

    if (!canRenderNodes) {
      debugPrint(
        '[AR] Confidence gate BLOCKED $poiId '
        '(hAcc=${_horizontalAccuracy.toStringAsFixed(1)}m > '
        '${kConfidenceGateMaxHorizontalAccuracyMeters}m, '
        'confidence=${_confidence.label})',
      );
      return null;
    }

    if (_activeNodes.containsKey(poiId)) {
      debugPrint('[AR] Node $poiId already placed — skipping');
      return poiId;
    }

    // Step 1: Register native GeospatialAnchor (terrain mode).
    // On iOS  → ARGeoAnchor (Apple Maps terrain query)
    // On Android → earth.resolveAnchorOnTerrainAsync
    // A failure here is non-fatal: we still place using GPS offset.
    var hasResolvedGeospatialAnchor = false;
    try {
      await _channel.invokeMethod<Map>(kMethodPlaceGeospatialAnchor, {
        'latitude': poiLat,
        'longitude': poiLng,
        'altitude': poiAltitude,
        'heading': _smoothedHeading ?? 0.0,
        'altitudeAboveTerrain': altitudeAboveTerrain,
        'label': poiId,
      });
      hasResolvedGeospatialAnchor = true;
      debugPrint('[AR] Native GeospatialAnchor registered for $poiId');
    } catch (e) {
      debugPrint('[AR] Native anchor failed for $poiId (using GPS offset): $e');
    }

    // Step 2: Compute AR world-space offset from device → POI.
    final devLat = _deviceLat;
    final devLng = _deviceLng;
    if (devLat == null || devLng == null) {
      debugPrint('[AR] Device GPS not yet available — cannot place $poiId');
      return null;
    }

    // Compute horizontal offset (X/Z) at Y=0 first so we can measure distance.
    final offsetXZ = gpsOffsetToArPosition(
      deviceLat: devLat,
      deviceLng: devLng,
      poiLat: poiLat,
      poiLng: poiLng,
      heightMeters: 0.0,
    );

    final dx = offsetXZ['x']!;
    final dz = offsetXZ['z']!;
    final distance = sqrt(dx * dx + dz * dz);

    // Safety check: if POI is unreasonably far (e.g. wrong city), skip it
    // so it doesn't pollute the scene with an invisible node.
    if (distance > 500.0) {
      debugPrint(
        '[AR] ⚠ $poiId is ${distance.toStringAsFixed(0)} m away '
        '— skipping (check POI coordinates match current city)',
      );
      return null;
    }

    // ── Altitude / Y-axis fix ──────────────────────────────────────────────
    //
    // ARKit world origin = camera pose at session start ≈ eye level (Y = 0).
    // Placing nodes at Y = 3.5 m puts them 3.5 m ABOVE the camera — invisible
    // unless the user tilts the phone up at a building top.
    //
    // Strategy:
    //   • When we have both device altitude and POI altitude from the native
    //     layer: compute the true relative height between them.
    //   • Fallback (no altitude data): Y = 0.0 = eye level = guaranteed visible.
    final double yPosition;
    if (_deviceAltitude != null && poiAltitude != 0.0) {
      // Relative altitude: how much higher/lower the POI is vs. the device.
      final relAlt = (poiAltitude - _deviceAltitude!) + altitudeAboveTerrain;
      // Clamp to ±4 m so poorly-calibrated WGS84 altitudes don't hide the node.
      yPosition = relAlt.clamp(-2.0, 4.0);
    } else {
      // Eye-level fallback — always visible straight ahead.
      yPosition = 0.0;
    }

    // ── Distance-based scaling ─────────────────────────────────────────────
    //
    // A 0.10 m sphere at 50 m subtends < 0.1°, which is below the human
    // visibility threshold outdoors.  Scale up with distance so the node
    // always covers a reasonable solid angle.
    final double scale = _scaleForDistance(distance);

    // Step 3: Generate sphere GLB and create ARNode.
    final sphereUri = await ArSphereGenerator.generateAndSave(
      radius: kPoiSphereRadius,
    );

    final node = ARNode(
      type: NodeType.fileSystemAppFolderGLTF2,
      uri: sphereUri,
      name: poiId, // Exact POI ID — critical for O(1) tap resolution
      scale: vector.Vector3.all(scale),
      position: vector.Vector3(dx, yPosition, dz),
    );

    final added = await _objectManager!.addNode(node);
    if (added == true) {
      _activeNodes[poiId] = node;
      _activeNodePositions[poiId] = vector.Vector3(dx, yPosition, dz);
      if (hasResolvedGeospatialAnchor) {
        _resolvedGeospatialNodeIds.add(poiId);
      }
      _emitAnchorUpdate();
      debugPrint(
        '[AR] Node placed: $poiId  '
        'dist=${distance.toStringAsFixed(1)}m  '
        'x=${dx.toStringAsFixed(2)}  y=${yPosition.toStringAsFixed(2)}  '
        'z=${dz.toStringAsFixed(2)}  scale=${scale.toStringAsFixed(2)}',
      );
      return poiId;
    }
    return null;
  }

  /// Backward-compatible anchor API used by legacy datasource paths.
  ///
  /// Delegates to [placeGeospatialNode] so callers that still depend on the
  /// old method name keep working without behavior changes.
  Future<String?> placeGeoAnchor({
    required double latitude,
    required double longitude,
    required double altitude,
    required String name,
    String? modelUri,
  }) {
    return placeGeospatialNode(
      poiId: name,
      poiLat: latitude,
      poiLng: longitude,
      poiAltitude: altitude,
    );
  }

  // ── Giant mode ────────────────────────────────────────────────────────────

  /// Enables Giant Mode: all new and existing nodes use scale 10.0 for
  /// [duration] (default 60 s), making spheres visible right in front of
  /// the camera even when GPS placement has minor offsets.
  void enableGiantMode({Duration duration = const Duration(minutes: 1)}) {
    _giantModeActive = true;
    _giantModeTimer?.cancel();
    _giantModeTimer = Timer(duration, () {
      _giantModeActive = false;
      debugPrint('[AR] Giant mode ended — reverting to distance-based scaling');
    });
    debugPrint('[AR] ★ Giant mode ON for ${duration.inSeconds}s (scale=10.0)');
  }

  // ── Snap test node ────────────────────────────────────────────────────────

  /// Places a sphere exactly [distanceAhead] metres straight ahead of the
  /// camera (camera-space Z = −distanceAhead, no GPS required).
  ///
  /// This is the "Visual Distance Snap" used during on-site calibration:
  /// if this sphere is not visible, the rendering pipeline itself has a
  /// problem — not GPS accuracy.
  Future<String?> placeSnapTestNode({
    String nodeName = 'snap_test_node',
    double distanceAhead = 3.0,
  }) async {
    if (!isReadyForNodePlacement) return null;
    if (_activeNodes.containsKey(nodeName)) return nodeName;

    final scale = _giantModeActive ? 10.0 : 3.0;
    final position = vector.Vector3(0.0, 0.0, -distanceAhead);

    final sphereUri = await ArSphereGenerator.generateAndSave(
      radius: kPoiSphereRadius,
    );
    final node = ARNode(
      type: NodeType.fileSystemAppFolderGLTF2,
      uri: sphereUri,
      name: nodeName,
      scale: vector.Vector3.all(scale),
      position: position,
    );

    final added = await _objectManager!.addNode(node);
    if (added == true) {
      _activeNodes[nodeName] = node;
      _activeNodePositions[nodeName] = position;
      _emitAnchorUpdate();
      debugPrint(
        '[AR] Snap test node placed: $nodeName '
        '${distanceAhead.toStringAsFixed(1)}m ahead scale=$scale',
      );
      return nodeName;
    }
    return null;
  }

  // ── Scale helper ──────────────────────────────────────────────────────────

  /// Distance-to-scale mapping for outdoor AR visibility.
  ///
  /// Returns 10.0 during Giant Mode regardless of distance.
  /// Formula tuned for daylight visibility:
  ///   < 5 m  → 0.3  (small, don't overwhelm close-range)
  ///   5-15 m → 1.0  (normal close-range marker)
  ///  15-30 m → 2.0  (standard mid-range)
  ///  30-50 m → 3.5  (large distant beacon)
  ///  > 50 m  → 5.0  (maximum-size beacon for far targets)
  double _scaleForDistance(double meters) {
    if (_giantModeActive) return 10.0;
    if (meters < 5.0) return 0.3;
    if (meters < 15.0) return 1.0;
    if (meters < 30.0) return 2.0;
    if (meters < 50.0) return 3.5;
    return 5.0;
  }

  // ── Remove node ───────────────────────────────────────────────────────────

  Future<bool> removeAnchor(String anchorId) async {
    if (!_isInitialized) return false;
    final node = _activeNodes.remove(anchorId);
    final anchor = _activeAnchors.remove(anchorId);
    _activeNodePositions.remove(anchorId);
    _resolvedGeospatialNodeIds.remove(anchorId);
    if (node != null) await _objectManager?.removeNode(node);
    if (anchor != null) _anchorManager?.removeAnchor(anchor);
    if (_activeNodes.isEmpty) _anchorsUnstable = false;
    _emitAnchorUpdate();
    return true;
  }

  List<String> getActiveAnchorIds() => _activeAnchors.keys.toList();

  // ── Tracking state updates (called externally) ────────────────────────────

  void updateTrackingState(String state, {String? failureReason}) {
    _trackingState = state;
    _trackingFailureReason = failureReason;
  }

  void updatePlaneCount(int count) => _detectedPlaneCount = count;
  void updateFeaturePointCount(int count) => _featurePointCount = count;

  /// Allows the page to inject device coordinates if obtained via an
  /// external location source (e.g. ARLocationManager callback).
  void updateDeviceLocation(double lat, double lng) {
    _deviceLat = lat;
    _deviceLng = lng;
  }

  // ── Debug data emission ───────────────────────────────────────────────────

  Future<void> _emitDebugData() async {
    if (!_isInitialized || _debugDataController.isClosed) return;

    _frameCount++;
    final now = DateTime.now();
    final elapsed = now.difference(_lastFpsCheck).inMilliseconds;
    if (elapsed >= 1000) {
      _currentFps = _frameCount * 1000.0 / elapsed;
      _frameCount = 0;
      _lastFpsCheck = now;
    }

    final uptime = _sessionStartTime != null
        ? now.difference(_sessionStartTime!).inMilliseconds / 1000.0
        : 0.0;

    Map<String, double>? debugAnchorScreenPoint;
    if (_debugVisualsEnabled && _resolvedGeospatialNodeIds.isNotEmpty) {
      debugAnchorScreenPoint = await _computeResolvedAnchorScreenPoint();
    }

    // Only surface lat/lng when device has a fix
    final hasGps = _deviceLat != null && _deviceLng != null;

    final debug = ArDebugData(
      trackingState: _trackingState,
      trackingFailureReason: _trackingFailureReason,
      detectedPlaneCount: _detectedPlaneCount,
      featurePointCount: _featurePointCount,
      cameraPosition: {'x': 0.0, 'y': 0.0, 'z': 0.0},
      cameraRotation: {'qx': 0.0, 'qy': 0.0, 'qz': 0.0, 'qw': 1.0},
      geospatialLatitude: hasGps ? _deviceLat : null,
      geospatialLongitude: hasGps ? _deviceLng : null,
      geospatialAltitude: _deviceAltitude,
      geospatialHorizontalAccuracy: _horizontalAccuracy.isInfinite
          ? null
          : _horizontalAccuracy,
      geospatialVerticalAccuracy: _verticalAccuracy.isInfinite
          ? null
          : _verticalAccuracy,
      geospatialHeadingAccuracy: _headingAccuracy.isInfinite
          ? null
          : _headingAccuracy,
      geospatialHeading: _rawHeading,
      smoothedHeading: _smoothedHeading,
      trackingMode: _trackingMode,
      vpsAvailability: _vpsAvailability,
      showVpsWarning: _showVpsWarning,
      confidence: _confidence,
      geospatialConfidencePercent: _geospatialConfidencePercent,
      isVpsMatchLocked: _isVpsMatchLocked,
      localizationSequenceActive: _localizationSequenceActive,
      anchorsUnstable: _anchorsUnstable,
      debugPointColorHex: _debugPointColorHex,
      hasResolvedGeospatialAnchor: _resolvedGeospatialNodeIds.isNotEmpty,
      debugAnchorScreenPoint: debugAnchorScreenPoint,
      activeAnchors: _activeNodes.keys
          .map(
            (id) => {
              'id': id,
              'trackingState': _anchorsUnstable ? 'unstable' : 'tracking',
            },
          )
          .toList(),
      detectedPlanes: [],
      sessionUptimeSeconds: uptime,
      estimatedFps: _currentFps,
      timestamp: now,
    );

    _latestDebugData = debug;
    _debugDataController.add(debug);
  }

  double _confidencePercentFromHorizontalAccuracy(double hAcc) {
    if (!hAcc.isFinite) return 0.0;
    if (hAcc <= 5.0) return 100.0;
    if (hAcc >= 25.0) return 0.0;
    final normalized = 1.0 - ((hAcc - 5.0) / 20.0);
    return (normalized * 100.0).clamp(0.0, 100.0);
  }

  String _normalizeVpsAvailability(String? raw) {
    final value = (raw ?? 'UNKNOWN').toUpperCase();
    if (value == 'AVAILABLE') return 'AVAILABLE';
    if (value.contains('UNSUPPORTED') || value.contains('NOT_SUPPORTED')) {
      return 'UNSUPPORTED';
    }
    if (value.contains('UNAVAILABLE')) return 'UNAVAILABLE';
    if (value.contains('UNKNOWN')) return 'UNKNOWN';
    return 'UNKNOWN';
  }

  double _normalizeNativeConfidence(
    double? nativeConfidence, {
    required double hAcc,
    required double vAcc,
  }) {
    if (nativeConfidence != null && nativeConfidence.isFinite) {
      if (nativeConfidence > 1.0) {
        return (nativeConfidence / 100.0).clamp(0.0, 1.0);
      }
      return nativeConfidence.clamp(0.0, 1.0);
    }

    // Fallback for platforms without an explicit native confidence scalar.
    final horizontalPercent = _confidencePercentFromHorizontalAccuracy(hAcc);
    final verticalPercent = _confidencePercentFromHorizontalAccuracy(vAcc);
    return ((horizontalPercent + verticalPercent) / 200.0).clamp(0.0, 1.0);
  }

  void _onVpsAvailabilityChanged(String availability) {
    if (availability == 'AVAILABLE') {
      _triggerLocalizationSequence();
      return;
    }
    _stopLocalizationSequence();
  }

  void _triggerLocalizationSequence() {
    _localizationSequenceTimer?.cancel();
    _localizationSequenceActive = true;
    _localizationSequenceTimer = Timer(const Duration(seconds: 3), () {
      _localizationSequenceActive = false;
    });
  }

  void _stopLocalizationSequence() {
    _localizationSequenceTimer?.cancel();
    _localizationSequenceTimer = null;
    _localizationSequenceActive = false;
  }

  Future<Map<String, double>?> _computeResolvedAnchorScreenPoint() async {
    final session = _sessionManager;
    if (session == null) return null;

    final cameraPose = await session.getCameraPose();
    if (cameraPose == null) return null;

    final cameraPosition = cameraPose.getTranslation();
    vector.Vector3? nearestAnchorPosition;
    var nearestDistance = double.infinity;

    for (final anchorId in _resolvedGeospatialNodeIds) {
      final position = _activeNodePositions[anchorId];
      if (position == null) continue;
      final dx = position.x - cameraPosition.x;
      final dy = position.y - cameraPosition.y;
      final dz = position.z - cameraPosition.z;
      final distance = sqrt(dx * dx + dy * dy + dz * dz);
      if (distance < nearestDistance) {
        nearestDistance = distance;
        nearestAnchorPosition = position;
      }
    }

    if (nearestAnchorPosition == null) return null;
    return _projectWorldPointToViewport(
      worldPoint: nearestAnchorPosition,
      cameraPose: cameraPose,
    );
  }

  Map<String, double>? _projectWorldPointToViewport({
    required vector.Vector3 worldPoint,
    required vector.Matrix4 cameraPose,
  }) {
    final inverseCamera = vector.Matrix4.inverted(cameraPose);
    final cameraSpace = inverseCamera.transform3(worldPoint.clone());

    // Use approximate perspective projection to map into normalized viewport
    // coordinates (0..1) without requiring native projection matrices.
    final depth = cameraSpace.z.abs().clamp(0.15, 1000.0);
    final focal = 0.5 / tan((60.0 * pi / 180.0) / 2.0);

    final nx = (0.5 + (cameraSpace.x / depth) * focal).clamp(0.0, 1.0);
    final ny = (0.5 - (cameraSpace.y / depth) * focal).clamp(0.0, 1.0);

    if (nx.isNaN || ny.isNaN) return null;
    return {'x': nx, 'y': ny};
  }

  // ── Dispose ───────────────────────────────────────────────────────────────

  Future<void> dispose() async {
    _debugTimer?.cancel();
    _accuracyPollTimer?.cancel();
    _giantModeTimer?.cancel();
    _localizationSequenceTimer?.cancel();

    for (final node in _activeNodes.values)
      await _objectManager?.removeNode(node);
    for (final anchor in _activeAnchors.values)
      _anchorManager?.removeAnchor(anchor);

    _activeNodes.clear();
    _activeAnchors.clear();
    _activeNodePositions.clear();
    _resolvedGeospatialNodeIds.clear();

    _sessionManager?.dispose();
    _isInitialized = false;
    _trackingState = 'notAvailable';
    _confidence = GeospatialConfidence.none;
    _trackingMode = 'UNKNOWN';
    _previousTrackingMode = 'UNKNOWN';
    _vpsAvailability = 'UNKNOWN';
    _showVpsWarning = false;
    _localizationSequenceActive = false;
    _isVpsMatchLocked = false;
    _anchorsUnstable = false;
    _debugPointColorHex = '#FFD54F';
    _geospatialConfidencePercent = 0.0;
    _debugVisualsEnabled = false;

    await _anchorUpdateController.close();
    await _debugDataController.close();
    await _nodeTapController.close();
    await _confidenceController.close();
  }

  // ── Private helpers ───────────────────────────────────────────────────────

  void _emitAnchorUpdate() {
    if (_anchorUpdateController.isClosed) return;
    _anchorUpdateController.add(
      _activeNodes.keys
          .map((id) => ArAnchorInfo(id: id, isActive: true))
          .toList(),
    );
  }
}

// ── Lightweight anchor info ───────────────────────────────────────────────────

class ArAnchorInfo {
  final String id;
  final bool isActive;
  const ArAnchorInfo({required this.id, required this.isActive});
}
