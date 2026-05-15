import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:get_it/get_it.dart';
import 'package:permission_handler/permission_handler.dart';

import 'package:active/features/ar_experience/data/services/ar_geospatial_controller.dart';
import 'package:active/features/ar_experience/data/services/ar_session_service.dart';
import 'package:active/features/ar_experience/presentation/widgets/ar_geospatial_view.dart';
import 'package:active/features/ar_experience/presentation/widgets/ar_mini_map.dart';
import 'package:active/features/ar_experience/presentation/widgets/ar_power_saver_wrapper.dart';
import 'package:active/features/ar_experience/presentation/widgets/vps_unavailable_dialog.dart';
import 'package:active/features/ar_experience/data/services/place_details_service.dart';
import 'package:active/features/ar_experience/presentation/controllers/active_pois_provider.dart';
import 'package:active/features/ar_experience/presentation/controllers/ar_experience_provider.dart';
import 'package:active/features/ar_experience/presentation/controllers/camera_tilt_provider.dart';
import 'package:active/features/ar_experience/presentation/widgets/ar_poi_info_card.dart';
import 'package:active/features/main_companion/domain/models/chat_message.dart';
import 'package:active/features/main_companion/presentation/controllers/main_companion_message_controller.dart';
import 'package:active/features/main_companion/presentation/controllers/main_companion_providers.dart';

import 'package:active/features/navigation/presentation/controllers/active_route_provider.dart';
import 'package:active/features/main_companion/presentation/pages/main_companion_chat_page.dart';
import 'package:active/features/main_companion/presentation/widgets/ar_overlay_wrapper.dart';
import 'package:active/features/main_companion/presentation/widgets/companion_input_bar.dart';
import 'package:active/features/main_companion/presentation/widgets/mention_text_editing_controller.dart';
import 'package:active/features/main_companion/presentation/widgets/status_bar_pill.dart';
import 'package:active/features/places/presentation/widgets/nearby_places_sheet.dart';
import 'package:active/features/voice/presentation/controllers/tts_provider.dart';
import 'package:active/features/voice/presentation/controllers/voice_provider.dart';
import 'package:active/core/theme/neo_theme.dart';
import 'package:active/features/profile/presentation/providers/profile_providers.dart';
import 'package:active/core/constants/routes.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';

/// Light status-bar content (white clock, battery, signal) over the AR feed.
const SystemUiOverlayStyle _mainCompanionSystemUiOverlayStyle =
    SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  statusBarBrightness: Brightness.dark,
  statusBarIconBrightness: Brightness.light,
  systemNavigationBarColor: Colors.transparent,
  systemNavigationBarIconBrightness: Brightness.light,
);

class MainCompanionScreen extends ConsumerStatefulWidget {
  const MainCompanionScreen({super.key});

  @override
  ConsumerState<MainCompanionScreen> createState() =>
      _MainCompanionScreenState();
}

