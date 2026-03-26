import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ar_flutter_plugin/ar_flutter_plugin.dart';
import 'package:ar_flutter_plugin/datatypes/config_planedetection.dart';
import 'package:ar_flutter_plugin/managers/ar_anchor_manager.dart';
import 'package:ar_flutter_plugin/managers/ar_location_manager.dart';
import 'package:ar_flutter_plugin/managers/ar_object_manager.dart';
import 'package:ar_flutter_plugin/managers/ar_session_manager.dart';
import 'package:geolocator/geolocator.dart';
import 'package:active/core/di/service_locator.dart';
import 'package:active/core/theme/app_colors.dart';
import 'package:active/core/theme/text_styles.dart';
import 'package:active/features/ar_experience/data/services/ar_session_service.dart';
import 'package:active/features/ar_experience/domain/entities/ar_anchor_entity.dart';
import 'package:active/features/ar_experience/presentation/controllers/ar_experience_provider.dart';
import 'package:active/features/ar_experience/presentation/controllers/geospatial_provider.dart';
import 'package:active/features/ar_experience/presentation/pages/ar_debug_test_page.dart';
import 'package:active/features/ar_experience/presentation/pages/ar_settings_page.dart';
import 'package:active/features/ar_experience/presentation/widgets/ar_power_saver_wrapper.dart';
import 'package:active/features/ar_experience/data/services/indoor_outdoor_detector.dart';
import 'package:active/features/ar_experience/presentation/widgets/ar_status_overlay.dart';


/// AR Experience Page - Shows ARView with blue sphere POI anchors
class ArExperiencePage extends ConsumerStatefulWidget {
  const ArExperiencePage({super.key});

  @override
  ConsumerState<ArExperiencePage> createState() => _ArExperiencePageState();
}

class _ArExperiencePageState extends ConsumerState<ArExperiencePage> {
  bool _isArActive = false;
  late final ArSessionService _arSessionService;
  StreamSubscription<String>? _nodeTapSub;

  /// Tracks which anchor IDs have already had a sphere rendered.
  final _renderedAnchorIds = <String>{};

  @override
  void initState() {
    super.initState();
    _arSessionService = getIt<ArSessionService>();
    // Subscribe to sphere taps — fires when onNodeTap returns a known anchor ID.
    _nodeTapSub = _arSessionService.nodeTaps.listen(_onSphereTapped);
  }

  @override
  void dispose() {
    _nodeTapSub?.cancel();
    _arSessionService.dispose();
    super.dispose();
  }

  /// Called by the nodeTaps stream when the user taps a placed sphere.
  void _onSphereTapped(String anchorId) {
    final anchor = ref
        .read(geospatialProvider)
        .placedAnchors
        .cast<ArAnchorEntity?>()
        .firstWhere((a) => a?.id == anchorId, orElse: () => null);
    if (anchor == null || !mounted) return;
    _showPoiDetail(anchor);
  }

