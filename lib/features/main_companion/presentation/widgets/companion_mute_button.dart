import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:active/features/main_companion/presentation/controllers/main_companion_providers.dart';
import 'package:active/features/voice/presentation/controllers/tts_provider.dart';

/// Frosted circular mute control for AI companion TTS ([ttsProvider]).
///
/// Uses [BackdropFilter] + translucent fill so it reads clearly over live AR.
class CompanionMuteButton extends ConsumerWidget {
  const CompanionMuteButton({super.key});

  static const double _size = 52;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final muted = ref.watch(ttsMutedProvider);

    return Tooltip(
      message: muted ? 'Unmute AI voice' : 'Mute AI voice',
      child: SizedBox(
        width: _size,
        height: _size,
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.38),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.35),
                blurRadius: 14,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: ClipOval(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
              child: Material(
                color: Colors.white.withValues(alpha: 0.12),
                child: InkWell(
                  onTap: () {
                    final newMuted = !muted;
                    ref.read(ttsMutedProvider.notifier).state = newMuted;
                    ref.read(ttsProvider.notifier).toggleMute(newMuted).ignore();
                  },
                  customBorder: const CircleBorder(),
                  child: Center(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 230),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      transitionBuilder: (child, animation) {
                        return FadeTransition(
                          opacity: animation,
                          child: ScaleTransition(
                            scale: Tween<double>(begin: 0.86, end: 1.0)
                                .animate(animation),
                            child: child,
                          ),
                        );
                      },
                      child: Icon(
                        muted
                            ? Icons.volume_off_rounded
                            : Icons.volume_up_rounded,
                        key: ValueKey<bool>(muted),
                        size: 26,
                        color: Colors.white,
                        shadows: const [
                          Shadow(
                            blurRadius: 10,
                            color: Color(0x88000000),
                            offset: Offset(0, 1),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