class _MainCompanionScreenState extends ConsumerState<MainCompanionScreen>
    with WidgetsBindingObserver {
  // Per-State GlobalKey for the ARKit platform view.
  //
  // Previously this was `static final` so the same key survived State
  // dispose/recreate cycles. That made `Duplicate GlobalKey detected in
  // widget tree` crashes inevitable: if Flutter ever had to rebuild the
  // screen mid-frame (e.g. after a Riverpod error aborted a build pass,
  // see [_onTiltSuspendEnd]), the same static key ended up attached to both
  // the half-torn-down sub-tree and the new one.
  //
  // An instance `final` is enough — Flutter's normal reconciliation already
  // keeps the ARGeospatialView's Element stable across rebuilds as long as
  // its position in the parent `Stack` and its widget type are unchanged.
  // The key is here so the [ArPowerSaverWrapper]'s `Offstage` swap doesn't
  // confuse the Element type at this slot.
  final GlobalKey _arViewKey = GlobalKey();

  late final ArSessionService _arSessionService;
  late final dynamic _voiceNotifier;

  StreamSubscription<String>? _nodeTapSub;
  StreamSubscription<VpsStatusEvent>? _vpsBlockSub;
  late final MentionTextEditingController _mainComposerController;
  bool _showMainComposer = false;

  // True while the chat page is on top of the Navigator stack. Used to prevent
  // the main-screen voice listener from scheduling a send that duplicates the
  // one the chat page's own listener already schedules.
  bool _isChatPageOpen = false;

  Timer? _proactiveMonitorTimer;
  bool _proactiveCheckInProgress = false;

  // Holds the controller that arrived via onViewCreated before camera
  // permission was granted, so we can initialise it once permission is given.
  ARGeospatialController? _pendingController;

  // True once onViewCreated has fired at least once. The platform view is
  // kept in the tree across pause/resume (via [Offstage] inside
  // [ArPowerSaverWrapper]) and shares the same [_arViewKey], so its Element
  // is reused and onViewCreated typically only fires once per State instance.
  // This flag lets a resume create a fresh controller rather than waiting on
  // a callback that won't be re-emitted.
  bool _nativeViewEverCreated = false;

  bool _isArActive = false;
  bool _isArViewReady = false;
  bool _permissionDenied = false;
  bool _hasShownVpsBlockingDialogThisSession = false;

  // ── POI info card state ───────────────────────────────────────────────────
  bool _showPoiCard = false;
  bool _loadingDetails = false;
  PlaceDetails? _poiDetails;
  double _poiCardExitDirection = 1.0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _arSessionService = GetIt.instance<ArSessionService>();
    _voiceNotifier = ref.read(voiceControllerNotifierProvider.notifier);
    _mainComposerController = MentionTextEditingController();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _requestCameraAndStartAr();
      _startProactiveMonitor();
    });

    // Listen for AR node taps and show the POI info card.
    _nodeTapSub = _arSessionService.nodeTaps.listen(_onArNodeTapped);
    _vpsBlockSub = _arSessionService.vpsBlockStream.listen(_onVpsBlockEvent);
  }

  void _startProactiveMonitor() {
    _proactiveMonitorTimer = Timer.periodic(
      const Duration(minutes: 5),
      (_) => _fireProactiveCheck(),
    );
  }

  Future<void> _fireProactiveCheck() async {
    if (_proactiveCheckInProgress) return;
    if (_isChatPageOpen) return;
    if (ref.read(isGuestProvider)) return;
    if (ref.read(appAuthStateProvider) != AppAuthState.authenticated) return;

    _proactiveCheckInProgress = true;
    try {
      await MainCompanionMessageController.sendMessage(
        ref: ref,
        text: '__monitor__',
        modality: 'auto',
      );
    } finally {
      _proactiveCheckInProgress = false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _proactiveMonitorTimer?.cancel();
    _nodeTapSub?.cancel();
    _vpsBlockSub?.cancel();

    final voiceNotifier = _voiceNotifier;
    final ttsNotifier = ref.read(ttsProvider.notifier);
    final arNotifier = ref.read(arExperienceNotifierProvider.notifier);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      voiceNotifier.reset();
      ttsNotifier.stop().ignore();
      arNotifier.reset();
    });

    _mainComposerController.dispose();

    PlaceDetailsService.clearCache();
    _arSessionService.dispose();

    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.inactive:
        // App going to background or interrupted — pause AR to stop camera
        if (_isArActive) {
          _pauseAr();
        }
        break;
      case AppLifecycleState.resumed:
        // App returning to foreground — only resume if AR was active before
        // The flag check prevents auto-resuming when user had manually turned off AR
        if (!_isArActive && !_permissionDenied) {
          _resumeAr();
        }
        break;
      case AppLifecycleState.detached:
      case AppLifecycleState.hidden:
        break;
    }
  }

  Future<void> _handleMainComposerSend(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    final mention = _mainComposerController.mention;
    final placeId = (mention != null && trimmed.startsWith(mention.trimRight()))
        ? _mainComposerController.placeId
        : null;
    _mainComposerController.clear();
    _mainComposerController.clearMention();
    if (mounted) setState(() => _showMainComposer = false);
    await MainCompanionMessageController.sendMessage(
      ref: ref,
      text: trimmed,
      mention: mention,
      placeId: placeId,
    );
  }

  // ── AR node tap → fetch + show card ──────────────────────���───────────────

  void _onArNodeTapped(String nodeName) {
    debugPrint('[AR] Node tapped: $nodeName');
    if (!mounted) return;

    // Seed the card instantly from the in-memory / Hive-cached ArPoi.
    // Background enrichment from _enrichNearbyHours already populates
    // weekday hours before the user taps, so no secondary fetch is needed.
    final livePoi = _arSessionService.activePoiById(nodeName);
    if (livePoi == null) return;

    setState(() {
      _showPoiCard = true;
      _loadingDetails = false;
      _poiDetails = PlaceDetails(
        name: livePoi.name,
        types: livePoi.types,
        rating: livePoi.rating,
        userRatingsTotal: livePoi.userRatingsTotal,
        isOpen: livePoi.openNow,
        placeId: livePoi.placeId,
        priceLevel: livePoi.priceLevel,
        openingWeekdayText: livePoi.openingWeekdayText,
        crowdLevel: livePoi.estimatedCrowdLevel,
      );
    });
    ref.read(activePOICardProvider.notifier).state = _poiDetails;
  }

  void _closePoiCard() {
    setState(() {
      _showPoiCard = false;
      _poiDetails = null;
      _loadingDetails = false;
    });
    ref.read(activePOICardProvider.notifier).state = null;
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
    final result = await showVpsUnavailableDialog();

    if (!mounted) return;
    if (result == VpsUnavailableDialogResult.exitAr) {
      await _pauseAr();
    }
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
    // Guard the "initializing" pill so it cannot persist if ARKit/Geospatial
    // stalls (e.g. weak VPS, no signal). The camera feed is already visible —
    // we just need to clear the small pill so the user isn't misled.
    await _arSessionService
        .onControllerReady(controller)
        .timeout(const Duration(seconds: 6), onTimeout: () {});
    if (!mounted) return;
    setState(() => _isArViewReady = true);
  }

  void _showGuestWarning() {
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          'Please log in to use this feature.',
          style: GoogleFonts.spaceGrotesk(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: NeoColors.white,
            letterSpacing: 0.1,
          ),
          textAlign: TextAlign.center,
        ),
        backgroundColor: NeoColors.black,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: const BorderSide(color: NeoColors.limeYellow, width: 1.5),
        ),
        margin: const EdgeInsets.fromLTRB(24, 0, 24, 96),
        duration: const Duration(seconds: 4),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        elevation: 0,
      ),
    );
  }

  Future<void> _openProfilePage() async {
    if (ref.read(isGuestProvider)) {
      ref.read(isGuestProvider.notifier).state = false;
      return;
    }
    final wasArActive = _isArActive;
    if (wasArActive) {
      await _pauseAr();
    }
    if (!mounted) return;
    await Navigator.pushNamed(context, Routes.userProfile);
    if (wasArActive && mounted) {
      _resumeAr();
    }
  }

  Future<void> _openChatPage({PlaceDetails? initialPlace}) async {
    if (ref.read(isGuestProvider)) {
      _showGuestWarning();
      return;
    }
    // Clear the unread-response badge the instant the user navigates to chat.
    ref.read(hasUnreadResponseProvider.notifier).state = false;
    final wasArActive = _isArActive;
    if (wasArActive) {
      await _pauseAr();
    }
    if (!mounted) return;
    _isChatPageOpen = true;
    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => MainCompanionChatPage(initialPlace: initialPlace),
      ),
    );
    _isChatPageOpen = false;
    if (wasArActive && mounted) {
      _resumeAr();
    }
  }

  void _onSpeak() {
    if (ref.read(isGuestProvider)) {
      _showGuestWarning();
      return;
    }
    _injectActivePOIMention();
    ref.read(voiceControllerNotifierProvider.notifier).startTapToTalk();
  }

  void _injectActivePOIMention() {
    final activePoi = ref.read(activePOICardProvider);
    if (activePoi != null) {
      _mainComposerController.setMention(
        '@${activePoi.name} ',
        id: activePoi.placeId ?? '',
      );
      if (mounted) setState(() => _showMainComposer = true);
    }
  }

  void _onAskAIFromPoiCard() {
    final place = _poiDetails;
    _closePoiCard();
    _openChatPage(initialPlace: place);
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

  // ── Tilt-based camera suspend ─────────────────────────────────────────────
  //
  // The accelerometer in [ArPowerSaverWrapper] tracks gravity along the
  // device's Y axis. Pitching the phone forward past the suspend threshold
  // for the wrapper's debounce window fires [_onTiltSuspendStart]; raising
  // it back upright past the (higher) resume threshold fires
  // [_onTiltSuspendEnd]. The asymmetric thresholds give us the hysteresis
  // band that prevents flicker at the boundary.

  Future<void> _onTiltSuspendStart() async {
    if (!mounted) return;
    // Pause the camera hardware to stop the green iOS indicator
    // MUST await to ensure hardware actually pauses before continuing
    await _arSessionService.pauseCameraHardware();
    debugPrint('[MainCompanion] Camera hardware paused - green dot should be OFF');
    // Mark the AR pipeline as paused so accuracy-poll / placement logic in
    // [ArSessionService] doesn't burn cycles while the lens is at the floor.
    _arSessionService.updateTrackingState('paused');
    // Provider mutation must land *after* the current build pass: this
    // callback can be reached synchronously from
    // [ArPowerSaverWrapper.didUpdateWidget] → [_forceExitPowerSave], which
    // runs inside Flutter's build phase. Mutating a Riverpod provider in
    // that window throws `Tried to modify a provider while the widget tree
    // was building`, which then cascades into a `Duplicate GlobalKey`
    // exception when the framework retries the aborted sub-tree.
    _setCameraTiltSuspended(true);
  }

  Future<void> _onTiltSuspendEnd() async {
    if (!mounted) return;
    // Only resume "normal" tracking if AR is actually still meant to be on —
    // when the user manually toggled AR off mid-suspend, leave the session in
    // its [_arSessionService.pause()]-set state.
    if (_isArActive) {
      // Resume the camera hardware
      // MUST await to ensure hardware actually resumes
      await _arSessionService.resumeCameraHardware();
      debugPrint('[MainCompanion] Camera hardware resumed - green dot should be ON');
      _arSessionService.updateTrackingState('normal');
    }
    // Defer for the same reason documented in [_onTiltSuspendStart].
    _setCameraTiltSuspended(false);
  }

  /// Defers the [cameraTiltSuspendedProvider] write to the next frame so it
  /// never lands during a build phase. Coalesces against [mounted] so a state
  /// dispose between scheduling and firing doesn't touch the provider.
  void _setCameraTiltSuspended(bool value) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final notifier = ref.read(cameraTiltSuspendedProvider.notifier);
      if (notifier.state == value) return;
      notifier.state = value;
    });
  }

  Future<void> _openNearbyPlaces() async {
    // The sheet reads from [filteredDiscoveredPoisProvider], which surfaces
    // every POI in the current 500 m discovery set and hosts the global
    // category chips — no separate Places fetch needed.
    await NearbyPlacesSheet.show(context);
  }

  /// Handles every outbound user message — typed or transcribed.
  ///
  /// [modality] is `'voice'` when called from the STT auto-send timer and
  /// `'text'` (default) when called from the keyboard send button.
  ///
  /// Flow:
  /// 1. Append the user message to [chatMessagesProvider] and a streaming
  @override
  Widget build(BuildContext context) {
    final keyboardInset = MediaQuery.of(context).viewInsets.bottom;
    final composerBottomOffset = keyboardInset > 72 ? keyboardInset : 72.0;
    final isCalculatingSafetyRoute =
        ref.watch(isCalculatingSafetyRouteProvider);
    final routeRequestStatus = ref.watch(routeRequestStatusProvider);
    final isSafetyRouting = ref.watch(safetyRoutingProvider);
    final isRouteLoading =
        isCalculatingSafetyRoute ||
        routeRequestStatus == RouteRequestStatus.loading;
    final activeRoute = ref.watch(activeRouteProvider);
    // Only treat a loading state as "show map" when safety routing is on —
    // non-safety fetches are fast enough that we don't need the map overlay.
    final showArMiniMap =
        (isRouteLoading && isSafetyRouting) ||
        (activeRoute?.polylinePoints.isNotEmpty ?? false);
    final showFullScreenMap = !_isArActive && showArMiniMap;

    // Voice transcript → send via the same Riverpod path as the Chat Screen.
    // Guard: when the chat page is open it handles the transcript itself, so
    // suppress this listener to prevent a duplicate message being sent.
    ref.listen<VoiceState>(voiceControllerNotifierProvider, (_, next) {
      if (next is VoiceStateTranscribed && !_isChatPageOpen) {
        final transcript = next.transcript.text.trim();
        if (transcript.isEmpty) return;
        final existingMention = _mainComposerController.mention;
        _mainComposerController.text = existingMention != null
            ? '$existingMention$transcript'
            : transcript;
        _mainComposerController.selection = TextSelection.fromPosition(
          TextPosition(offset: _mainComposerController.text.length),
        );
        if (mounted) setState(() => _showMainComposer = true);
        _voiceNotifier.reset();
      }
    });

    // Badge: lights up the Chat nav-button when an AI reply finishes
    // streaming while the user is on this screen (not in the Chat page).
    ref.listen<List<ChatMessage>>(chatMessagesProvider, (prev, next) {
      if (prev == null || prev.isEmpty || next.isEmpty) return;
      final last = next.last;
      if (last.role != ChatRole.assistant ||
          last.isStreaming ||
          last.text.isEmpty) {
        return;
      }
      final prevIdx = prev.indexWhere((m) => m.id == last.id);
      if (prevIdx >= 0 && prev[prevIdx].isStreaming) {
        ref.read(hasUnreadResponseProvider.notifier).state = true;
      }
    });

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: _mainCompanionSystemUiOverlayStyle,
      child: Scaffold(
        resizeToAvoidBottomInset: false,
      // Companion UI stacks on the AR feed. Hybrid AR status sits in the same
      // [Stack] as the POI card but **before** it so the POI layer paints on top.
      body: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        behavior: HitTestBehavior.translucent,
        child: ArOverlayWrapper(
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Always in the tree with a static GlobalKey so the native ARKit
              // view is never torn down between pause/resume cycles.
              //
              // [ArPowerSaverWrapper] watches the accelerometer and, when the
              // phone tilts forward / down past its hysteresis band for a 1 s
              // debounce window, Offstage-hides this AR view and fades in a
              // "Power Saver" overlay. Other chrome below in the stack
              // (status pill, mini-map, nav bar, POI card) still paints on
              // top, so the rest of the screen stays interactive. When the
              // small mini-map is visible, the overlay card lifts so it does
              // not sit under the map.
              //
              // The wrapper's `enabled` is tied to [_isArActive] so the
              // sensor stream is automatically released when the user turns
              // AR off.
              ArPowerSaverWrapper(
                enabled: _isArActive,
                liftContentForSmallMiniMap:
                    showArMiniMap && !showFullScreenMap,
                onPowerSaveStart: _onTiltSuspendStart,
                onPowerSaveEnd: _onTiltSuspendEnd,
                child: ARGeospatialView(
                  key: _arViewKey,
                  onViewCreated: _onARGeospatialViewCreated,
                ),
              ),

              // Overlay a placeholder when the camera is not active.
              // The mini-map (later in the Stack) renders on top of this
              // placeholder so it stays fully visible and usable.
              if (!_isArActive && !showArMiniMap)
                _permissionDenied
                    ? _PermissionStateView(
                        permissionDenied: _permissionDenied,
                        onRetryPressed: _requestCameraAndStartAr,
                        onOpenSettingsPressed: () async {
                          await openAppSettings();
                        },
                      )
                    : const _CameraOffPlaceholder(),

              // ── Small mini-map — anchored above the nav bar when navigation
              // is active and the camera is on. Restored to a direct Positioned
              // so it never interferes with swipe gestures on the rest of the
              // screen.
              if (showArMiniMap && !showFullScreenMap)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 86,
                  child: SafeArea(
                    top: false,
                    child: Center(
                      child: ArMiniMap(
                        isCalculatingSafetyRoute: isRouteLoading,
                      ),
                    ),
                  ),
                ),

              // ── Full-screen map — fades in when navigation is active and
              // the camera is off. Separate Positioned.fill so it never sits
              // in the tree while the camera is on (no hit-test interference).
              if (showFullScreenMap)
                Positioned(
                  // Leave room at the top for the status pill + top strip.
                  // SafeArea top inset + 8 padding + pill height (≈36) + 8 gap
                  // + strip height (≈44) = we let the map start at top:0 but
                  // the strip floats above it via the Positioned below.
                  top: 0,
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: ArMiniMap(
                    isFullScreen: true,
                    showTopStrip: false,
                    isCalculatingSafetyRoute: isRouteLoading,
                    recenterBottomOffset:
                        86 + MediaQuery.of(context).padding.bottom + 8,
                    recenterRightOffset: 16,
                  ),
                ),

              // Status pill + top strip — always on top of the map.
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const StatusBarPill(),
                        if (showFullScreenMap) ...[
                          const SizedBox(height: 8),
                          // Show the calculating bar while loading, or the ETA
                          // strip once the route is calculated.
                          Center(
                            child: _FullScreenMapTopStrip(
                              isRouteLoading: isRouteLoading &&
                                  ref.watch(safetyRoutingProvider),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),

              Positioned(
                top: 12,
                right: 16,
                child: SafeArea(
                  bottom: false,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      _NeoProfileIconButton(
                        size: 38,
                        onProfileTap: _openProfilePage,
                      ),
                      const SizedBox(height: 12),
                      const _MuteIconButton(size: 38),
                    ],
                  ),
                ),
              ),

              Positioned(
                left: 0,
                right: 0,
                bottom: composerBottomOffset,
                child: SafeArea(
                  top: false,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    child: _showMainComposer
                        ? CompanionInputBar(
                            key: const ValueKey('main_companion_composer'),
                            controller: _mainComposerController,
                            onSend: _handleMainComposerSend,
                            onStop: () =>
                                MainCompanionMessageController.stopCurrentResponse(
                                  ref,
                                ),
                            chatMode: true,
                            onMicActivated: _injectActivePOIMention,
                            onDismiss: () {
                              FocusScope.of(context).unfocus();
                              _mainComposerController.clear();
                              _mainComposerController.clearMention();
                              if (mounted) {
                                setState(() => _showMainComposer = false);
                              }
                            },
                          )
                        : const SizedBox.shrink(),
                  ),
                ),
              ),

              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: SafeArea(
                  top: false,
                  child: _NeoNavBar(
                    isArActive: _isArActive,
                    isSpeaking:
                        ref.watch(voiceControllerNotifierProvider)
                            is VoiceStateListening,
                    hasUnread: ref.watch(hasUnreadResponseProvider),
                    onArToggle: _toggleCameraFeed,
                    onPlaces: _openNearbyPlaces,
                    onChat: _openChatPage,
                    onSpeak: _onSpeak,
                  ),
                ),
              ),

              if (_isArActive && !_isArViewReady)
                const Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: EdgeInsets.only(top: 56),
                      child: _ArInitializingPill(),
                    ),
                  ),
                ),

              // ── Hybrid AR status (satellite) — below POI card in z-order ──
              Positioned(
                top: MediaQuery.of(context).padding.top + 12,
                left: 16,
                child: HybridArStatusPill(arSessionService: _arSessionService),
              ),

              // ── Debug: mock POI button (kDebugMode only) ──────────────────
              /*
              if (kDebugMode)
                Positioned(
                  bottom: 160,
                  right: 16,
                  child: SafeArea(
                    top: false,
                    child: GestureDetector(
                      onTap: () {
                        const mock = PlaceDetails(
                          name: 'Mock Café',
                          placeId: 'mock_place_id_001',
                          types: ['cafe'],
                        );
                        setState(() {
                          _showPoiCard = true;
                          _loadingDetails = false;
                          _poiDetails = mock;
                        });
                        ref.read(activePOICardProvider.notifier).state = mock;
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          border: Border.all(color: Colors.black, width: 2),
                          borderRadius: BorderRadius.circular(8),
                          boxShadow: const [
                            BoxShadow(
                              offset: Offset(3, 3),
                              color: Colors.black,
                            ),
                          ],
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.bug_report, size: 14),
                            SizedBox(width: 4),
                            Text(
                              'MOCK POI',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              */

              // ── POI Info Card — enters from top, exits downward when hidden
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
                    offset: _showPoiCard
                        ? Offset.zero
                        : Offset(0, _poiCardExitDirection),
                    duration: const Duration(milliseconds: 280),
                    curve: Curves.easeOutCubic,
                    child: AnimatedOpacity(
                      opacity: _showPoiCard ? 1.0 : 0.0,
                      duration: const Duration(milliseconds: 200),
                      child: ArPoiInfoCard(
                        details: _poiDetails,
                        isLoading: _loadingDetails,
                        isVisible: _showPoiCard,
                        onSwipeDismiss: (direction) {
                          _poiCardExitDirection = direction;
                        },
                        onClose: _closePoiCard,
                        onAskAI: _onAskAIFromPoiCard,
                      ),
                    ),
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
}

