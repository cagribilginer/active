import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:active/core/theme/neo_theme.dart';
import 'package:active/features/main_companion/presentation/controllers/main_companion_message_controller.dart';
import 'package:active/features/main_companion/presentation/controllers/main_companion_providers.dart';
import 'package:active/features/main_companion/presentation/widgets/chat_message_list.dart';
import 'package:active/features/main_companion/presentation/widgets/companion_input_bar.dart';
import 'package:active/features/voice/presentation/controllers/voice_provider.dart';

class MainCompanionChatPage extends ConsumerStatefulWidget {
  const MainCompanionChatPage({super.key});

  @override
  ConsumerState<MainCompanionChatPage> createState() =>
      _MainCompanionChatPageState();
}

class _MainCompanionChatPageState
    extends ConsumerState<MainCompanionChatPage> {
  final TextEditingController _inputController = TextEditingController();
  Timer? _autoSendTimer;
  late final dynamic _voiceNotifier;

  @override
  void initState() {
    super.initState();
    _voiceNotifier = ref.read(voiceControllerNotifierProvider.notifier);
  }

  @override
  void dispose() {
    _voiceNotifier.reset();
    _autoSendTimer?.cancel();
    _inputController.dispose();
    super.dispose();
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

    final muted = ref.watch(ttsMutedProvider);

    return Scaffold(
      backgroundColor: NeoColors.chatBackground,
      // Custom app-bar built inline so it matches the neo-brutalist design
      // (white card with border, no elevation, Space Grotesk title).
      appBar: _buildAppBar(context, muted),
      body: Column(
        children: [
          const Expanded(
            child: _ChatBackground(
              child: ChatMessageList(
                chatMode: true,
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: CompanionInputBar(
              controller: _inputController,
              onSend: _handleSend,
              chatMode: true,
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
          border: Border(
            bottom: BorderSide(color: NeoColors.black, width: 2),
          ),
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
                  onTap: () =>
                      ref.read(ttsMutedProvider.notifier).state = !muted,
                ),
              ],
            ),
          ),
        ),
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
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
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
                  )
                ]
              : const [
                  BoxShadow(
                    color: NeoColors.black,
                    offset: Offset(3, 3),
                    blurRadius: 0,
                  )
                ],
        ),
        transform: _pressed
            ? Matrix4.translationValues(1.5, 1.5, 0)
            : Matrix4.identity(),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.arrow_back_rounded,
                size: 16, color: NeoColors.black),
            const SizedBox(width: 5),
            Text(
              'Back',
              style: GoogleFonts.spaceGrotesk(
                fontSize: 13,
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
                  )
                ]
              : const [
                  BoxShadow(
                    color: NeoColors.black,
                    offset: Offset(3, 3),
                    blurRadius: 0,
                  )
                ],
        ),
        transform: _pressed
            ? Matrix4.translationValues(1.5, 1.5, 0)
            : Matrix4.identity(),
        child: Icon(
          widget.muted
              ? Icons.volume_off_outlined
              : Icons.volume_up_outlined,
          size: 18,
          color: NeoColors.black,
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
    return CustomPaint(
      painter: _DotGridPainter(),
      child: child,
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
