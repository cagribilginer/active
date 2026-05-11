// lib/features/main_companion/presentation/widgets/ar_overlay_wrapper.dart
//
// Production overlay stack — hybrid status pill on top of the AR feed.
//
// ── BackdropFilter warning ────────────────────────────────────────────────────
// BackdropFilter inside a Stack forces Flutter's compositor to call SaveLayer
// over the ENTIRE scene — including the native ARKit UiKitView — not just the
// widget's own area.  This causes a full-screen grey-out.  NEVER add a
// BackdropFilter to any child of this Stack.
//
// ── Layer architecture ────────────────────────────────────────────────────────
// 0 — widget.child      : full companion UI (AR camera + input bar + compass)
// 1 — _HybridStatusPill : satellite icon + accuracy pill (top-left)
//
// [Master Rule §1 — SRP]   Widget owns only the user-facing AR-status concern.
// [Master Rule §3 — Z-Index & Hit Testing]  Pill is a small Positioned widget;
//   nothing about this overlay is ever full-screen or pointer-blocking.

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

// ─────────────────────────────────────────────────────────────────────────────
// ArOverlayWrapper
// ─────────────────────────────────────────────────────────────────────────────

class ArOverlayWrapper extends StatefulWidget {
  const ArOverlayWrapper({
    super.key,
    required this.arSessionService,
    required this.child,
    this.onResetSessionRequested,
  });

  final Widget child;
  final ArSessionService arSessionService;
  final VoidCallback? onResetSessionRequested;

  @override
  State<ArOverlayWrapper> createState() => _ArOverlayWrapperState();
}

class _ArOverlayWrapperState extends State<ArOverlayWrapper> {
  // ── Status pill ───────────────────────────────────────────────────────────
  double _hAcc = double.infinity;
  bool _pillOpen = false;
  bool _prevAccBad = false; // tracks good→bad / bad→good accuracy transitions

  // ── Anchor placement ──────────────────────────────────────────────────────
  int _anchorCount = 0;
  bool _hasCelebratedFirstAnchor = false;
  Timer? _autoCloseTimer;

  /// How long the pill stays popped open after the very first anchor lands.
  /// Long enough to read the "Anchors Placed" feedback, short enough not to
  /// linger over the AR scene.
  static const Duration _kFirstAnchorCelebration = Duration(seconds: 3);

  // ── Streams ───────────────────────────────────────────────────────────────
  StreamSubscription<ArLocationUpdate>? _locationSub;
  StreamSubscription<List<ArAnchorInfo>>? _anchorSub;

  // ── Lifecycle ─────────────────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();

    _locationSub = widget.arSessionService.locationStream.listen(
      _handleLocation,
    );
    _anchorSub = widget.arSessionService.anchorUpdates.listen(
      _handleAnchorUpdate,
    );

    // Seed from last-known snapshots so there's no flicker on first build.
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

  // ── Location handler ──────────────────────────────────────────────────────

  void _handleLocation(ArLocationUpdate update) {
    if (!mounted) return;
    setState(() {
      _hAcc = update.horizontalAccuracy;

      // Auto-manage the pill on accuracy transitions.
      final accBad = _hAcc.isFinite && _hAcc > _kPillWarnThreshold;
      if (accBad && !_prevAccBad) {
        _pillOpen = true; // degraded → pop open
        _autoCloseTimer?.cancel(); // keep open while accuracy is bad
      }
      if (!accBad && _prevAccBad) {
        _pillOpen = false; // recovered → slide away
        _autoCloseTimer?.cancel();
      }
      _prevAccBad = accBad;
    });
  }

  // ── Anchor handler ────────────────────────────────────────────────────────
  //
  // Anchors land asynchronously after VPS / terrain resolution. The first
  // successful placement is the moment the experience "comes alive", so we
  // briefly pop the pill open to confirm it to the user — once per session.
  // Subsequent placements / removals just update the count silently.

