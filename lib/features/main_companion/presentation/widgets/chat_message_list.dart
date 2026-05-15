import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:get_it/get_it.dart';

import 'package:active/core/theme/neo_theme.dart';
import 'package:active/features/ar_experience/data/services/ar_session_service.dart';
import 'package:active/features/ar_experience/data/services/place_details_service.dart';
import 'package:active/features/ar_experience/data/services/poi_service.dart';
import 'package:active/features/companion/domain/entities/map_pin_entity.dart';
import 'package:active/features/main_companion/domain/models/chat_message.dart';
import 'package:active/features/main_companion/presentation/controllers/main_companion_providers.dart';
import 'package:active/features/navigation/domain/map_pin_extensions.dart';
import 'package:active/features/navigation/presentation/controllers/start_route_action.dart';
import 'package:active/features/places/domain/place_category.dart';

/// Scrollable chat bubble list — newest message at the bottom.
///
/// Pass [chatMode] = true for the full-screen chat page (light backgrounds,
/// neo-brutalist card bubbles).  Leave it false for the dark AR overlay mode.
class ChatMessageList extends ConsumerStatefulWidget {
  const ChatMessageList({super.key, this.chatMode = false});

  /// When true, renders bubbles in the light neo-brutalist style.
  final bool chatMode;

  @override
  ConsumerState<ChatMessageList> createState() => _ChatMessageListState();
}

class _ChatMessageListState extends ConsumerState<ChatMessageList> {
  final ScrollController _scrollCtrl = ScrollController();

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollCtrl.hasClients) return;
      _scrollCtrl.animateTo(
        0,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final messages = ref.watch(chatMessagesProvider);

    ref.listen<List<ChatMessage>>(chatMessagesProvider, (_, __) {
      _scrollToBottom();
    });

    if (messages.isEmpty) return const SizedBox.shrink();

    return ListView.builder(
      controller: _scrollCtrl,
      reverse: true,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      itemCount: messages.length,
      itemBuilder: (context, index) {
        final message = messages[messages.length - 1 - index];
        return _MessageTile(message: message, chatMode: widget.chatMode);
      },
    );
  }
}

// ── Message tile ──────────────────────────────────────────────────────────────

class _MessageTile extends StatelessWidget {
  const _MessageTile({required this.message, required this.chatMode});

  final ChatMessage message;
  final bool chatMode;

  @override
  Widget build(BuildContext context) {
    final isUser = message.role == ChatRole.user;
    final isThinking = !isUser && message.isStreaming && message.text.isEmpty;
    final width = MediaQuery.of(context).size.width;

    final timeStr =
        '${message.timestamp.hour.toString().padLeft(2, '0')}:'
        '${message.timestamp.minute.toString().padLeft(2, '0')}';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: isUser
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          if (!isUser)
            // A.C.T.I.V.E avatar + name row
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: _AiHeader(chatMode: chatMode),
            ),

          if (isThinking)
            _ThinkingBubble(chatMode: chatMode)
          else if (isUser)
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: width * 0.72),
              child: _UserBubble(
                text: message.text,
                mention: message.mention,
                chatMode: chatMode,
              ),
            )
          else
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: width * 0.86),
              child: _AiBubble(message: message, chatMode: chatMode),
            ),

          const SizedBox(height: 3),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              timeStr,
              style: TextStyle(
                color: chatMode ? NeoColors.textHint : Colors.white54,
                fontSize: 11,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── A.C.T.I.V.E header row (avatar + name) ────────────────────────────────────

class _AiHeader extends StatelessWidget {
  const _AiHeader({required this.chatMode});
  final bool chatMode;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Robot avatar — neo-brutalist square
        Container(
          width: 32,
          height: 32,
          decoration: chatMode
              ? BoxDecoration(
                  color: NeoColors.limeYellow,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: NeoColors.black, width: 1.5),
                  boxShadow: const [
                    BoxShadow(
                      color: NeoColors.black,
                      offset: Offset(2, 2),
                      blurRadius: 0,
                    ),
                  ],
                )
              : BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
          child: const Icon(
            Icons.smart_toy_outlined,
            size: 18,
            color: NeoColors.black,
          ),
        ),
        const SizedBox(width: 8),
        Text(
          'A.C.T.I.V.E ✦',
          style: GoogleFonts.spaceGrotesk(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: chatMode ? NeoColors.textSecondary : Colors.white70,
          ),
        ),
      ],
    );
  }
}

