import 'dart:async';
import 'package:ar_flutter_plugin/ar_flutter_plugin.dart';
import 'package:ar_flutter_plugin/datatypes/config_planedetection.dart';
import 'package:ar_flutter_plugin/datatypes/hittest_result_types.dart';
import 'package:ar_flutter_plugin/datatypes/node_types.dart';
import 'package:ar_flutter_plugin/managers/ar_anchor_manager.dart';
import 'package:ar_flutter_plugin/managers/ar_location_manager.dart';
import 'package:ar_flutter_plugin/managers/ar_object_manager.dart';
import 'package:ar_flutter_plugin/managers/ar_session_manager.dart';
import 'package:ar_flutter_plugin/models/ar_anchor.dart';
import 'package:ar_flutter_plugin/models/ar_node.dart';
import 'package:flutter/material.dart';
import 'package:vector_math/vector_math_64.dart' as vector;
import 'package:active/core/constants/ar_constants.dart';
import 'package:active/features/ar_experience/data/services/ar_sphere_generator.dart';

/// Raw debug data snapshot from the ARCore/ARKit session.
///
/// This captures everything the native AR engine provides per frame,
/// surfaced for the debug overlay so you can see exactly what ARCore returns.
class ArDebugData {
  /// Session tracking state: notAvailable, limited, normal
  final String trackingState;

  /// Reason for limited tracking (if applicable)
  final String? trackingFailureReason;

  /// Number of detected horizontal/vertical planes
  final int detectedPlaneCount;

  /// Number of tracked feature points in current frame
  final int featurePointCount;

  /// Camera pose: position (x,y,z) in world coordinates (meters)
  final Map<String, double> cameraPosition;

  /// Camera pose: rotation as quaternion (qx,qy,qz,qw)
  final Map<String, double> cameraRotation;

  /// Light estimation: ambient intensity (lumens, 0-2000)
  final double? ambientIntensity;

  /// Light estimation: color temperature (Kelvin, 1000-10000)
  final double? colorTemperature;

  /// Light estimation: color correction RGBA
  final List<double>? colorCorrection;

  /// Geospatial API: resolved latitude
  final double? geospatialLatitude;

  /// Geospatial API: resolved longitude
  final double? geospatialLongitude;

  /// Geospatial API: resolved altitude (meters above WGS84 ellipsoid)
  final double? geospatialAltitude;

  /// Geospatial API: heading in degrees (0-360, 0=North)
  final double? geospatialHeading;

  /// Geospatial API: horizontal accuracy in meters
  final double? geospatialHorizontalAccuracy;

  /// Geospatial API: vertical accuracy in meters
  final double? geospatialVerticalAccuracy;

  /// Geospatial API: heading accuracy in degrees
  final double? geospatialHeadingAccuracy;

  /// Active anchor details: id → {transform, trackingState}
  final List<Map<String, dynamic>> activeAnchors;

  /// Detected planes: {center, extentX, extentZ, type, alignment}
  final List<Map<String, dynamic>> detectedPlanes;

  /// Session uptime in seconds
  final double sessionUptimeSeconds;

  /// Frames per second (estimated)
  final double estimatedFps;

