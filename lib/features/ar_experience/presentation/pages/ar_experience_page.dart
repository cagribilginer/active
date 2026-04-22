import 'dart:async';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:active/core/constants/ar_constants.dart';
import 'package:active/core/di/service_locator.dart';
import 'package:active/core/theme/app_colors.dart';
import 'package:active/core/theme/text_styles.dart';
import 'package:active/features/ar_experience/data/services/ar_geospatial_controller.dart';
import 'package:active/features/ar_experience/data/services/ar_session_service.dart';
import 'package:active/features/ar_experience/data/services/nearby_poi_service.dart';
import 'package:active/features/ar_experience/data/services/place_details_service.dart';
import 'package:active/features/ar_experience/data/services/poi_service.dart';
import 'package:active/features/ar_experience/domain/entities/ar_anchor_entity.dart';
import 'package:active/features/ar_experience/presentation/controllers/ar_experience_provider.dart';
import 'package:active/features/ar_experience/presentation/controllers/geospatial_provider.dart';
import 'package:active/features/ar_experience/presentation/controllers/poi_category_filter_provider.dart';
import 'package:active/features/ar_experience/presentation/pages/ar_debug_test_page.dart';
import 'package:active/features/ar_experience/presentation/pages/ar_settings_page.dart';
import 'package:active/features/ar_experience/presentation/widgets/ar_geospatial_view.dart';
import 'package:active/features/ar_experience/presentation/widgets/ar_poi_compass_overlay.dart';
import 'package:active/features/ar_experience/presentation/widgets/category_filter_bar.dart';
import 'package:active/features/ar_experience/presentation/widgets/ar_power_saver_wrapper.dart';
import 'package:active/features/ar_experience/presentation/widgets/ar_status_overlay.dart';
import 'package:active/features/ar_experience/presentation/widgets/vps_unavailable_dialog.dart';

/// AR Experience Page — Geospatial mode with hAcc-gated beacon placement.
///
/// Flow:
///   1. User taps "Start AR" → ARView initialises, native session configured.
///   2. [ArSessionService] polls horizontal accuracy every 2 s.
///   3. When hAcc ≤ 10 m, the service auto-places terrain anchors for nearby
///      real-world POIs (production) or a local sphere (home-test).
///   4. Beacons are placed exactly once per AR session.
class ArExperiencePage extends ConsumerStatefulWidget {
  const ArExperiencePage({super.key});

  @override
  ConsumerState<ArExperiencePage> createState() => _ArExperiencePageState();
}

class _ArExperiencePageState extends ConsumerState<ArExperiencePage> {
  bool _isArActive = false;

  late final ArSessionService _arSessionService;

  StreamSubscription<String>? _nodeTapSub;
  StreamSubscription<GeospatialConfidence>? _confidenceSub;
  StreamSubscription<GeospatialConfidence>? _planeTapSub;
  StreamSubscription<String>? _firstAnchorSub;
  StreamSubscription<VpsStatusEvent>? _vpsBlockSub;
  StreamSubscription<List<ArAnchorInfo>>? _anchorUpdateSub;

  // ── Anchor-placed banner ──────────────────────────────────────────────────
  String? _anchorPlacedBannerName;
  Timer? _anchorBannerTimer;

  /// POIs shown on the compass overlay. Populated from real-world service
  /// data (production) or mock POIs (home-test). Kept for the session lifetime.
  List<PoiData> _activePois = const [];

  // ── Scan-hint toast ───────────────────────────────────────────────────────
  Timer? _scanHintTimer;
  bool _showScanHint = false;
  Timer? _scanHintHideTimer;

  // ── VPS warning layer ─────────────────────────────────────────────────
  bool _showLocationVerified = false;
  Timer? _locationVerifiedTimer;

  // ── Debug overlay ─────────────────────────────────────────────────────
  bool _showDebugOverlay = false;
  bool _featurePointsEnabled = false;
  // Matches the native auto-on default for LiDAR-capable devices. The
  // toggle is still only rendered when `sceneDepthSupported` is true, so
  // this flag is inert on non-Pro hardware.
  bool _occlusionEnabled = true;
  bool _isVpsBlockingDialogShown = false;