// ── User bubble ───────────────────────────────────────────────────────────────

class _UserBubble extends StatelessWidget {
  const _UserBubble({required this.text, required this.chatMode, this.mention});

  final String text;
  final String? mention;
  final bool chatMode;

  @override
  Widget build(BuildContext context) {
    if (chatMode) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: const BoxDecoration(
          color: NeoColors.black,
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(16),
            topRight: Radius.circular(16),
            bottomLeft: Radius.circular(16),
            bottomRight: Radius.circular(4),
          ),
        ),
        child: RichText(
          text: TextSpan(
            style: GoogleFonts.inter(
              fontSize: 15,
              color: Colors.white,
              height: 1.45,
            ),
            children: _buildMentionSpans(text: text, baseColor: Colors.white),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: const BoxDecoration(
        color: Color(0xFF007AFF),
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(18),
          topRight: Radius.circular(18),
          bottomLeft: Radius.circular(18),
          bottomRight: Radius.circular(4),
        ),
      ),
      child: RichText(
        text: TextSpan(
          style: const TextStyle(
            color: Colors.white,
            fontSize: 15,
            height: 1.4,
          ),
          children: _buildMentionSpans(text: text, baseColor: Colors.white),
        ),
      ),
    );
  }

  List<TextSpan> _buildMentionSpans({
    required String text,
    required Color baseColor,
  }) {
    final m = mention;
    if (m != null && m.isNotEmpty && text.startsWith(m)) {
      return [
        TextSpan(
          text: m,
          style: const TextStyle(color: Colors.blue),
        ),
        if (text.length > m.length)
          TextSpan(
            text: text.substring(m.length),
            style: TextStyle(color: baseColor),
          ),
      ];
    }
    return [
      TextSpan(
        text: text,
        style: TextStyle(color: baseColor),
      ),
    ];
  }
}

// ── AI bubble ─────────────────────────────────────────────────────────────────

class _AiBubble extends StatelessWidget {
  const _AiBubble({required this.message, required this.chatMode});

  final ChatMessage message;
  final bool chatMode;

  @override
  Widget build(BuildContext context) {
    if (chatMode) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: NeoColors.white,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(4),
            topRight: Radius.circular(16),
            bottomLeft: Radius.circular(16),
            bottomRight: Radius.circular(16),
          ),
          border: Border.all(color: NeoColors.black, width: 2),
          boxShadow: const [
            BoxShadow(
              color: NeoColors.black,
              offset: Offset(4, 4),
              blurRadius: 0,
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Message text
            Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Flexible(
                  child: Text(
                    message.text,
                    style: GoogleFonts.inter(
                      fontSize: 15,
                      color: NeoColors.textPrimary,
                      height: 1.45,
                    ),
                  ),
                ),
                if (message.isStreaming) ...[
                  const SizedBox(width: 2),
                  const _BlinkingCursor(dark: true),
                ],
              ],
            ),

            // Embedded place result cards.
            // Show 1 card when replying to a specific place mention,
            // up to 3 cards for general nearby / search results.
            if (message.mapPins.isNotEmpty)
              ...message.mapPins
                  .take(message.placeId != null ? 1 : 3)
                  .map((pin) => _InlinePlaceCard(pin: pin)),
          ],
        ),
      );
    }

    // Dark (AR overlay) mode
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.10),
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(4),
          topRight: Radius.circular(18),
          bottomLeft: Radius.circular(18),
          bottomRight: Radius.circular(18),
        ),
        border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Flexible(
            child: Text(
              message.text,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                height: 1.4,
              ),
            ),
          ),
          if (message.isStreaming) ...[
            const SizedBox(width: 2),
            const _BlinkingCursor(dark: false),
          ],
        ],
      ),
    );
  }
}

