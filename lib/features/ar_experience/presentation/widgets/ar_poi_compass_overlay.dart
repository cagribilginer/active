// lib/features/ar_experience/presentation/widgets/ar_poi_compass_overlay.dart
//
// "Look-At Arrow" overlay — tells the user which way to point the camera
// to find each POI, using live GPS + heading data.
//
// Layout: horizontal row of cards, one per POI, placed just above the
// bottom control panel. Each card shows:
//   ↖  Test Anchor A   15 m  LEFT  ↑ Look UP
//
// The arrow icon rotates to match the relative bearing.
// The vertical hint ("Look UP" / "Look DOWN") is derived from the node's
// AR world-space Y position cached in ArSessionService.activeNodePositions.

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:vector_math/vector_math_64.dart' show Vector3;
import 'package:active/features/ar_experience/data/services/ar_session_service.dart';
import 'package:active/features/ar_experience/data/services/poi_service.dart';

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
  StreamSubscription<ArDebugData>? _sub;
  double? _heading;
  double? _deviceLat;
  double? _deviceLng;
  Map<String, Vector3> _nodePositions = {};

  @override
  void initState() {
    super.initState();
    // Seed from latest snapshot immediately.
    final snap = widget.arSessionService.latestDebugData;
    if (snap != null) _applySnapshot(snap);
    _nodePositions = widget.arSessionService.activeNodePositions;

    _sub = widget.arSessionService.debugDataStream.listen((snap) {
      if (mounted) setState(() {
        _applySnapshot(snap);
        _nodePositions = widget.arSessionService.activeNodePositions;
      });
    });
  }

  void _applySnapshot(ArDebugData d) {
    _heading   = d.smoothedHeading;
    _deviceLat = d.geospatialLatitude;
    _deviceLng = d.geospatialLongitude;
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Need at least heading + device position to compute directions.
    final heading = _heading;
    final devLat  = _deviceLat;
    final devLng  = _deviceLng;

    if (heading == null || devLat == null || devLng == null) {
      return const SizedBox.shrink();
    }

    final cards = widget.pois.map((poi) {
      final dist    = haversineDistance(devLat, devLng, poi.latitude, poi.longitude);
      final bear    = compassBearing(devLat, devLng, poi.latitude, poi.longitude);
      final rel     = relativeBearing(heading, bear);
      final nodePos = _nodePositions[poi.id];
      return _PoiDirectionCard(
        poi:             poi,
        distanceMeters:  dist,
        relativeBearing: rel,
        nodeY:           nodePos?.y,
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
    this.nodeY,
  });

  final PoiData poi;
  final double  distanceMeters;

  /// Degrees relative to current heading:
  ///   > 0 → RIGHT, < 0 → LEFT, ~0 → AHEAD, ±~180 → BEHIND
  final double relativeBearing;

  /// AR world-space Y of the placed node (null = not yet placed).
  /// Used to show "Look UP" / "Look DOWN" vertical hint.
  final double? nodeY;

  /// Returns ("Look UP", upIcon) or ("Look DOWN", downIcon) when the placed
  /// node's Y coordinate is outside the ±0.5 m "eye-level" band.
  /// Returns null when the node is at eye level or not yet placed.
  (String, IconData)? get _verticalHint {
    final y = nodeY;
    if (y == null) return null;
    if (y >  0.5) return ('Look UP',   Icons.keyboard_arrow_up);
    if (y < -0.5) return ('Look DOWN', Icons.keyboard_arrow_down);
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final (label, icon, color) = _directionInfo(relativeBearing);
    final distText = distanceMeters < 1000
        ? '${distanceMeters.toStringAsFixed(0)} m'
        : '${(distanceMeters / 1000).toStringAsFixed(1)} km';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color:        const Color(0xCC1A1A2E),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.7)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Rotated arrow icon
          Transform.rotate(
            angle: relativeBearing * 3.14159265 / 180.0,
            child: Icon(Icons.navigation, color: color, size: 22),
          ),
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
                    color:    color,
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (_verticalHint != null) ...[
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Icon(
                        _verticalHint!.$2,
                        color:    Colors.cyanAccent,
                        size:     12,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        _verticalHint!.$1,
                        style: const TextStyle(
                          color:      Colors.cyanAccent,
                          fontSize:   10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Maps a relative bearing to a human-readable direction label + icon + colour.
  (String, IconData, Color) _directionInfo(double rel) {
    final abs = rel.abs();
    if (abs < 22.5) {
      return ('AHEAD',        Icons.arrow_upward,    Colors.greenAccent);
    } else if (rel > 0 && rel < 67.5) {
      return ('SLIGHT RIGHT', Icons.arrow_upward,    Colors.lightGreen);
    } else if (rel > 0 && rel < 112.5) {
      return ('RIGHT',        Icons.arrow_forward,   Colors.amber);
    } else if (rel > 0 && rel < 157.5) {
      return ('BEHIND-RIGHT', Icons.arrow_downward,  Colors.orange);
    } else if (rel < 0 && rel > -67.5) {
      return ('SLIGHT LEFT',  Icons.arrow_upward,    Colors.lightGreen);
    } else if (rel < 0 && rel > -112.5) {
      return ('LEFT',         Icons.arrow_back,      Colors.amber);
    } else if (rel < 0 && rel > -157.5) {
      return ('BEHIND-LEFT',  Icons.arrow_downward,  Colors.orange);
    } else {
      return ('BEHIND',       Icons.arrow_downward,  Colors.redAccent);
    }
  }
}
