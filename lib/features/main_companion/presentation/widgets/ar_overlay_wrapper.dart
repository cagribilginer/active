// lib/features/main_companion/presentation/widgets/ar_overlay_wrapper.dart
//
// [HybridArStatusPill] — satellite control + expandable AR accuracy / anchor card.
// Mount it inside the companion [Stack] **below** the POI details layer so the
// card always wins hit tests and paints on top.
//
// ── BackdropFilter warning ────────────────────────────────────────────────────
// BackdropFilter inside a Stack forces Flutter's compositor to call SaveLayer
// over the ENTIRE scene — including the native ARKit UiKitView — not just the
// widget's own area.  This causes a full-screen grey-out.  NEVER add a
// BackdropFilter to any child of the companion AR stack.
//
// [Master Rule §1 — SRP]   Hybrid pill owns only the user-facing AR-status UI.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:active/core/theme/neo_theme.dart';
import 'package:active/features/ar_experience/data/services/ar_session_service.dart';

// ── Constants ─────────────────────────────────────────────────────────────────

const Duration _kAnim = Duration(milliseconds: 300);
const Curve _kCurve = Curves.easeOutCubic;

/// Accuracy (m) that triggers the "Better Accuracy Needed" auto-pop.
/// Intentionally tighter than the 10 m placement gate so the pill only fires
/// when accuracy meaningfully degrades after the initial VPS lock.
const double _kPillWarnThreshold = 5.0;

/// Expanded panel auto-collapses this long after every open (manual tap,
/// accuracy warning, or first-anchor celebration).
const Duration _kPillExpandedAutoClose = Duration(seconds: 5);

// ─────────────────────────────────────────────────────────────────────────────
// ArOverlayWrapper
// ─────────────────────────────────────────────────────────────────────────────