// ═══════════════════════════════════════════════════════════════════════════
// Neo-Brutalist UI widgets for MainCompanionScreen
// ═══════════════════════════════════════════════════════════════════════════

class _NeoProfileIconButton extends ConsumerStatefulWidget {
  const _NeoProfileIconButton({
    required this.size,
    required this.onProfileTap,
  });

  final double size;
  final VoidCallback onProfileTap;

  @override
  ConsumerState<_NeoProfileIconButton> createState() =>
      _NeoProfileIconButtonState();
}

class _NeoProfileIconButtonState extends ConsumerState<_NeoProfileIconButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final sessionAsync = ref.watch(authStateProvider);
    final isGuest = ref.watch(isGuestProvider);
    final profile = ref.watch(profileProvider);

    void handleProfileTap() {
      if (isGuest) {
        ref.read(isGuestProvider.notifier).state = false;
        return;
      }
      widget.onProfileTap();
    }

    return sessionAsync.when(
      data: (session) {
        final isLoggedIn = session != null;
        final initials = _initialsFromSession(session);
        final imageUrl = profile.profileImageUrl?.trim() ?? '';
        final hasImage = imageUrl.isNotEmpty;

        Widget avatarContent;
        if (!isLoggedIn) {
          avatarContent = Icon(
            isGuest ? Icons.person_off_outlined : Icons.person_outline_rounded,
            size: widget.size * 0.5,
            color: Colors.white,
          );
        } else if (hasImage) {
          avatarContent = ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.network(
              imageUrl,
              fit: BoxFit.cover,
              width: widget.size - 6,
              height: widget.size - 6,
              errorBuilder: (_, __, ___) => _buildInitialsBox(initials),
            ),
          );
        } else {
          avatarContent = _buildInitialsBox(initials);
        }

        return GestureDetector(
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) {
            setState(() => _pressed = false);
            handleProfileTap();
          },
          onTapCancel: () => setState(() => _pressed = false),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 80),
            width: widget.size,
            height: widget.size,
            decoration: _neoOverlayChromeDecoration(pressed: _pressed),
            transform: _pressed
                ? Matrix4.translationValues(1.5, 1.5, 0)
                : Matrix4.identity(),
            child: Center(child: avatarContent),
          ),
        );
      },
      loading: () => AnimatedContainer(
        duration: const Duration(milliseconds: 80),
        width: widget.size,
        height: widget.size,
        decoration: _neoOverlayChromeDecoration(pressed: _pressed),
        child: Center(
          child: SizedBox(
            width: widget.size * 0.5,
            height: widget.size * 0.5,
            child: const CircularProgressIndicator(
              strokeWidth: 2,
              color: Colors.white,
            ),
          ),
        ),
      ),
      error: (_, __) => GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) {
          setState(() => _pressed = false);
          handleProfileTap();
        },
        onTapCancel: () => setState(() => _pressed = false),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 80),
          width: widget.size,
          height: widget.size,
          decoration: _neoOverlayChromeDecoration(pressed: _pressed),
          transform: _pressed
              ? Matrix4.translationValues(1.5, 1.5, 0)
              : Matrix4.identity(),
          child: Center(
            child: Icon(
              Icons.person_outline_rounded,
              size: widget.size * 0.5,
              color: Colors.white,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInitialsBox(String initials) {
    return Container(
      width: widget.size - 6,
      height: widget.size - 6,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Center(
        child: Text(
          initials,
          style: TextStyle(
            fontSize: widget.size * 0.3,
            fontWeight: FontWeight.w700,
            color: Theme.of(context).colorScheme.onPrimaryContainer,
          ),
        ),
      ),
    );
  }

  String _initialsFromSession(Session? session) {
    final email = session?.user.email?.trim() ?? '';
    if (email.isEmpty) return 'A';
    final namePart = email.split('@').first;
    if (namePart.isEmpty) return 'A';

    final parts = namePart
        .replaceAll(RegExp(r'[^a-zA-Z0-9 ]'), ' ')
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .toList(growable: false);

    if (parts.isEmpty) return namePart.substring(0, 1).toUpperCase();
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts.first.substring(0, 1) + parts.last.substring(0, 1))
        .toUpperCase();
  }
}

