import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:active/core/theme/neo_theme.dart';

/// Colorful neo-brutalist chip with a trailing × remove button.
class NeoInterestChip extends StatelessWidget {
  const NeoInterestChip({
    super.key,
    required this.label,
    required this.color,
    required this.onRemove,
  });

  final String label;
  final Color color;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: NeoColors.black, width: 1.5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: GoogleFonts.spaceGrotesk(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: NeoColors.black,
              height: 1,
            ),
          ),
          const SizedBox(width: 6),
          GestureDetector(
            onTap: onRemove,
            behavior: HitTestBehavior.opaque,
            child: const Icon(Icons.close_rounded, size: 14, color: NeoColors.black),
          ),
        ],
      ),
    );
  }
}

/// Dashed "+ Add" chip for adding new interests.
class NeoAddChip extends StatelessWidget {
  const NeoAddChip({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: CustomPaint(
        painter: _DashedBorderPainter(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.add, size: 14, color: NeoColors.textSecondary),
              const SizedBox(width: 4),
              Text(
                'Add',
                style: GoogleFonts.spaceGrotesk(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: NeoColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const double dashWidth = 4;
    const double dashSpace = 3;
    final paint = Paint()
      ..color = NeoColors.textHint
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;

    const radius = Radius.circular(8);
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, 0, size.width, size.height),
      radius,
    );
    final path = Path()..addRRect(rect);

    double distance = 0;
    for (final metric in path.computeMetrics()) {
      while (distance < metric.length) {
        final end = (distance + dashWidth).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(distance, end), paint);
        distance += dashWidth + dashSpace;
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

/// Ordered chip color palette — assigned cyclically by index.
const List<Color> kChipColors = [
  Color(0xFFE8FF57), // lime
  Color(0xFFFF6B6B), // coral
  Color(0xFF74C0FC), // sky blue
  Color(0xFFFFB347), // orange
  Color(0xFF4ECDC4), // teal
  Color(0xFFBB8FCE), // purple
  Color(0xFF98D8C8), // mint
  Color(0xFFFF8C94), // pink
];
