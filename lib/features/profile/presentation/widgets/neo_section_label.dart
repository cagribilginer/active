import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:active/core/theme/neo_theme.dart';

/// Small-caps section header used throughout the redesigned ProfileScreen.
/// Renders an optional emoji or icon followed by ALL-CAPS label text.
class NeoSectionLabel extends StatelessWidget {
  const NeoSectionLabel({
    super.key,
    required this.label,
    this.emoji,
    this.icon,
  }) : assert(emoji != null || icon != null || true);

  final String label;
  final String? emoji;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (emoji != null) ...[
          Text(emoji!, style: const TextStyle(fontSize: 13)),
          const SizedBox(width: 6),
        ] else if (icon != null) ...[
          Icon(icon, size: 13, color: NeoColors.black),
          const SizedBox(width: 6),
        ],
        Text(
          label.toUpperCase(),
          style: GoogleFonts.spaceGrotesk(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: NeoColors.black,
            letterSpacing: 1.6,
          ),
        ),
      ],
    );
  }
}