  /// Timestamp of this snapshot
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
    required this.activeAnchors,
    required this.detectedPlanes,
    required this.sessionUptimeSeconds,
    required this.estimatedFps,
    required this.timestamp,
  });

  /// Convert to a flat map for display in the debug overlay
  Map<String, String> toDisplayMap() {
    final map = <String, String>{};

    // -- Session --
    map['Tracking State'] = trackingState;
    if (trackingFailureReason != null) {
      map['Failure Reason'] = trackingFailureReason!;
    }
    map['Session Uptime'] = '${sessionUptimeSeconds.toStringAsFixed(1)}s';
    map['Est. FPS'] = estimatedFps.toStringAsFixed(1);

    // -- World Mapping --
    map['Detected Planes'] = '$detectedPlaneCount';
    map['Feature Points'] = '$featurePointCount';

    // -- Camera Pose --
    map['Camera X'] = '${cameraPosition['x']?.toStringAsFixed(3)}m';
    map['Camera Y'] = '${cameraPosition['y']?.toStringAsFixed(3)}m';
    map['Camera Z'] = '${cameraPosition['z']?.toStringAsFixed(3)}m';
    map['Rotation qX'] = cameraRotation['qx']?.toStringAsFixed(4) ?? 'n/a';
    map['Rotation qY'] = cameraRotation['qy']?.toStringAsFixed(4) ?? 'n/a';
    map['Rotation qZ'] = cameraRotation['qz']?.toStringAsFixed(4) ?? 'n/a';
    map['Rotation qW'] = cameraRotation['qw']?.toStringAsFixed(4) ?? 'n/a';

    // -- Light Estimation --
    if (ambientIntensity != null) {
      map['Ambient Intensity'] = '${ambientIntensity!.toStringAsFixed(0)} lm';
    }
    if (colorTemperature != null) {
      map['Color Temp'] = '${colorTemperature!.toStringAsFixed(0)} K';
    }

    // -- Geospatial API --
    if (geospatialLatitude != null) {
      map['Geo Latitude'] = geospatialLatitude!.toStringAsFixed(7);
      map['Geo Longitude'] = geospatialLongitude?.toStringAsFixed(7) ?? 'n/a';
      map['Geo Altitude'] = '${geospatialAltitude?.toStringAsFixed(2) ?? 'n/a'}m';
      map['Geo Heading'] = '${geospatialHeading?.toStringAsFixed(1) ?? 'n/a'}°';
      map['Geo H-Accuracy'] =
          '±${geospatialHorizontalAccuracy?.toStringAsFixed(2) ?? 'n/a'}m';
      map['Geo V-Accuracy'] =
          '±${geospatialVerticalAccuracy?.toStringAsFixed(2) ?? 'n/a'}m';
      map['Geo Heading Acc'] =
          '±${geospatialHeadingAccuracy?.toStringAsFixed(1) ?? 'n/a'}°';
    } else {
      map['Geospatial'] = 'Not available';
    }

    // -- Anchors --
    map['Active Anchors'] = '${activeAnchors.length}';
    for (var i = 0; i < activeAnchors.length; i++) {
      final a = activeAnchors[i];
      map['  Anchor[$i] ID'] = '${a['id']}';
      map['  Anchor[$i] State'] = '${a['trackingState'] ?? 'active'}';
    }

    // -- Planes --
    for (var i = 0; i < detectedPlanes.length && i < 3; i++) {
      final p = detectedPlanes[i];
      map['  Plane[$i]'] =
          '${p['alignment'] ?? 'horizontal'} ${p['extentX']?.toStringAsFixed(1) ?? '?'}×${p['extentZ']?.toStringAsFixed(1) ?? '?'}m';
    }

    return map;
  }
}

/// Service that manages the AR session lifecycle and provides
/// access to ARCore/ARKit managers from ar_flutter_plugin.
///
/// This service acts as a bridge between the Flutter widget layer
/// (ARView) and the data/domain layers of the application.
class ArSessionService {
  ARSessionManager? _sessionManager;
  ARObjectManager? _objectManager;
  ARAnchorManager? _anchorManager;
  ARLocationManager? _locationManager;

  bool _isInitialized = false;

  /// Map of anchor IDs to their ARNode references for cleanup
  final Map<String, ARNode> _activeNodes = {};

  /// Map of anchor IDs to their ARAnchor references
  final Map<String, ARAnchor> _activeAnchors = {};

  /// Stream controller for tracking state changes
  final _anchorUpdateController =
      StreamController<List<ArAnchorInfo>>.broadcast();

  /// Stream controller for debug data
  final _debugDataController = StreamController<ArDebugData>.broadcast();

  /// Emits the anchor ID whenever the user taps a sphere node.
  final _nodeTapController = StreamController<String>.broadcast();
  Stream<String> get nodeTaps => _nodeTapController.stream;


