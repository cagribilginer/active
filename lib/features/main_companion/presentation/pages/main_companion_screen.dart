import 'dart:async';
import 'dart:convert';
import 'dart:ui' show ImageFilter;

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
import 'package:active/features/main_companion/domain/models/chat_message.dart';
import 'package:active/features/main_companion/presentation/controllers/main_companion_providers.dart';
import 'package:active/features/navigation/presentation/controllers/active_route_provider.dart';
import 'package:active/features/navigation/presentation/controllers/map_pins_provider.dart';
import 'package:active/features/voice/data/services/tts_service.dart';
import 'package:uuid/uuid.dart';
import 'package:active/features/main_companion/presentation/pages/main_companion_chat_page.dart';
import 'package:active/features/main_companion/presentation/widgets/ar_overlay_wrapper.dart';
import 'package:active/features/main_companion/presentation/widgets/companion_input_bar.dart';
import 'package:active/features/main_companion/presentation/widgets/status_bar_pill.dart';
import 'package:active/features/navigation/presentation/pages/navigation_page.dart';
import 'package:active/features/places/presentation/widgets/nearby_places_sheet.dart';
import 'package:active/features/companion/domain/repositories/ai_agent_repository.dart';
import 'package:active/features/companion/presentation/controllers/device_status_provider.dart';
import 'package:active/features/companion/presentation/controllers/location_provider.dart';
import 'package:active/features/companion/presentation/controllers/weather_provider.dart';
import 'package:active/features/voice/domain/models/gemini_voice.dart';
import 'package:active/features/voice/presentation/controllers/tts_provider.dart';
import 'package:active/features/voice/presentation/controllers/voice_provider.dart';
import 'package:active/core/theme/neo_theme.dart';
import 'package:active/features/profile/presentation/widgets/profile_icon_button.dart';
import 'package:google_fonts/google_fonts.dart';

class MainCompanionScreen extends ConsumerStatefulWidget {
  const MainCompanionScreen({super.key});

  @override
  ConsumerState<MainCompanionScreen> createState() =>
      _MainCompanionScreenState();
}

