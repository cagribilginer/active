import 'dart:async';
import 'package:flutter/material.dart';
import 'package:active/features/ar_experience/data/services/ar_session_service.dart';

/// Full-screen visual debugger drawn on top of the AR view.
///
/// Renders:
/// 1) GeospatialPose confidence percentage.
/// 2) A thin green link line from the camera center to the nearest resolved
///    geospatial anchor center.
class ArVisualDebugOverlay extends StatefulWidget {
  const ArVisualDebugOverlay({super.key, required this.arSessionService});

  final ArSessionService arSessionService;

  @override
  State<ArVisualDebugOverlay> createState() => _ArVisualDebugOverlayState();
}

class _ArVisualDebugOverlayState extends State<ArVisualDebugOverlay> {
  StreamSubscription<ArDebugData>? _sub;
  ArDebugData? _data;

  @override
  void initState() {
    super.initState();
    _data = widget.arSessionService.latestDebugData;
    _sub = widget.arSessionService.debugDataStream.listen((data) {
      if (!mounted) return;
      setState(() => _data = data);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    if (data == null) return const SizedBox.shrink();

    final pointColor = _colorFromHex(data.debugPointColorHex);
    final percent = data.geospatialConfidencePercent.clamp(0.0, 100.0).round();
    final showVpsWarning = data.showVpsWarning;

    return Positioned.fill(
      child: IgnorePointer(
        child: Stack(
          children: [
            CustomPaint(
              painter: _AnchorLinkPainter(
                anchorPoint: data.hasResolvedGeospatialAnchor
                    ? data.debugAnchorScreenPoint
                    : null,
              ),
              child: const SizedBox.expand(),
            ),
            Positioned(
              top: 16,
              left: 16,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xB0000000),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: pointColor.withValues(alpha: 0.70)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'GeospatialPose.confidence: $percent%',
                      style: TextStyle(
                        color: pointColor,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'VPS: ${data.vpsAvailability}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      data.isVpsMatchLocked
                          ? 'PointCloud: CYAN (VPS MATCH)'
                          : 'PointCloud: YELLOW (SEARCHING)',
                      style: TextStyle(
                        color: pointColor,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (data.localizationSequenceActive) ...[
                      const SizedBox(height: 2),
                      const Text(
                        'Localization sequence active',
                        style: TextStyle(
                          color: Color(0xFF80DEEA),
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    if (data.anchorsUnstable) ...[
                      const SizedBox(height: 2),
                      const Text(
                        'Anchors: UNSTABLE (held visible)',
                        style: TextStyle(
                          color: Color(0xFFFFB74D),
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (showVpsWarning)
              Positioned(
                top: 128,
                left: 16,
                right: 16,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xD0B71C1C),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFFFCDD2)),
                  ),
                  child: Text(
                    'VPS warning: ${data.vpsAvailability}. Real-world localization may be degraded.',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Color _colorFromHex(String hex) {
    final cleaned = hex.replaceAll('#', '');
    final value = int.tryParse(cleaned, radix: 16);
    if (value == null) return const Color(0xFFFFD54F);
    return Color(0xFF000000 | value);
  }
}

class _AnchorLinkPainter extends CustomPainter {
  const _AnchorLinkPainter({required this.anchorPoint});

  final Map<String, double>? anchorPoint;

  @override
  void paint(Canvas canvas, Size size) {
    if (anchorPoint == null) return;

    final pointX = (anchorPoint!['x'] ?? 0.5).clamp(0.0, 1.0);
    final pointY = (anchorPoint!['y'] ?? 0.5).clamp(0.0, 1.0);

    final camera = Offset(size.width / 2, size.height / 2);
    final anchor = Offset(size.width * pointX, size.height * pointY);

    final linePaint = Paint()
      ..color = const Color(0xFF4CAF50)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;

    final anchorPaint = Paint()
      ..color = const Color(0xFF4CAF50)
      ..style = PaintingStyle.fill;

    canvas.drawLine(camera, anchor, linePaint);
    canvas.drawCircle(anchor, 3, anchorPaint);
  }

  @override
  bool shouldRepaint(covariant _AnchorLinkPainter oldDelegate) {
    return oldDelegate.anchorPoint != anchorPoint;
  }
}
