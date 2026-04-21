import 'dart:async';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:get_it/get_it.dart';
import 'package:permission_handler/permission_handler.dart';

import 'package:active/features/ar_experience/data/services/ar_geospatial_controller.dart';
import 'package:active/features/ar_experience/data/services/ar_session_service.dart';
import 'package:active/features/ar_experience/presentation/pages/ar_mini_map_debug_page.dart';
import 'package:active/features/ar_experience/presentation/widgets/ar_geospatial_view.dart';
import 'package:active/features/ar_experience/presentation/widgets/ar_mini_map.dart';
import 'package:active/features/ar_experience/presentation/widgets/vps_unavailable_dialog.dart';
import 'package:active/features/ar_experience/data/services/place_details_service.dart';
import 'package:active/features/ar_experience/presentation/controllers/ar_experience_provider.dart';
import 'package:active/features/ar_experience/presentation/widgets/ar_poi_info_card.dart';
import 'package:active/features/main_companion/presentation/controllers/main_companion_message_controller.dart';
import 'package:active/features/main_companion/presentation/pages/main_companion_chat_page.dart';
import 'package:active/features/main_companion/presentation/widgets/ar_overlay_wrapper.dart';
import 'package:active/features/main_companion/presentation/widgets/companion_input_bar.dart';
import 'package:active/features/main_companion/presentation/widgets/status_bar_pill.dart';
import 'package:active/features/navigation/presentation/pages/navigation_page.dart';
import 'package:active/features/places/presentation/controllers/nearby_places_provider.dart';
import 'package:active/features/places/presentation/widgets/nearby_places_sheet.dart';
import 'package:active/features/voice/data/services/tts_service.dart';
import 'package:active/features/voice/presentation/controllers/voice_provider.dart';

class MainCompanionScreen extends ConsumerStatefulWidget {
  const MainCompanionScreen({super.key});

  @override
  ConsumerState<MainCompanionScreen> createState() =>
      _MainCompanionScreenState();
}

class _MainCompanionScreenState extends ConsumerState<MainCompanionScreen> {
  // Static key: persists across State dispose/recreate cycles so Flutter never
  // tears down the native ARKit view when the widget is temporarily removed and
  // re-added — this prevents the "Session Reset" loop.
  static final GlobalKey _arViewKey = GlobalKey();

  late final ArSessionService _arSessionService;
  late final dynamic _voiceNotifier;

  final TextEditingController _inputController = TextEditingController();
  Timer? _autoSendTimer;
  StreamSubscription<String>? _nodeTapSub;
  StreamSubscription<VpsStatusEvent>? _vpsBlockSub;

  // Holds the controller that arrived via onViewCreated before camera
  // permission was granted, so we can initialise it once permission is given.
  ARGeospatialController? _pendingController;

  // True once onViewCreated has fired at least once. Because _arViewKey is
  // static, the native UiKitView is never torn down between pause/resume
  // cycles, so onViewCreated only fires once per app launch. We use this flag
  // to know that a resume should create a fresh controller rather than waiting
  // for a callback that will never come.
  bool _nativeViewEverCreated = false;

  bool _isArActive = false;
  bool _isArViewReady = false;
  bool _permissionDenied = false;
  bool _hasShownVpsBlockingDialogThisSession = false;

  // ── POI info card state ───────────────────────────────────────────────────
  bool _showPoiCard = false;
  bool _loadingDetails = false;
  PlaceDetails? _poiDetails;

