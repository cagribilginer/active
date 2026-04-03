import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:active/core/theme/app_colors.dart';
import 'package:active/features/voice/presentation/controllers/voice_provider.dart';

/// Glassmorphism input bar overlaid at the bottom of MainCompanionScreen.
///
/// Layout (left → right):
///   [expandable TextField]  [MicButton]  [SendButton — appears when non-empty]
///
/// The MicButton uses onTapDown / onTapUp (not onLongPress) to preserve the
/// browser user-gesture context required for getUserMedia() on Chrome.
class CompanionInputBar extends ConsumerStatefulWidget {
  const CompanionInputBar({
    super.key,
    required this.controller,
    required this.onSend,
  });

  final TextEditingController controller;
  final ValueChanged<String> onSend;

  @override
  ConsumerState<CompanionInputBar> createState() =>
      _CompanionInputBarState();
}

class _CompanionInputBarState extends ConsumerState<CompanionInputBar> {
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onTextChanged);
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
    final voiceState = ref.watch(voiceControllerNotifierProvider);
    final isListening = voiceState is VoiceStateListening;
    final isProcessing = voiceState is VoiceStateProcessing;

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
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
               // ── Text field ──────────────────────────────────────────────
                Expanded(
                  child: Material(
                    color: Colors.transparent,
                    child: TextField(
                      controller: widget.controller,
                      maxLines: 3,
                      minLines: 1,
                      enabled: !isProcessing,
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

                        contentPadding: EdgeInsets.zero,
                        isDense: true,
                      ),

                      onSubmitted: (_) => _send(),
                    ),
                  ),
                ),

                const SizedBox(width: 10),

                // ── Mic button ───────────────────────────────────────────────
                // onTapDown / onTapUp preserves browser user-gesture context
                // for getUserMedia() — do NOT change to onLongPress.
                GestureDetector(
                  onTapDown: (_) => ref
                      .read(voiceControllerNotifierProvider.notifier)
                      .startHoldToTalk(),
                  onTapUp: (_) => ref
                      .read(voiceControllerNotifierProvider.notifier)
                      .stopHoldToTalk(),
                  onTapCancel: () => ref
                      .read(voiceControllerNotifierProvider.notifier)
                      .stopHoldToTalk(),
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
                              )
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
                ),

                // ── Send button (appears when text is non-empty) ─────────────
                AnimatedSize(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOut,
                  child: _hasText
                      ? Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: GestureDetector(
                            onTap: _send,
                            child: Container(
                              width: 38,
                              height: 38,
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                color: AppColors.primary,
                              ),
                              child: const Icon(
                                Icons.send_rounded,
                                color: Colors.white,
                                size: 18,
                              ),
                            ),
                          ),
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
