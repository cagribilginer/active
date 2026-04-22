// lib/features/main_companion/presentation/widgets/ar_overlay_wrapper.dart
//
// A compact 280 px debug sidebar that slides in from the left edge.
//
// ── Why the previous version broke the AR feed ───────────────────────────────
// BackdropFilter inside a Stack forces Flutter's compositor to call SaveLayer
// over the ENTIRE scene below it — including the native ARKit UiKitView — not
// just the panel area.  This is a known Flutter limitation and is the cause of
// the full-screen gray-out.
//
// ── Safe approach used here ───────────────────────────────────────────────────
// • AnimatedPositioned moves the sidebar from left: -kPanelW (physically off-
//   screen) to left: 0.  When hidden the panel occupies ZERO visible pixels and
//   receives ZERO touches — no IgnorePointer gymnastics needed.
// • The toggle button also uses AnimatedPositioned so it slides right when the
//   sidebar opens and is never covered by the panel.
// • NO BackdropFilter.  NO Positioned.fill.  NO full-screen overlays of any kind.
//   The right 280 px+ of the screen is completely untouched at all times.
//
// [Master Rule §1 — SRP]   Widget owns only the debug-HUD concern.
// [Master Rule §3 — Z-Index & Hit Testing]  Panel is physically off-screen
//   when hidden; no hit-testing trickery required.

import 'package:flutter/material.dart';

import 'package:active/features/ar_experience/data/services/ar_session_service.dart';

// ── Layout constants ──────────────────────────────────────────────────────────
const double   _kPanelW       = 280.0;
const double   _kToggleSize   = 36.0;
const double   _kToggleMargin = 10.0; // gap between panel right edge and button
const Duration _kAnim         = Duration(milliseconds: 260);
const Curve    _kCurve        = Curves.easeOutCubic;

class ArOverlayWrapper extends StatefulWidget {
  const ArOverlayWrapper({
    super.key,
    required this.arSessionService,
    required this.child,
    /// Called when the user taps "Reset Session".  The parent screen handles
    /// pausing and restarting the ARKit view — that lifecycle belongs there.
    this.onResetSessionRequested,
  });

  final Widget           child;
  final ArSessionService arSessionService;
  final VoidCallback?    onResetSessionRequested;

  @override
  State<ArOverlayWrapper> createState() => _ArOverlayWrapperState();
}

class _ArOverlayWrapperState extends State<ArOverlayWrapper> {
  bool _open                 = false;
  bool _featurePointsEnabled = false;
  // Matches native auto-on default; rendered only when sceneDepthSupported.
  bool _occlusionEnabled     = true;
  bool _clearingAnchors      = false;
  bool _resettingSession     = false;

  // ── Actions ───────────────────────────────────────────────────────────────

  void _togglePanel() => setState(() => _open = !_open);

  void _toggleFeaturePoints() {
    final next = !_featurePointsEnabled;
    setState(() => _featurePointsEnabled = next);
    debugPrint('[AR_HUD] featurePoints → $next');
    widget.arSessionService.setShowFeaturePoints(next);
  }

  void _toggleOcclusion() {
    final next = !_occlusionEnabled;
    setState(() => _occlusionEnabled = next);
    debugPrint('[AR_HUD] sceneDepthOcclusion → $next');
    widget.arSessionService.setSceneDepthOcclusion(next);
  }

  Future<void> _clearAnchors() async {
    if (_clearingAnchors) return;
    setState(() => _clearingAnchors = true);
    try {
      await widget.arSessionService.clearAnchors();
      debugPrint('[AR_HUD] clearAnchors ✓');
    } finally {
      if (mounted) setState(() => _clearingAnchors = false);
    }
  }

