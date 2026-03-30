import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ar_flutter_plugin/ar_flutter_plugin.dart';
import 'package:ar_flutter_plugin/datatypes/config_planedetection.dart';
import 'package:ar_flutter_plugin/managers/ar_anchor_manager.dart';
import 'package:ar_flutter_plugin/managers/ar_location_manager.dart';
import 'package:ar_flutter_plugin/managers/ar_object_manager.dart';
import 'package:ar_flutter_plugin/managers/ar_session_manager.dart';
import 'package:active/core/di/service_locator.dart';
import 'package:active/core/theme/app_colors.dart';
import 'package:active/core/theme/text_styles.dart';
import 'package:active/features/ar_experience/data/services/ar_session_service.dart';
import 'package:active/features/ar_experience/data/services/poi_service.dart';
import 'package:active/features/ar_experience/domain/entities/ar_anchor_entity.dart';
import 'package:active/features/ar_experience/presentation/controllers/ar_experience_provider.dart';
import 'package:active/features/ar_experience/presentation/controllers/geospatial_provider.dart';
import 'package:active/features/ar_experience/presentation/pages/ar_debug_test_page.dart';
import 'package:active/features/ar_experience/presentation/pages/ar_settings_page.dart';
import 'package:active/features/ar_experience/presentation/widgets/ar_debug_overlay.dart';
import 'package:active/features/ar_experience/presentation/widgets/ar_poi_compass_overlay.dart';
import 'package:active/features/ar_experience/presentation/widgets/ar_power_saver_wrapper.dart';
import 'package:active/features/ar_experience/presentation/widgets/ar_status_overlay.dart';

/// AR Experience Page — Geospatial mode with confidence-gated POI placement.
///
/// Flow:
///   1. User taps "Start AR" → ARView initialises, native session configured
///      with worldAlignment = .gravityAndHeading (iOS) / GeospatialMode.ENABLED
///      (Android).
///   2. Accuracy polling begins.  The confidence gate blocks rendering until
///      horizontalAccuracy ≤ 15 m.
///   3. On gate opening (Medium or High confidence), POI spheres are placed
///      using GPS offset + +3.5 m terrain height offset.
///   4. Node name = exact POI ID → tap resolves directly from PoiService.
class ArExperiencePage extends ConsumerStatefulWidget {
  const ArExperiencePage({super.key});

  @override
  ConsumerState<ArExperiencePage> createState() => _ArExperiencePageState();
}

class _ArExperiencePageState extends ConsumerState<ArExperiencePage> {
  bool _isArActive    = false;
  bool _isArViewReady = false;

  late final ArSessionService _arSessionService;

  StreamSubscription<String>?               _nodeTapSub;
  StreamSubscription<GeospatialConfidence>? _confidenceSub;

  /// POI IDs for which a node has already been placed this session.
  final _renderedPoiIds = <String>{};

  /// Active POI list for this session.
  /// Populated by [_resolveActivePois] — either static mock POIs (when nearby)
  /// or dynamically-generated nearby POIs (when static ones are > 300 m away).
  List<PoiData> _activePois = const [];

  // ── Scan-hint toast ───────────────────────────────────────────────────────

  /// Fires every 10 s while GPS accuracy is too low to render nodes.
  Timer?  _scanHintTimer;
  /// Controls the animated visibility of the scan-hint banner.
  bool    _showScanHint  = false;
  /// Timer that hides the banner 4 s after it appears.
  Timer?  _scanHintHideTimer;

  @override
  void initState() {
    super.initState();
    _arSessionService = getIt<ArSessionService>();
    _nodeTapSub = _arSessionService.nodeTaps.listen(_onSphereTapped);
  }

  @override
  void dispose() {
    _nodeTapSub?.cancel();
    _confidenceSub?.cancel();
    _scanHintTimer?.cancel();
    _scanHintHideTimer?.cancel();
    _arSessionService.dispose();
    super.dispose();
  }

  // ── Sphere tap handler ────────────────────────────────────────────────────

