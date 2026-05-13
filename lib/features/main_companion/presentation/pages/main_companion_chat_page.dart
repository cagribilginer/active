import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:active/core/theme/neo_theme.dart';
import 'package:active/features/ar_experience/data/services/place_details_service.dart';
import 'package:active/features/main_companion/presentation/controllers/main_companion_message_controller.dart';
import 'package:active/features/main_companion/presentation/controllers/main_companion_providers.dart';
import 'package:active/features/main_companion/presentation/utils/poi_suggestion_generator.dart';
import 'package:active/features/main_companion/presentation/widgets/chat_message_list.dart';
import 'package:active/features/main_companion/presentation/widgets/companion_input_bar.dart';
import 'package:active/features/main_companion/presentation/widgets/mention_text_editing_controller.dart';
import 'package:active/features/main_companion/presentation/widgets/safe_route_card.dart';
import 'package:active/features/navigation/presentation/controllers/active_route_provider.dart';
import 'package:active/features/navigation/presentation/controllers/safe_route_data_provider.dart';
import 'package:active/features/voice/presentation/controllers/tts_provider.dart';
import 'package:active/features/voice/presentation/controllers/voice_provider.dart';

class MainCompanionChatPage extends ConsumerStatefulWidget {
  const MainCompanionChatPage({super.key, this.initialPlace});

  /// Optional POI context. When provided, the chat opens with `@{name}`
  /// pre-filled in the input and 3 category-specific suggestion pills above
  /// the input bar.
  final PlaceDetails? initialPlace;

  @override
  ConsumerState<MainCompanionChatPage> createState() =>
      _MainCompanionChatPageState();
}

class _MainCompanionChatPageState extends ConsumerState<MainCompanionChatPage> {
  late final MentionTextEditingController _inputController;
  Timer? _autoSendTimer;
  late final dynamic _voiceNotifier;

  List<String> _suggestions = const [];
  bool _suggestionsVisible = false;

  /// Preserved from [MainCompanionChatPage.initialPlace] so it can be forwarded
  /// to [MainCompanionMessageController.sendMessage] on the first send.
  String? _initialPlaceId;

  @override
  void initState() {
    super.initState();
    _voiceNotifier = ref.read(voiceControllerNotifierProvider.notifier);

    final place = widget.initialPlace;
    final mention = place != null ? '@${place.name} ' : null;
    _inputController = MentionTextEditingController(mention: mention);
    if (place != null) {
      _initialPlaceId = place.placeId;
      debugPrint(
        '[Chat] 🏛️ Initialized with POI: name=${place.name}, placeId=$_initialPlaceId',
      );
      _suggestions = PoiSuggestionGenerator.generateSuggestions(place);
      _suggestionsVisible = true;
      _inputController.text = mention!;
      _inputController.selection = TextSelection.fromPosition(
        TextPosition(offset: _inputController.text.length),
      );
    }
  }

  @override
  void dispose() {
    _voiceNotifier.reset();
    _autoSendTimer?.cancel();
    _inputController.dispose();
    super.dispose();
  }

  Future<void> _handleSend(String text) async {
    if (ref.read(aiResponseInProgressProvider)) return;
    if (text.trim().isEmpty) return;
    FocusManager.instance.primaryFocus?.unfocus();
    // Capture mention + placeId before clearing the controller.
    final mention = _inputController.mention;
    // placeId is only relevant when the mention prefix is still present in the
    // message; clear it afterwards so subsequent messages don't re-attach it.
    final placeId =
        (mention != null && text.trimLeft().startsWith(mention.trimRight()))
        ? _initialPlaceId
        : null;
    debugPrint(
      '[Chat] 📤 Sending message: text="$text", mention="$mention", placeId="$placeId"',
    );
    _inputController.clear();
    if (_suggestionsVisible) {
      setState(() => _suggestionsVisible = false);
    }
    await MainCompanionMessageController.sendMessage(
      ref: ref,
      text: text,
      mention: mention,
      placeId: placeId,
    );
  }