  Future<void> _resetSession() async {
    if (_resettingSession) return;
    setState(() => _resettingSession = true);
    try {
      await widget.arSessionService.debugResetPlacementState();
      widget.onResetSessionRequested?.call();
      debugPrint('[AR_HUD] resetSession ✓');
    } finally {
      if (mounted) setState(() => _resettingSession = false);
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final safePadTop = MediaQuery.of(context).padding.top;

    // When the panel is open, slide the toggle button just past the right edge
    // of the sidebar so it remains fully tappable and visible at all times.
    final buttonLeft = _open ? _kPanelW + _kToggleMargin : _kToggleMargin;
    final buttonTop  = safePadTop + 8.0;

    return Stack(
      fit: StackFit.expand,
      children: [

        // ── Layer 0: Full companion UI (AR camera + input bar + status) ──────
        widget.child,

        // ── Layer 1: Debug sidebar ───────────────────────────────────────────
        // Slides from left: -_kPanelW (off-screen) → left: 0 (on-screen).
        // Width is fixed at _kPanelW so it NEVER covers more than 280 px.
        // When hidden the panel is physically outside the viewport — no taps
        // land on it and the AR camera feed is fully unobstructed.
        AnimatedPositioned(
          duration: _kAnim,
          curve:    _kCurve,
          left:     _open ? 0.0 : -_kPanelW,
          top:      0,
          bottom:   0,
          width:    _kPanelW,
          child:    _Sidebar(
            svc:                   widget.arSessionService,
            featurePointsEnabled:  _featurePointsEnabled,
            occlusionEnabled:      _occlusionEnabled,
            clearingAnchors:       _clearingAnchors,
            resettingSession:      _resettingSession,
            onClose:               _togglePanel,
            onToggleFeaturePoints: _toggleFeaturePoints,
            onToggleOcclusion:     _toggleOcclusion,
            onClearAnchors:        _clearAnchors,
            onResetSession:        _resetSession,
          ),
        ),

        // ── Layer 2: Developer-mode toggle button ────────────────────────────
        // AnimatedPositioned keeps it just to the right of the sidebar when
        // the panel is open, and at the screen left edge when closed.
        // It is always the topmost child — nothing can cover it.
        AnimatedPositioned(
          duration: _kAnim,
          curve:    _kCurve,
          left:     buttonLeft,
          top:      buttonTop,
          width:    _kToggleSize,
          height:   _kToggleSize,
          child: _DevToggleButton(
            isActive:  _open,
            onPressed: _togglePanel,
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _Sidebar
// A self-contained 280 px panel: header → telemetry list → action buttons.
// Uses a solid semi-transparent dark colour — NO BackdropFilter.
// ─────────────────────────────────────────────────────────────────────────────

class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.svc,
    required this.featurePointsEnabled,
    required this.occlusionEnabled,
    required this.clearingAnchors,
    required this.resettingSession,
    required this.onClose,
    required this.onToggleFeaturePoints,
    required this.onToggleOcclusion,
    required this.onClearAnchors,
    required this.onResetSession,
  });

  final ArSessionService svc;
  final bool             featurePointsEnabled;
  final bool             occlusionEnabled;
  final bool             clearingAnchors;
  final bool             resettingSession;
  final VoidCallback     onClose;
  final VoidCallback     onToggleFeaturePoints;
  final VoidCallback     onToggleOcclusion;
  final VoidCallback     onClearAnchors;
  final VoidCallback     onResetSession;

  // ── Colour helpers ────────────────────────────────────────────────────────

  Color _vpsColor(VpsAvailability v) => switch (v) {
    VpsAvailability.available   => const Color(0xFF00FF88),
    VpsAvailability.unavailable => Colors.redAccent,
    VpsAvailability.unknown     => Colors.amber,
  };

  Color _hAccColor(double h) {
    if (!h.isFinite) return Colors.white38;
    if (h <= 10)     return const Color(0xFF00FF88);
    if (h <= 25)     return Colors.amber;
    return Colors.redAccent;
  }

  // ── Widget ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final hAcc = svc.latestLocation?.horizontalAccuracy ?? double.infinity;

    return Container(
      // Semi-transparent dark navy — covers only the 280 px sidebar area.
      // The rest of the screen (and the AR camera) is completely unaffected.
      color: const Color(0xCC07111F),
      child: SafeArea(
        right: false, // sidebar is on the left; don't inset the right side
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [

            // ── Header ─────────────────────────────────────────────────────
            _buildHeader(),
            _divider(),

            // ── Telemetry rows + toggles (scrollable) ──────────────────────
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(
                    horizontal: 16, vertical: 12),
                children: [
                  _TelemetryRow(
                    label:      'VPS',
                    value:      svc.vpsAvailability.label,
                    valueColor: _vpsColor(svc.vpsAvailability),
                  ),
                  _TelemetryRow(
                    label:      'hAcc',
                    value:      hAcc.isFinite
                        ? '${hAcc.toStringAsFixed(1)} m'
                        : '—',
                    valueColor: _hAccColor(hAcc),
                  ),
                  _TelemetryRow(
                    label:      'Earth',
                    value:      svc.earthState,
                    valueColor: Colors.white70,
                  ),
                  _TelemetryRow(
                    label:      'VPS Lock',
                    value:      svc.isVpsLocalized ? 'YES' : 'NO',
                    valueColor: svc.isVpsLocalized
                        ? const Color(0xFF00FF88)
                        : Colors.orange,
                  ),
                  _TelemetryRow(
                    label:      'Beacon',
                    value:      svc.isBeaconPlaced ? 'PLACED' : 'PENDING',
                    valueColor: svc.isBeaconPlaced
                        ? const Color(0xFF00FF88)
                        : Colors.amber,
                  ),

                  const SizedBox(height: 14),
                  _divider(),
                  const SizedBox(height: 14),

                  // Feature-point toggle
                  _CheckRow(
                    label:    'Feature Points',
                    value:    featurePointsEnabled,
                    onToggle: onToggleFeaturePoints,
                  ),
                  if (svc.sceneDepthSupported) ...[
                    const SizedBox(height: 6),
                    _CheckRow(
                      label:    'LiDAR Occlusion',
                      value:    occlusionEnabled,
                      onToggle: onToggleOcclusion,
                    ),
                  ],
                ],
              ),
            ),

            // ── Action buttons ──────────────────────────────────────────────
            _divider(),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _HudButton(
                    icon:      Icons.layers_clear_outlined,
                    label:     'Clear Anchors',
                    color:     Colors.orangeAccent,
                    isLoading: clearingAnchors,
                    onPressed: onClearAnchors,
                  ),
                  const SizedBox(height: 8),
                  _HudButton(
                    icon:      Icons.restart_alt_rounded,
                    label:     'Reset Session',
                    color:     Colors.redAccent,
                    isLoading: resettingSession,
                    onPressed: onResetSession,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
      child: Row(
        children: [
          const Icon(
            Icons.developer_mode_rounded,
            color: Color(0xFF00D9FF),
            size:  16,
          ),
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              'Debug Info',
              style: TextStyle(
                color:      Color(0xFF00D9FF),
                fontSize:   14,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
              ),
            ),
          ),
          // Close button — in addition to the external toggle button
          GestureDetector(
            onTap:    onClose,
            behavior: HitTestBehavior.opaque,
            child: const Padding(
              padding: EdgeInsets.all(6),
              child: Icon(
                Icons.close_rounded,
                color: Colors.white54,
                size:  20,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _divider() => const Divider(
        height:    1,
        thickness: 1,
        color:     Color(0x22FFFFFF),
      );
}

// ─────────────────────────────────────────────────────────────────────────────
// _DevToggleButton — persistent developer-mode pill
// ─────────────────────────────────────────────────────────────────────────────

class _DevToggleButton extends StatelessWidget {
  const _DevToggleButton({
    required this.isActive,
    required this.onPressed,
  });

  final bool         isActive;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    const activeColour = Color(0xFF00D9FF);

    return AnimatedContainer(
      duration: _kAnim,
      curve:    _kCurve,
      width:    _kToggleSize,
      height:   _kToggleSize,
      decoration: BoxDecoration(
        color: isActive
            ? activeColour.withValues(alpha: 0.18)
            : Colors.black.withValues(alpha: 0.60),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isActive
              ? activeColour.withValues(alpha: 0.85)
              : Colors.white.withValues(alpha: 0.22),
          width: 1.2,
        ),
      ),
      child: Material(
        type:  MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap:        onPressed,
          child: Center(
            child: Icon(
              Icons.developer_mode_rounded,
              size:  18,
              color: isActive ? activeColour : Colors.white54,
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Small reusable sub-widgets
// ─────────────────────────────────────────────────────────────────────────────

/// One telemetry label + value row.
class _TelemetryRow extends StatelessWidget {
  const _TelemetryRow({
    required this.label,
    required this.value,
    required this.valueColor,
  });

  final String label;
  final String value;
  final Color  valueColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          SizedBox(
            width: 72,
            child: Text(
              '$label:',
              style: const TextStyle(
                color:      Colors.white38,
                fontSize:   12,
                fontFamily: 'Courier',
              ),
            ),
          ),
          Flexible(
            child: Text(
              value,
              style: TextStyle(
                color:      valueColor,
                fontSize:   12,
                fontWeight: FontWeight.w700,
                fontFamily: 'Courier',
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

/// Checkbox-style toggle row.
class _CheckRow extends StatelessWidget {
  const _CheckRow({
    required this.label,
    required this.value,
    required this.onToggle,
  });

  final String       label;
  final bool         value;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap:    onToggle,
      behavior: HitTestBehavior.opaque,
      child: Row(
        children: [
          Icon(
            value
                ? Icons.check_box_rounded
                : Icons.check_box_outline_blank,
            color: value ? const Color(0xFF00D9FF) : Colors.white38,
            size:  17,
          ),
          const SizedBox(width: 8),
          Text(
            label,
            style: const TextStyle(
              color:      Colors.white70,
              fontSize:   12,
              fontFamily: 'Courier',
            ),
          ),
        ],
      ),
    );
  }
}

/// Full-width action button for the bottom of the sidebar.
class _HudButton extends StatelessWidget {
  const _HudButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onPressed,
    this.isLoading = false,
  });

  final IconData     icon;
  final String       label;
  final Color        color;
  final VoidCallback onPressed;
  final bool         isLoading;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 36,
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          side:    BorderSide(color: color.withValues(alpha: 0.50)),
          backgroundColor: color.withValues(alpha: 0.10),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8)),
        ),
        onPressed: isLoading ? null : onPressed,
        child: isLoading
            ? SizedBox(
                width:  14,
                height: 14,
                child:  CircularProgressIndicator(
                  strokeWidth: 1.8,
                  color:       color,
                ),
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, color: color, size: 14),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: TextStyle(
                      color:      color,
                      fontSize:   12,
                      fontWeight: FontWeight.w600,
                      fontFamily: 'Courier',
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