class _MainCompanionScreenState extends ConsumerState<MainCompanionScreen>
    with WidgetsBindingObserver {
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
    WidgetsBinding.instance.addObserver(this);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _requestCameraAndStartAr();
    });

    // Listen for AR node taps and show the POI info card.
    _nodeTapSub = _arSessionService.nodeTaps.listen(_onArNodeTapped);
    _vpsBlockSub = _arSessionService.vpsBlockStream.listen(_onVpsBlockEvent);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
        if (_isArActive) {
          _arSessionService.pause();
          debugPrint('[MainCompanionScreen] App paused → AR session paused');
        }
      case AppLifecycleState.resumed:
        if (!_isArActive && !_permissionDenied) {
          debugPrint('[MainCompanionScreen] App resumed → restarting AR');
          _resumeAr();
        }
      default:
        break;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _nodeTapSub?.cancel();
    _vpsBlockSub?.cancel();
    _voiceNotifier.reset();
    ref.read(ttsProvider.notifier).stop().ignore();
    _autoSendTimer?.cancel();
    _inputController.dispose();

    PlaceDetailsService.clearCache();
    _arSessionService.dispose();
    ref.read(arExperienceNotifierProvider.notifier).reset();

    super.dispose();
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
      if (!mounted) return;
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
  ///    placeholder for the assistant reply.
  /// 2. Dispatch the ContextPacket to `/v1/process` and await the parsed
  ///    [CompanionResponseEntity].
  /// 3. Replace the placeholder with `reply_text`, speak `tts_text` via
  ///    [TtsService] (unless muted), and push `map_pins` to
  ///    [mapPinsProvider] for the map layer.
  Future<void> _handleSend(String text, {String modality = 'text'}) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;

    FocusManager.instance.primaryFocus?.unfocus();
    _inputController.clear();

    unawaited(GetIt.instance<TtsService>().stop());

    const uuid = Uuid();
    final userMsg = ChatMessage(
      id: uuid.v4(),
      role: ChatRole.user,
      text: trimmed,
      isStreaming: false,
      timestamp: DateTime.now(),
    );
    ref.read(chatMessagesProvider.notifier).state = [
      ...ref.read(chatMessagesProvider),
      userMsg,
    ];

    final placeholderId = uuid.v4();
    final placeholder = ChatMessage(
      id: placeholderId,
      role: ChatRole.assistant,
      text: '',
      isStreaming: true,
      timestamp: DateTime.now(),
    );
    ref.read(chatMessagesProvider.notifier).state = [
      ...ref.read(chatMessagesProvider),
      placeholder,
    ];

    await _dispatchToAIAgent(trimmed, modality, placeholderId: placeholderId);
  }

  void _replacePlaceholder(
    String placeholderId, {
    required String text,
    required bool isStreaming,
  }) {
    final current = ref.read(chatMessagesProvider);
    final idx = current.indexWhere((m) => m.id == placeholderId);
    if (idx < 0) return;
    final updated = List<ChatMessage>.from(current);
    updated[idx] = updated[idx].copyWith(text: text, isStreaming: isStreaming);
    ref.read(chatMessagesProvider.notifier).state = updated;
  }

  // ── [TEMP] Mock-backend TTS test ─────────────────────────────────────────
  // Remove this method and its FAB once the real backend integration is verified.

  /// Simulates a backend JSON response and feeds the extracted text to the TTS
  /// pipeline.  Useful for validating the end-to-end audio path without a live
  /// server.
  ///
  /// Mock payload mirrors the shape the backend will eventually return:
  ///   { "ai_response": "<spoken text>", "voice_mode": "<voice label>" }
  ///
  /// [voice_mode] → [GeminiVoice] mapping:
  ///   "friendly"       → Kore   (warm, clear)
  ///   "authoritative"  → Charon (deep, confident)
  ///   "playful"        → Puck   (upbeat)
  ///   "calm"           → Fenrir (steady)
  ///   "warm"           → Aoede  (melodic)
  ///   <anything else>  → Kore   (default)
  Future<void> _testMockBackendTTS() async {
    const mockJsonResponse = '''{
    "ai_response": "Hi, I'm your assistant! It's so nice talking to you.",
      "voice_mode": "friendly"
      }''';

    debugPrint('[TTS Mock] Raw mock JSON → $mockJsonResponse');

    final Map<String, dynamic> parsed;
    try {
      parsed = jsonDecode(mockJsonResponse) as Map<String, dynamic>;
    } catch (e) {
      debugPrint('[TTS Mock] ❌ JSON parse error: $e');
      return;
    }

    final aiResponse = (parsed['ai_response'] as String? ?? '').trim();
    final voiceMode = (parsed['voice_mode'] as String? ?? '').toLowerCase();

    debugPrint('[TTS Mock] ai_response : "$aiResponse"');
    debugPrint('[TTS Mock] voice_mode  : "$voiceMode"');

    if (aiResponse.isEmpty) {
      debugPrint('[TTS Mock] ai_response is empty — skipping TTS.');
      return;
    }

    final voice = switch (voiceMode) {
      'friendly' => GeminiVoice.kore,
      'authoritative' => GeminiVoice.charon,
      'playful' => GeminiVoice.puck,
      'calm' => GeminiVoice.fenrir,
      'warm' => GeminiVoice.aoede,
      _ => GeminiVoice.defaultVoice,
    };

    debugPrint('[TTS Mock] Mapped voice_mode "$voiceMode" → ${voice.apiName}');

    try {
      await ref.read(ttsProvider.notifier).speak(aiResponse, voice: voice);
      debugPrint('[TTS Mock] ✅ TTS speak() completed successfully.');
    } catch (e) {
      debugPrint('[TTS Mock] ❌ TTS error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('TTS error: $e'),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    }
  }

  // ── end [TEMP] ────────────────────────────────────────────────────────────

  /// Fetches live sensor + weather data, POSTs a [ContextPacketModel] to
  /// `/v1/process`, then routes the response to chat, TTS, and map layers.
  ///
  /// The streaming assistant placeholder in [chatMessagesProvider] (created
  /// by [_handleSend]) is updated in-place so the user sees a single bubble
  /// that finalises when the backend returns.
  Future<void> _dispatchToAIAgent(
    String text,
    String modality, {
    required String placeholderId,
  }) async {
    debugPrint(
      '[AIAgent] ← dispatch start  text: "$text"  modality: $modality',
    );
    try {
      await Future.wait([
        ref.read(locationNotifierProvider.notifier).fetch(),
        ref.read(deviceStatusNotifierProvider.notifier).fetch(),
      ]);

      final location = ref.read(locationNotifierProvider).valueOrNull;
      final status = ref.read(deviceStatusNotifierProvider).valueOrNull;

      if (location == null) {
        _replacePlaceholder(
          placeholderId,
          text: 'Location unavailable — cannot reach the AI backend.',
          isStreaming: false,
        );
        return;
      }
      if (status == null) {
        _replacePlaceholder(
          placeholderId,
          text: 'Device status unavailable — cannot reach the AI backend.',
          isStreaming: false,
        );
        return;
      }

      final weather = await ref
          .read(weatherNotifierProvider.notifier)
          .fetchWeather(location.latitude, location.longitude);

      if (weather == null) {
        debugPrint(
          '[AIAgent] ⚠ Weather unavailable — using fallback in packet.',
        );
      }

      final response = await GetIt.instance<AIAgentRepository>()
          .processInteraction(
            text: text,
            modality: modality,
            location: location,
            status: status,
            weather: weather,
          );

      _replacePlaceholder(
        placeholderId,
        text: response.messageText,
        isStreaming: false,
      );

      if (response.mapPins.isNotEmpty) {
        ref.read(mapPinsProvider.notifier).state = response.mapPins;
      }

      if (!ref.read(ttsMutedProvider) && response.ttsText.isNotEmpty) {
        unawaited(GetIt.instance<TtsService>().speak(response.ttsText));
      }

      debugPrint(
        '[AIAgent] ✅ reply=${response.messageText.length}ch '
        'pins=${response.mapPins.length} mode=${response.mode}',
      );
    } catch (e) {
      debugPrint('[AIAgent] ❌ Context packet dispatch failed: $e');
      _replacePlaceholder(
        placeholderId,
        text:
            'Sorry, the AI backend is unreachable right now. Please try again.',
        isStreaming: false,
      );
    }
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
          // modality: 'voice' — this path is only reached after STT transcription.
          if (mounted)
            _handleSend(_inputController.text.trim(), modality: 'voice');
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
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const ProfileIconButton(size: 38),
                    const SizedBox(height: 12),
                    _NeoIconButton(
                      icon: _isArActive
                          ? Icons.videocam_rounded
                          : Icons.videocam_off_rounded,
                      tooltip: _isArActive
                          ? 'Turn Camera Off'
                          : 'Turn Camera On',
                      onTap: _toggleCameraFeed,
                    ),
                  ],
                ),
              ),
            ),

            // ── [TEMP] TTS mock-test + debug buttons (debug only) ─────────────
            if (kDebugMode)
              Positioned(
                right: 16,
                bottom: keyboardInset + 172,
                child: SafeArea(
                  top: false,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _NeoIconButton(
                        icon: Icons.record_voice_over_outlined,
                        tooltip: '[TEMP] Test TTS with mock backend response',
                        onTap: _testMockBackendTTS,
                        accent: true,
                      ),
                      const SizedBox(height: 10),
                      _NeoIconButton(
                        icon: Icons.bug_report_outlined,
                        tooltip: 'Mini-Map Debug',
                        onTap: () => ArMiniMapDebugPage.push(context),
                      ),
                    ],
                  ),
                ),
              ),

            // ── 2D mini-map — shown only while a navigation route is active
            // AND the polyline has been successfully parsed (non-empty).
            // Guarding on polylinePoints.isNotEmpty prevents the 'first-go-no-map'
            // flash where activeRouteProvider is set before geometry arrives.
            if ((ref.watch(activeRouteProvider)?.polylinePoints.isNotEmpty ??
                false))
              Positioned(
                left: 0,
                right: 0,
                // Raised above the new nav bar (≈76 px) + input bar (≈74 px).
                bottom: keyboardInset + 160,
                child: const SafeArea(
                  top: false,
                  child: Center(
                    child: RepaintBoundary(child: ArMiniMap()),
                  ),
                ),
              ),

            Positioned(
              left: 0,
              right: 0,
              bottom: keyboardInset,
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _NeoNavBar(
                      isArActive: _isArActive,
                      onArToggle: _toggleCameraFeed,
                      onMap: _openMapPage,
                      onPlaces: _openNearbyPlaces,
                      onChat: _openChatPage,
                    ),
                    CompanionInputBar(
                      controller: _inputController,
                      onSend: (text) => _handleSend(text),
                    ),
                  ],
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