BoxDecoration _neoOverlayChromeDecoration({required bool pressed}) {
  return BoxDecoration(
    color: Colors.black.withValues(alpha: 0.42),
    borderRadius: BorderRadius.circular(10),
    border: Border.all(color: Colors.white, width: 2),
    boxShadow: pressed
        ? const [
            BoxShadow(
              color: NeoColors.black,
              offset: Offset(1.5, 1.5),
              blurRadius: 0,
            ),
          ]
        : const [
            BoxShadow(
              color: NeoColors.black,
              offset: Offset(3, 3),
              blurRadius: 0,
            ),
          ],
  );
}

/// Standalone mute / unmute button positioned below the profile avatar.
///
/// Solid white neo tile with black border so it reads clearly over the camera.
class _MuteIconButton extends ConsumerStatefulWidget {
  const _MuteIconButton({required this.size});

  final double size;

  @override
  ConsumerState<_MuteIconButton> createState() => _MuteIconButtonState();
}

class _MuteIconButtonState extends ConsumerState<_MuteIconButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final muted = ref.watch(ttsMutedProvider);

    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        final newMuted = !muted;
        ref.read(ttsMutedProvider.notifier).state = newMuted;
        ref.read(ttsProvider.notifier).toggleMute(newMuted).ignore();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 80),
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: NeoColors.black, width: 2),
          boxShadow: _pressed
              ? const [
                  BoxShadow(
                    color: NeoColors.black,
                    offset: Offset(1.5, 1.5),
                    blurRadius: 0,
                  ),
                ]
              : const [
                  BoxShadow(
                    color: NeoColors.black,
                    offset: Offset(3, 3),
                    blurRadius: 0,
                  ),
                ],
        ),
        transform: _pressed
            ? Matrix4.translationValues(1.5, 1.5, 0)
            : Matrix4.identity(),
        child: Center(
          child: Icon(
            muted ? Icons.volume_off_outlined : Icons.volume_up_outlined,
            size: widget.size * 0.5,
            color: NeoColors.black,
          ),
        ),
      ),
    );
  }
}