  /// Session start time for uptime tracking
  DateTime? _sessionStartTime;

  /// Frame counter for FPS estimation
  int _frameCount = 0;
  DateTime _lastFpsCheck = DateTime.now();
  double _currentFps = 0.0;

  /// Detected plane count (updated by plane detection callback)
  int _detectedPlaneCount = 0;

  /// Feature point count
  int _featurePointCount = 0;

  /// Latest tracking state
  String _trackingState = 'notAvailable';
  String? _trackingFailureReason;

  /// Timer for periodic debug data emission
  Timer? _debugTimer;

  /// Whether the AR session is currently initialized
  bool get isInitialized => _isInitialized;

  /// Stream of anchor updates
  Stream<List<ArAnchorInfo>> get anchorUpdates =>
      _anchorUpdateController.stream;

  /// Stream of debug data snapshots (emitted ~2x per second)
  Stream<ArDebugData> get debugDataStream => _debugDataController.stream;

  /// Latest debug snapshot (synchronous access)
  ArDebugData? get latestDebugData => _latestDebugData;
  ArDebugData? _latestDebugData;

  /// Called by the ARView widget's onARViewCreated callback to inject managers
  void onArViewCreated(
    ARSessionManager sessionManager,
    ARObjectManager objectManager,
    ARAnchorManager anchorManager,
    ARLocationManager locationManager,
  ) {
    _sessionManager = sessionManager;
    _objectManager = objectManager;
    _anchorManager = anchorManager;
    _locationManager = locationManager;

    _sessionManager!.onInitialize(
      showFeaturePoints: false,
      showPlanes: false,
      showWorldOrigin: false,
      handleTaps: true,
      handlePans: false,
      handleRotation: false,
    );

    _objectManager!.onInitialize();

    // Route node taps back to Flutter via the nodeTaps stream.
    // ar_flutter_plugin walks up the scene-graph from the tapped renderable
    // to the registered ARNode, so the name we set on the node IS returned here.
    _objectManager!.onNodeTap = (tappedNames) {
      for (final nodeName in tappedNames) {
        if (_activeNodes.containsKey(nodeName) &&
            !_nodeTapController.isClosed) {
          _nodeTapController.add(nodeName);
          break;
        }
      }
    };

    _sessionStartTime = DateTime.now();
    _isInitialized = true;
    _trackingState = 'normal';

    print('✅ [AR] onArViewCreated — session initialised, managers ready');

    // Start emitting debug data every 500ms
    _debugTimer?.cancel();
    _debugTimer = Timer.periodic(
      const Duration(milliseconds: 500),
      (_) => _emitDebugData(),
    );
  }