  @override
  void initState() {
    super.initState();
    _arSessionService = GetIt.instance<ArSessionService>();
    _voiceNotifier = ref.read(voiceControllerNotifierProvider.notifier);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _requestCameraAndStartAr();
    });

    // Listen for AR node taps and show the POI info card.
    _nodeTapSub = _arSessionService.nodeTaps.listen(_onArNodeTapped);
    _vpsBlockSub = _arSessionService.vpsBlockStream.listen(_onVpsBlockEvent);
  }

  @override
  void dispose() {
    _nodeTapSub?.cancel();
    _vpsBlockSub?.cancel();
    _voiceNotifier.reset();
    GetIt.instance<TtsService>().stop().ignore();
    _autoSendTimer?.cancel();
    _inputController.dispose();

    PlaceDetailsService.clearCache();
    _arSessionService.dispose();
    ref.read(arExperienceNotifierProvider.notifier).reset();

    super.dispose();
  }

  // ── AR node tap → fetch + show card ──────────────────────���───────────────

  Future<void> _onArNodeTapped(String nodeName) async {
    debugPrint('[AR] Node tapped: $nodeName');
    if (!mounted) return;

    final isMutlu = nodeName == 'poi_mutlu_mini_market';

    // Show card immediately; only fetch live data for the real geospatial beacon.
    setState(() {
      _showPoiCard = true;
      _loadingDetails = isMutlu;
      _poiDetails = null;
    });

    if (isMutlu) {
      final details = await PlaceDetailsService.fetch(
        query: 'Mutlu Mini Market',
        lat: 41.0846294,
        lng: 29.0024227,
      );
      if (!mounted) return;
      setState(() {
        _poiDetails = details?.copyWith(
          crowdLevel: 'Low',
          recommendedPath: 'Straight & Safe',
        );
        _loadingDetails = false;
      });
    }
  }

  void _closePoiCard() {
    setState(() {
      _showPoiCard = false;
      _poiDetails = null;
      _loadingDetails = false;
    });
  }

  Future<void> _requestCameraAndStartAr() async {
    final cameraStatus = await Permission.camera.request();
    if (!mounted) return;

    if (!cameraStatus.isGranted) {
      setState(() {
        _permissionDenied = true;
        _isArActive = false;
        _isArViewReady = false;
      });
      return;
    }

    await ref.read(arExperienceNotifierProvider.notifier).initializeArSession();
    if (!mounted) return;

    setState(() {
      _permissionDenied = false;
      _isArActive = true;
      _hasShownVpsBlockingDialogThisSession = false;
      _isArViewReady = false;
    });

    // If onViewCreated already fired (first launch path), use the cached
    // controller.  On subsequent resumes after a pause the static GlobalKey
    // keeps the native view alive but onViewCreated never fires again, so
    // _pendingController is null — create a fresh controller in that case.
    if (_pendingController != null) {
      await _startArSession(_pendingController!);
    } else if (_nativeViewEverCreated) {
      final freshController = ARGeospatialController();
      _pendingController = freshController;
      await _startArSession(freshController);
    }
  }

  Future<void> _onVpsBlockEvent(VpsStatusEvent event) async {
    debugPrint(
      '[MainCompanionScreen] VPS event: available=${event.isAvailable} '
      'reason=${event.reason}',
    );

    if (!mounted || !_isArActive) return;
    if (event.isAvailable) return;
    if (_hasShownVpsBlockingDialogThisSession) return;

    _hasShownVpsBlockingDialogThisSession = true;
    await showVpsUnavailableDialog();

    if (!mounted) return;
    await _pauseAr();
  }

  Future<void> _onARGeospatialViewCreated(
    ARGeospatialController controller,
  ) async {
    // Cache the controller. If AR is already active (permission granted before
    // the platform view finished creating), start immediately; otherwise wait
    // for _requestCameraAndStartAr() to pick it up.
    _nativeViewEverCreated = true;
    _pendingController = controller;
    if (_isArActive) {
      await _startArSession(controller);
    }
  }

  Future<void> _startArSession(ARGeospatialController controller) async {
    await _arSessionService.onControllerReady(controller);
    if (!mounted) return;
    setState(() => _isArViewReady = true);
  }

  Future<void> _openChatPage() async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(builder: (_) => const MainCompanionChatPage()),
    );
  }

  Future<void> _openMapPage() async {
    // [Master Rule §3 — Z-Index & Hit Testing]
    // Two native platform views (ARKit + Google Maps) cannot share the
    // camera / CLLocationManager simultaneously on iOS.
    // Pause AR → navigate → resume on return.
    await _pauseAr();

    if (!mounted) return;

    // [Master Rule §1 — SRP / §4 — Graceful Failures]
    // Guard the navigation with try-catch so a broken route or missing
    // Google Maps API key never kills the app.
    try {
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(builder: (_) => const NavigationPage()),
      );
    } catch (e) {
      debugPrint('[NAV] Map navigation failed: $e');
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not open map: $e')));
      }
    }

    if (mounted) _resumeAr();
  }

  Future<void> _pauseAr() async {
    await _arSessionService.pause();
    _pendingController = null;
    if (!mounted) return;
    setState(() {
      _isArActive = false;
      _isArViewReady = false;
    });
  }

  void _resumeAr() {
    _requestCameraAndStartAr();
  }

  Future<void> _toggleCameraFeed() async {
    if (_isArActive) {
      await _pauseAr();
      return;
    }
    _resumeAr();
  }

  Future<void> _openNearbyPlaces() async {
    // Kick off the fetch, then open the sheet — the sheet reacts to provider state.
    ref.read(nearbyPlacesProvider.notifier).fetchNearby();
    if (!mounted) return;
    await NearbyPlacesSheet.show(context);
  }

  Future<void> _handleSend(String text) async {
    if (text.trim().isEmpty) return;

    FocusManager.instance.primaryFocus?.unfocus();
    _inputController.clear();

    await MainCompanionMessageController.sendMessage(ref: ref, text: text);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<VoiceState>(voiceControllerNotifierProvider, (_, next) {
      if (next is VoiceStateTranscribed) {
        _inputController.text = next.transcript.text;
        _inputController.selection = TextSelection.fromPosition(
          TextPosition(offset: _inputController.text.length),
        );
        _voiceNotifier.reset();

        _autoSendTimer?.cancel();
        _autoSendTimer = Timer(const Duration(milliseconds: 500), () {
          if (mounted) _handleSend(_inputController.text.trim());
        });
      }
    });

    final keyboardInset = MediaQuery.of(context).viewInsets.bottom;

    return Scaffold(
      resizeToAvoidBottomInset: false,
      // [Master Rule §3 — Z-Index & Hit Testing]
      // ArOverlayWrapper is the outermost Stack layer, guaranteeing the
      // geospatial debug controls render above the AR camera feed, companion
      // input bar, status pill, and POI card at all times.
      body: ArOverlayWrapper(
        arSessionService: _arSessionService,
        // "Reset Session" from the debug HUD: pause the current AR view and
        // immediately restart camera + session initialisation.
        onResetSessionRequested: () async {
          await _pauseAr();
          if (mounted) _resumeAr();
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Always in the tree with a static GlobalKey so the native ARKit
            // view is never torn down between pause/resume cycles.
            ARGeospatialView(
              key: _arViewKey,
              onViewCreated: _onARGeospatialViewCreated,
            ),

            // Overlay a placeholder when the camera is not active.
            if (!_isArActive)
              _permissionDenied
                  ? _PermissionStateView(
                      permissionDenied: _permissionDenied,
                      onRetryPressed: _requestCameraAndStartAr,
                      onOpenSettingsPressed: () async {
                        await openAppSettings();
                      },
                    )
                  : const _CameraOffPlaceholder(),

            const Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: StatusBarPill(),
                ),
              ),
            ),

            Positioned(
              top: 12,
              right: 16,
              child: SafeArea(
                bottom: false,
                child: FloatingActionButton.small(
                  heroTag: 'camera_toggle',
                  onPressed: _toggleCameraFeed,
                  tooltip: _isArActive ? 'Turn Camera Off' : 'Turn Camera On',
                  child: Icon(
                    _isArActive
                        ? Icons.videocam_rounded
                        : Icons.videocam_off_rounded,
                  ),
                ),
              ),
            ),

            Positioned(
              right: 16,
              bottom: keyboardInset + 90,
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FloatingActionButton.small(
                      heroTag: 'open_map',
                      onPressed: _openMapPage,
                      child: const Icon(Icons.map_outlined),
                    ),
                    const SizedBox(height: 12),
                    FloatingActionButton.small(
                      heroTag: 'nearby_places',
                      onPressed: _openNearbyPlaces,
                      child: const Icon(Icons.place_outlined),
                    ),
                    const SizedBox(height: 12),
                    FloatingActionButton(
                      heroTag: 'open_chat',
                      onPressed: _openChatPage,
                      child: const Icon(Icons.chat_bubble_outline),
                    ),
                    if (kDebugMode) ...[
                      const SizedBox(height: 12),
                      FloatingActionButton.small(
                        heroTag: 'mini_map_debug',
                        onPressed: () => ArMiniMapDebugPage.push(context),
                        tooltip: 'Mini-Map Debug',
                        child: const Icon(Icons.bug_report_outlined),
                      ),
                    ],
                  ],
                ),
              ),
            ),

            // ── 2D mini-map (heading-up, OSM tiles) ───────────────────────────
            if (_isArActive)
              Positioned(
                left: 0,
                right: 0,
                bottom: keyboardInset + 90,
                child: const SafeArea(
                  top: false,
                  child: Center(child: ArMiniMap()),
                ),
              ),

            Positioned(
              left: 0,
              right: 0,
              bottom: keyboardInset,
              child: SafeArea(
                top: false,
                child: CompanionInputBar(
                  controller: _inputController,
                  onSend: _handleSend,
                ),
              ),
            ),

            if (_isArActive && !_isArViewReady)
              const ColoredBox(
                color: Color(0xBB000000),
                child: Center(child: CircularProgressIndicator()),
              ),

            // ── POI Info Card — slides down from the top when a beacon is tapped
            // Positioned must be a DIRECT Stack child so its ParentData is
            // valid. IgnorePointer prevents the invisible card from eating AR
            // taps while hidden (AnimatedSlide keeps the hit-test box live even
            // at opacity 0 via FractionalTranslation).
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: IgnorePointer(
                ignoring: !_showPoiCard,
                child: AnimatedSlide(
                  offset: _showPoiCard ? Offset.zero : const Offset(0, -1),
                  duration: const Duration(milliseconds: 280),
                  curve: Curves.easeOutCubic,
                  child: AnimatedOpacity(
                    opacity: _showPoiCard ? 1.0 : 0.0,
                    duration: const Duration(milliseconds: 200),
                    child: ArPoiInfoCard(
                      details: _poiDetails,
                      isLoading: _loadingDetails,
                      onClose: _closePoiCard,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PermissionStateView extends StatelessWidget {
  const _PermissionStateView({
    required this.permissionDenied,
    required this.onRetryPressed,
    required this.onOpenSettingsPressed,
  });

  final bool permissionDenied;
  final VoidCallback onRetryPressed;
  final Future<void> Function() onOpenSettingsPressed;

  @override
  Widget build(BuildContext context) {
    final message = permissionDenied
        ? 'Camera permission is required to start AR.'
        : 'Starting AR camera...';

    return Container(
      color: Colors.black,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.view_in_ar, color: Colors.white70, size: 72),
          const SizedBox(height: 16),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontSize: 16),
          ),
          const SizedBox(height: 16),
          if (permissionDenied) ...[
            ElevatedButton.icon(
              onPressed: onRetryPressed,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry Permission'),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: onOpenSettingsPressed,
              child: const Text('Open Settings'),
            ),
          ] else
            const CircularProgressIndicator(),
        ],
      ),
    );
  }
}

class _CameraOffPlaceholder extends StatelessWidget {
  const _CameraOffPlaceholder();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF0F1014), Color(0xFF050607)],
        ),
      ),
      alignment: Alignment.center,
      child: const Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.videocam_off_rounded, color: Colors.white70, size: 72),
          SizedBox(height: 14),
          Text(
            'Camera is off',
            style: TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w600,
            ),
          ),
          SizedBox(height: 6),
          Text(
            'Use the top-right button to restart AR.',
            style: TextStyle(color: Colors.white54, fontSize: 13),
          ),
        ],
      ),
    );
  }
}