/// Thin wrapper kept for call-site stability; forwards [child] only.
class ArOverlayWrapper extends StatelessWidget {
  const ArOverlayWrapper({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

// ─────────────────────────────────────────────────────────────────────────────
// HybridArStatusPill
// ─────────────────────────────────────────────────────────────────────────────

/// Neo-brutalist satellite button + animated drop-down accuracy card.
///
/// Auto-collapses [Duration] seconds after any open. Parent should position
/// this widget (e.g. [Positioned]) in a [Stack] below POI overlays.
class HybridArStatusPill extends StatefulWidget {
  const HybridArStatusPill({super.key, required this.arSessionService});

  final ArSessionService arSessionService;

  @override
  State<HybridArStatusPill> createState() => _HybridArStatusPillState();
}

class _HybridArStatusPillState extends State<HybridArStatusPill> {
  double _hAcc = double.infinity;
  bool _pillOpen = false;
  bool _prevAccBad = false;

  int _anchorCount = 0;
  bool _hasCelebratedFirstAnchor = false;
  Timer? _autoCloseTimer;

  StreamSubscription<ArLocationUpdate>? _locationSub;
  StreamSubscription<List<ArAnchorInfo>>? _anchorSub;

  @override
  void initState() {
    super.initState();

    _locationSub = widget.arSessionService.locationStream.listen(
      _handleLocation,
    );
    _anchorSub = widget.arSessionService.anchorUpdates.listen(
      _handleAnchorUpdate,
    );

    final snap = widget.arSessionService.latestLocation;
    if (snap != null) _handleLocation(snap);
    _anchorCount = widget.arSessionService.activePois.length;
    if (_anchorCount > 0) _hasCelebratedFirstAnchor = true;
  }

  @override
  void dispose() {
    _locationSub?.cancel();
    _anchorSub?.cancel();
    _autoCloseTimer?.cancel();
    super.dispose();
  }

  void _schedulePillAutoClose() {
    _autoCloseTimer?.cancel();
    if (!_pillOpen) return;
    _autoCloseTimer = Timer(_kPillExpandedAutoClose, () {
      if (!mounted) return;
      setState(() => _pillOpen = false);
    });
  }

  void _handleLocation(ArLocationUpdate update) {
    if (!mounted) return;
    final accBad =
        update.horizontalAccuracy.isFinite &&
        update.horizontalAccuracy > _kPillWarnThreshold;
    final wasBad = _prevAccBad;
    final openedByAcc = accBad && !wasBad;
    final closedByAcc = !accBad && wasBad;

    setState(() {
      _hAcc = update.horizontalAccuracy;
      if (openedByAcc) {
        _pillOpen = true;
      }
      if (closedByAcc) {
        _pillOpen = false;
      }
      _prevAccBad = accBad;
    });

    if (openedByAcc) {
      _schedulePillAutoClose();
    }
    if (closedByAcc) {
      _autoCloseTimer?.cancel();
    }
  }

  void _handleAnchorUpdate(List<ArAnchorInfo> anchors) {
    if (!mounted) return;
    final next = anchors.length;
    final prev = _anchorCount;
    var opened = false;
    setState(() {
      _anchorCount = next;

      final isFirstPlacement =
          !_hasCelebratedFirstAnchor && prev == 0 && next > 0;
      if (isFirstPlacement) {
        _hasCelebratedFirstAnchor = true;
        _pillOpen = true;
        opened = true;
      }
    });
    if (opened) {
      _schedulePillAutoClose();
    }
  }

  @override
  Widget build(BuildContext context) {
    return _HybridStatusPill(
      hAcc: _hAcc,
      anchorCount: _anchorCount,
      expanded: _pillOpen,
      onTap: () {
        _autoCloseTimer?.cancel();
        setState(() => _pillOpen = !_pillOpen);
        if (_pillOpen) {
          _schedulePillAutoClose();
        }
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _HybridStatusPill
// ─────────────────────────────────────────────────────────────────────────────

class _HybridStatusPill extends StatelessWidget {
  const _HybridStatusPill({
    required this.hAcc,
    required this.anchorCount,
    required this.expanded,
    required this.onTap,
  });

  final double hAcc;
  final int anchorCount;
  final bool expanded;
  final VoidCallback onTap;

  bool get _isHighAcc => hAcc.isFinite && hAcc <= _kPillWarnThreshold;
  bool get _hasAnchors => anchorCount > 0;

  Color get _accent => _isHighAcc ? NeoColors.pastelmint : NeoColors.limeYellow;

  String get _label => _isHighAcc ? 'High Accuracy' : 'Better Accuracy Needed';

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _NeoSatelliteButton(
          onTap: onTap,
          statusColor: _accent,
          isOpen: expanded,
          showWarningDot: !_isHighAcc || !_hasAnchors,
        ),
        AnimatedSize(
          duration: _kAnim,
          curve: _kCurve,
          alignment: Alignment.topLeft,
          child: expanded
              ? Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: _NeoStatusCard(
                    accent: _accent,
                    label: _label,
                    hAcc: hAcc,
                    anchorCount: anchorCount,
                    isHighAcc: _isHighAcc,
                  ),
                )
              : const SizedBox.shrink(),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _NeoSatelliteButton
// ─────────────────────────────────────────────────────────────────────────────

class _NeoSatelliteButton extends StatefulWidget {
  const _NeoSatelliteButton({
    required this.onTap,
    required this.statusColor,
    required this.isOpen,
    required this.showWarningDot,
  });

  final VoidCallback onTap;
  final Color statusColor;
  final bool isOpen;
  final bool showWarningDot;

  @override
  State<_NeoSatelliteButton> createState() => _NeoSatelliteButtonState();
}

class _NeoSatelliteButtonState extends State<_NeoSatelliteButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 80),
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: widget.isOpen ? widget.statusColor : NeoColors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: NeoColors.black, width: 2),
          boxShadow: _pressed
              ? const [
                  BoxShadow(
                    color: NeoColors.black,
                    offset: Offset(1.5, 1.5),
                    blurRadius: 0,
                  ),
                ]
              : const [
                  BoxShadow(
                    color: NeoColors.black,
                    offset: Offset(3, 3),
                    blurRadius: 0,
                  ),
                ],
        ),
        transform: _pressed
            ? Matrix4.translationValues(1.5, 1.5, 0)
            : Matrix4.identity(),
        child: Stack(
          children: [
            const Center(
              child: Icon(
                Icons.satellite_alt_rounded,
                size: 18,
                color: NeoColors.black,
              ),
            ),
            if (widget.showWarningDot)
              Positioned(
                top: 4,
                right: 4,
                child: Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: widget.statusColor,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _NeoStatusCard
// ─────────────────────────────────────────────────────────────────────────────

class _NeoStatusCard extends StatelessWidget {
  const _NeoStatusCard({
    required this.accent,
    required this.label,
    required this.hAcc,
    required this.anchorCount,
    required this.isHighAcc,
  });

  final Color accent;
  final String label;
  final double hAcc;
  final int anchorCount;
  final bool isHighAcc;

  Color get _anchorAccent =>
      anchorCount > 0 ? NeoColors.pastelmint : NeoColors.limeYellow;

  IconData get _anchorIcon => anchorCount > 0
      ? Icons.push_pin_rounded
      : Icons.radar_rounded;

  String get _anchorLabel {
    if (anchorCount > 0) {
      return anchorCount == 1 ? '1 Anchor Placed' : '$anchorCount Anchors Placed';
    }
    return isHighAcc ? 'Placing Anchors…' : 'Waiting for Accuracy';
  }

  String get _anchorSubLabel => anchorCount > 0
      ? 'AR points live in view'
      : 'Resolving terrain anchors';

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 220),
      padding: const EdgeInsets.fromLTRB(10, 10, 14, 10),
      decoration: BoxDecoration(
        color: NeoColors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: NeoColors.black, width: 2),
        boxShadow: const [
          BoxShadow(
            color: NeoColors.black,
            offset: Offset(1, 1),
            blurRadius: 0,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          _StatusRow(
            accent: accent,
            icon: Icons.satellite_alt_rounded,
            label: label,
            subLabel: hAcc.isFinite
                ? '±${hAcc.toStringAsFixed(1)} m  ·  GPS / VPS'
                : null,
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: _NeoHairline(),
          ),
          _StatusRow(
            accent: _anchorAccent,
            icon: _anchorIcon,
            label: _anchorLabel,
            subLabel: _anchorSubLabel,
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _StatusRow
// ─────────────────────────────────────────────────────────────────────────────

class _StatusRow extends StatelessWidget {
  const _StatusRow({
    required this.accent,
    required this.icon,
    required this.label,
    this.subLabel,
  });

  final Color accent;
  final IconData icon;
  final String label;
  final String? subLabel;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 22,
          height: 22,
          decoration: BoxDecoration(
            color: accent,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: NeoColors.black, width: 1.5),
          ),
          child: Icon(icon, size: 13, color: NeoColors.black),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: GoogleFonts.spaceGrotesk(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: NeoColors.black,
                  height: 1.1,
                ),
              ),
              if (subLabel != null) ...[
                const SizedBox(height: 3),
                Text(
                  subLabel!,
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: NeoColors.textSecondary,
                    height: 1.1,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _NeoHairline
// ─────────────────────────────────────────────────────────────────────────────

class _NeoHairline extends StatelessWidget {
  const _NeoHairline();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 1.2,
      color: NeoColors.black.withValues(alpha: 0.12),
    );
  }
}