  void _handleAnchorUpdate(List<ArAnchorInfo> anchors) {
    if (!mounted) return;
    final next = anchors.length;
    final prev = _anchorCount;
    setState(() {
      _anchorCount = next;

      final isFirstPlacement =
          !_hasCelebratedFirstAnchor && prev == 0 && next > 0;
      if (isFirstPlacement) {
        _hasCelebratedFirstAnchor = true;
        _pillOpen = true;
        _autoCloseTimer?.cancel();
        _autoCloseTimer = Timer(_kFirstAnchorCelebration, () {
          if (!mounted) return;
          // Don't auto-close if accuracy is currently flagged bad — that
          // panel is intentionally sticky until accuracy recovers.
          if (_prevAccBad) return;
          setState(() => _pillOpen = false);
        });
      }
    });
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final safePadTop = MediaQuery.of(context).padding.top;

    return Stack(
      fit: StackFit.expand,
      children: [
        // ── Layer 0: Full companion UI (AR camera + input + compass) ──────
        widget.child,

        // ── Layer 1: Hybrid status pill ───────────────────────────────────
        Positioned(
          top: safePadTop + 12.0,
          left: 16.0,
          child: _HybridStatusPill(
            hAcc: _hAcc,
            anchorCount: _anchorCount,
            expanded: _pillOpen,
            onTap: () {
              _autoCloseTimer?.cancel();
              setState(() => _pillOpen = !_pillOpen);
            },
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _HybridStatusPill
//
// Neo-brutalist satellite button + animated drop-down accuracy card.
// Matches the rest of the app's neo theme: white fills, solid 2 px black
// borders, hard offset shadows (zero blur), and press-down translation.
// Status colour appears as a small accent block / dot — never as the whole
// surface — so the surface itself stays unambiguously "neo".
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

  /// Mint = locked / good, lime = needs better accuracy.
  /// Both pull from `NeoColors` so they read as native neo-brutalism, not
  /// an ad-hoc neon palette.
  Color get _accent => _isHighAcc ? NeoColors.pastelmint : NeoColors.limeYellow;

  String get _label => _isHighAcc ? 'High Accuracy' : 'Better Accuracy Needed';

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // ── Satellite icon button ─────────────────────────────────────────
        _NeoSatelliteButton(
          onTap: onTap,
          statusColor: _accent,
          isOpen: expanded,
          // Warning dot fires when EITHER accuracy is degraded OR no anchors
          // are placed yet — both states the user should be aware of without
          // having to tap the satellite button.
          showWarningDot: !_isHighAcc || !_hasAnchors,
        ),

        // ── Pill body (AnimatedSize drives the slide-in/out) ──────────────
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
// White card · 2 px black border · hard 4,4 shadow · press-down to 1.5,1.5.
// A small status dot in the top-right corner gives at-a-glance accuracy
// state without breaking the monochrome neo surface.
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

  /// True only when accuracy has degraded into the "Better Accuracy Needed"
  /// state.  In the all-clear state the button stays dot-less so it carries
  /// the exact same visual weight as the sibling profile / mute buttons.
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
          // Open state subtly fills with the status accent so the user sees
          // the button is "armed". Closed state is plain white.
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
            // Warning dot — only rendered when accuracy is degraded.
            //
            // Two reasons to keep it conditional:
            //   1. A constantly-on badge gives the button a second visual
            //      element none of the sibling top-bar buttons have, which
            //      makes the eye read it as bigger / heavier than them.
            //   2. UX: a status indicator that's always "green / good" adds
            //      noise; one that only fires on degradation reads as a
            //      proper alert.
            //
            // Intentionally borderless: a black ring here would sit right
            // next to the button's outer 2 px border and visually merge
            // with it, amplifying the perceived border thickness.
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
// White card · 2 px black border · hard 4,4 shadow · accent-coloured chip
// behind the status dot.  Typography uses Space Grotesk (heading) + Inter
// (sub-label) to match the rest of the neo design system.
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

  // ── Anchor row state derivation ───────────────────────────────────────────
  //
  // Three logical states:
  //   • anchors > 0                → mint, "$N Anchor(s) Placed"
  //   • anchors == 0 && high acc   → lime, "Placing Anchors…"
  //   • anchors == 0 && low acc    → lime, "Waiting for Accuracy"
  // The accent is intentionally lime (warning) for both pending states so
  // the user reads "not yet ready"; only successful placement turns mint.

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
          // ── Accuracy row ─────────────────────────────────────────────────
          _StatusRow(
            accent: accent,
            icon: Icons.satellite_alt_rounded,
            label: label,
            subLabel: hAcc.isFinite
                ? '±${hAcc.toStringAsFixed(1)} m  ·  GPS / VPS'
                : null,
          ),

          // ── Divider ──────────────────────────────────────────────────────
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: _NeoHairline(),
          ),

          // ── Anchor-placement row ─────────────────────────────────────────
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
// Reusable two-line row used inside `_NeoStatusCard`: a 22 px coloured icon
// chip on the left, a heading line + optional sub-label stacked on the right.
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
        // Accent chip — same shape language as the lime-yellow icon
        // tile in `_NeoRouteCard` (ar_mini_map.dart).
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
// Slim black divider used between status rows.  Keeps the card visually
// segmented without introducing a heavy second border.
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
