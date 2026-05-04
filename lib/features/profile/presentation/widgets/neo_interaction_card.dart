import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:active/core/theme/neo_theme.dart';

/// Selectable vertical card for the "Preferred Interaction Style" section.
/// Active state: black background, lime-yellow icon container, white text.
/// Inactive state: white background, grey icon container, black text.
class NeoInteractionCard extends StatelessWidget {
  const NeoInteractionCard({
    super.key,
    required this.iconData,
    required this.title,
    required this.subtitle,
    required this.active,
    required this.onTap,
  });

  final IconData iconData;
  final String title;
  final String subtitle;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 10),
        constraints: const BoxConstraints(minHeight: 176),
        decoration: BoxDecoration(
          color: active ? NeoColors.black : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: NeoColors.black, width: 2),
          boxShadow: [NeoShadows.hard],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Icon container
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: active ? NeoColors.limeYellow : const Color(0xFFF0F0F0),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(iconData, size: 22, color: NeoColors.black),
            ),
            const SizedBox(height: 10),
            Text(
              title,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.spaceGrotesk(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: active ? Colors.white : NeoColors.black,
                height: 1.2,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                fontSize: 11,
                fontWeight: FontWeight.w400,
                color: active
                    ? Colors.white.withAlpha(180)
                    : NeoColors.textSecondary,
                height: 1.35,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
