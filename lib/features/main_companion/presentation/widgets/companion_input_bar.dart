import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:active/core/theme/app_colors.dart';
import 'package:active/core/theme/neo_theme.dart';
import 'package:active/features/main_companion/presentation/controllers/main_companion_providers.dart';
import 'package:active/features/voice/presentation/controllers/voice_provider.dart';

/// Input bar for the companion interface.
///
/// Renders two distinct styles controlled by [chatMode]:
///   • [chatMode] = false (default) — glassmorphic dark overlay for the
///     main AR screen.
///   • [chatMode] = true — neo-brutalist white card for the full-screen
///     chat page (2 px black border, 4 px hard shadow, no blur).
///
/// Layout (left → right): [expandable TextField] · [MicButton] ·
///   [SendButton — visible when text is non-empty]
///
/// The MicButton uses onTapDown / onTapUp (not onLongPress) to preserve the
/// browser user-gesture context required for getUserMedia() on Chrome.
class CompanionInputBar extends ConsumerStatefulWidget {
  const CompanionInputBar({
    super.key,
    required this.controller,
    required this.onSend,
    required this.onStop,
    this.chatMode = false,
    this.onDismiss,
    this.singleTapMic = false,
    this.onMicActivated,
  });

  final TextEditingController controller;
  final ValueChanged<String> onSend;
  final VoidCallback onStop;

  /// When true renders a light neo-brutalist style instead of glassmorphic.
  final bool chatMode;
  final VoidCallback? onDismiss;
  final bool singleTapMic;

  /// Called synchronously when the AR-bar mic is pressed (before STT starts).
  /// Use this to inject a place mention into the text field.
  final VoidCallback? onMicActivated;

  @override
  ConsumerState<CompanionInputBar> createState() => _CompanionInputBarState();
}