// ── Inline place result card inside AI bubble ─────────────────────────────────

class _InlinePlaceCard extends ConsumerWidget {
  const _InlinePlaceCard({required this.pin});
  final MapPinEntity pin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      margin: const EdgeInsets.only(top: 10),
      decoration: BoxDecoration(
        color: NeoColors.limeYellow,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: NeoColors.black, width: 1.5),
        boxShadow: const [
          BoxShadow(
            color: NeoColors.black,
            offset: Offset(3, 3),
            blurRadius: 0,
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        child: Row(
          children: [
            const Icon(Icons.place_rounded, size: 15, color: NeoColors.black),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                pin.label,
                style: GoogleFonts.spaceGrotesk(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: NeoColors.black,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 6),
            // Info button — opens details sheet
            GestureDetector(
              onTap: () => _showDetails(context, ref),
              behavior: HitTestBehavior.opaque,
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 2, vertical: 2),
                child: Icon(
                  Icons.info_outline_rounded,
                  size: 16,
                  color: NeoColors.black,
                ),
              ),
            ),
            const SizedBox(width: 6),
            // Navigate button
            _InlineNavigateButton(
              enabled: pin.hasCoordinates,
              onTap: () => _onNavigate(context, ref),
            ),
          ],
        ),
      ),
    );
  }

  void _showDetails(BuildContext context, WidgetRef ref) {
    final future = PlaceDetailsService.fetch(
      placeId: pin.placeId,
      fallbackName: pin.label,
    );
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _PlaceDetailsSheet(pin: pin, detailsFuture: future),
    );
  }

  void _onNavigate(BuildContext context, WidgetRef ref) {
    final arPoi = pin.toArPoi();
    if (arPoi != null) {
      startRouteToPoi(ref, arPoi);
      // Close the chat page to reveal the AR view + mini map.
      Navigator.of(context).popUntil((r) => r.isFirst);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Location not available for this place'),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }
}

// ── Inline navigate button with press animation ───────────────────────────────

class _InlineNavigateButton extends StatefulWidget {
  const _InlineNavigateButton({required this.enabled, required this.onTap});

  final bool enabled;
  final VoidCallback onTap;

  @override
  State<_InlineNavigateButton> createState() => _InlineNavigateButtonState();
}

class _InlineNavigateButtonState extends State<_InlineNavigateButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: widget.enabled ? (_) => setState(() => _pressed = true) : null,
      onTapUp: widget.enabled
          ? (_) {
              setState(() => _pressed = false);
              widget.onTap();
            }
          : null,
      onTapCancel: widget.enabled
          ? () => setState(() => _pressed = false)
          : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 80),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: NeoColors.black,
          borderRadius: BorderRadius.circular(7),
          boxShadow: [
            BoxShadow(
              color: NeoColors.black,
              offset: _pressed ? const Offset(1, 1) : const Offset(2, 2),
              blurRadius: 0,
            ),
          ],
        ),
        transform: _pressed
            ? Matrix4.translationValues(1, 1, 0)
            : Matrix4.identity(),
        child: const Icon(
          Icons.navigation_rounded,
          size: 14,
          color: NeoColors.limeYellow,
        ),
      ),
    );
  }
}

// ── Place details bottom sheet ────────────────────────────────────────────────

class _PlaceDetailsSheet extends ConsumerWidget {
  const _PlaceDetailsSheet({required this.pin, required this.detailsFuture});