  /// Place a blue sphere POI marker at a geographic location.
  ///
  /// The sphere is generated procedurally at runtime via [ArSphereGenerator]
  /// and loaded as a [NodeType.fileSystemAppFolderGLTF2] node — no GLB asset
  /// file needs to ship with the app.
  ///
  /// For true Geospatial world-locking, the native [GeospatialPlugin] creates
  /// the ARCore/ARKit anchor via the platform channel.  This Flutter-side anchor
  /// is used for the visual node attachment managed by ar_flutter_plugin.
  ///
  /// Returns [name] on success, or [null] if the session is not ready.
  Future<String?> placeGeoAnchor({
    required double latitude,
    required double longitude,
    required double altitude,
    required String name,
    String? modelUri,
  }) async {
    print('🌐 [AR] placeGeoAnchor() called — name=$name '
        'lat=$latitude lng=$longitude alt=$altitude');

    // ── Guard: session must be ready ─────────────────────────────────────────
    if (!_isInitialized) {
      print('❌ [AR] placeGeoAnchor ABORTED — session not initialised');
      return null;
    }
    if (_objectManager == null) {
      print('❌ [AR] placeGeoAnchor ABORTED — objectManager is null');
      return null;
    }
    if (_anchorManager == null) {
      print('❌ [AR] placeGeoAnchor ABORTED — anchorManager is null');
      return null;
    }

    // NOTE ─────────────────────────────────────────────────────────────────────
    // ar_flutter_plugin does NOT expose ARGeospatialAnchor.
    // True lat/lng world-locking is handled by GeospatialPlugin.kt/swift via a
    // separate MethodChannel (com.example.active/ar_geospatial).
    // On the Flutter/ar_flutter_plugin side we use ARPlaneAnchor as the visual
    // attachment point.  The EarthState guard lives in GeospatialPlugin.kt;
    // adding one here would require a round-trip native call before placement.
    // ──────────────────────────────────────────────────────────────────────────

    // ── 1. Generate (or reuse) the blue sphere GLB on disk ───────────────────
    print('🔵 [AR] Generating sphere GLB...');
    final String sphereUri = await ArSphereGenerator.generateAndSave(
      radius: kPoiSphereRadius,
    );
    print('✅ [AR] Sphere GLB ready at: $sphereUri');

    // ── 2. Build the ARNode ───────────────────────────────────────────────────
    // iOS tap handler (IosARView.swift) only fires onNodeTap for nodes whose
    // name starts with "[#" (the prefix Flutter's UniqueKey uses).  Wrap the
    // anchor ID in that format so taps are correctly reported back.
    // iOS's makeNodeFromFileSystemGltf applies an internal 0.01 scale to
    // compensate for mm-based models; our GLB uses metres (radius=0.10 m),
    // so we counter-compensate: 0.20 m target ÷ (0.10 m × 0.01) = 200.
    final nodeName = '[#$name]';
    const iosScale = 200.0;
    final node = ARNode(
      type:     NodeType.fileSystemAppFolderGLTF2,
      uri:      sphereUri,
      name:     nodeName,
      scale:    vector.Vector3.all(iosScale),
      position: vector.Vector3(0.0, 0.0, 0.0),
    );
    print('🔵 [AR] ARNode built — name=${node.name} scale=${node.scale}');

    // ── 3. Create ARPlaneAnchor at identity (world origin) ───────────────────
    // This is the attach point ar_flutter_plugin requires.
    // If no plane has been detected yet this call may return false — in that
    // case ask the user to slowly scan the floor first.
    final anchor = ARPlaneAnchor(transformation: Matrix4.identity());
    print('🔵 [AR] Attempting to add ARPlaneAnchor...');

    final anchorAdded = await _anchorManager!.addAnchor(anchor);
    print('🔵 [AR] addAnchor result: $anchorAdded');

    if (anchorAdded != true) {
      print('❌ [AR] addAnchor FAILED — no plane detected yet. '
          'Ask user to scan the floor with the camera.');
      return null;
    }

    // ── 4. Attach the sphere node to the anchor ───────────────────────────────
    print('🔵 [AR] Adding node to plane anchor...');
    final nodeAdded = await _objectManager!.addNode(node, planeAnchor: anchor);
    print('🔵 [AR] addNode result: $nodeAdded');

    if (nodeAdded == true) {
      // Store by nodeName ("[#anchorId]") so onNodeTap lookup matches what iOS returns.
      _activeNodes[nodeName]   = node;
      _activeAnchors[nodeName] = anchor;
      print('✅ [AR] Sphere "$nodeName" successfully added to AR scene. '
          'Total active nodes: ${_activeNodes.length}');
      _emitAnchorUpdate();
      return nodeName;
    }

    print('❌ [AR] addNode FAILED for "$nodeName"');
    _anchorManager!.removeAnchor(anchor); // clean up orphan anchor
    return null;
  }

  /// Remove a sphere node from the AR scene
  Future<bool> removeAnchor(String anchorId) async {
    if (!_isInitialized) return false;
    final node = _activeNodes.remove(anchorId);
    _activeAnchors.remove(anchorId);
    if (node != null) {
      await _objectManager?.removeNode(node);
    }
    _emitAnchorUpdate();
    return true;
  }

  /// Get all currently active anchor IDs
  List<String> getActiveAnchorIds() {
    return _activeAnchors.keys.toList();
  }