/// Floating neo-brutalist navigation bar displayed above the companion input.
///
/// Layout: 4 equal tabs — Chat · AR · Places · Speak
///   • Chat   → lime-yellow pill (always "selected" on the main companion screen)
///   • AR     → pastelmint pill when AR is active
///   • Places → opens the nearby-places sheet
///   • Speak  → tap-to-talk; coral-red pill while [isSpeaking] is true
class _NeoNavBar extends StatelessWidget {
  const _NeoNavBar({
    required this.isArActive,
    required this.isSpeaking,
    required this.hasUnread,
    required this.onArToggle,
    required this.onPlaces,
    required this.onChat,
    required this.onSpeak,
  });

  final bool isArActive;
  final bool isSpeaking;
  final bool hasUnread;
  final VoidCallback onArToggle;
  final VoidCallback onPlaces;
  final VoidCallback onChat;
  final VoidCallback onSpeak;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: NeoColors.black, width: 2),
          boxShadow: const [
            BoxShadow(
              color: NeoColors.black,
              offset: Offset(4, 4),
              blurRadius: 0,
            ),
          ],
        ),
        child: Row(
          children: [
            Expanded(
              child: _NavItem(
                icon: Icons.chat_bubble_outline_rounded,
                label: 'Chat',
                selected: true,
                selectedColor: NeoColors.limeYellow,
                hasBadge: hasUnread,
                onTap: onChat,
              ),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: _NavItem(
                icon: isArActive
                    ? Icons.videocam_rounded
                    : Icons.videocam_off_rounded,
                label: 'AR',
                selected: isArActive,
                selectedColor: NeoColors.pastelmint,
                onTap: onArToggle,
              ),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: _NavItem(
                icon: Icons.place_outlined,
                label: 'Places',
                selected: false,
                selectedColor: NeoColors.limeYellow,
                onTap: onPlaces,
              ),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: _NavItem(
                icon: isSpeaking ? Icons.mic_rounded : Icons.mic_none_rounded,
                label: 'Speak',
                selected: isSpeaking,
                selectedColor: NeoColors.coral,
                onTap: onSpeak,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Individual navigation tab inside [_NeoNavBar].
/// Selected state renders a filled pill with [selectedColor] background.
class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.selectedColor = NeoColors.limeYellow,
    this.hasBadge = false,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color selectedColor;
  final bool hasBadge;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: double.infinity,
        height: 50,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? selectedColor : NeoColors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: NeoColors.black,
            width: selected ? 2.0 : 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: NeoColors.black,
              offset: selected ? const Offset(3, 3) : const Offset(2, 2),
              blurRadius: 0,
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Icon wrapped in a Stack so the unread badge can float at
            // the top-right corner without affecting layout metrics.
            Stack(
              clipBehavior: Clip.none,
              children: [
                Icon(icon, size: 19, color: NeoColors.black),
                Positioned(
                  top: -4,
                  right: -5,
                  child: AnimatedScale(
                    scale: hasBadge ? 1.0 : 0.0,
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.elasticOut,
                    child: Container(
                      width: 9,
                      height: 9,
                      decoration: BoxDecoration(
                        color: const Color(0xFFFF3B30),
                        shape: BoxShape.circle,
                        border: Border.all(color: NeoColors.black, width: 1.5),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.spaceGrotesk(
                fontSize: 9.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: NeoColors.black,
                height: 1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ───────────────────────────────────────────────────────────────────────────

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

/// Small top-center pill shown while AR initializes. Scoped rigorously: the
/// `BackdropFilter` lives inside a `ClipRRect` so the SaveLayer is bounded to
/// the pill's rounded rectangle and never dims the full camera feed.
class _ArInitializingPill extends StatelessWidget {
  const _ArInitializingPill();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.8,
                    color: Colors.white,
                  ),
                ),
                SizedBox(width: 10),
                Text(
                  'Initializing AR…',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.3,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Top strip shown above the full-screen map when the camera is off.
///
/// Mirrors the logic inside [ArMiniMap]'s own top-strip but rendered
/// outside the map so it paints over the status bar area correctly.
/// Shows [SafetyRouteCalculatingBar] while a route is loading, and a
/// compact ETA pill once the route is calculated.
class _FullScreenMapTopStrip extends ConsumerWidget {
  const _FullScreenMapTopStrip({required this.isRouteLoading});

  final bool isRouteLoading;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final route = ref.watch(activeRouteProvider);
    final hasRoute =
        route != null && route.polylinePoints.length >= 2;

    if (isRouteLoading) {
      return SafetyRouteCalculatingBar(
        onCancel: () => ref.read(activeRouteProvider.notifier).clear(),
      );
    }

    if (!hasRoute) return const SizedBox.shrink();

    final distanceMeters = route.distanceMeters;
    final durationMinutes = (route.durationSeconds / 60).round();
    final distanceLabel = distanceMeters < 1000
        ? '$distanceMeters m'
        : '${(distanceMeters / 1000).toStringAsFixed(1)} km';
    final durationLabel =
        durationMinutes < 1 ? '<1 min' : '$durationMinutes min';
    final name = route.destinationName?.trim() ?? '';
    final hasName = name.isNotEmpty;

    return Container(
      constraints: const BoxConstraints(maxWidth: 280),
      padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
      decoration: BoxDecoration(
        color: NeoColors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: NeoColors.black, width: 2),
        boxShadow: const [
          BoxShadow(
            color: NeoColors.black,
            offset: Offset(4, 4),
            blurRadius: 0,
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: NeoColors.limeYellow,
              borderRadius: BorderRadius.circular(7),
              border: Border.all(color: NeoColors.black, width: 1.5),
            ),
            child: const Icon(
              Icons.directions_walk_rounded,
              size: 13,
              color: NeoColors.black,
            ),
          ),
          const SizedBox(width: 9),
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (hasName)
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.spaceGrotesk(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: NeoColors.black,
                      height: 1.2,
                    ),
                  ),
                Text(
                  '$distanceLabel · $durationLabel',
                  style: GoogleFonts.spaceGrotesk(
                    fontSize: hasName ? 11 : 12,
                    fontWeight: FontWeight.w600,
                    color: hasName
                        ? NeoColors.textSecondary
                        : NeoColors.black,
                    height: 1.2,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _FullScreenMapCloseButton(
            onTap: () => ref.read(activeRouteProvider.notifier).clear(),
          ),
        ],
      ),
    );
  }
}

class _FullScreenMapCloseButton extends StatefulWidget {
  const _FullScreenMapCloseButton({required this.onTap});
  final VoidCallback onTap;

  @override
  State<_FullScreenMapCloseButton> createState() =>
      _FullScreenMapCloseButtonState();
}

class _FullScreenMapCloseButtonState
    extends State<_FullScreenMapCloseButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 80),
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          color: NeoColors.white,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: NeoColors.black, width: 1.5),
          boxShadow: [
            BoxShadow(
              color: NeoColors.black,
              offset: _pressed ? const Offset(1, 1) : const Offset(2.5, 2.5),
              blurRadius: 0,
            ),
          ],
        ),
        transform: _pressed
            ? Matrix4.translationValues(1.5, 1.5, 0)
            : Matrix4.identity(),
        child: const Icon(Icons.close_rounded, size: 13, color: NeoColors.black),
      ),
    );
  }
}

/// Camera-off state for the Main Companion Screen.
///
/// Displays a neo-brutalist card centred on a dark background. Use the
/// AR toggle in the nav bar to re-enable the camera feed.
class _CameraOffPlaceholder extends StatelessWidget {
  const _CameraOffPlaceholder();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF1A1A1E), Color(0xFF070709)],
        ),
      ),
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(
        horizontal: NeoDimensions.arStateCardOuterHorizontalPadding,
      ),
      child: SizedBox(
        width: NeoDimensions.arStateCardWidth(context),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: NeoDimensions.arStateCardInnerHorizontalPadding,
            vertical: NeoDimensions.arStateCardInnerVerticalPadding,
          ),
          decoration: BoxDecoration(
            color: NeoColors.chatBackground,
            borderRadius: BorderRadius.circular(
              NeoDimensions.arStateCardBorderRadius,
            ),
            border: Border.all(color: NeoColors.black, width: 2),
            boxShadow: const [
              BoxShadow(
                color: NeoColors.black,
                offset: NeoDimensions.arStateCardBoxShadowOffset,
                blurRadius: 0,
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Camera-off icon in a dark rounded container
              Container(
                width: NeoDimensions.arStateCardIconCellSize,
                height: NeoDimensions.arStateCardIconCellSize,
                decoration: BoxDecoration(
                  color: const Color(0xFF1A1A1E),
                  borderRadius: BorderRadius.circular(
                    NeoDimensions.arStateCardIconCellRadius,
                  ),
                ),
                child: const Icon(
                  Icons.videocam_off_rounded,
                  color: Colors.white54,
                  size: NeoDimensions.arStateCardIconGlyphSize,
                ),
              ),
              const SizedBox(height: NeoDimensions.arStateCardGapAfterIcon),
              Text(
                'Camera is off',
                style: GoogleFonts.spaceGrotesk(
                  fontSize: NeoDimensions.arStateCardTitleFontSize,
                  fontWeight: FontWeight.w700,
                  color: NeoColors.black,
                ),
              ),
              const SizedBox(height: NeoDimensions.arStateCardGapTitleBody),
              Text(
                'Enable AR mode to activate your\nsurroundings scanner.',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  fontSize: NeoDimensions.arStateCardBodyFontSize,
                  color: NeoColors.textSecondary,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