  @override
  void initState() {
    super.initState();
    _arSessionService = getIt<ArSessionService>();
    _nodeTapSub = _arSessionService.nodeTaps.listen(_onBeaconTapped);
    _planeTapSub = _arSessionService.planeTaps.listen(
      _onPlaneTapWhileCalibrating,
    );
    _firstAnchorSub = _arSessionService.firstAnchorPlaced.listen(
      _onFirstAnchorPlaced,
    );
    _vpsBlockSub = _arSessionService.vpsBlockStream.listen(_onVpsBlockEvent);
    _anchorUpdateSub = _arSessionService.anchorUpdates.listen(_onAnchorUpdate);
  }

  @override
  void dispose() {
    _nodeTapSub?.cancel();
    _confidenceSub?.cancel();
    _planeTapSub?.cancel();
    _firstAnchorSub?.cancel();
    _vpsBlockSub?.cancel();
    _anchorUpdateSub?.cancel();
    _scanHintTimer?.cancel();
    _scanHintHideTimer?.cancel();
    _anchorBannerTimer?.cancel();
    _locationVerifiedTimer?.cancel();
    _arSessionService.dispose();
    super.dispose();
  }

  // ── Beacon tap handler ────────────────────────────────────────────────────

  void _onBeaconTapped(String nodeId) {
    if (!mounted) return;

    // Real-world path — node name == Google Place ID.
    final realPoi = _arSessionService.activePoiById(nodeId);
    if (realPoi != null) {
      ref.read(geospatialProvider.notifier).markNodeTapped(realPoi.placeId);
      _showRealPoiDetail(realPoi);
      return;
    }

    // Home-test fallback — node name matches a mock POI id.
    final pois = fetchMockPOIs();
    final tapped = {for (final p in pois) p.id: p}[nodeId];
    if (tapped == null) return;

    ref.read(geospatialProvider.notifier).markNodeTapped(tapped.id);

    final placed = ref.read(geospatialProvider).placedAnchors;
    final anchor = placed.firstWhere(
      (a) => a.poiId == tapped.id || a.id == tapped.id,
      orElse: () => ArAnchorEntity(
        id: tapped.id,
        poiId: tapped.id,
        poiName: tapped.name,
        latitude: tapped.latitude,
        longitude: tapped.longitude,
        altitude: tapped.altitude,
        description: tapped.description,
        metadata: {'altitudeAboveTerrain': tapped.altitudeAboveTerrain},
        createdAt: DateTime.now(),
      ),
    );
    _showPoiDetail(anchor, tapped);
  }

  // ── Plane tap while calibrating ───────────────────────────────────────────

