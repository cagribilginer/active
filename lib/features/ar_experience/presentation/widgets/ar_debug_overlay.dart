// lib/features/ar_experience/presentation/widgets/ar_debug_overlay.dart
//
// Transparent debug overlay — always visible in both Debug AND Release builds.
//
// Displays real-time AR session metrics:
//   • Session State  (Tracking / Initializing / Limited / Paused)
//   • Horizontal Accuracy  — RED > 15 m, AMBER 5-15 m, GREEN < 5 m
//   • Geospatial Pose       (Lat / Lng / Alt)
//   • Anchor Count          (live GeospatialAnchors in scene)
//   • VIO vs VPS indicator  (Inertial-only or Visual Positioning active)
//
// Positioned at top-right, below the settings FAB.
// Tap the header to collapse / expand the detail panel.

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:active/features/ar_experience/data/services/ar_session_service.dart';

// ── Constants ─────────────────────────────────────────────────────────────────

const double _kOverlayWidth = 196.0;
const Color _kBg = Color(0xB8000000); // ~72 % opacity black
const Color _kDivider = Color(0x33FFFFFF);

// ── Widget ────────────────────────────────────────────────────────────────────

/// Drop-in debug overlay for the AR experience page.
///
/// Pass the same [ArSessionService] instance used by the page.
/// The overlay subscribes independently via [ArSessionService.debugDataStream]
/// so it never blocks the rendering pipeline.
class ArDebugOverlay extends StatefulWidget {
  const ArDebugOverlay({super.key, required this.arSessionService});

  final ArSessionService arSessionService;

  @override
  State<ArDebugOverlay> createState() => _ArDebugOverlayState();
}

