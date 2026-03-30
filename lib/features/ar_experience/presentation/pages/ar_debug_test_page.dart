import 'dart:io';
import 'package:ar_flutter_plugin/ar_flutter_plugin.dart';
import 'package:ar_flutter_plugin/datatypes/config_planedetection.dart';
import 'package:ar_flutter_plugin/datatypes/node_types.dart';
import 'package:ar_flutter_plugin/managers/ar_anchor_manager.dart';
import 'package:ar_flutter_plugin/managers/ar_location_manager.dart';
import 'package:ar_flutter_plugin/managers/ar_object_manager.dart';
import 'package:ar_flutter_plugin/managers/ar_session_manager.dart';
import 'package:ar_flutter_plugin/models/ar_node.dart';
import 'package:arcore_flutter_plugin/arcore_flutter_plugin.dart';
import 'package:flutter/material.dart';
import 'package:vector_math/vector_math_64.dart' as vector;
import 'package:active/features/ar_experience/data/services/ar_sphere_generator.dart';
import 'package:active/core/constants/ar_constants.dart';

/// Cross-platform AR interaction test.
///
/// Android → arcore_flutter_plugin  (ArCoreSphere, native primitive)
/// iOS     → ar_flutter_plugin      (ARView + procedural GLB sphere)
///
/// Red sphere at (0, 0, -3).  Tap → green flash + POI sheet.
class ArDebugTestPage extends StatefulWidget {
  const ArDebugTestPage({super.key});

  static void push(BuildContext context) => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const ArDebugTestPage()),
      );

  @override
  State<ArDebugTestPage> createState() => _ArDebugTestPageState();
}

class _ArDebugTestPageState extends State<ArDebugTestPage> {
  // ── Android (arcore_flutter_plugin) ───────────────────────────────────────
  ArCoreController? _arcoreController;
  ArCoreSphere? _sphere; // keep ref so we can swap color via ValueNotifier

  // ── iOS (ar_flutter_plugin) ───────────────────────────────────────────────
  ARObjectManager? _arObjectManager;

  // iOS tap handler (IosARView.swift) walks up the scene graph looking for a
  // node whose name starts with "[#" — the prefix Flutter's UniqueKey uses.
  // Custom names without this prefix are silently ignored on iOS.
  static const _nodeName = '[#debug_sphere_01]';

  @override
  void dispose() {
    _arcoreController?.dispose();
    super.dispose();
  }

  // =========================================================================
  // Android path
  // =========================================================================

  void _onArCoreViewCreated(ArCoreController controller) {
    _arcoreController = controller;
    controller.onNodeTap = _onArCoreNodeTap; // Function(String)
    _placeAndroidSphere(Colors.red);
    print('✅ [AR DEBUG] ArCoreView ready — sphere at (0, 0, -3)');
  }

  void _placeAndroidSphere(Color color) {
    _sphere = ArCoreSphere(
      materials: [ArCoreMaterial(color: color, reflectance: 1.0)],
      radius: 0.5,
    );
    final node = ArCoreNode(
      name: _nodeName,
      shape: _sphere,
      position: vector.Vector3(0.0, 0.0, -3.0),
    );
    _arcoreController?.addArCoreNode(node);
    print('🔵 [AR DEBUG] addArCoreNode — name=$_nodeName color=$color');
  }

  void _onArCoreNodeTap(String tappedName) {
    print('👆 [AR DEBUG] onNodeTap — "$tappedName"');
    if (tappedName != _nodeName) return;
    print('✅ [AR DEBUG] Hit confirmed: $_nodeName');
    _flashAndroid();
    _showPoiSheet();
  }

  void _flashAndroid() {
    // Swap color via ValueNotifier → triggers native updateMaterials.
    _sphere?.materials.value = [
      ArCoreMaterial(color: Colors.green, reflectance: 1.0)
    ];
    print('🎨 [AR DEBUG] → green');
    Future.delayed(const Duration(seconds: 1), () {
      if (mounted) {
        _sphere?.materials.value = [
          ArCoreMaterial(color: Colors.red, reflectance: 1.0)
        ];
        print('🎨 [AR DEBUG] → red');
      }
    });
  }

  // =========================================================================
  // iOS path
  // =========================================================================

  void _onARViewCreated(
    ARSessionManager sessionManager,
    ARObjectManager objectManager,
    ARAnchorManager anchorManager,
    ARLocationManager locationManager,
  ) {
    _arObjectManager = objectManager;

    sessionManager.onInitialize(
      showFeaturePoints: false,
      showPlanes: false,
      showWorldOrigin: false,
      handleTaps: true,
      handlePans: false,
      handleRotation: false,
    );
    objectManager.onInitialize();

    objectManager.onNodeTap = (List<String> names) {
      print('👆 [AR DEBUG iOS] onNodeTap — $names');
      if (names.contains(_nodeName)) {
        print('✅ [AR DEBUG iOS] Hit confirmed: $_nodeName');
        _showPoiSheet();
      }
    };

    _placeIosSphere();
    print('✅ [AR DEBUG iOS] ARView ready');
  }

  Future<void> _placeIosSphere() async {
    final uri = await ArSphereGenerator.generateAndSave(
      radius: kPoiSphereRadius,
    );
    // iOS's makeNodeFromFileSystemGltf applies an internal 0.01 scale to
    // compensate for mm-based models; our GLB uses metres (radius=0.10 m),
    // so we counter-compensate: 0.20 m target ÷ (0.10 m × 0.01) = 200.
    const iosScale = 200.0;
    final node = ARNode(
      type: NodeType.fileSystemAppFolderGLTF2,
      uri: uri,
      name: _nodeName,
      scale: vector.Vector3.all(iosScale),
      position: vector.Vector3(0.0, 0.0, -3.0),
    );
    final result = await _arObjectManager?.addNode(node);
    print('🔵 [AR DEBUG iOS] addNode result: $result — name=$_nodeName');
  }

  // =========================================================================
  // Shared
  // =========================================================================

  void _showPoiSheet() {
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => const _DebugPoiSheet(),
    );
  }

  // =========================================================================
  // Build
  // =========================================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('AR Debug Test')),
      body: Platform.isAndroid ? _buildAndroid() : _buildIos(),
    );
  }

  Widget _buildAndroid() => ArCoreView(
        onArCoreViewCreated: _onArCoreViewCreated,
        enableTapRecognizer: true,
        enablePlaneRenderer: false,
      );

  Widget _buildIos() => ARView(
        onARViewCreated: _onARViewCreated,
        planeDetectionConfig: PlaneDetectionConfig.none,
      );
}

// ── POI detail sheet ──────────────────────────────────────────────────────────

class _DebugPoiSheet extends StatelessWidget {
  const _DebugPoiSheet();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 36),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Container(
                width: 14,
                height: 14,
                decoration: const BoxDecoration(
                  color: Colors.red,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 10),
              const Text(
                'Debug POI: Test Marker',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const _InfoRow(label: 'Distance', value: '3 m'),
          const _InfoRow(label: 'Node',     value: 'debug_sphere_01'),
          const _InfoRow(label: 'Position', value: '(0, 0, −3)'),
          const _InfoRow(label: 'Tap test', value: '✅ onNodeTap confirmed'),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          children: [
            SizedBox(
              width: 80,
              child: Text(
                label,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  color: Colors.grey,
                  fontSize: 13,
                ),
              ),
            ),
            Text(value, style: const TextStyle(fontSize: 13)),
          ],
        ),
      );
}
