import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:intl/intl.dart';
import 'package:location/location.dart';
import 'package:uuid/uuid.dart';

import 'package:get_it/get_it.dart';

import 'package:active/core/theme/app_colors.dart';
import 'package:active/features/voice/data/services/tts_service.dart';
import 'package:active/core/theme/text_styles.dart';
import 'package:active/features/ar_experience/domain/entities/geospatial_location_entity.dart';
import 'package:active/features/companion/domain/entities/user_context_entity.dart';
import 'package:active/features/companion/presentation/controllers/companion_provider.dart';
import 'package:active/features/main_companion/domain/models/chat_message.dart';
import 'package:active/features/main_companion/presentation/controllers/main_companion_providers.dart';
import 'package:active/features/main_companion/presentation/widgets/chat_message_list.dart';
import 'package:active/features/main_companion/presentation/widgets/companion_input_bar.dart';
import 'package:active/features/main_companion/presentation/widgets/map_fab.dart';
import 'package:active/features/main_companion/presentation/widgets/status_bar_pill.dart';
import 'package:active/features/navigation/data/models/poi_data_model.dart';
import 'package:active/features/navigation/presentation/mixins/map_routing_mixin.dart';
import 'package:active/features/user_profile/domain/repositories/user_profile_repository.dart';
import 'package:active/features/voice/presentation/controllers/voice_provider.dart';

class MainCompanionScreen extends ConsumerStatefulWidget {
  const MainCompanionScreen({super.key});

  @override
  ConsumerState<MainCompanionScreen> createState() =>
      _MainCompanionScreenState();
}