class _ArDebugOverlayState extends State<ArDebugOverlay>
    with SingleTickerProviderStateMixin {
  // ── Stream subscription ───────────────────────────────────────────────────
  StreamSubscription<ArDebugData>? _sub;
  ArDebugData? _data;

  // ── Collapse / expand animation ───────────────────────────────────────────
  bool _expanded = true;
  late final AnimationController _animController;
  late final Animation<double> _expandAnim;

  // ── Pulse animation for the live indicator dot ────────────────────────────
  late final AnimationController _pulseController;

  @override
  void initState() {
    super.initState();

    // Expand / collapse
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
      value: 1.0, // starts expanded
    );
    _expandAnim = CurvedAnimation(
      parent: _animController,
      curve: Curves.easeInOut,
    );

    // Pulse
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);

    _sub = widget.arSessionService.debugDataStream.listen((data) {
      if (mounted) setState(() => _data = data);
    });

    // Seed with latest snapshot so UI is immediately populated.
    _data = widget.arSessionService.latestDebugData;
  }

  @override
  void dispose() {
    _sub?.cancel();
    _animController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  // ── Toggle ────────────────────────────────────────────────────────────────

  void _toggleExpand() {
    setState(() => _expanded = !_expanded);
    if (_expanded) {
      _animController.forward();
    } else {
      _animController.reverse();
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: 72, // below the settings FAB (top: 16 + 40 + margin)
      right: 8,
      child: SizedBox(
        width: _kOverlayWidth,
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            decoration: BoxDecoration(
              color: _kBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.white.withOpacity(0.15)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildHeader(),
                SizeTransition(
                  sizeFactor: _expandAnim,
                  axisAlignment: -1,
                  child: _buildBody(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Header ────────────────────────────────────────────────────────────────

  Widget _buildHeader() {
    final confidence = _data?.confidence ?? GeospatialConfidence.none;
    final dotColor = _confidenceColor(confidence);

    return GestureDetector(
      onTap: _toggleExpand,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          children: [
            // Pulsing live indicator
            AnimatedBuilder(
              animation: _pulseController,
              builder: (_, __) => Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: dotColor.withOpacity(
                    0.5 + 0.5 * _pulseController.value,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            const Text(
              'AR DEBUG',
              style: TextStyle(
                color: Colors.white,
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.2,
              ),
            ),
            const Spacer(),
            Icon(
              _expanded ? Icons.expand_less : Icons.expand_more,
              color: Colors.white54,
              size: 14,
            ),
          ],
        ),
      ),
    );
  }

  // ── Body ──────────────────────────────────────────────────────────────────

  Widget _buildBody() {
    final d = _data;
    if (d == null) {
      return const Padding(
        padding: EdgeInsets.all(8),
        child: Text(
          'Waiting for AR session…',
          style: TextStyle(color: Colors.white54, fontSize: 11),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _divider(),
        _buildSessionRow(d),
        _buildAccuracyRow(d),
        _divider(),
        _buildPoseRows(d),
        _divider(),
        _buildAnchorRow(d),
        _buildTrackingModeRow(d),
        _buildVpsAvailabilityRow(d),
        const SizedBox(height: 4),
      ],
    );
  }

  // ── Row builders ──────────────────────────────────────────────────────────

  Widget _buildSessionRow(ArDebugData d) {
    final label = _sessionLabel(d.trackingState);
    final color = switch (d.trackingState) {
      'normal' => Colors.green,
      'limited' => Colors.orange,
      'paused' => Colors.blue,
      'notAvailable' => Colors.grey,
      _ => Colors.white,
    };
    return _Row(
      label: 'Session',
      value: label,
      valueColor: color,
      icon: Icons.radar,
    );
  }

  Widget _buildAccuracyRow(ArDebugData d) {
    final hAcc = d.geospatialHorizontalAccuracy;
    final (text, color) = _accuracyDisplay(hAcc);
    return _Row(
      label: 'H.Acc',
      value: text,
      valueColor: color,
      icon: Icons.gps_fixed,
      iconColor: color,
    );
  }

  Widget _buildPoseRows(ArDebugData d) {
    final lat = d.geospatialLatitude;
    final lng = d.geospatialLongitude;
    final alt = d.geospatialAltitude;

    if (lat == null || lng == null) {
      return _Row(
        label: 'Pose',
        value: 'Acquiring…',
        valueColor: Colors.white38,
        icon: Icons.place_outlined,
      );
    }

    return Column(
      children: [
        _Row(label: 'Lat', value: lat.toStringAsFixed(6), icon: Icons.north),
        _Row(label: 'Lng', value: lng.toStringAsFixed(6), icon: Icons.east),
        _Row(
          label: 'Alt',
          value: '${alt?.toStringAsFixed(1) ?? '—'} m',
          icon: Icons.height,
        ),
      ],
    );
  }

  Widget _buildAnchorRow(ArDebugData d) {
    final count = d.activeAnchors.length;
    final unstable = d.anchorsUnstable;
    final labelColor = unstable
        ? const Color(0xFFFFB74D)
        : (count > 0 ? Colors.lightGreenAccent : Colors.white38);
    return _Row(
      label: 'Anchors',
      value: unstable ? '$count unstable' : '$count active',
      valueColor: labelColor,
      icon: Icons.anchor,
      iconColor: labelColor,
    );
  }

  Widget _buildTrackingModeRow(ArDebugData d) {
    final mode = d.trackingMode;
    final isVps = mode == 'VPS';
    final color = switch (mode) {
      'VPS' => Colors.greenAccent,
      'INERTIAL' => Colors.amber,
      _ => Colors.white38,
    };
    final icon = isVps ? Icons.visibility : Icons.sensors;

    return _Row(
      label: 'Track',
      value: _trackingModeLabel(mode),
      valueColor: color,
      icon: icon,
      iconColor: color,
    );
  }

  Widget _buildVpsAvailabilityRow(ArDebugData d) {
    final availability = d.vpsAvailability;
    final color = switch (availability) {
      'AVAILABLE' => Colors.cyanAccent,
      'UNSUPPORTED' => Colors.redAccent,
      'UNKNOWN' => Colors.orangeAccent,
      _ => Colors.white38,
    };
    return _Row(
      label: 'VPS',
      value: availability,
      valueColor: color,
      icon: Icons.location_searching,
      iconColor: color,
    );
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  Widget _divider() => Container(
    height: 1,
    color: _kDivider,
    margin: const EdgeInsets.symmetric(vertical: 2),
  );

  String _sessionLabel(String raw) => switch (raw) {
    'normal' => 'Tracking',
    'limited' => 'Limited',
    'notAvailable' => 'Initializing',
    'paused' => 'Paused',
    _ => raw,
  };

  (String, Color) _accuracyDisplay(double? hAcc) {
    if (hAcc == null || hAcc.isInfinite) return ('—', Colors.white38);
    final text = '±${hAcc.toStringAsFixed(1)} m';
    final color = hAcc < 5.0
        ? Colors.greenAccent
        : hAcc <= 15.0
        ? Colors.amber
        : Colors.redAccent;
    return (text, color);
  }

  String _trackingModeLabel(String mode) => switch (mode) {
    'VPS' => 'Visual (VPS)',
    'INERTIAL' => 'Inertial',
    _ => 'Unknown',
  };

  Color _confidenceColor(GeospatialConfidence c) => switch (c) {
    GeospatialConfidence.high => Colors.greenAccent,
    GeospatialConfidence.medium => Colors.lightGreen,
    GeospatialConfidence.low => Colors.orange,
    GeospatialConfidence.none => Colors.grey,
  };
}

// ── Reusable row ──────────────────────────────────────────────────────────────

class _Row extends StatelessWidget {
  const _Row({
    required this.label,
    required this.value,
    this.valueColor,
    this.icon,
    this.iconColor,
  });

  final String label;
  final String value;
  final Color? valueColor;
  final IconData? icon;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, size: 10, color: iconColor ?? Colors.white38),
            const SizedBox(width: 4),
          ],
          SizedBox(
            width: 52,
            child: Text(
              label,
              style: const TextStyle(color: Colors.white54, fontSize: 10),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                color: valueColor ?? Colors.white,
                fontSize: 10,
                fontWeight: FontWeight.w600,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