  /// Get the current camera transformation matrix from the AR session
  Matrix4? getCameraTransformation() {
    // The session manager doesn't directly expose camera pose,
    // but we can get snapshots through the session
    return null; // Available through ARView's onPlaneOrPointTapped
  }

  /// Build and emit a debug data snapshot
  void _emitDebugData() {
    if (!_isInitialized || _debugDataController.isClosed) return;

    // Estimate FPS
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

    final debugData = ArDebugData(
      trackingState: _trackingState,
      trackingFailureReason: _trackingFailureReason,
      detectedPlaneCount: _detectedPlaneCount,
      featurePointCount: _featurePointCount,
      cameraPosition: _extractCameraPosition(),
      cameraRotation: _extractCameraRotation(),
      ambientIntensity: null, // Populated when light estimation is available
      colorTemperature: null,
      colorCorrection: null,
      geospatialLatitude: null, // Populated when Geospatial API resolves
      geospatialLongitude: null,
      geospatialAltitude: null,
      geospatialHeading: null,
      geospatialHorizontalAccuracy: null,
      geospatialVerticalAccuracy: null,
      geospatialHeadingAccuracy: null,
      activeAnchors: _activeAnchors.entries.map((e) {
        return {
          'id': e.key,
          'trackingState': 'tracking',
          'type': e.value.runtimeType.toString(),
        };
      }).toList(),
      detectedPlanes: [], // Populated by plane detection callback
      sessionUptimeSeconds: uptime,
      estimatedFps: _currentFps,
      timestamp: now,
    );

    _latestDebugData = debugData;
    _debugDataController.add(debugData);
  }

  /// Extract camera position from session (if available)
  Map<String, double> _extractCameraPosition() {
    final transform = getCameraTransformation();
    if (transform != null) {
      return {
        'x': transform.getColumn(3).x,
        'y': transform.getColumn(3).y,
        'z': transform.getColumn(3).z,
      };
    }
    return {'x': 0.0, 'y': 0.0, 'z': 0.0};
  }

  /// Extract camera rotation as quaternion
  Map<String, double> _extractCameraRotation() {
    final transform = getCameraTransformation();
    if (transform != null) {
      final rotation = vector.Quaternion.fromRotation(transform.getRotation());
      return {
        'qx': rotation.x,
        'qy': rotation.y,
        'qz': rotation.z,
        'qw': rotation.w,
      };
    }
    return {'qx': 0.0, 'qy': 0.0, 'qz': 0.0, 'qw': 1.0};
  }

  /// Update tracking state (called by session callbacks)
  void updateTrackingState(String state, {String? failureReason}) {
    _trackingState = state;
    _trackingFailureReason = failureReason;
  }

  /// Update detected plane count
  void updatePlaneCount(int count) {
    _detectedPlaneCount = count;
  }

  /// Update feature point count
  void updateFeaturePointCount(int count) {
    _featurePointCount = count;
  }

  /// Dispose of all resources
  Future<void> dispose() async {
    _debugTimer?.cancel();

    // Remove all nodes and anchors
    for (final entry in _activeNodes.entries) {
      await _objectManager?.removeNode(entry.value);
    }
    for (final entry in _activeAnchors.entries) {
      _anchorManager?.removeAnchor(entry.value);
    }
    _activeNodes.clear();
    _activeAnchors.clear();

    _sessionManager?.dispose();
    _isInitialized = false;
    _trackingState = 'notAvailable';
    await _anchorUpdateController.close();
    await _debugDataController.close();
    await _nodeTapController.close();
  }

  void _emitAnchorUpdate() {
    if (_anchorUpdateController.isClosed) return;
    _anchorUpdateController.add(
      _activeAnchors.entries.map((e) {
        return ArAnchorInfo(id: e.key, isActive: true);
      }).toList(),
    );
  }
}

/// Lightweight info about a placed anchor
class ArAnchorInfo {
  final String id;
  final bool isActive;

  const ArAnchorInfo({required this.id, required this.isActive});
}