  void _onPlaneTapWhileCalibrating(GeospatialConfidence confidence) {
    if (!mounted) return;
    final message = switch (confidence) {
      GeospatialConfidence.none =>
        '📡 Acquiring GPS signal… step outside and wait.',
      GeospatialConfidence.low =>
        '🔄 Improving accuracy — move the phone slowly.',
      _ => '⏳ Almost ready — accuracy improving…',
    };
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(
            message,
            style: const TextStyle(color: Colors.white, fontSize: 13),
          ),
          backgroundColor: const Color(0xCC1A1A2E),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 80),
          duration: const Duration(seconds: 3),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
  }

  // ── First anchor placed ───────────────────────────────────────────────────

  void _onFirstAnchorPlaced(String anchorId) {
    if (!mounted) return;
    // Real-world path: look up from the service's active POI map.
    final realPoi = _arSessionService.activePoiById(anchorId);
    final displayName =
        realPoi?.name ??
        _activePois
            .where((p) => p.id == anchorId)
            .map((p) => p.name)
            .firstOrNull ??
        'Beacon';

    _anchorBannerTimer?.cancel();
    setState(() => _anchorPlacedBannerName = displayName);
    _anchorBannerTimer = Timer(const Duration(seconds: 5), () {
      if (mounted) setState(() => _anchorPlacedBannerName = null);
    });
  }

  // ── Anchor update handler ────────────────────────────────────────────────

  /// Called when the session service emits an anchor update (real-world
  /// beacons finished placing). Populates [_activePois] for the compass
  /// overlay and Riverpod state.
  void _onAnchorUpdate(List<ArAnchorInfo> anchors) {
    if (!mounted || kHomeTestMode) return;
    final realPois = _arSessionService.activePois;
    if (realPois.isEmpty) return;

    _activePois = realPois.values.map(_arPoiToPoiData).toList();
    ref
        .read(geospatialProvider.notifier)
        .setAnchors(
          _activePois
              .map(
                (poi) => ArAnchorEntity(
                  id: poi.id,
                  poiId: poi.id,
                  poiName: poi.name,
                  latitude: poi.latitude,
                  longitude: poi.longitude,
                  altitude: poi.altitude,
                  description: poi.description,
                  metadata: {'altitudeAboveTerrain': poi.altitudeAboveTerrain},
                  createdAt: DateTime.now(),
                ),
              )
              .toList(),
        );
    if (mounted) setState(() {});
  }

  /// Bridges [ArPoi] (from NearbyPoiService) to [PoiData] (for compass overlay).
  static PoiData _arPoiToPoiData(ArPoi p) => PoiData(
    id: p.placeId,
    name: p.name,
    latitude: p.lat,
    longitude: p.lng,
    altitude: 0,
    description: p.types.join(', '),
    category: p.category,
  );

  Future<void> _onVpsBlockEvent(VpsStatusEvent event) async {
    debugPrint(
      '[ArExperiencePage] VPS event: available=${event.isAvailable} '
      'reason=${event.reason}',
    );
    if (!mounted || !_isArActive) return;
    if (event.isAvailable) return;
    if (_isVpsBlockingDialogShown) return;

    _isVpsBlockingDialogShown = true;
    await showVpsUnavailableDialog();

    if (!mounted) return;
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
    _isVpsBlockingDialogShown = false;
  }

  Future<void> _onTestWarningDialogPressed() async {
    if (!mounted || _isVpsBlockingDialogShown) return;
    debugPrint('[ArExperiencePage] Manual VPS warning dialog test triggered');
    _isVpsBlockingDialogShown = true;
    await showVpsUnavailableDialog();
    _isVpsBlockingDialogShown = false;
  }

  void _showPoiDetail(ArAnchorEntity anchor, PoiData? poiData) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _PoiDetailSheet(anchor: anchor, poiData: poiData),
    );
  }

  /// Bottom-sheet for a real-world Place: hydrates from in-memory [ArPoi]
  /// straight away, then enriches with [PlaceDetailsService] (which itself
  /// is session-cached, so repeated taps stay free).
  void _showRealPoiDetail(ArPoi poi) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _RealPoiDetailSheet(poi: poi),
    );
  }

  // ── AR view lifecycle ─────────────────────────────────────────────────────

  /// Called by [ARGeospatialView] once the native UiKitView is embedded and
  /// the MethodChannel is live.  Replaces the old four-manager callback.
  void _onARViewCreated(ARGeospatialController controller) {
    _arSessionService.onControllerReady(controller);

    ref.read(geospatialProvider.notifier).onSessionInitialising();

    _confidenceSub?.cancel();
    _confidenceSub = _arSessionService.confidenceStream.listen(
      _onConfidenceChanged,
    );
  }

  void _onConfidenceChanged(GeospatialConfidence confidence) {
    if (!mounted || !_isArActive) return;

    final hAcc = _arSessionService.latestLocation?.horizontalAccuracy;

    if (confidence.canPlaceBeacon) {
      ref
          .read(geospatialProvider.notifier)
          .setConfidenceReady(
            confidence: confidence,
            horizontalAccuracy: hAcc ?? 0.0,
          );
      _stopScanHintTimer();

      // Case C: show brief "Location Verified" when VPS-localized.
      if (_arSessionService.isVpsLocalized && !_showLocationVerified) {
        _showLocationVerifiedBanner();
      }
      // Home-test: seed compass overlay with mock POI.
      // Real-world: _onAnchorUpdate populates _activePois once beacons are placed.
      if (kHomeTestMode && _activePois.isEmpty) {
        _activePois = fetchMockPOIs()
            .where((p) => p.id == 'poi_mutlu_mini_market')
            .toList();
        ref
            .read(geospatialProvider.notifier)
            .setAnchors(
              _activePois
                  .map(
                    (poi) => ArAnchorEntity(
                      id: poi.id,
                      poiId: poi.id,
                      poiName: poi.name,
                      latitude: poi.latitude,
                      longitude: poi.longitude,
                      altitude: poi.altitude,
                      description: poi.description,
                      metadata: {
                        'altitudeAboveTerrain': poi.altitudeAboveTerrain,
                      },
                      createdAt: DateTime.now(),
                    ),
                  )
                  .toList(),
            );
      }
    } else {
      ref
          .read(geospatialProvider.notifier)
          .setWaitingForAccuracy(hAcc ?? double.infinity);
      _startScanHintTimer();
    }
  }

  // ── Location Verified banner (Case C) ────────────────────────────────────

  void _showLocationVerifiedBanner() {
    if (!mounted) return;
    _locationVerifiedTimer?.cancel();
    setState(() => _showLocationVerified = true);
    _locationVerifiedTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _showLocationVerified = false);
    });
  }

  // ── Debug overlay toggle ────────────────────────────────────────────────

  void _toggleDebugOverlay() {
    setState(() => _showDebugOverlay = !_showDebugOverlay);
  }

  void _toggleFeaturePoints() {
    final next = !_featurePointsEnabled;
    _featurePointsEnabled = next;
    _arSessionService.setShowFeaturePoints(next);
    setState(() {});
  }

  void _toggleSceneDepthOcclusion() {
    final next = !_occlusionEnabled;
    _occlusionEnabled = next;
    _arSessionService.setSceneDepthOcclusion(next);
    setState(() {});
  }

  // ── Scan-hint toast ───────────────────────────────────────────────────────

  void _startScanHintTimer() {
    if (_scanHintTimer?.isActive == true) return;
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

  void _showScanHintBanner() {
    if (!mounted || !_isArActive) return;
    setState(() => _showScanHint = true);
    _scanHintHideTimer?.cancel();
    _scanHintHideTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _showScanHint = false);
    });
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    ref.watch(arExperienceNotifierProvider);
    final arNotifier = ref.read(arExperienceNotifierProvider.notifier);
    final geoState = ref.watch(geospatialProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('AR Experience'),
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.bug_report_outlined),
            tooltip: 'AR Debug',
            onPressed: () => ArDebugTestPage.push(context),
          ),
        ],
      ),
      body: Stack(
        children: [
          // ── AR view ──────────────────────────────────────────────────────
          ArPowerSaverWrapper(
            enabled: _isArActive,
            onPowerSaveStart: () =>
                _arSessionService.updateTrackingState('paused'),
            onPowerSaveEnd: () =>
                _arSessionService.updateTrackingState('normal'),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (_isArActive)
                  ARGeospatialView(onViewCreated: _onARViewCreated)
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

          // ── Status overlay ───────────────────────────────────────────────
          const ArStatusOverlay(),

          // ── Scan-hint banner ──────────────────────────────────────────────
          _buildScanHintBanner(),

          // ── VPS warning layers ────────────────────────────────────────────
          if (_isArActive) _buildVpsWarningLayer(),

          // ── Location Verified banner (Case C) ─────────────────────────────
          if (_isArActive && _showLocationVerified)
            _buildLocationVerifiedBanner(),

          // ── Anchor-placed banner ──────────────────────────────────────────
          if (_isArActive && _anchorPlacedBannerName != null)
            _buildAnchorPlacedBanner(_anchorPlacedBannerName!),

          // ── Confidence gate overlay ───────────────────────────────────────
          if (_isArActive &&
              geoState.status == GeospatialStatus.waitingForAccuracy &&
              _arSessionService.vpsAvailability != VpsAvailability.unavailable)
            Positioned.fill(
              child: IgnorePointer(
                child: Container(
                  alignment: Alignment.center,
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.gps_not_fixed,
                        size: 48,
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
                          '(need ≤ 10 m)',
                          style: TextStyles.body2.copyWith(
                            color: Colors.amber.shade300,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),

          // ── Compass overlay ───────────────────────────────────────────────
          if (_isArActive && _activePois.isNotEmpty)
            Positioned(
              bottom: 220,
              left: 0,
              right: 0,
              child: ArPoiCompassOverlay(
                pois: _activePois
                    .where((p) => ref
                        .watch(poiCategoryFilterProvider)
                        .contains(p.category))
                    .toList(),
                arSessionService: _arSessionService,
              ),
            ),

          // ── Category filter bar ───────────────────────────────────────────
          if (_isArActive)
            const Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: CategoryFilterBar(),
                ),
              ),
            ),

          // ── Bottom gradient (decorative, non-interactive) ─────────────────
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: Container(
                height: 220,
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
              ),
            ),
          ),

          // ── Bottom control panel ──────────────────────────────────────────
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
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
                          style: TextStyles.body2.copyWith(color: Colors.white),
                        ),
                        const Spacer(),
                        if (_arSessionService.isBeaconPlaced)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(
                                0xFF00FF65,
                              ).withValues(alpha: 0.90),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Text(
                              'MUTLU ✓',
                              style: TextStyle(
                                color: Colors.black87,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.8,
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
                                _anchorBannerTimer?.cancel();
                                _locationVerifiedTimer?.cancel();
                                setState(() {
                                  _isArActive = false;
                                  _anchorPlacedBannerName = null;
                                  _showLocationVerified = false;
                                  _showDebugOverlay = false;
                                  _featurePointsEnabled = false;
                                });
                                _activePois = const [];
                                ref.read(geospatialProvider.notifier).reset();
                                arNotifier.reset();
                              } else {
                                final status = await Permission.camera
                                    .request();
                                if (!status.isGranted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Camera access is required to start AR.',
                                      ),
                                    ),
                                  );
                                  return;
                                }
                                await arNotifier.initializeArSession();
                                setState(() => _isArActive = true);
                              }
                            },
                            icon: Icon(
                              _isArActive ? Icons.videocam : Icons.videocam_off,
                            ),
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
                            size: 20,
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
                    ),
                  ],
                ),
              ),
            ),
          ),

          // ── Beacon label (shown when placed) ──────────────────────────────
          if (_isArActive && _arSessionService.isBeaconPlaced)
            Positioned(
              top: MediaQuery.of(context).padding.top + 100,
              left: 24,
              right: 24,
              child: IgnorePointer(
                child: Material(
                  type: MaterialType.transparency,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xCC000000),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: const Color(0xFF00FF65),
                        width: 1.5,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: const BoxDecoration(
                            color: Color(0xFF00FF65),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Text(
                          'MUTLU MINI MARKET',
                          style: TextStyle(
                            color: Colors.white,
                            fontFamily: 'Courier',
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.4,
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Text(
                          '● PLACED',
                          style: TextStyle(
                            color: Color(0xFF00FF65),
                            fontFamily: 'Courier',
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

          // ── Debug overlay (long-press top-left to toggle) ─────────────────
          if (_isArActive) ...[
            // Invisible long-press hit target in the top-left corner.
            Positioned(
              top: MediaQuery.of(context).padding.top,
              left: 0,
              child: GestureDetector(
                onLongPress: _toggleDebugOverlay,
                behavior: HitTestBehavior.translucent,
                child: const SizedBox(width: 60, height: 60),
              ),
            ),
            if (_showDebugOverlay) _buildDebugOverlay(),
          ],

          // ── Settings FAB ──────────────────────────────────────────────────
          Positioned(
            top: MediaQuery.of(context).padding.top + 8,
            right: 16,
            child: FloatingActionButton(
              mini: true,
              heroTag: 'settings_fab',
              backgroundColor: Colors.white,
              onPressed: () => ArSettingsPage.push(context),
              child: const Icon(Icons.tune, color: Colors.black),
            ),
          ),
        ],
      ),
    );
  }

  // ── Banner builders ───────────────────────────────────────────────────────

  Widget _buildAnchorPlacedBanner(String poiName) {
    return Positioned(
      top: MediaQuery.of(context).padding.top + 12,
      left: 20,
      right: 20,
      child: IgnorePointer(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: const Color(0xEE0A2E1A),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: Colors.greenAccent.withValues(alpha: 0.75),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.45),
                blurRadius: 12,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: Colors.greenAccent.withValues(alpha: 0.18),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.place,
                  color: Colors.greenAccent,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'ANCHOR PLACED',
                      style: TextStyle(
                        color: Colors.greenAccent,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.1,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      poiName,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(
                Icons.check_circle_outline,
                color: Colors.greenAccent,
                size: 22,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildScanHintBanner() {
    return AnimatedPositioned(
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
      top: _showScanHint
          ? MediaQuery.of(context).padding.top + 96
          : MediaQuery.of(context).padding.top + 76,
      left: 24,
      right: 24,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 300),
        opacity: _showScanHint ? 1.0 : 0.0,
        child: IgnorePointer(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xCC1A1A2E),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.amber.withValues(alpha: 0.6)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.4),
                  blurRadius: 8,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: const Row(
              children: [
                Icon(
                  Icons.screen_rotation_outlined,
                  color: Colors.amber,
                  size: 20,
                ),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Move your phone around to scan nearby buildings…',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      height: 1.35,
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

  // ── VPS warning layer (Cases A & B) ────────────────────────────────────

  Widget _buildVpsWarningLayer() {
    final vps = _arSessionService.vpsAvailability;
    final hAcc =
        _arSessionService.latestLocation?.horizontalAccuracy ?? double.infinity;

    // Case A: VPS not available in this area.
    if (vps == VpsAvailability.unavailable) {
      return Positioned(
        top: MediaQuery.of(context).padding.top + 64,
        left: 20,
        right: 20,
        child: IgnorePointer(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xEE2E1A1A),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: Colors.redAccent.withValues(alpha: 0.75),
                width: 1.2,
              ),
            ),
            child: const Row(
              children: [
                Icon(Icons.location_off, color: Colors.redAccent, size: 22),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'AR features are not yet available in this area.',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // Case B: VPS available but still calibrating (hAcc > 15 m).
    if (vps == VpsAvailability.available &&
        hAcc > kVpsCalibratingHAccThreshold) {
      return Positioned(
        top: MediaQuery.of(context).padding.top + 64,
        left: 20,
        right: 20,
        child: IgnorePointer(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xEE1A1A2E),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: Colors.amber.withValues(alpha: 0.75),
                width: 1.2,
              ),
            ),
            child: const Row(
              children: [
                Icon(Icons.camera_alt_outlined, color: Colors.amber, size: 22),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'VPS supported! Please point your camera at nearby '
                    'buildings to calibrate.',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // No warning needed — localized or still unknown.
    return const SizedBox.shrink();
  }

  // ── Location Verified banner (Case C) ──────────────────────────────────

  Widget _buildLocationVerifiedBanner() {
    return Positioned(
      top: MediaQuery.of(context).padding.top + 64,
      left: 20,
      right: 20,
      child: IgnorePointer(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: const Color(0xEE0A2E1A),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: Colors.greenAccent.withValues(alpha: 0.75),
              width: 1.2,
            ),
          ),
          child: const Row(
            children: [
              Icon(Icons.check_circle, color: Colors.greenAccent, size: 22),
              SizedBox(width: 12),
              Text(
                'Location Verified',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Debug overlay ──────────────────────────────────────────────────────

  Widget _buildDebugOverlay() {
    final loc = _arSessionService.latestLocation;
    final vps = _arSessionService.vpsAvailability;
    final hAcc = loc?.horizontalAccuracy ?? double.infinity;
    final earth = _arSessionService.earthState;

    return Positioned(
      top: MediaQuery.of(context).padding.top + 64,
      left: 12,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.70),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'DEBUG',
              style: TextStyle(
                color: Colors.cyanAccent,
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.5,
              ),
            ),
            const SizedBox(height: 8),
            _debugRow('VPS Avail', vps.label),
            _debugRow(
              'hAcc',
              hAcc.isFinite ? '${hAcc.toStringAsFixed(1)}m' : '—',
            ),
            _debugRow('EarthState', earth),
            _debugRow(
              'Localized',
              _arSessionService.isVpsLocalized ? 'YES' : 'NO',
            ),
            const SizedBox(height: 8),
            GestureDetector(
              onTap: _toggleFeaturePoints,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _featurePointsEnabled
                        ? Icons.check_box
                        : Icons.check_box_outline_blank,
                    color: Colors.cyanAccent,
                    size: 18,
                  ),
                  const SizedBox(width: 6),
                  const Text(
                    'Feature Points',
                    style: TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
              ),
            ),
            if (_arSessionService.sceneDepthSupported) ...[
              const SizedBox(height: 6),
              GestureDetector(
                onTap: _toggleSceneDepthOcclusion,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _occlusionEnabled
                          ? Icons.check_box
                          : Icons.check_box_outline_blank,
                      color: Colors.cyanAccent,
                      size: 18,
                    ),
                    const SizedBox(width: 6),
                    const Text(
                      'LiDAR Occlusion',
                      style: TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 10),
            SizedBox(
              width: 170,
              height: 34,
              child: TextButton(
                onPressed: _onTestWarningDialogPressed,
                style: TextButton.styleFrom(
                  backgroundColor: const Color(0xFF2C2C2C),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: const Text(
                  'Test Warning Dialog',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _debugRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 80,
            child: Text(
              '$label:',
              style: const TextStyle(
                color: Colors.white54,
                fontSize: 11,
                fontFamily: 'Courier',
              ),
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w600,
              fontFamily: 'Courier',
            ),
          ),
        ],
      ),
    );
  }

  // ── Hint text ─────────────────────────────────────────────────────────────

  String _buildHintText(GeospatialState state) {
    if (!_isArActive) {
      return 'Start AR to activate geospatial mode. '
          'Walk outdoors for best accuracy.';
    }
    switch (state.status) {
      case GeospatialStatus.initialising:
        return 'Initialising AR session…';
      case GeospatialStatus.waitingForAccuracy:
        final acc = state.horizontalAccuracy;
        return 'Improving GPS accuracy '
            '(±${acc?.toStringAsFixed(0) ?? '?'} m — need ≤ 10 m). '
            'Move to an open area.';
      case GeospatialStatus.ready:
        if (_arSessionService.isBeaconPlaced) {
          return 'Beacon placed ✓ — point toward Mutlu Market.';
        }
        return 'Good GPS lock. Placing beacon…';
      case GeospatialStatus.nodeTapped:
        return 'POI selected: ${state.tappedNodeId ?? ''}';
    }
  }
}

// ── POI detail bottom sheet ───────────────────────────────────────────────────

class _PoiDetailSheet extends StatelessWidget {
  const _PoiDetailSheet({required this.anchor, this.poiData});
  final ArAnchorEntity anchor;
  final PoiData? poiData;

  @override
  Widget build(BuildContext context) {
    final description = poiData?.description ?? anchor.description;
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        20,
        MediaQuery.of(context).viewInsets.bottom + 28,
      ),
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
                width: 38,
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
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (description != null && description.isNotEmpty) ...[
            Text(
              description,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Colors.grey.shade700,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 14),
            const Divider(),
            const SizedBox(height: 10),
          ],
          _InfoRow(
            label: 'Latitude',
            value: anchor.latitude.toStringAsFixed(7),
          ),
          _InfoRow(
            label: 'Longitude',
            value: anchor.longitude.toStringAsFixed(7),
          ),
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
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: Colors.grey),
          ),
        ],
      ),
    );
  }

  String _formatDate(DateTime dt) {
    final diff = DateTime.now().difference(dt);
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
          width: 88,
          child: Text(
            label,
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              color: Colors.grey,
              fontSize: 13,
            ),
          ),
        ),
        Expanded(child: Text(value, style: const TextStyle(fontSize: 13))),
      ],
    ),
  );
}

// ── Real-world POI bottom sheet ────────────────────────────────────────────

/// Renders the rich Places card (rating, status, type, crowd, price level).
/// Seeds from the in-memory [ArPoi] so the user sees content immediately,
/// then asynchronously enriches with [PlaceDetailsService] for fields that
/// Nearby Search doesn't return (e.g. weekday opening hours, price level).
class _RealPoiDetailSheet extends StatefulWidget {
  const _RealPoiDetailSheet({required this.poi});
  final ArPoi poi;

  @override
  State<_RealPoiDetailSheet> createState() => _RealPoiDetailSheetState();
}

class _RealPoiDetailSheetState extends State<_RealPoiDetailSheet> {
  PlaceDetails? _details;
  bool _enriching = true;

  @override
  void initState() {
    super.initState();
    _details = _seedFromArPoi(widget.poi);
    _enrich();
  }

  PlaceDetails _seedFromArPoi(ArPoi p) => PlaceDetails(
    name: p.name,
    rating: p.rating,
    userRatingsTotal: p.userRatingsTotal,
    types: p.types,
    isOpen: p.openNow,
    placeId: p.placeId,
    priceLevel: p.priceLevel,
    crowdLevel: p.estimatedCrowdLevel,
  );

  Future<void> _enrich() async {
    try {
      final fresh = await PlaceDetailsService.fetch(
        query: widget.poi.name,
        lat: widget.poi.lat,
        lng: widget.poi.lng,
      );
      if (!mounted) return;
      if (fresh == null) {
        // API unavailable — keep the seed data from ArPoi.
        setState(() => _enriching = false);
        return;
      }
      setState(() {
        // Keep the locally-derived crowd estimate; let the API fill the rest.
        _details = fresh.copyWith(crowdLevel: _details?.crowdLevel);
        _enriching = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _enriching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _details ?? _seedFromArPoi(widget.poi);
    final priceLabel = d.priceLevel == null
        ? null
        : (d.priceLevel! <= 0 ? 'Free' : '\$' * d.priceLevel!.clamp(1, 4));
    final categoryLabel = d.types.isEmpty ? '—' : d.categoryLabel;
    final openLabel = d.isOpen == null ? '—' : (d.isOpen! ? 'Open' : 'Closed');
    final ratingLabel = d.rating == null
        ? '—'
        : '${d.rating!.toStringAsFixed(1)}'
              '${d.userRatingsTotal == null ? '' : ' (${d.userRatingsTotal})'}';

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        20,
        MediaQuery.of(context).viewInsets.bottom + 28,
      ),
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
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: d.category.color.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(d.category.icon, color: d.category.color, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  d.name,
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              if (_enriching)
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
          const SizedBox(height: 16),
          _InfoRow(label: 'Status', value: openLabel),
          _InfoRow(label: 'Rating', value: ratingLabel),
          _InfoRow(label: 'Category', value: categoryLabel),
          _InfoRow(label: 'Crowd', value: d.crowdLevel ?? '—'),
          if (priceLabel != null) _InfoRow(label: 'Price', value: priceLabel),
          if (widget.poi.distanceKm != null)
            _InfoRow(
              label: 'Distance',
              value: '${(widget.poi.distanceKm! * 1000).toStringAsFixed(0)} m',
            ),
          if (d.openingWeekdayText.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Divider(),
            const SizedBox(height: 8),
            const Text(
              'Hours',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: Colors.grey,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 4),
            for (final line in d.openingWeekdayText)
              Text(
                line,
                style: const TextStyle(fontSize: 13, color: Colors.black87),
              ),
          ],
          const SizedBox(height: 12),
          Text(
            'Place ID: ${widget.poi.placeId}',
            style: const TextStyle(color: Colors.grey, fontSize: 11),
          ),
        ],
      ),
    );
  }
}