// ═══════════════════════════════════════════════════════════════════════════
// Neo-Brutalist UI widgets for MainCompanionScreen
// ═══════════════════════════════════════════════════════════════════════════

/// Small square icon button with white background, black border, and hard shadow.
/// Used for the camera toggle and debug buttons.
class _NeoIconButton extends StatelessWidget {
  const _NeoIconButton({
    required this.icon,
    required this.onTap,
    this.tooltip,
    this.accent = false,
  });

  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;
  // accent = true gives it a green tint for temporary debug buttons
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final widget = GestureDetector(
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: accent ? const Color(0xFFD4EDDA) : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: NeoColors.black, width: 2),
          boxShadow: const [
            BoxShadow(
              color: NeoColors.black,
              offset: Offset(3, 3),
              blurRadius: 0,
            ),
          ],
        ),
        child: Icon(icon, size: 20, color: NeoColors.black),
      ),
    );
    if (tooltip != null) {
      return Tooltip(message: tooltip!, child: widget);
    }
    return widget;
  }
}

/// Floating neo-brutalist navigation bar displayed above the companion input.
/// Houses the AR toggle, Map, Places as nav items and Chat as the primary CTA.
class _NeoNavBar extends StatelessWidget {
  const _NeoNavBar({
    required this.isArActive,
    required this.onArToggle,
    required this.onMap,
    required this.onPlaces,
    required this.onChat,
  });