  /// Resolves the POI directly from the node name (which is the exact POI ID).
  ///
  /// No string sanitisation needed — node.name is set to poi.id verbatim in
  /// [ArSessionService.placeGeospatialNode].
  void _onSphereTapped(String nodeId) {
    if (!mounted) return;

    final pois     = fetchMockPOIs();
    final poiMap   = {for (final p in pois) p.id: p};
    final tappedPoi = poiMap[nodeId];
    if (tappedPoi == null) {
      debugPrint('[AR] Tap: no POI found for nodeId="$nodeId"');
      return;
    }

    ref.read(geospatialProvider.notifier).markNodeTapped(tappedPoi.id);

    // Resolve the ArAnchorEntity from placed anchors or construct on the fly.
    final placed = ref.read(geospatialProvider).placedAnchors;
    final anchor = placed.firstWhere(
      (a) => a.poiId == tappedPoi.id || a.id == tappedPoi.id,
      orElse: () => ArAnchorEntity(
        id:          tappedPoi.id,
        poiId:       tappedPoi.id,
        poiName:     tappedPoi.name,
        latitude:    tappedPoi.latitude,
        longitude:   tappedPoi.longitude,
        altitude:    tappedPoi.altitude,
        description: tappedPoi.description,
        metadata:    {'altitudeAboveTerrain': tappedPoi.altitudeAboveTerrain},
        createdAt:   DateTime.now(),
      ),
    );

    _showPoiDetail(anchor, tappedPoi);
  }

  void _showPoiDetail(ArAnchorEntity anchor, PoiData? poiData) {
    showModalBottomSheet<void>(
      context:             context,
      backgroundColor:     Colors.transparent,
      isScrollControlled:  true,
      builder:             (_) => _PoiDetailSheet(anchor: anchor, poiData: poiData),
    );
  }

  // ── AR view lifecycle ─────────────────────────────────────────────────────

  void _onARViewCreated(
    ARSessionManager  sessionManager,
    ARObjectManager   objectManager,
    ARAnchorManager   anchorManager,
    ARLocationManager locationManager,
  ) {
    _arSessionService.onArViewCreated(
      sessionManager,
      objectManager,
      anchorManager,
      locationManager,
    );

    setState(() => _isArViewReady = true);
    ref.read(geospatialProvider.notifier).onSessionInitialising();

    // Subscribe to confidence changes — place nodes when gate opens.
    _confidenceSub?.cancel();
    _confidenceSub = _arSessionService.confidenceStream.listen(
      _onConfidenceChanged,
    );

    // Enable Giant Mode immediately so the first nodes are huge (scale=10)
    // and visible even if GPS placement has minor offsets.
    _arSessionService.enableGiantMode();

    // After 1 s the session is stable — place a snap test node exactly 3 m
    // ahead in camera space so we can verify the rendering pipeline works
    // independently of GPS accuracy.
    Future.delayed(const Duration(seconds: 1), () {
      if (!mounted || !_isArActive) return;
      _arSessionService.placeSnapTestNode();
    });
  }

  /// Called whenever the confidence level changes.
  ///
  /// • Below gate threshold → update UI, start scan-hint toast loop.
  /// • Gate opens (Medium/High) → place nodes, stop hint timer.
  void _onConfidenceChanged(GeospatialConfidence confidence) {
    if (!mounted || !_isArActive) return;

    final hAcc = _arSessionService.latestDebugData
        ?.geospatialHorizontalAccuracy;

    if (confidence.canRenderNodes) {
      ref.read(geospatialProvider.notifier).setConfidenceReady(
        confidence:         confidence,
        horizontalAccuracy: hAcc ?? 0.0,
      );
      _stopScanHintTimer();
      _placeGeospatialNodes();
    } else {
      ref.read(geospatialProvider.notifier).setWaitingForAccuracy(
        hAcc ?? double.infinity,
      );
      _startScanHintTimer();
    }
  }

  // ── Scan-hint toast logic ─────────────────────────────────────────────────

  /// Starts a repeating 10-second timer that shows the scan-hint banner
  /// while GPS accuracy is still too low.  Shows the hint immediately on
  /// the first call so users don't wait 10 s before seeing feedback.
  void _startScanHintTimer() {
    if (_scanHintTimer?.isActive == true) return; // already running
    _showScanHintBanner();
    _scanHintTimer = Timer.periodic(
      const Duration(seconds: 10),
      (_) => _showScanHintBanner(),
    );
  }

  void _stopScanHintTimer() {
    _scanHintTimer?.cancel();
    _scanHintTimer = null;
    _scanHintHideTimer?.cancel();
    _scanHintHideTimer = null;
    if (mounted) setState(() => _showScanHint = false);
  }

  /// Makes the banner visible for 4 seconds then hides it.
  void _showScanHintBanner() {
    if (!mounted || !_isArActive) return;
    setState(() => _showScanHint = true);
    _scanHintHideTimer?.cancel();
    _scanHintHideTimer = Timer(
      const Duration(seconds: 4),
      () { if (mounted) setState(() => _showScanHint = false); },
    );
  }