  final MapPinEntity pin;
  final Future<PlaceDetails?> detailsFuture;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Prefer the AR session's pre-computed distance (already known for nearby
    // POIs). For AI-suggested places not in the session, compute directly from
    // the pin's coordinates and the device's latest known location.
    String distanceLabel = '—';
    try {
      final session = GetIt.instance<ArSessionService>();
      final arDistKm = session.activePoiById(pin.placeId)?.distanceKm;
      if (arDistKm != null) {
        distanceLabel = arDistKm < 1
            ? '${(arDistKm * 1000).round()} m'
            : '${arDistKm.toStringAsFixed(1)} km';
      } else if (pin.hasCoordinates) {
        final loc = session.latestLocation;
        if (loc?.latitude != null && loc?.longitude != null) {
          final distM = haversineDistance(
            loc!.latitude!,
            loc.longitude!,
            pin.latitude!,
            pin.longitude!,
          );
          final distKm = distM / 1000.0;
          distanceLabel = distKm < 1
              ? '${distM.round()} m'
              : '${distKm.toStringAsFixed(1)} km';
        }
      }
    } catch (_) {}

    return Container(
      decoration: const BoxDecoration(
        color: NeoColors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        border: Border(
          top: BorderSide(color: NeoColors.black, width: NeoDimensions.borderWidth),
          left: BorderSide(color: NeoColors.black, width: NeoDimensions.borderWidth),
          right: BorderSide(color: NeoColors.black, width: NeoDimensions.borderWidth),
        ),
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
          // Drag handle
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
          // Name row — always visible while details load
          Row(
            children: [
              FutureBuilder<PlaceDetails?>(
                future: detailsFuture,
                builder: (_, snap) {
                  final category = PlaceCategory.fromTypes(
                    snap.data?.types ?? [],
                  );
                  return Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: category.color.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(category.icon, color: category.color, size: 20),
                  );
                },
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  pin.label,
                  style: GoogleFonts.spaceGrotesk(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: NeoColors.black,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(color: Color(0xFFE5E5E5), height: 1),
          const SizedBox(height: 12),
          // Detail rows — spinner while loading, populated once resolved
          FutureBuilder<PlaceDetails?>(
            future: detailsFuture,
            builder: (_, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 32),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              final details = snap.data;
              final category = PlaceCategory.fromTypes(details?.types ?? []);

              final ratingLabel = details?.rating == null
                  ? '—'
                  : '${details!.rating!.toStringAsFixed(1)}'
                        '${details.userRatingsTotal == null ? '' : ' (${details.userRatingsTotal})'}';

              final statusLabel = details?.isOpen == null
                  ? '—'
                  : (details!.isOpen! ? 'Open now' : 'Closed');

              final statusColor = details?.isOpen == null
                  ? NeoColors.textHint
                  : (details!.isOpen! ? NeoColors.success : NeoColors.error);

              final priceLabel = details?.priceLevel == null
                  ? null
                  : (details!.priceLevel! <= 0
                        ? 'Free'
                        : '\$' * details.priceLevel!.clamp(1, 4));

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  _PlaceDetailRow(label: 'Rating', value: ratingLabel),
                  _PlaceDetailRow(
                    label: 'Status',
                    value: statusLabel,
                    valueColor: statusColor,
                  ),
                  _PlaceDetailRow(label: 'Distance', value: distanceLabel),
                  _PlaceDetailRow(label: 'Category', value: category.shortLabel),
                  if (priceLabel != null)
                    _PlaceDetailRow(label: 'Price', value: priceLabel),
                ],
              );
            },
          ),
          const SizedBox(height: 16),
          _SheetNavigateButton(
            enabled: pin.hasCoordinates,
            onTap: () {
              final arPoi = pin.toArPoi();
              if (arPoi != null) {
                // startRouteToPoi must run BEFORE the sheet pops so its
                // synchronous ref.read(...) calls execute while this
                // WidgetRef is still mounted. popUntil then collapses the
                // sheet + chat page in one go to reveal the AR mini-map.
                startRouteToPoi(ref, arPoi);
                Navigator.of(context).popUntil((r) => r.isFirst);
              }
            },
          ),
        ],
      ),
    );
  }
}

class _PlaceDetailRow extends StatelessWidget {
  const _PlaceDetailRow({
    required this.label,
    required this.value,
    this.valueColor,
  });

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          SizedBox(
            width: 80,
            child: Text(
              label,
              style: GoogleFonts.inter(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: NeoColors.textSecondary,
              ),
            ),
          ),
          Text(
            value,
            style: GoogleFonts.spaceGrotesk(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: valueColor ?? NeoColors.black,
            ),
          ),
        ],
      ),
    );
  }
}

