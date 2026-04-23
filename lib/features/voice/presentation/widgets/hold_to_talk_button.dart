import 'package:active/core/theme/app_colors.dart';
import 'package:flutter/material.dart';

/// A circular press-and-hold microphone button.
///
/// ## Why onTapDown / onTapUp instead of onLongPress
///
/// Chrome's microphone permission API (`getUserMedia`) requires the call to
/// originate from a **direct user gesture** — i.e., within the synchronous
/// JavaScript event handler for a click/touchstart event.
///
/// `GestureDetector.onLongPressStart` fires 500 ms AFTER the initial press via
/// a Dart timer.  By the time that fires, Chrome has already invalidated the
/// user-gesture context and will block the microphone request.
///
/// `onTapDown` maps directly to the browser's `mousedown`/`touchstart` event,
/// so the gesture context is preserved and `getUserMedia` succeeds.
/// `onTapUp` / `onTapCancel` fire on finger lift, completing the hold cycle.
class HoldToTalkButton extends StatelessWidget {
  const HoldToTalkButton({
    super.key,
    required this.isListening,
    required this.onHoldStart,
    required this.onHoldEnd,
  });

  final bool isListening;
  final VoidCallback onHoldStart;
  final VoidCallback onHoldEnd;

  @override
  Widget build(BuildContext context) {
    final color = isListening ? AppColors.error : AppColors.primary;

    return GestureDetector(
      // TapDown fires synchronously on mousedown/touchstart — preserves the
      // browser user-gesture context required for getUserMedia().
      onTapDown: (_) => onHoldStart(),
      // Both lift and cancel should stop recording.
      onTapUp: (_) => onHoldEnd(),
      onTapCancel: onHoldEnd,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Outer animated ring — visible only while listening
          AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
            width: isListening ? 160 : 120,
            height: isListening ? 160 : 120,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color.withValues(alpha: isListening ? 0.15 : 0),
            ),
          ),

          // Core button
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            width: isListening ? 128 : 120,
            height: isListening ? 128 : 120,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color,
              boxShadow: [
                BoxShadow(
                  color: color.withValues(alpha: 0.35),
                  blurRadius: isListening ? 24 : 16,
                  spreadRadius: isListening ? 6 : 4,
                ),
              ],
            ),
            child: Icon(
              isListening ? Icons.mic : Icons.mic_none,
              color: Colors.white,
              size: 46,
            ),
          ),
        ],
      ),
    );
  }
}
