import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:active/core/theme/neo_theme.dart';
import 'package:active/features/health/presentation/providers/step_count_provider.dart';

/// Neo-brutalist status pill anchored at the top of the screen.
///
/// Shows only the live step count — the mute toggle has been moved to the
/// standalone [_MuteIconButton] below the profile avatar.
class StatusBarPill extends ConsumerWidget {
  const StatusBarPill({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stepCountAsync = ref.watch(stepCountProvider);

    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
        decoration: BoxDecoration(
          color: NeoColors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: NeoColors.black, width: 2),
          boxShadow: const [
            BoxShadow(
              color: NeoColors.black,
              offset: Offset(3, 3),
              blurRadius: 0,
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.directions_walk_rounded,
              color: NeoColors.black,
              size: 15,
            ),
            const SizedBox(width: 5),
            stepCountAsync.when(
              data: (steps) => Text(
                '${_formatSteps(steps)} steps',
                style: GoogleFonts.spaceGrotesk(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: NeoColors.black,
                ),
              ),
              loading: () => Text(
                '— steps',
                style: GoogleFonts.spaceGrotesk(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: NeoColors.textSecondary,
                ),
              ),
              error: (_, __) => Text(
                '— steps',
                style: GoogleFonts.spaceGrotesk(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: NeoColors.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Formats a step count for the compact pill UI.
  ///
  /// - Under 1 000:  "847"
  /// - 1 000–9 999:  "1.2k"
  /// - 10 000+:      "10k", "12.5k"
  String _formatSteps(int steps) {
    if (steps < 1000) return steps.toString();
    final k = steps / 1000;
    return k == k.truncateToDouble()
        ? '${k.toInt()}k'
        : '${k.toStringAsFixed(1)}k';
  }
}