class _SheetNavigateButton extends StatefulWidget {
  const _SheetNavigateButton({required this.onTap, this.enabled = true});

  final VoidCallback onTap;
  final bool enabled;

  @override
  State<_SheetNavigateButton> createState() => _SheetNavigateButtonState();
}

class _SheetNavigateButtonState extends State<_SheetNavigateButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: widget.enabled ? (_) => setState(() => _pressed = true) : null,
      onTapUp: widget.enabled
          ? (_) {
              setState(() => _pressed = false);
              widget.onTap();
            }
          : null,
      onTapCancel: widget.enabled
          ? () => setState(() => _pressed = false)
          : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 80),
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 13),
        decoration: BoxDecoration(
          color: widget.enabled ? NeoColors.limeYellow : NeoColors.textHint,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: NeoColors.black,
            width: NeoDimensions.borderWidth,
          ),
          boxShadow: [
            BoxShadow(
              color: NeoColors.black,
              offset: _pressed ? const Offset(1.5, 1.5) : const Offset(3, 3),
              blurRadius: 0,
            ),
          ],
        ),
        transform: _pressed
            ? Matrix4.translationValues(1.5, 1.5, 0)
            : Matrix4.identity(),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.navigation_rounded,
              size: 16,
              color: NeoColors.black,
            ),
            const SizedBox(width: 8),
            Text(
              'Navigate',
              style: GoogleFonts.spaceGrotesk(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: NeoColors.black,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Thinking bubble (pulsing italic text) ─────────────────────────────────────

class _ThinkingBubble extends StatefulWidget {
  const _ThinkingBubble({required this.chatMode});
  final bool chatMode;

  @override
  State<_ThinkingBubble> createState() => _ThinkingBubbleState();
}

class _ThinkingBubbleState extends State<_ThinkingBubble>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fade;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _fade = Tween<double>(
      begin: 0.40,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _fade,
      child: widget.chatMode ? _chatBubble() : _darkBubble(),
    );
  }

  Widget _chatBubble() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: NeoColors.white,
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(4),
          topRight: Radius.circular(16),
          bottomLeft: Radius.circular(16),
          bottomRight: Radius.circular(16),
        ),
        border: Border.all(color: NeoColors.black, width: 2),
        boxShadow: const [
          BoxShadow(
            color: NeoColors.black,
            offset: Offset(4, 4),
            blurRadius: 0,
          ),
        ],
      ),
      child: Text(
        'Thinking...',
        style: GoogleFonts.inter(
          fontSize: 15,
          fontStyle: FontStyle.italic,
          fontWeight: FontWeight.w300,
          color: NeoColors.textSecondary,
          height: 1.45,
        ),
      ),
    );
  }

  Widget _darkBubble() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.10),
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(4),
          topRight: Radius.circular(18),
          bottomLeft: Radius.circular(18),
          bottomRight: Radius.circular(18),
        ),
        border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
      ),
      child: const Text(
        'Thinking',
        style: TextStyle(
          color: Colors.white70,
          fontStyle: FontStyle.italic,
          fontWeight: FontWeight.w300,
          fontSize: 15,
          height: 1.4,
        ),
      ),
    );
  }
}

// ── Blinking cursor ───────────────────────────────────────────────────────────

class _BlinkingCursor extends StatefulWidget {
  const _BlinkingCursor({required this.dark});
  final bool dark;

  @override
  State<_BlinkingCursor> createState() => _BlinkingCursorState();
}

class _BlinkingCursorState extends State<_BlinkingCursor>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (_, __) => Opacity(
        opacity: _controller.value >= 0.5 ? 1.0 : 0.0,
        child: Text(
          '▍',
          style: TextStyle(
            color: widget.dark ? NeoColors.textSecondary : Colors.white70,
            fontSize: 15,
            height: 1.4,
          ),
        ),
      ),
    );
  }
}

