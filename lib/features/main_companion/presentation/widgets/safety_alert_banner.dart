import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:active/core/theme/neo_theme.dart';
import 'package:active/models/safety_assessment.dart';
import 'package:active/features/main_companion/presentation/widgets/neo_widgets.dart';

/// Neo-brutalist banner displayed when the monitor agent raises a safety alert.
///
/// Anchored at the bottom of the screen (or wherever the parent positions it).
/// High severity renders red; medium renders orange.
class SafetyAlertBanner extends StatelessWidget {
  const SafetyAlertBanner({
    super.key,
    required this.alert,
    required this.onDismiss,
    required this.onFindAlternative,
  });

  final SafetyAlert alert;
  final VoidCallback onDismiss;
  final VoidCallback onFindAlternative;

  static const Color _highColor   = NeoColors.error;            // #FF3B30
  static const Color _mediumColor = Color(0xFFFF8C00);          // orange

  Color get _bannerColor =>
      alert.isHighSeverity ? _highColor : _mediumColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: _bannerColor,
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
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Header row: icon + severity label + score ────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: Row(
              children: [
                const Icon(
                  Icons.warning_rounded,
                  color: Colors.white,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Text(
                  alert.isHighSeverity ? 'HIGH RISK' : 'CAUTION',
                  style: GoogleFonts.spaceGrotesk(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    letterSpacing: 1.2,
                  ),
                ),
                const Spacer(),
                // Safety score badge
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: NeoColors.black, width: 1.5),
                  ),
                  child: Text(
                    '${alert.safetyScore}/100',
                    style: GoogleFonts.spaceGrotesk(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _bannerColor,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // ── Message ──────────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
            child: Text(
              alert.message,
              style: GoogleFonts.spaceGrotesk(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: Colors.white,
                height: 1.35,
              ),
            ),
          ),

          // ── Divider ──────────────────────────────────────────────────────
          Container(height: 2, color: NeoColors.black),

          // ── Action buttons ───────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                // Dismiss — white bg, press-sink animation via NeoActionButton
                Expanded(
                  child: NeoActionButton(
                    label: 'Dismiss',
                    onTap: onDismiss,
                    color: Colors.white,
                    textColor: NeoColors.black,
                    fullWidth: true,
                    fontSize: 14,
                    verticalPadding: 11,
                    horizontalPadding: 12,
                  ),
                ),
                const SizedBox(width: 10),
                // Find Safer Route — lime accent, dominant CTA
                Expanded(
                  flex: 2,
                  child: NeoActionButton(
                    label: 'Find Safer Route',
                    icon: Icons.alt_route_rounded,
                    onTap: onFindAlternative,
                    color: NeoColors.limeYellow,
                    textColor: NeoColors.black,
                    fullWidth: true,
                    fontSize: 14,
                    verticalPadding: 11,
                    horizontalPadding: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
