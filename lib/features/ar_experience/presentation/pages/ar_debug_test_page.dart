import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';

import 'package:active/features/ar_experience/data/services/ar_geospatial_controller.dart';
import 'package:active/features/ar_experience/data/services/ar_session_service.dart';
import 'package:active/features/ar_experience/presentation/widgets/ar_geospatial_view.dart';

/// Debug page for the new ARGeospatialView / ARGeospatialController bridge.
///
/// Shows the native ARKit scene via [ARGeospatialView], delegates all session
/// and anchor logic to [ArSessionService], and pops up a sheet when a beacon
/// is tapped.
class ArDebugTestPage extends StatefulWidget {
  const ArDebugTestPage({super.key});

  static void push(BuildContext context) => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const ArDebugTestPage()),
      );

  @override
  State<ArDebugTestPage> createState() => _ArDebugTestPageState();
}

class _ArDebugTestPageState extends State<ArDebugTestPage> {
  late final ArSessionService _arSessionService;
  StreamSubscription<String>? _nodeTapSub;

  @override
  void initState() {
    super.initState();
    _arSessionService = GetIt.instance<ArSessionService>();
    _nodeTapSub = _arSessionService.nodeTaps.listen(_onNodeTapped);
  }

  @override
  void dispose() {
    _nodeTapSub?.cancel();
    super.dispose();
  }

  Future<void> _onARGeospatialViewCreated(ARGeospatialController controller) async {
    debugPrint('✅ [AR DEBUG] ARGeospatialView ready — handing off to ArSessionService');
    await _arSessionService.onControllerReady(controller);
  }

  void _onNodeTapped(String nodeId) {
    debugPrint('👆 [AR DEBUG] nodeTap — "$nodeId"');
    _showPoiSheet(nodeId);
  }

  void _showPoiSheet(String nodeId) {
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _DebugPoiSheet(nodeId: nodeId),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('AR Debug Test')),
      body: ARGeospatialView(onViewCreated: _onARGeospatialViewCreated),
    );
  }
}

// ── POI detail sheet ──────────────────────────────────────────────────────────

class _DebugPoiSheet extends StatelessWidget {
  const _DebugPoiSheet({required this.nodeId});
  final String nodeId;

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
                'Debug POI: Beacon Tapped',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _InfoRow(label: 'Node ID', value: nodeId),
          const _InfoRow(label: 'Tap test', value: '✅ nodeTaps stream confirmed'),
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
