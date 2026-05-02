import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:active/core/theme/neo_theme.dart';
import 'package:active/features/navigation/data/models/route_result.dart';
import 'package:active/models/safety_assessment.dart';

class SafeRouteCard extends StatelessWidget {
  const SafeRouteCard({
    super.key,
    required this.route,
    required this.assessment,
    required this.isSelected,
    required this.onSelect,
  });

  final RouteResult route;
  final SafetyAssessment assessment;
  final bool isSelected;
  final VoidCallback onSelect;

  Color get _scoreColor {
    if (assessment.safetyScore >= 70) return const Color(0xFF34C759);
    if (assessment.safetyScore >= 50) return const Color(0xFFFF8C00);
    return NeoColors.error;
  }

  String get _durationLabel {
    final minutes = (route.durationSeconds / 60).round();
    if (minutes < 60) return '$minutes min';
    final h = minutes ~/ 60;
    final m = minutes % 60;
    return m == 0 ? '${h}h' : '${h}h ${m}m';
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onSelect,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? NeoColors.limeYellow : NeoColors.cardBg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: NeoColors.black,
            width: isSelected ? 2.5 : 2,
          ),
          boxShadow: [
            BoxShadow(
              color: NeoColors.black,
              offset: isSelected ? const Offset(3, 3) : const Offset(4, 4),
              blurRadius: 0,
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              // ── Route icon ───────────────────────────────────────────────
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: isSelected
                      ? NeoColors.black
                      : NeoColors.black.withValues(alpha: 0.07),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.alt_route_rounded,
                  size: 20,
                  color: isSelected ? NeoColors.limeYellow : NeoColors.black,
                ),
              ),
              const SizedBox(width: 12),

              // ── Title + reasoning ────────────────────────────────────────
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${route.distanceKm.toStringAsFixed(1)} km · $_durationLabel',
                      style: GoogleFonts.spaceGrotesk(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: NeoColors.black,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      assessment.reasoning,
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        fontWeight: FontWeight.w400,
                        color: NeoColors.textSecondary,
                        height: 1.4,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),

              // ── Safety score chip ────────────────────────────────────────
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: _scoreColor,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: NeoColors.black, width: 1.5),
                  boxShadow: const [
                    BoxShadow(
                      color: NeoColors.black,
                      offset: Offset(2, 2),
                      blurRadius: 0,
                    ),
                  ],
                ),
                child: Text(
                  '${assessment.safetyScore}/100',
                  style: GoogleFonts.spaceGrotesk(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