  void _showPoiDetail(ArAnchorEntity anchor) {
    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _PoiDetailCard(anchor: anchor),
    );
  }

  /// Called by ARView once the AR engine is ready.
  void _onARViewCreated(
    ARSessionManager sessionManager,
    ARObjectManager objectManager,
    ARAnchorManager anchorManager,
    ARLocationManager locationManager,
  ) {
    _arSessionService.onArViewCreated(
      sessionManager,
      objectManager,
      anchorManager,
      locationManager,
    );
    // Kick off geospatial support check
    ref.read(geospatialProvider.notifier).onSessionReady();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(arExperienceNotifierProvider);
    final arNotifier = ref.read(arExperienceNotifierProvider.notifier);

    // When a new anchor is placed, render its blue sphere in the AR scene.
    ref.listen<GeospatialState>(geospatialProvider, (prev, next) {
      if (next.status == GeospatialStatus.anchorPlaced &&
          next.placedAnchor != null) {
        final anchor = next.placedAnchor!;
        if (!_renderedAnchorIds.contains(anchor.id)) {
          _renderedAnchorIds.add(anchor.id);
          _arSessionService.placeGeoAnchor(
            latitude:  anchor.latitude,
            longitude: anchor.longitude,
            altitude:  anchor.altitude,
            name:      anchor.id,
          );
        }
      }
    });

    return Scaffold(
      appBar: AppBar(
        title: const Text('AR Experience'),
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.bug_report_outlined),
            tooltip: 'AR Debug Test',
            onPressed: () => ArDebugTestPage.push(context),
          ),
        ],
      ),
      body: Stack(
        children: [
          // AR content — managed by power saver.
          ArPowerSaverWrapper(
            enabled: _isArActive,
            onPowerSaveStart: () =>
                _arSessionService.updateTrackingState('paused'),
            onPowerSaveEnd: () =>
                _arSessionService.updateTrackingState('normal'),
            child: Stack(
              fit: StackFit.expand,
              children: [
                // AR viewport — real ARView with plane detection
                if (_isArActive)
                  ARView(
                    onARViewCreated: _onARViewCreated,
                    planeDetectionConfig:
                        PlaneDetectionConfig.horizontalAndVertical,
                  )
                else
                  Container(
                    color: Colors.black87,
                    child: Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.view_in_ar,
                            size: 80,
                            color: AppColors.secondary,
                          ),
                          const SizedBox(height: 24),
                          Text(
                            'AR View',
                            style: TextStyles.headline4.copyWith(
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Tap "Start AR" to activate',
                            style: TextStyles.body2.copyWith(
                              color: Colors.white70,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  ),

              ],
            ),
          ),

          // Geospatial status overlay — top of screen
          const ArStatusOverlay(),

          // Settings button — always visible
          Positioned(
            top: 16,
            right: 16,
            child: FloatingActionButton(
              mini: true,
              backgroundColor: Colors.white,
              onPressed: () => ArSettingsPage.push(context),
              child: const Icon(Icons.tune, color: Colors.black),
            ),
          ),

          // VPS check — vertically centred on the right edge
          Positioned(
            right: 16,
            top: 0,
            bottom: 0,
            child: Center(
              child: FloatingActionButton(
                heroTag: 'vps_check',
                onPressed: _isArActive ? _checkVps : null,
                tooltip: 'Check VPS',
                backgroundColor: _isArActive ? null : Colors.grey,
                child: const Icon(Icons.satellite_alt),
              ),
            ),
          ),

          // Bottom control panel
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [
                    Colors.black87,
                    Colors.black54,
                    Colors.transparent,
                  ],
                ),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // AR Status indicator
                      Row(
                        children: [
                          Container(
                            width: 12,
                            height: 12,
                            decoration: BoxDecoration(
                              color: _isArActive
                                  ? AppColors.success
                                  : AppColors.error,
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            _isArActive ? 'AR Active' : 'AR Inactive',
                            style: TextStyles.body2
                                .copyWith(color: Colors.white),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // Start / Stop AR button
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: () async {
                                if (_isArActive) {
                                  setState(() => _isArActive = false);
                                  _renderedAnchorIds.clear();
                                  arNotifier.reset();
                                } else {
                                  await arNotifier.initializeArSession();
                                  setState(() => _isArActive = true);
                                }
                              },
                              icon: Icon(
                                _isArActive
                                    ? Icons.videocam
                                    : Icons.videocam_off,
                              ),
                              label: Text(
                                _isArActive ? 'Stop AR' : 'Start AR',
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // Info card
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.info_outline,
                              color: Colors.white70,
                              size: 20,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'Point your camera at POIs to see them in AR',
                                style: TextStyles.caption
                                    .copyWith(color: Colors.white70),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _checkVps() async {
    // 1. Show "Checking VPS…" in the overlay immediately
    ref.read(geospatialProvider.notifier).checkVpsAvailability(
          latitude: 0,
          longitude: 0,
          checkingOnly: true,
        );

    try {
      // 2. Request location permission explicitly
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (!mounted) return;
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        ref.read(geospatialProvider.notifier).setError(
              'Location permission is required for VPS check.',
            );
        return;
      }

      // 3. Get position once — reuse it for both detection and VPS call
      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.best,
      ).timeout(const Duration(seconds: 8));

      if (!mounted) return;

      // 4. Indoor/outdoor check using the accuracy we already have
      final detection = IndoorOutdoorDetector.fromAccuracy(position.accuracy);

      if (detection.isIndoor) {
        final proceed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('You appear to be indoors'),
            content: Text(
              'GPS accuracy: ${position.accuracy.toStringAsFixed(0)} m\n\n'
              'VPS works best outdoors with Street View coverage. '
              'Results may be inaccurate indoors.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Check anyway'),
              ),
            ],
          ),
        );
        if (proceed != true || !mounted) return;
      }

      // 5. Fire the actual VPS check
      ref.read(geospatialProvider.notifier).checkVpsAvailability(
            latitude: position.latitude,
            longitude: position.longitude,
          );
    } catch (e) {
      if (!mounted) return;
      ref
          .read(geospatialProvider.notifier)
          .setError('Location error: $e');
    }
  }

}

// ── POI detail card (shown when a sphere is tapped) ───────────────────────────

class _PoiDetailCard extends StatelessWidget {
  const _PoiDetailCard({required this.anchor});
  final ArAnchorEntity anchor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Handle bar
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
              const Icon(Icons.place, color: Colors.blue, size: 28),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  anchor.poiName,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _InfoRow(label: 'Latitude',  value: anchor.latitude.toStringAsFixed(7)),
          _InfoRow(label: 'Longitude', value: anchor.longitude.toStringAsFixed(7)),
          _InfoRow(label: 'Altitude',  value: '${anchor.altitude.toStringAsFixed(1)} m'),
          if (anchor.description != null && anchor.description!.isNotEmpty)
            _InfoRow(label: 'Note', value: anchor.description!),
          const SizedBox(height: 8),
          Text(
            'Added ${_formatDate(anchor.createdAt)}',
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: Colors.grey),
          ),
        ],
      ),
    );
  }

  String _formatDate(DateTime dt) {
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inMinutes < 1) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${dt.day}/${dt.month}/${dt.year}';
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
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
            Expanded(
              child: Text(value, style: const TextStyle(fontSize: 13)),
            ),
          ],
        ),
      );
}