  final bool isArActive;
  final VoidCallback onArToggle;
  final VoidCallback onMap;
  final VoidCallback onPlaces;
  final VoidCallback onChat;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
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
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            // Left group: AR, Map, Places
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _NavItem(
                  icon: isArActive
                      ? Icons.videocam_rounded
                      : Icons.videocam_off_rounded,
                  label: 'AR',
                  selected: isArActive,
                  onTap: onArToggle,
                ),
                const SizedBox(width: 4),
                _NavItem(
                  icon: Icons.map_outlined,
                  label: 'Map',
                  selected: false,
                  onTap: onMap,
                ),
                const SizedBox(width: 4),
                _NavItem(
                  icon: Icons.place_outlined,
                  label: 'Places',
                  selected: false,
                  onTap: onPlaces,
                ),
              ],
            ),

            // Right: Chat — primary lime-yellow CTA
            GestureDetector(
              onTap: onChat,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: NeoColors.limeYellow,
                  borderRadius: BorderRadius.circular(10),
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
                    const Icon(
                      Icons.chat_bubble_outline_rounded,
                      size: 18,
                      color: NeoColors.black,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Chat',
                      style: GoogleFonts.spaceGrotesk(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: NeoColors.black,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Individual navigation item inside [_NeoNavBar].
/// Selected state renders a lime-yellow pill background.
class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? NeoColors.limeYellow : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: selected
              ? Border.all(color: NeoColors.black, width: 1.5)
              : null,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 20,
              color: selected ? NeoColors.black : NeoColors.textSecondary,
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: GoogleFonts.spaceGrotesk(
                fontSize: 10,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? NeoColors.black : NeoColors.textSecondary,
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