  /// Selects the POI list for this session.
  ///
  /// If all static POIs are further than [kDynamicPoisFallbackThresholdMeters]
  /// from the device, generates nearby test POIs instead.  This makes the app
  /// work correctly regardless of which city the user is in.
  List<PoiData> _resolveActivePois() {
    final devLat = _arSessionService.deviceLat;
    final devLng = _arSessionService.deviceLng;

    final mockPois = fetchMockPOIs();

    if (devLat == null || devLng == null) return mockPois;

    // Check if any static POI is within the fallback threshold.
    for (final poi in mockPois) {
      final d = haversineDistance(devLat, devLng, poi.latitude, poi.longitude);
      if (d <= kDynamicPoisFallbackThresholdMeters) return mockPois;
    }

    // All static POIs are too far (different city) — use dynamic nearby POIs.
    debugPrint('[AR] Static POIs are > '
        '${kDynamicPoisFallbackThresholdMeters.toStringAsFixed(0)} m away. '
        'Generating dynamic test POIs near current location.');
    return generateDynamicPois(
      centerLat:      devLat,
      centerLng:      devLng,
      centerAltitude: _arSessionService.deviceAltitude ?? 0.0,
    );
  }

  /// Places geospatial sphere nodes for all POIs not yet rendered.
  ///
  /// Only executes if the confidence gate is currently open.
  /// Skips POIs whose IDs are already in [_renderedPoiIds].
  Future<void> _placeGeospatialNodes() async {
    if (!_isArViewReady || !_arSessionService.canRenderNodes) return;

    // Resolve which POI list to use (static or dynamic fallback).
    final pois = _resolveActivePois();
    if (mounted) setState(() => _activePois = pois);

    // Populate the placed-anchor list in Riverpod for tap resolution.
    final anchors = pois.map((poi) => ArAnchorEntity(
      id:          poi.id,
      poiId:       poi.id,
      poiName:     poi.name,
      latitude:    poi.latitude,
      longitude:   poi.longitude,
      altitude:    poi.altitude,
      description: poi.description,
      metadata:    {'altitudeAboveTerrain': poi.altitudeAboveTerrain},
      createdAt:   DateTime.now(),
    )).toList();
    ref.read(geospatialProvider.notifier).setAnchors(anchors);

    for (final poi in pois) {
      if (!mounted || !_isArActive) return;
      if (_renderedPoiIds.contains(poi.id)) continue;

      final placed = await _arSessionService.placeGeospatialNode(
        poiId:                poi.id,
        poiLat:               poi.latitude,
        poiLng:               poi.longitude,
        poiAltitude:          poi.altitude,
        altitudeAboveTerrain: poi.altitudeAboveTerrain,
      );

      if (placed != null) {
        _renderedPoiIds.add(poi.id);
        if (mounted) setState(() {});
      }
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    ref.watch(arExperienceNotifierProvider);
    final arNotifier = ref.read(arExperienceNotifierProvider.notifier);
    final geoState   = ref.watch(geospatialProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('AR Experience'),
        elevation: 0,
        actions: [
          IconButton(
            icon:    const Icon(Icons.bug_report_outlined),
            tooltip: 'AR Debug',
            onPressed: () => ArDebugTestPage.push(context),
          ),
        ],
      ),
      body: Stack(
        children: [
<<<<<<< HEAD
          // AR viewport - Camera feed or placeholder
          if (_isArActive && _cameraInitialized && _cameraController != null)
            SizedBox.expand(
              child: CameraPreview(_cameraController!),
            )
          else
            Container(
              color: Colors.black87,
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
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
                      _cameraInitialized
                          ? 'Tap "Start AR" to activate camera'
                          : 'Initializing camera...',
                      style: TextStyles.body2.copyWith(
                        color: Colors.white70,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),

          // Overlay controls
          Positioned(
            top: 16,
            right: 16,
            child: FloatingActionButton(
              mini: true,
              backgroundColor: Colors.white,
              onPressed: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Settings panel'),
                    duration: Duration(milliseconds: 500),
                  ),
                );
              },
              child: const Icon(Icons.settings, color: Colors.black),
            ),
          ),

          // Bottom control panel
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Container(
              decoration: const BoxDecoration(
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
                      // AR Status
                      Row(
=======
          // ── AR content ──────────────────────────────────────────────────
          ArPowerSaverWrapper(
            enabled:         _isArActive,
            onPowerSaveStart: () =>
                _arSessionService.updateTrackingState('paused'),
            onPowerSaveEnd:   () =>
                _arSessionService.updateTrackingState('normal'),
            child: Stack(
              fit: StackFit.expand,
              children: [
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
>>>>>>> ar-development
                        children: [
                          Icon(
                            Icons.view_in_ar,
                            size:  80,
                            color: AppColors.secondary,
                          ),
                          const SizedBox(height: 24),
                          Text(
                            'AR Experience',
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
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),

          // ── Status overlay (top) ─────────────────────────────────────────
          const ArStatusOverlay(),

          // ── Settings button ──────────────────────────────────────────────
          Positioned(
            top:   16,
            right: 16,
            child: FloatingActionButton(
              mini:            true,
              backgroundColor: Colors.white,
              onPressed:       () => ArSettingsPage.push(context),
              child:           const Icon(Icons.tune, color: Colors.black),
            ),
          ),

          // ── Debug overlay (top-right, release-mode visible) ───────────────
          if (_isArActive)
            ArDebugOverlay(arSessionService: _arSessionService),

          // ── Scan-hint banner ──────────────────────────────────────────────
          _buildScanHintBanner(),

          // ── Confidence gate overlay — shows when waiting for GPS ─────────
          if (_isArActive &&
              geoState.status == GeospatialStatus.waitingForAccuracy)
            Positioned.fill(
              child: IgnorePointer(
                child: Container(
                  alignment: Alignment.center,
                  padding:   const EdgeInsets.all(32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.gps_not_fixed,
                        size:  48,
                        color: Colors.amber,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Acquiring GPS accuracy…',
                        style: TextStyles.headline4.copyWith(
                          color: Colors.white,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      if (geoState.horizontalAccuracy != null)
                        Text(
                          '±${geoState.horizontalAccuracy!.toStringAsFixed(0)} m  '
                          '(need ≤ 15 m)',
                          style: TextStyles.body2.copyWith(
                            color: Colors.amber.shade300,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),

          // ── Look-At compass (above bottom panel) ─────────────────────────
          if (_isArActive && _activePois.isNotEmpty)
            Positioned(
              bottom: 220,
              left:   0,
              right:  0,
              child: ArPoiCompassOverlay(
                pois:              _activePois,
                arSessionService:  _arSessionService,
              ),
            ),

          // ── Bottom gradient ──────────────────────────────────────────────
          Positioned(
            bottom: 0,
            left:   0,
            right:  0,
            child: Container(
              height: 220,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin:  Alignment.bottomCenter,
                  end:    Alignment.topCenter,
                  colors: [Colors.black87, Colors.black54, Colors.transparent],
                ),
              ),
            ),
          ),

          // ── Bottom control panel ─────────────────────────────────────────
          Positioned(
            bottom: 0,
            left:   0,
            right:  0,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Status row
                    Row(
                      children: [
                        Container(
                          width:  12,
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
                          style: TextStyles.body2.copyWith(
                            color: Colors.white,
                          ),
                        ),
                        const Spacer(),
                        if (_renderedPoiIds.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.blue.withValues(alpha: 0.8),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '${_renderedPoiIds.length} POI${_renderedPoiIds.length != 1 ? 's' : ''} placed',
                              style: const TextStyle(
                                color:      Colors.white,
                                fontSize:   11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Start / Stop button
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () async {
                              if (_isArActive) {
                                _confidenceSub?.cancel();
                                _confidenceSub = null;
                                _stopScanHintTimer();
                                setState(() {
                                  _isArActive    = false;
                                  _isArViewReady = false;
                                });
                                _renderedPoiIds.clear();
                                _activePois = const [];
                                ref.read(geospatialProvider.notifier).reset();
                                arNotifier.reset();
                              } else {
                                await arNotifier.initializeArSession();
                                setState(() => _isArActive = true);
                              }
                            },
                            icon:  Icon(_isArActive ? Icons.videocam : Icons.videocam_off),
                            label: Text(_isArActive ? 'Stop AR' : 'Start AR'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Info hint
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
                            size:  20,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              _buildHintText(geoState),
                              style: TextStyles.caption.copyWith(
                                color: Colors.white70,
                              ),
                            ),
                          ),
                        ],
                      ),
<<<<<<< HEAD
                      const SizedBox(height: 12),

                      // Info card
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: Colors.white.withOpacity(0.3),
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
                                style: TextStyles.caption.copyWith(
                                  color: Colors.white70,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
=======
                    ),
                  ],
>>>>>>> ar-development
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Scan-hint banner ──────────────────────────────────────────────────────

  /// Animated banner that slides in from the bottom of the status area
  /// and tells the user how to improve GPS accuracy.
  Widget _buildScanHintBanner() {
    return AnimatedPositioned(
      duration: const Duration(milliseconds: 350),
      curve:    Curves.easeOutCubic,
      // Slide in just below the status overlay (~100 dp from top)
      top:  _showScanHint
          ? MediaQuery.of(context).padding.top + 96
          : MediaQuery.of(context).padding.top + 76,
      left:  24,
      right: 24,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 300),
        opacity:  _showScanHint ? 1.0 : 0.0,
        child: IgnorePointer(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xCC1A1A2E),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: Colors.amber.withOpacity(0.6),
              ),
              boxShadow: [
                BoxShadow(
                  color:      Colors.black.withOpacity(0.4),
                  blurRadius: 8,
                  offset:     const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.screen_rotation_outlined,
                  color: Colors.amber,
                  size:  20,
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'Move your phone around to scan nearby buildings…',
                    style: TextStyle(
                      color:      Colors.white,
                      fontSize:   13,
                      fontWeight: FontWeight.w500,
                      height:     1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _buildHintText(GeospatialState state) {
    if (!_isArActive) {
      return 'Start AR to activate geospatial mode. '
          'Walk outdoors for best accuracy.';
    }
    switch (state.status) {
      case GeospatialStatus.initialising:
        return 'Initialising AR session and geospatial API…';
      case GeospatialStatus.waitingForAccuracy:
        final acc = state.horizontalAccuracy;
        return 'GPS accuracy too low '
            '(±${acc?.toStringAsFixed(0) ?? '?'} m). '
            'Move to an open area — POIs appear below ±15 m.';
      case GeospatialStatus.ready:
        if (_renderedPoiIds.isEmpty) {
          return 'Good GPS lock. Placing POI anchors…';
        }
        return '${_renderedPoiIds.length} POI${_renderedPoiIds.length != 1 ? 's' : ''} placed. '
            'Tap a blue sphere for details.';
      case GeospatialStatus.nodeTapped:
        return 'POI selected: ${state.tappedNodeId ?? ''}';
    }
  }
}

// ── POI detail bottom sheet ───────────────────────────────────────────────────

class _PoiDetailSheet extends StatelessWidget {
  const _PoiDetailSheet({required this.anchor, this.poiData});
  final ArAnchorEntity anchor;
  final PoiData?       poiData;

  @override
  Widget build(BuildContext context) {
    final description = poiData?.description ?? anchor.description;
    return Container(
      decoration: const BoxDecoration(
        color:        Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        20,
        MediaQuery.of(context).viewInsets.bottom + 28,
      ),
      child: Column(
        mainAxisSize:     MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Handle bar
          Center(
            child: Container(
              width:  40,
              height: 4,
              decoration: BoxDecoration(
                color:        Colors.grey.shade300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Title row
          Row(
            children: [
              Container(
                width:  38,
                height: 38,
                decoration: BoxDecoration(
                  color: Colors.blue.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.place, color: Colors.blue, size: 22),
              ),
              const SizedBox(width: 12),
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
          const SizedBox(height: 16),

          if (description != null && description.isNotEmpty) ...[
            Text(
              description,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color:  Colors.grey.shade700,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 14),
            const Divider(),
            const SizedBox(height: 10),
          ],

          _InfoRow(label: 'Latitude',  value: anchor.latitude.toStringAsFixed(7)),
          _InfoRow(label: 'Longitude', value: anchor.longitude.toStringAsFixed(7)),
          _InfoRow(
            label: 'Altitude',
            value: '${anchor.altitude.toStringAsFixed(1)} m WGS84',
          ),
          _InfoRow(
            label: 'Eye-level',
            value: '${poiData?.altitudeAboveTerrain ?? 1.5} m above terrain',
          ),
          const SizedBox(height: 8),
          Text(
            'Anchor placed ${_formatDate(anchor.createdAt)}',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Colors.grey,
            ),
          ),
        ],
      ),
    );
  }

  String _formatDate(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1)  return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours   < 24) return '${diff.inHours}h ago';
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
          width: 88,
          child: Text(
            label,
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              color:      Colors.grey,
              fontSize:   13,
            ),
          ),
        ),
        Expanded(child: Text(value, style: const TextStyle(fontSize: 13))),
      ],
    ),
  );
}