  void _onSuggestionTapped(String suggestion) {
    final current = _inputController.text;
    final needsSpace = current.isNotEmpty && !current.endsWith(' ');
    final composed = '$current${needsSpace ? ' ' : ''}$suggestion';
    _inputController.text = composed;
    _inputController.selection = TextSelection.fromPosition(
      TextPosition(offset: composed.length),
    );

    setState(() => _suggestionsVisible = false);

    _autoSendTimer?.cancel();
    _autoSendTimer = Timer(const Duration(milliseconds: 100), () {
      if (mounted) _handleSend(_inputController.text.trim());
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<VoiceState>(voiceControllerNotifierProvider, (_, next) {
      if (next is VoiceStateTranscribed) {
        debugPrint(
          '[CHAT] VoiceStateTranscribed received — text="${next.transcript.text}"',
        );
        final existingMention = _inputController.mention;
        _inputController.text = existingMention != null
            ? '$existingMention${next.transcript.text}'
            : next.transcript.text;
        _inputController.selection = TextSelection.fromPosition(
          TextPosition(offset: _inputController.text.length),
        );
        _voiceNotifier.reset();
      }
    });

    final muted = ref.watch(ttsMutedProvider);

    return Scaffold(
      backgroundColor: NeoColors.chatBackground,
      // Custom app-bar built inline so it matches the neo-brutalist design
      // (white card with border, no elevation, Space Grotesk title).
      appBar: _buildAppBar(context, muted),
      body: Column(
        children: [
          const Expanded(
            child: _ChatBackground(child: ChatMessageList(chatMode: true)),
          ),
          _SafeRoutePanel(),
          if (_suggestionsVisible && _suggestions.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Column(
                children: [
                  for (var i = 0; i < _suggestions.length; i++) ...[
                    if (i > 0) const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: _SuggestionPill(
                        label: _suggestions[i],
                        onTap: () => _onSuggestionTapped(_suggestions[i]),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          SafeArea(
            top: false,
            child: CompanionInputBar(
              controller: _inputController,
              onSend: _handleSend,
              onStop: () =>
                  MainCompanionMessageController.stopCurrentResponse(ref),
              chatMode: true,
              singleTapMic: true,
            ),
          ),
        ],
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(BuildContext context, bool muted) {
    return PreferredSize(
      preferredSize: const Size.fromHeight(64),
      child: Container(
        decoration: const BoxDecoration(
          color: NeoColors.white,
          border: Border(bottom: BorderSide(color: NeoColors.black, width: 2)),
        ),
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                // Back button — neo-brutalist outlined chip
                _NeoBackButton(onTap: () => Navigator.of(context).pop()),
                const Spacer(),
                Text(
                  'Companion Chat',
                  style: GoogleFonts.spaceGrotesk(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: NeoColors.black,
                  ),
                ),
                const Spacer(),
                // Mute toggle
                _NeoMuteButton(
                  muted: muted,
                  onTap: () {
                    final newMuted = !muted;
                    ref.read(ttsMutedProvider.notifier).state = newMuted;
                    ref
                        .read(ttsProvider.notifier)
                        .toggleMute(newMuted)
                        .ignore();
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Shows safety-scored route cards when the AI response includes route_data.
/// Primary route is always shown; alternatives are listed below.
/// Tapping an alternative switches the active polyline on the minimap.
/// The dismiss button clears [safeRouteDataProvider].
class _SafeRoutePanel extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final routeData = ref.watch(safeRouteDataProvider);
    if (routeData == null) return const SizedBox.shrink();

    final allSegments = [routeData.primaryRoute, ...routeData.alternatives];
    final selected = ref.watch(activeRouteProvider);

    return Container(
      decoration: const BoxDecoration(
        color: NeoColors.cream,
        border: Border(top: BorderSide(color: NeoColors.black, width: 2)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
            child: Row(
              children: [
                const Icon(
                  Icons.shield_outlined,
                  size: 16,
                  color: NeoColors.black,
                ),
                const SizedBox(width: 6),
                Text(
                  'Safe Routes',
                  style: GoogleFonts.spaceGrotesk(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: NeoColors.black,
                  ),
                ),
                const Spacer(),
                GestureDetector(
                  onTap: () =>
                      ref.read(safeRouteDataProvider.notifier).state = null,
                  child: const Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: NeoColors.black,
                  ),
                ),
              ],
            ),
          ),
          for (final segment in allSegments)
            Builder(
              builder: (_) {
                final name = routeData.destinationName.trim();
                final destName = name.isEmpty ? null : name;
                return SafeRouteCard(
                  route: segment.toRouteResult(
                    origin: routeData.originLatLng,
                    destination: routeData.destinationLatLng,
                    destinationName: destName,
                  ),
                  assessment: segment.toSafetyAssessment(),
                  isSelected:
                      selected?.encodedPolyline == segment.encodedPolyline,
                  onSelect: () {
                    final result = segment.toRouteResult(
                      origin: routeData.originLatLng,
                      destination: routeData.destinationLatLng,
                      destinationName: destName,
                    );
                    if (result.polylinePoints.isNotEmpty) {
                      ref.read(activeRouteProvider.notifier).set(result);
                    }
                  },
                );
              },
            ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

// ── Back button ───────────────────────────────────────────────────────────────

class _NeoBackButton extends StatefulWidget {
  const _NeoBackButton({required this.onTap});
  final VoidCallback onTap;

  @override
  State<_NeoBackButton> createState() => _NeoBackButtonState();
}

class _NeoBackButtonState extends State<_NeoBackButton> {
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
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: NeoColors.white,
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
        child: const Icon(
          Icons.arrow_back_rounded,
          size: 18,
          color: NeoColors.black,
        ),
      ),
    );
  }
}

// ── Mute toggle button ────────────────────────────────────────────────────────

class _NeoMuteButton extends StatefulWidget {
  const _NeoMuteButton({required this.muted, required this.onTap});
  final bool muted;
  final VoidCallback onTap;

  @override
  State<_NeoMuteButton> createState() => _NeoMuteButtonState();
}

class _NeoMuteButtonState extends State<_NeoMuteButton> {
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
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: NeoColors.white,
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
        child: Icon(
          widget.muted ? Icons.volume_off_outlined : Icons.volume_up_outlined,
          size: 18,
          color: NeoColors.black,
        ),
      ),
    );
  }
}

// ── Suggestion pill (POI contextual quick-reply) ─────────────────────────────

/// Neo-brutalist pill rendered above the chat input when a POI context is
/// active. Tapping appends the [label] to the input and triggers an auto-send.
class _SuggestionPill extends StatefulWidget {
  const _SuggestionPill({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  State<_SuggestionPill> createState() => _SuggestionPillState();
}

class _SuggestionPillState extends State<_SuggestionPill> {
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
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: NeoColors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: NeoColors.black, width: 1.5),
          boxShadow: _pressed
              ? const []
              : const [
                  BoxShadow(
                    color: NeoColors.black,
                    offset: Offset(2, 2),
                    blurRadius: 0,
                  ),
                ],
        ),
        transform: _pressed
            ? Matrix4.translationValues(2, 2, 0)
            : Matrix4.identity(),
        child: Text(
          widget.label,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.spaceGrotesk(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: NeoColors.black,
          ),
        ),
      ),
    );
  }
}

// ── Scrollable background with subtle dot-grid pattern ───────────────────────

class _ChatBackground extends StatelessWidget {
  const _ChatBackground({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SizedBox.expand(
      child: CustomPaint(painter: _DotGridPainter(), child: child),
    );
  }
}

class _DotGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFCECABE)
      ..style = PaintingStyle.fill;

    const spacing = 22.0;
    const dotRadius = 1.2;

    for (double x = spacing; x < size.width; x += spacing) {
      for (double y = spacing; y < size.height; y += spacing) {
        canvas.drawCircle(Offset(x, y), dotRadius, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