class _MainCompanionScreenState extends ConsumerState<MainCompanionScreen>
    with MapRoutingMixin<MainCompanionScreen> {
  // ── Input / Voice ──────────────────────────────────────────────────────────
  final TextEditingController _inputController = TextEditingController();
  Timer? _autoSendTimer;

  // ── Map ────────────────────────────────────────────────────────────────────
  final Completer<GoogleMapController> _mapController = Completer();
  final Location _location = Location();
  final ScrollController _poiListCtrl = ScrollController();
  final Map<int, GlobalKey> _poiCardKeys = {};

  bool _mapReady = false;
  String? _mapError;

  // Location — null means "unknown", not an error blocking the UI.
  LatLng? _userLocation;

  static const _mapInitial = LatLng(41.0082, 28.9784);
  static const _mapZoom = 14.0;

  final List<PoiModel> _mockPois = kIstanbulPois;

  // ── Peek sheet key — used to collapse sheet on map tap ────────────────────
  final _peekSheetKey = GlobalKey<_ChatPeekSheetState>();

  // ── Mixin abstract getter implementations ──────────────────────────────────

  @override
  LatLng? get userLocation => _userLocation;

  @override
  Completer<GoogleMapController> get mapController => _mapController;

  @override
  List<PoiModel> get pois => _mockPois;

  // ── Lifecycle ──────────────────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
    _initLocation();
  }

  @override
  void dispose() {
    // Stop mic / WebSocket before releasing the widget to prevent the voice
    // StreamSubscription from calling setState after unmount and to free the
    // AVAudioSession microphone lock so ARKit can reconfigure it cleanly.
    ref.read(voiceControllerNotifierProvider.notifier).reset();

    // Stop any in-progress TTS so the audio session is idle when iOS tears
    // down the screen (prevents AVAudioSession "deactivate while playing"
    // warnings that can freeze the next AR session startup).
    GetIt.instance<TtsService>().stop().ignore();

    _inputController.dispose();
    _autoSendTimer?.cancel();
    _poiListCtrl.dispose();
    super.dispose();
  }

  // ── LLM send ───────────────────────────────────────────────────────────────

  Future<void> _handleSend(String text) async {
    // FocusManager.instance.primaryFocus?.unfocus(); // The keyboard turns off when you click anywhere on the screen.

    if (text.trim().isEmpty) return;

    // Cut off any in-progress TTS when the user sends a new message.
    unawaited(GetIt.instance<TtsService>().stop());

    _inputController.clear();

    // 1. Append user message to chat history.
    final userMsg = ChatMessage(
      id: const Uuid().v4(),
      role: ChatRole.user,
      text: text,
      isStreaming: false,
      timestamp: DateTime.now(),
    );
    ref.read(chatMessagesProvider.notifier).state = [
      ...ref.read(chatMessagesProvider),
      userMsg,
    ];

    // 2. Append empty AI placeholder (isStreaming = true).
    final aiMsg = ChatMessage(
      id: const Uuid().v4(),
      role: ChatRole.assistant,
      text: '',
      isStreaming: true,
      timestamp: DateTime.now(),
    );
    ref.read(chatMessagesProvider.notifier).state = [
      ...ref.read(chatMessagesProvider),
      aiMsg,
    ];

    final mockContext = UserContextEntity(
      userId: 'user123',
      currentLocation: GeospatialLocationEntity(
        latitude: _userLocation?.latitude ?? 0.0,
        longitude: _userLocation?.longitude ?? 0.0,
        altitude: 10.0,
        accuracy: 5.0,
        timestamp: DateTime.now(),
      ),
      fatigueLevel: FatigueLevel.lowFatigue,
      stepCount: 5000,
      heartRate: 70,
      travelDuration: const Duration(hours: 2),
      currentActivity: 'exploring',
      timestamp: DateTime.now(),
      preferredTone: 'concise',
      additionalMetadata: {
        'location_is_mock': _userLocation == null,
      },
    );

    try {
      var accumulatedText = '';

      await for (final chunk in ref
          .read(companionRepositoryProvider)
          .getCompanionResponseStream(
            userMessage: text,
            context: mockContext,
          )) {
        if (!mounted) return;
        accumulatedText += chunk;

        // 3. Replace last item in provider with growing text.
        final current = ref.read(chatMessagesProvider);
        final updated = List<ChatMessage>.from(current);
        updated[updated.length - 1] =
            updated.last.copyWith(text: accumulatedText);
        ref.read(chatMessagesProvider.notifier).state = updated;
      }

      // 4. Stream ended — mark as no longer streaming.
      if (mounted) {
        final current = ref.read(chatMessagesProvider);
        final updated = List<ChatMessage>.from(current);
        updated[updated.length - 1] =
            updated.last.copyWith(isStreaming: false);
        ref.read(chatMessagesProvider.notifier).state = updated;

        // Speak the completed response if TTS is not muted (fire-and-forget).
        if (!ref.read(ttsMutedProvider)) {
          debugPrint(
              '[_handleSend] TTS not muted, calling speak() with: $accumulatedText');
          unawaited(GetIt.instance<TtsService>().speak(accumulatedText));
        } else {
          debugPrint('[_handleSend] TTS is muted, skipping speak()');
        }
      }
    } catch (e) {
      debugPrint('[AI] error: $e');
      if (mounted) {
        final current = ref.read(chatMessagesProvider);
        if (current.isNotEmpty &&
            current.last.role == ChatRole.assistant &&
            current.last.isStreaming) {
          final updated = List<ChatMessage>.from(current);

          final errorText = e.toString();
          String userMessage = 'Sorry, something went wrong. Try again.';

          if (errorText.contains('429') ||
              errorText.contains('RESOURCE_EXHAUSTED') ||
              errorText.contains('quota')) {
            userMessage =
                'AI usage limit reached. Please wait a moment and try again.';
          }

          updated[updated.length - 1] = updated.last.copyWith(
            text: userMessage,
            isStreaming: false,
          );

          ref.read(chatMessagesProvider.notifier).state = updated;
        }
      }
    }
  }

  // ── Map: location ──────────────────────────────────────────────────────────

  /// Location init is best-effort: if anything fails the map still works,
  /// the user marker is just hidden and routing is disabled.
  Future<void> _initLocation() async {
    try {
      if (kIsWeb) {
        await _initLocationWeb();
      } else {
        await _initLocationNative();
      }
    } catch (_) {
      // Silent: user marker omitted, map/POI cards remain functional.
    }
  }

  Future<void> _initLocationNative() async {
    bool svc = await _location.serviceEnabled();
    if (!svc) svc = await _location.requestService();
    if (!svc) return;

    PermissionStatus perm = await _location.hasPermission();
    if (perm == PermissionStatus.denied) {
      perm = await _location.requestPermission();
    }
    if (perm == PermissionStatus.denied ||
        perm == PermissionStatus.deniedForever) {
      return;
    }

    final loc = await _location
        .getLocation()
        .timeout(const Duration(seconds: 15));
    if (!mounted) return;
    if (loc.latitude != null && loc.longitude != null) {
      setState(() {
        _userLocation = LatLng(loc.latitude!, loc.longitude!);
      });
    }
  }

  Future<void> _initLocationWeb() async {
    try {
      await _location.changeSettings(accuracy: LocationAccuracy.high);
    } catch (_) {}

    final loc = await _location
        .getLocation()
        .timeout(const Duration(seconds: 15));
    if (!mounted) return;
    if (loc.latitude != null && loc.longitude != null) {
      setState(() {
        _userLocation = LatLng(loc.latitude!, loc.longitude!);
      });
      await _recenterMap();
    }
  }

  Future<void> _recenterMap() async {
    if (_userLocation == null || !_mapController.isCompleted) return;
    final c = await _mapController.future;
    await c.animateCamera(
        CameraUpdate.newLatLngZoom(_userLocation!, _mapZoom));
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final mapVisible = ref.watch(mapVisibleProvider);
    final topPad = MediaQuery.of(context).padding.top;

    // Voice transcription → populate input field → auto-send.
    ref.listen<VoiceState>(voiceControllerNotifierProvider, (_, next) {
      if (next is VoiceStateTranscribed) {
        _inputController.text = next.transcript.text;
        _inputController.selection = TextSelection.fromPosition(
          TextPosition(offset: _inputController.text.length),
        );
        ref.read(voiceControllerNotifierProvider.notifier).reset();

        _autoSendTimer?.cancel();
        _autoSendTimer = Timer(const Duration(milliseconds: 500), () {
          if (mounted) _handleSend(_inputController.text.trim());
        });
      }
    });

    // viewInsets.bottom = keyboard height (0 when keyboard is closed).
    //
    // We intentionally keep resizeToAvoidBottomInset: false so the Scaffold
    // body stays full-screen height.  The keyboard inset is then applied
    // manually to only the interactive bottom widgets (input bar, FAB, peek
    // sheet) so they slide up with the keyboard without shrinking the
    // AR/map background.
    //
    // Using resizeToAvoidBottomInset: true here causes double-counting:
    // the body is already shrunk by K, and bottom: K would place widgets
    // another K pixels higher → input bar floats to the middle of screen.
    final keyboardInset = MediaQuery.of(context).viewInsets.bottom;

    return Scaffold(
      // false: background (AR/map) stays full-screen; bottom widgets move up
      // via keyboardInset so they are never hidden by the software keyboard.
      resizeToAvoidBottomInset: false,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // ── Layer 0 — AR / background (always FIRST = lowest Z) ───────────
          // Plain Flutter Container; actual ARView lives in ar_experience_page.
          // Being the first child in the Stack gives it the lowest Z-index so
          // it never renders on top of any interactive UI element.
          _buildArPlaceholder(),

          // ── Layer 1 — Full-screen chat (map-off mode) ─────────────────────
          // Uses Positioned with explicit top/bottom instead of
          // Positioned.fill(Padding(...)) to avoid any ambiguity about which
          // widget owns hit-testing in the padded area.
          if (!mapVisible)
            Positioned(
              top: topPad + 56,
              bottom: 80 + keyboardInset, // Lift above input bar when keyboard is open.
              left: 0,
              right: 0,
              child: const ChatMessageList(),
            ),

          // ── Layer 1b — Draggable peek sheet (map-on mode) ─────────────────
          if (mapVisible)
            Positioned(
              bottom: 80 + keyboardInset,
              left: 0,
              right: 0,
              child: _ChatPeekSheet(key: _peekSheetKey),
            ),

          // ── Layer 2 — Map overlay (contains GoogleMap UiKitView on iOS) ───
          // HitTestBehavior.translucent: the detector participates in hit-
          // testing across its full area (needed so tapping outside the peek
          // sheet collapses it), but does NOT prevent the Positioned UI widgets
          // above it (Layers 3–5) from also receiving the same tap.
          GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: () {
              FocusManager.instance.primaryFocus?.unfocus(); // The keyboard turns off when you click anywhere on the screen.
              _peekSheetKey.currentState?.collapse();
            },
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              reverseDuration: const Duration(milliseconds: 200),
              child: mapVisible
                  ? KeyedSubtree(
                      key: const ValueKey('map'),
                      child: _buildMapOverlay(),
                    )
                  : const SizedBox.shrink(key: ValueKey('empty')),
            ),
          ),

          // ── Layer 3 — Status pill (top, always visible) ───────────────────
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

          // ── Layer 4 — Map FAB (bottom-right, above input bar) ─────────────
          // keyboardInset lifts it above the keyboard when open.
          Positioned(
            bottom: 96 + keyboardInset,
            right: 16,
            child: const MapFab(),
          ),

          // ── Layer 5 — Chat input bar (bottom, highest Z) ──────────────────
          // Positioned at viewInsets.bottom so it sits exactly above the
          // software keyboard on both iOS and Android.
          Positioned(
            bottom: keyboardInset,
            left: 0,
            right: 0,
            child: SafeArea(
              top: false,
              child: CompanionInputBar(
                controller: _inputController,
                onSend: _handleSend,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── AR placeholder ─────────────────────────────────────────────────────────

  Widget _buildArPlaceholder() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF0A0A1A), Color(0xFF1A1A2E), Color(0xFF0D0D1A)],
        ),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.view_in_ar_outlined,
              size: 72,
              color: Colors.white.withValues(alpha: 0.12),
            ),
            const SizedBox(height: 16),
            Text(
              'AR View',
              style: TextStyles.body2.copyWith(
                color: Colors.white.withValues(alpha: 0.18),
                letterSpacing: 2,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Map overlay ────────────────────────────────────────────────────────────

  Widget _buildMapOverlay() {
    if (_mapError != null) {
      return Container(
        color: AppColors.primaryLight,
        child: Center(
          child: Text(_mapError!, style: TextStyles.body2,
              textAlign: TextAlign.center),
        ),
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        // ── Google Map ───────────────────────────────────────────────────────
        GoogleMap(
          initialCameraPosition: const CameraPosition(
            target: _mapInitial,
            zoom: _mapZoom,
          ),
          markers: buildMarkers((i) => () => selectPoi(i), _userLocation),
          circles: buildUserCircles(_userLocation),
          polylines: buildPolylines(),
          myLocationEnabled: true,
          myLocationButtonEnabled: false,
          zoomControlsEnabled: false,
          mapToolbarEnabled: false,
          onMapCreated: (controller) async {
            if (!_mapController.isCompleted) {
              _mapController.complete(controller);
            }
            if (kIsWeb && _userLocation != null) await _recenterMap();
            if (mounted) setState(() => _mapReady = true);
          },
        ),

        if (!_mapReady)
          Container(
            color: AppColors.primaryLight,
            child: const Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            ),
          ),

        // ── Clear route button (top-left when route is active) ───────────────
        if (activeRoute != null)
          Positioned(
            top: 12,
            left: 12,
            child: SafeArea(
              bottom: false,
              child: FloatingActionButton.small(
                heroTag: 'clear_route',
                backgroundColor: Colors.white,
                onPressed: clearRoute,
                tooltip: 'Clear route',
                child: const Icon(Icons.close, color: Colors.black87),
              ),
            ),
          ),

        // ── Bottom panel: route summary + POI strip ─────────────────────────
        // Positioned 80 px above the bottom to clear the CompanionInputBar.
        Positioned(
          bottom: 80,
          left: 0,
          right: 0,
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Route summary strip
                if (activeRoute != null) _buildRouteSummary(),

                // Route error banner
                if (routeError != null && activeRoute == null)
                  _buildRouteErrorBanner(),

                // Directions action strip (shown when a POI is selected,
                // no route active yet)
                if (selectedPoiIndex != -1 && activeRoute == null)
                  _buildDirectionsStrip(),

                // Horizontal POI cards
                Container(
                  height: 130,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: [
                        Colors.black.withValues(alpha: 0.65),
                        Colors.transparent,
                      ],
                    ),
                  ),
                  child: ListView.builder(
                    controller: _poiListCtrl,
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 8),
                    itemCount: pois.length,
                    itemBuilder: (_, i) => _buildPoiCard(i),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ── Route summary strip ───────────────────────────────────────────────────

  Widget _buildRouteSummary() {
    final route = activeRoute!;
    final distText = route.distanceKm.toStringAsFixed(1);
    final durMinutes = (route.durationSeconds / 60).ceil();
    final etaText = DateFormat.Hm().format(route.eta);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.96),
        border: const Border(bottom: BorderSide(color: AppColors.divider)),
      ),
      child: Row(
        children: [
          const Icon(Icons.directions_walk, color: AppColors.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '$distText km  •  $durMinutes min',
                  style: TextStyles.headline6
                      .copyWith(color: AppColors.primary),
                ),
                Text(
                  'ETA $etaText',
                  style: TextStyles.caption
                      .copyWith(color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 20),
            onPressed: clearRoute,
            tooltip: 'Clear route',
          ),
        ],
      ),
    );
  }

  // ── Route error banner ─────────────────────────────────────────────────────

  Widget _buildRouteErrorBanner() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: AppColors.error.withValues(alpha: 0.10),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: AppColors.error, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              routeError!,
              style: TextStyles.caption.copyWith(color: AppColors.error),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 16),
            onPressed: () => setState(() => routeError = null),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
        ],
      ),
    );
  }

  // ── Directions action strip ────────────────────────────────────────────────

  Widget _buildDirectionsStrip() {
    final poi = pois[selectedPoiIndex];
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.96),
        border: const Border(bottom: BorderSide(color: AppColors.divider)),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.place, color: AppColors.primary, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(poi.name, style: TextStyles.headline6),
                Text(
                  '${poi.distance} km  •  ★ ${poi.rating}',
                  style: TextStyles.caption
                      .copyWith(color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          _userLocation == null
              ? Tooltip(
                  message: 'Enable GPS to get directions',
                  child: ElevatedButton.icon(
                    onPressed: null,
                    icon: const Icon(Icons.directions, size: 18),
                    label: const Text('Directions'),
                  ),
                )
              : ElevatedButton.icon(
                  onPressed: routeLoading ? null : requestRoute,
                  icon: routeLoading
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : const Icon(Icons.directions, size: 18),
                  label: const Text('Directions'),
                ),
        ],
      ),
    );
  }

  // ── POI card (horizontal strip) ────────────────────────────────────────────

  Widget _buildPoiCard(int index) {
    final poi = pois[index];
    final isSelected = selectedPoiIndex == index;

    return GestureDetector(
      onTap: () => selectPoi(index),
      child: Card(
        key: _poiCardKeys.putIfAbsent(index, () => GlobalKey()),
        margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        elevation: isSelected ? 4 : 1,
        color: isSelected
            ? AppColors.primary.withValues(alpha: 0.92)
            : Colors.white.withValues(alpha: 0.95),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: SizedBox(
            width: 148,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  poi.name,
                  style: TextStyles.headline6.copyWith(
                    color: isSelected ? Colors.white : null,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  poi.category,
                  style: TextStyles.caption.copyWith(
                    color: isSelected ? Colors.white70 : null,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(Icons.star, color: Colors.amber, size: 13),
                    const SizedBox(width: 3),
                    Text(
                      '${poi.rating}',
                      style: TextStyles.caption.copyWith(
                        color: isSelected ? Colors.white70 : null,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '${poi.distance} km',
                      style: TextStyles.caption.copyWith(
                        color: isSelected
                            ? Colors.white
                            : AppColors.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// Chat Peek Sheet — draggable panel above the input bar in map-on mode
// ═══════════════════════════════════════════════════════════════════════════════

class _ChatPeekSheet extends StatefulWidget {
  const _ChatPeekSheet({super.key});

  @override
  _ChatPeekSheetState createState() => _ChatPeekSheetState();
}

class _ChatPeekSheetState extends State<_ChatPeekSheet>
    with SingleTickerProviderStateMixin {
  static const double _maxHeight = 320.0;

  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
      value: 0,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  // ── Public API (callable via GlobalKey) ────────────────────────────────────

  void collapse() {
    _controller.animateTo(
      0,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
    );
  }

  void _expand() {
    _controller.animateTo(
      1,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
    );
  }

  // ── Drag handlers ──────────────────────────────────────────────────────────

  void _onDragUpdate(DragUpdateDetails details) {
    // Drag upward (negative dy) opens; drag downward (positive dy) closes.
    final delta = -details.delta.dy / _maxHeight;
    _controller.value = (_controller.value + delta).clamp(0.0, 1.0);
  }

  void _onDragEnd(DragEndDetails details) {
    final vy = details.velocity.pixelsPerSecond.dy;
    if (vy < -300) {
      _expand();
    } else if (vy > 300) {
      collapse();
    } else if (_controller.value >= 0.5) {
      _expand();
    } else {
      collapse();
    }
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Drag handle — always visible even when the content is collapsed.
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onVerticalDragUpdate: _onDragUpdate,
          onVerticalDragEnd: _onDragEnd,
          onTap: () => _controller.value < 0.5 ? _expand() : collapse(),
          child: const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Center(child: _DragHandlePill()),
          ),
        ),

        // Animated content area.
        AnimatedBuilder(
          animation: _controller,
          builder: (context, child) => SizedBox(
            height: _controller.value * _maxHeight,
            child: child,
          ),
          child: ClipRect(
            child: Container(
              color: Colors.black.withValues(alpha: 0.80),
              child: const ChatMessageList(),
            ),
          ),
        ),
      ],
    );
  }
}

// ── Drag handle pill ──────────────────────────────────────────────────────────

class _DragHandlePill extends StatelessWidget {
  const _DragHandlePill();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 4,
      decoration: BoxDecoration(
        color: Colors.white30,
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }
}
