// lib/features/ar_experience/presentation/widgets/ar_poi_compass_overlay.dart
//
// "Look-At Arrow" overlay — tells the user which way to point the camera
// to find each POI, using live GPS + heading data.
//
// Layout: horizontal row of cards, one per POI, placed just above the
// bottom control panel. Each card shows:
//   ↖  Mutlu Mini Market   15 m  LEFT
//
// The arrow icon rotates to match the relative bearing.

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:active/features/ar_experience/data/services/ar_session_service.dart';
import 'package:active/features/ar_experience/data/services/poi_service.dart';
import 'package:active/features/places/domain/place_category.dart';

class ArPoiCompassOverlay extends StatefulWidget {
  const ArPoiCompassOverlay({
    super.key,
    required this.pois,
    required this.arSessionService,
  });

  final List<PoiData>    pois;
  final ArSessionService arSessionService;

  @override
  State<ArPoiCompassOverlay> createState() => _ArPoiCompassOverlayState();
}

class _ArPoiCompassOverlayState extends State<ArPoiCompassOverlay> {
  StreamSubscription<ArLocationUpdate>? _sub;
  double? _heading;
  double? _deviceLat;
  double? _deviceLng;

  @override
  void initState() {
    super.initState();
    final snap = widget.arSessionService.latestLocation;
    if (snap != null) _applyUpdate(snap);

    _sub = widget.arSessionService.locationStream.listen((update) {
      if (mounted) setState(() => _applyUpdate(update));
    });
  }

  void _applyUpdate(ArLocationUpdate u) {
    _heading   = u.smoothedHeading;
    _deviceLat = u.latitude;
    _deviceLng = u.longitude;
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final heading = _heading;
    final devLat  = _deviceLat;
    final devLng  = _deviceLng;

    if (heading == null || devLat == null || devLng == null) {
      return const SizedBox.shrink();
    }

    final cards = widget.pois.map((poi) {
      final dist = haversineDistance(devLat, devLng, poi.latitude, poi.longitude);
      final bear = compassBearing(devLat, devLng, poi.latitude, poi.longitude);
      final rel  = relativeBearing(heading, bear);
      return _PoiDirectionCard(
        poi:             poi,
        distanceMeters:  dist,
        relativeBearing: rel,
      );
    }).toList();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          for (int i = 0; i < cards.length; i++) ...[
            Expanded(child: cards[i]),
            if (i < cards.length - 1) const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }
}

// ── Single POI direction card ─────────────────────────────────────────────────

class _PoiDirectionCard extends StatelessWidget {
  const _PoiDirectionCard({
    required this.poi,
    required this.distanceMeters,
    required this.relativeBearing,
  });

  final PoiData poi;
  final double  distanceMeters;

  /// Degrees relative to current heading:
  ///   > 0 → RIGHT, < 0 → LEFT, ~0 → AHEAD, ±~180 → BEHIND
  final double relativeBearing;

  @override
  Widget build(BuildContext context) {
    final PlaceCategory category = poi.category;
    final Color categoryColor = category.color;
    final (label, _, _) = _directionInfo(relativeBearing);
    final distText = distanceMeters < 1000
        ? '${distanceMeters.toStringAsFixed(0)} m'
        : '${(distanceMeters / 1000).toStringAsFixed(1)} km';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color:        const Color(0xCC1A1A2E),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: categoryColor.withValues(alpha: 0.85), width: 1.5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(category.icon, color: categoryColor, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize:       MainAxisSize.min,
              children: [
                Text(
                  poi.name,
                  style: const TextStyle(
                    color:      Colors.white,
                    fontSize:   12,
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  '$distText  •  $label',
                  style: TextStyle(
                    color:      categoryColor,
                    fontSize:   11,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Transform.rotate(
            angle: relativeBearing * 3.14159265 / 180.0,
            child: Icon(Icons.navigation, color: categoryColor, size: 18),
          ),
        ],
      ),
    );
  }

  (String, IconData, Color) _directionInfo(double rel) {
    final abs = rel.abs();
    if (abs < 22.5)              return ('AHEAD',        Icons.arrow_upward,   Colors.greenAccent);
    if (rel > 0 && rel < 67.5)   return ('SLIGHT RIGHT', Icons.arrow_upward,   Colors.lightGreen);
    if (rel > 0 && rel < 112.5)  return ('RIGHT',        Icons.arrow_forward,  Colors.amber);
    if (rel > 0 && rel < 157.5)  return ('BEHIND-RIGHT', Icons.arrow_downward, Colors.orange);
    if (rel < 0 && rel > -67.5)  return ('SLIGHT LEFT',  Icons.arrow_upward,   Colors.lightGreen);
    if (rel < 0 && rel > -112.5) return ('LEFT',         Icons.arrow_back,     Colors.amber);
    if (rel < 0 && rel > -157.5) return ('BEHIND-LEFT',  Icons.arrow_downward, Colors.orange);
    return ('BEHIND', Icons.arrow_downward, Colors.redAccent);
  }
}