class _CompanionInputBarState extends ConsumerState<CompanionInputBar> {
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onTextChanged);
    // Important for programmatic text insertion (e.g. STT transcript): if the
    // controller is already non-empty when this widget mounts, show Send
    // immediately instead of waiting for a new keystroke.
    _onTextChanged();
  }

  @override
  void didUpdateWidget(covariant CompanionInputBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onTextChanged);
      widget.controller.addListener(_onTextChanged);
      _onTextChanged();
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onTextChanged);
    super.dispose();
  }

  void _onTextChanged() {
    final hasText = widget.controller.text.trim().isNotEmpty;
    if (hasText != _hasText) setState(() => _hasText = hasText);
  }

  void _send() {
    final text = widget.controller.text.trim();
    if (text.isEmpty) return;
    widget.onSend(text);
    widget.controller.clear();
  }

  @override
  Widget build(BuildContext context) {
    return widget.chatMode ? _buildChatBar() : _buildArBar();
  }

  // ── Neo-brutalist chat-mode bar ─────────────────────────────────────────

  Widget _buildChatBar() {
    final voiceState = ref.watch(voiceControllerNotifierProvider);
    final isListening = voiceState is VoiceStateListening;
    final isProcessing = voiceState is VoiceStateProcessing;
    final aiInProgress = ref.watch(aiResponseInProgressProvider);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: NeoColors.white,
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
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Text field
            Expanded(
              child: Material(
                color: Colors.transparent,
                child: TextField(
                  controller: widget.controller,
                  maxLines: 3,
                  minLines: 1,
                  textAlignVertical: TextAlignVertical.center,
                  enabled: !isProcessing && !aiInProgress,
                  textInputAction: TextInputAction.newline,
                  cursorColor: NeoColors.black,
                  style: GoogleFonts.inter(
                    fontSize: 15,
                    color: NeoColors.textPrimary,
                    height: 1.4,
                  ),
                  decoration: InputDecoration(
                    hintText: isProcessing
                        ? 'Transcribing…'
                        : aiInProgress
                        ? 'Tap Stop button to interrupt'
                        : isListening
                        ? 'Listening…'
                        : 'Ask your companion…',
                    hintStyle: GoogleFonts.inter(
                      fontSize: 15,
                      color: NeoColors.textHint,
                    ),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    filled: false,
                    contentPadding: const EdgeInsets.symmetric(vertical: 2),
                    isDense: true,
                  ),
                  onSubmitted: (_) => aiInProgress ? null : _send(),
                ),
              ),
            ),

            const SizedBox(width: 10),

            if (widget.onDismiss != null) ...[
              _DismissButton(onTap: widget.onDismiss!),
              const SizedBox(width: 8),
            ],

            // Mic button — always visible, lime-yellow in chat mode.
            // When the Send button appears it slides in to the right of Mic,
            // pushing Mic leftward (AnimatedSize expands the Send slot).
            _MicButton(
              isListening: isListening,
              isProcessing: isProcessing || aiInProgress,
              chatMode: true,
              singleTapMic: widget.singleTapMic,
              onTapDown: aiInProgress
                  ? () {}
                  : () {
                      widget.onMicActivated?.call();
                      ref
                          .read(voiceControllerNotifierProvider.notifier)
                          .startHoldToTalk();
                    },
              onTapUp: aiInProgress
                  ? () {}
                  : () => ref
                        .read(voiceControllerNotifierProvider.notifier)
                        .stopHoldToTalk(),
              onTap: aiInProgress
                  ? () {}
                  : () => ref
                        .read(voiceControllerNotifierProvider.notifier)
                        .startTapToTalk(),
            ),

            // Send button — slides in from the right when text is non-empty,
            // pushing the Mic button to its left.
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              child: aiInProgress
                  ? Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: _SendButton(
                        onTap: widget.onStop,
                        chatMode: true,
                        isStop: true,
                      ),
                    )
                  : _hasText
                  ? Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: _SendButton(onTap: _send, chatMode: true),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }

  // ── Glassmorphic AR-overlay bar ─────────────────────────────────────────

  Widget _buildArBar() {
    final voiceState = ref.watch(voiceControllerNotifierProvider);
    final isListening = voiceState is VoiceStateListening;
    final isProcessing = voiceState is VoiceStateProcessing;
    final aiInProgress = ref.watch(aiResponseInProgressProvider);

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.38),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: isListening
                    ? AppColors.error.withValues(alpha: 0.70)
                    : Colors.white.withValues(alpha: 0.15),
                width: isListening ? 1.5 : 1.0,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Material(
                    color: Colors.transparent,
                    child: TextField(
                      controller: widget.controller,
                      maxLines: 3,
                      minLines: 1,
                      textAlignVertical: TextAlignVertical.center,
                      enabled: !isProcessing && !aiInProgress,
                      textInputAction: TextInputAction.newline,
                      cursorColor: Colors.white,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        height: 1.4,
                      ),
                      decoration: InputDecoration(
                        hintText: isProcessing
                            ? 'Transcribing…'
                            : aiInProgress
                            ? 'AI is responding… tap Stop to interrupt'
                            : isListening
                            ? 'Listening…'
                            : 'Ask your companion…',
                        hintStyle: const TextStyle(
                          color: Colors.white54,
                          fontSize: 15,
                        ),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        disabledBorder: InputBorder.none,
                        filled: false,
                        fillColor: Colors.transparent,
                        contentPadding: const EdgeInsets.symmetric(vertical: 2),
                        isDense: true,
                      ),
                      onSubmitted: (_) => aiInProgress ? null : _send(),
                    ),
                  ),
                ),

                const SizedBox(width: 10),

                _MicButton(
                  isListening: isListening,
                  isProcessing: isProcessing || aiInProgress,
                  chatMode: false,
                  singleTapMic: false,
                  onTapDown: aiInProgress
                      ? () {}
                      : () {
                          widget.onMicActivated?.call();
                          ref
                              .read(voiceControllerNotifierProvider.notifier)
                              .startHoldToTalk();
                        },
                  onTapUp: aiInProgress
                      ? () {}
                      : () => ref
                            .read(voiceControllerNotifierProvider.notifier)
                            .stopHoldToTalk(),
                  onTap: () {},
                ),

                AnimatedSize(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOut,
                  child: aiInProgress
                      ? Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: _SendButton(
                            onTap: widget.onStop,
                            chatMode: false,
                            isStop: true,
                          ),
                        )
                      : _hasText
                      ? Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: _SendButton(onTap: _send, chatMode: false),
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Mic button ────────────────────────────────────────────────────────────────

class _MicButton extends StatelessWidget {
  const _MicButton({
    required this.isListening,
    required this.isProcessing,
    required this.chatMode,
    required this.singleTapMic,
    required this.onTapDown,
    required this.onTapUp,
    required this.onTap,
  });

  final bool isListening;
  final bool isProcessing;
  final bool chatMode;
  final bool singleTapMic;
  final VoidCallback onTapDown;
  final VoidCallback onTapUp;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    if (chatMode) {
      if (singleTapMic) {
        return GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: isListening ? AppColors.error : NeoColors.limeYellow,
              shape: BoxShape.circle,
              border: Border.all(color: NeoColors.black, width: 1.5),
            ),
            child: isProcessing
                ? const Padding(
                    padding: EdgeInsets.all(10),
                    child: CircularProgressIndicator(
                      color: NeoColors.black,
                      strokeWidth: 2,
                    ),
                  )
                : Icon(
                    isListening ? Icons.mic : Icons.mic_none_rounded,
                    color: NeoColors.black,
                    size: 20,
                  ),
          ),
        );
      }

      // Listener gives raw pointer events, bypassing the gesture arena. This
      // guarantees onPointerUp fires even when the finger drifts outside the
      // button while holding — critical for reliable hold-to-talk release.
      // HitTestBehavior.opaque ensures the entire bounding box is hit-testable
      // even during redraws (e.g. when the spinner replaces the icon).
      return Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (_) => onTapDown(),
        onPointerUp: (_) => onTapUp(),
        onPointerCancel: (_) => onTapUp(),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: isListening ? AppColors.error : NeoColors.limeYellow,
            shape: BoxShape.circle,
            border: Border.all(color: NeoColors.black, width: 1.5),
          ),
          child: isProcessing
              ? const Padding(
                  padding: EdgeInsets.all(10),
                  child: CircularProgressIndicator(
                    color: NeoColors.black,
                    strokeWidth: 2,
                  ),
                )
              : Icon(
                  isListening ? Icons.mic : Icons.mic_none_rounded,
                  color: NeoColors.black,
                  size: 20,
                ),
        ),
      );
    }

    // Dark / glassmorphic AR-overlay mode.
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (_) => onTapDown(),
      onPointerUp: (_) => onTapUp(),
      onPointerCancel: (_) => onTapUp(),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: isListening
              ? AppColors.error.withValues(alpha: 0.90)
              : isProcessing
              ? AppColors.primary.withValues(alpha: 0.50)
              : Colors.white.withValues(alpha: 0.15),
          boxShadow: isListening
              ? [
                  BoxShadow(
                    color: AppColors.error.withValues(alpha: 0.40),
                    blurRadius: 12,
                    spreadRadius: 2,
                  ),
                ]
              : null,
        ),
        child: isProcessing
            ? const Padding(
                padding: EdgeInsets.all(10),
                child: CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 2,
                ),
              )
            : Icon(
                isListening ? Icons.mic : Icons.mic_none,
                color: Colors.white,
                size: 20,
              ),
      ),
    );
  }
}

// ── Send button ───────────────────────────────────────────────────────────────

class _SendButton extends StatelessWidget {
  const _SendButton({
    required this.onTap,
    required this.chatMode,
    this.isStop = false,
  });
  final VoidCallback onTap;
  final bool chatMode;
  final bool isStop;

  @override
  Widget build(BuildContext context) {
    if (chatMode) {
      return GestureDetector(
        onTap: onTap,
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: isStop ? NeoColors.coral : NeoColors.white,
            shape: BoxShape.circle,
            border: Border.all(color: NeoColors.black, width: 1.5),
          ),
          child: Icon(
            isStop ? Icons.stop_rounded : Icons.arrow_upward_rounded,
            color: NeoColors.black,
            size: isStop ? 18 : 20,
          ),
        ),
      );
    }

    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: isStop ? AppColors.error : AppColors.primary,
        ),
        child: Icon(
          isStop ? Icons.stop_rounded : Icons.send_rounded,
          color: Colors.white,
          size: 18,
        ),
      ),
    );
  }
}

class _DismissButton extends StatelessWidget {
  const _DismissButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: NeoColors.white,
          shape: BoxShape.circle,
          border: Border.all(color: NeoColors.black, width: 1.5),
        ),
        child: const Icon(
          Icons.close_rounded,
          color: NeoColors.black,
          size: 20,
        ),
      ),
    );
  }
}
