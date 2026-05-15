import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sensors_plus/sensors_plus.dart';

import 'package:active/core/theme/neo_theme.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Orientation thresholds
//
// Coordinate frame – phone held upright in portrait mode:
//   x: positive → right edge
//   y: positive → top edge  (gravity reaction ≈ +9.81 when upright)
//   z: positive → screen face / toward user
//
//   z > 0 : screen faces toward user / sky  → camera tilts UP   (looking at buildings)
//   z < 0 : screen faces toward ground      → camera tilts DOWN  (phone drooping)
//
// Pitch = atan2(sqrt(x²+z²), y) * 180/π  — deviation from upright, 0°–90°.
// IMPORTANT: pitch alone is directionless; z distinguishes up-tilt from down-tilt.
//
// Decision matrix for a traveller pointing at buildings:
//
//   Orientation                     z        pitch   Action
//   ──────────────────────────────  ───────  ──────  ──────────────────────
//   Upright portrait                ≈ 0      0°      Active
//   Tilted back 30° (buildings)     > 0      30°     Active
//   Tilted back 60° (tall building) > 0      60°     Active
//   Lying flat, face-up on table    +9.81    90°     SUSPEND  (pitch > 75°)
//   Drooping down 50°               < 0      50°     SUSPEND  (z<0, pitch > 45°)
//   Flat face-down / pocket         ≈ -9.81  90°     SUSPEND  (z < -7)
//
// Hysteresis: suspend thresholds are always looser than resume thresholds.
// ─────────────────────────────────────────────────────────────────────────────

// Suspend triggers
const double _kSuspendDownwardPitch = 45.0; // z<0: suspend when drooping > 45° from vertical
const double _kSuspendFlatPitch     = 75.0; // any direction: suspend when within 15° of horizontal
const double _kFaceDownZ            = -7.0; // z < this: firmly face-down / in pocket

// Resume triggers (stricter than suspend — hysteresis)
const double _kResumeBackwardPitch  = 65.0; // z>=0: stay suspended until < 65° (generous for buildings)
const double _kResumeUprightPitch   = 25.0; // z<0:  only resume if nearly vertical

const Duration _kSuspendDebounce = Duration(milliseconds: 700);
const Duration _kResumeDebounce  = Duration(milliseconds: 200);

/// Wraps an AR view and automatically enters **Power Saver Mode** when the
/// device is tilted downward or placed face-down (e.g. in a pocket, resting
/// on a surface).
///
/// ### Orientation logic
/// Uses **pitch angle** calculated from the accelerometer for precise tilt
/// detection:
///
/// | Orientation             | Pitch Angle | Action                    |
/// |-------------------------|-------------|---------------------------|
/// | Upright portrait        | 0°          | Normal AR (active)        |
/// | Tilted forward 30°      | 30°         | Normal AR (active)        |
/// | Tilted forward 45°      | 45°         | **Power Saver triggers**  |
/// | Tilted forward 60°      | 60°         | Power Saver (suspended)   |
/// | Horizontal (face-up)    | 90°         | Power Saver (suspended)   |
/// | Face-down               | -90°        | Power Saver (suspended)   |
///
/// **Trigger timings:**
/// - **Suspend**: 700ms debounce when tilted > 45° (comfortable resting angle)
/// - **Resume**: 200ms debounce when raised back < 30° (nearly instant)
/// - **Hysteresis**: 15° gap (45° suspend, 30° resume) prevents rapid toggling
///
/// ### Camera/AR session management
/// When power saver activates, the [onPowerSaveStart] callback is fired where
/// you should physically pause the camera/AR session (not just hide it). When
/// the user lifts the phone back up, [onPowerSaveEnd] fires to resume it.
/// The child is hidden via [Offstage] during power-save, but the real power
/// savings come from actually pausing the hardware sensors in the callbacks.
///
/// ```dart
/// ArPowerSaverWrapper(
///   enabled: _isArActive,
///   onPowerSaveStart: () => _arSessionService.updateTrackingState('paused'),
///   onPowerSaveEnd:   () => _arSessionService.updateTrackingState('normal'),
///   child: ARGeospatialView(onViewCreated: _onARViewCreated),
/// )
/// ```
class ArPowerSaverWrapper extends StatefulWidget {
  /// The AR view to conditionally render.
  final Widget child;

  /// Set to `false` when the AR session is not running so the widget stops
  /// sampling the accelerometer and immediately exits power-save mode.
  final bool enabled;

  /// When `true`, the centered power-save card animates upward so it stays
  /// clear of the small [ArMiniMap] strip, which paints above this wrapper on
  /// the companion screen.
  final bool liftContentForSmallMiniMap;

  /// Fired when power-save mode is entered (after the debounce delay).
  /// Can be async - will be awaited to ensure hardware pause completes.
  final Future<void> Function()? onPowerSaveStart;

  /// Fired when power-save mode is exited (after the debounce delay).
  /// Can be async - will be awaited to ensure hardware resume completes.
  final Future<void> Function()? onPowerSaveEnd;

  const ArPowerSaverWrapper({
    super.key,
    required this.child,
    this.enabled = true,
    this.liftContentForSmallMiniMap = false,
    this.onPowerSaveStart,
    this.onPowerSaveEnd,
  });

  @override
  State<ArPowerSaverWrapper> createState() => _ArPowerSaverWrapperState();
}

class _ArPowerSaverWrapperState extends State<ArPowerSaverWrapper>
    with SingleTickerProviderStateMixin {
  // ── Sensor ────────────────────────────────────────────────────────────────
  StreamSubscription<AccelerometerEvent>? _accelSub;

  // ── Debounce ──────────────────────────────────────────────────────────────
  /// Timestamp of the first sample in the current unbroken run of the pending
  /// condition (enter-power-save OR exit-power-save). Null when no run is
  /// in progress.
  DateTime? _conditionSince;

  // ── State ─────────────────────────────────────────────────────────────────
  bool _isPowerSaving = false;

  // ── Overlay animation ─────────────────────────────────────────────────────
  late final AnimationController _fade;

  // ── Lifecycle ─────────────────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
    _fade = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
    );
    if (widget.enabled) _startListening();
  }

  @override
  void didUpdateWidget(ArPowerSaverWrapper old) {
    super.didUpdateWidget(old);
    if (widget.enabled == old.enabled) return;
    if (widget.enabled) {
      _startListening();
    } else {
      _stopListening();
      _forceExitPowerSave();
    }
  }

  @override
  void dispose() {
    _stopListening();
    _fade.dispose();
    super.dispose();
  }

  // ── Sensor management ─────────────────────────────────────────────────────

  void _startListening() {
    _accelSub?.cancel();
    _accelSub = accelerometerEventStream(
      samplingPeriod: const Duration(milliseconds: 100), // 10 Hz
    ).listen(_onAccelerometer, onError: (_) {});
  }

  void _stopListening() {
    _accelSub?.cancel();
    _accelSub = null;
  }

  // ── Orientation helpers ───────────────────────────────────────────────────

  /// Calculate pitch angle FROM VERTICAL (in degrees).
  ///
  /// Returns angle from upright position:
  ///   0° = upright/vertical (normal AR viewing)
  ///   45° = tilted forward 45 degrees from vertical
  ///   90° = horizontal (screen facing up/forward)
  double _calculatePitchFromVertical(AccelerometerEvent e) {
    // Calculate angle FROM vertical using atan2
    // When upright: y=9.81, x≈0, z≈0 → pitch = atan2(0, 9.81) = 0°
    // When horizontal: y≈0, z=9.81 → pitch = atan2(9.81, 0) = 90°
    final pitch = math.atan2(math.sqrt(e.x * e.x + e.z * e.z), e.y);
    return pitch * 180.0 / math.pi;
  }

  bool _phoneIsDown(AccelerometerEvent e) {
    final pitch = _calculatePitchFromVertical(e);
    // Pocket/face-down: z strongly negative regardless of pitch.
    if (e.z < _kFaceDownZ) return true;
    // Nearly horizontal in ANY direction (flat on table face-up, or drooping flat).
    if (pitch > _kSuspendFlatPitch) return true;
    // Drooping downward (z < 0) past the downward threshold.
    if (e.z < 0 && pitch > _kSuspendDownwardPitch) return true;
    return false;
  }

  bool _phoneIsUp(AccelerometerEvent e) {
    final pitch = _calculatePitchFromVertical(e);
    // Still pocket / firmly face-down — don't resume.
    if (e.z < _kFaceDownZ) return false;
    // Still nearly horizontal — don't resume until well clear of flat.
    if (pitch > _kResumeBackwardPitch) return false;
    // Was drooping down: require nearly vertical before resuming.
    if (e.z < 0 && pitch > _kResumeUprightPitch) return false;
    return true;
  }

  // ── Accelerometer handler ─────────────────────────────────────────────────

  void _onAccelerometer(AccelerometerEvent event) {
    if (!widget.enabled) return;
    final now = DateTime.now();

    if (!_isPowerSaving) {
      // Looking to enter power-save ─────────────────────────────────────────
      if (_phoneIsDown(event)) {
        _conditionSince ??= now; // start timing this run
        if (now.difference(_conditionSince!) >= _kSuspendDebounce) {
          _enterPowerSave();
        }
      } else {
        _conditionSince = null; // phone back up — reset run
      }
    } else {
      // In power-save — looking to exit ─────────────────────────────────────
      if (_phoneIsUp(event)) {
        _conditionSince ??= now;
        // Fast resume - nearly instant when phone is lifted
        if (now.difference(_conditionSince!) >= _kResumeDebounce) {
          _exitPowerSave();
        }
      } else {
        _conditionSince = null; // phone went down again — reset run
      }
    }
  }

  // ── State transitions ─────────────────────────────────────────────────────

  Future<void> _enterPowerSave() async {
    if (!mounted || _isPowerSaving) return;
    _conditionSince = null;
    setState(() => _isPowerSaving = true);
    _fade.forward();
    // CRITICAL: Await the callback to ensure hardware pause completes
    await widget.onPowerSaveStart?.call();
    debugPrint('[PowerSaver] Enter complete - camera hardware paused');
  }

  Future<void> _exitPowerSave() async {
    if (!mounted || !_isPowerSaving) return;
    _conditionSince = null;
    setState(() => _isPowerSaving = false);
    _fade.reverse();
    // CRITICAL: Await the callback to ensure hardware resume completes
    await widget.onPowerSaveEnd?.call();
    debugPrint('[PowerSaver] Exit complete - camera hardware resumed');
  }

  /// Immediately exits power-save without animation (used when [enabled]
  /// flips to `false`, e.g. user manually stops AR).
  Future<void> _forceExitPowerSave() async {
    if (!mounted || !_isPowerSaving) return;
    _conditionSince = null;
    _fade.value = 0.0;
    setState(() => _isPowerSaving = false);
    // CRITICAL: Await the callback to ensure hardware resume completes
    await widget.onPowerSaveEnd?.call();
    debugPrint('[PowerSaver] Force exit complete - camera hardware resumed');
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        // Keep child alive in the widget tree (AR session / camera state is
        // preserved) but skip Flutter's paint and composite passes while
        // power-saving. This avoids the cost of tearing down and rebuilding
        // the camera texture on every orientation change.
        Offstage(
          offstage: _isPowerSaving,
          child: widget.child,
        ),

        // Overlay fades in when entering power-save, fades out when exiting.
        IgnorePointer(
          ignoring: !_isPowerSaving,
          child: FadeTransition(
            opacity: _fade,
            child: _PowerSaveOverlay(
              liftForBottomMap: widget.liftContentForSmallMiniMap,
            ),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Power-save overlay
// ─────────────────────────────────────────────────────────────────────────────

class _PowerSaveOverlay extends StatelessWidget {
  const _PowerSaveOverlay({required this.liftForBottomMap});

  final bool liftForBottomMap;

  @override
  Widget build(BuildContext context) {
    // Same backdrop as [_CameraOffPlaceholder] on the main companion screen.
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF1A1A1E), Color(0xFF070709)],
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final h = constraints.maxHeight;
          final bottomLift = liftForBottomMap
              // [Center] moves up by half the bottom inset; scale so the card
              // clears the small mini-map + ETA strip above the nav bar.
              ? (h * 0.28).clamp(220.0, 320.0)
              : 0.0;
          return AnimatedPadding(
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutCubic,
            padding: EdgeInsets.only(bottom: bottomLift),
            child: const Center(
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: NeoDimensions.arStateCardOuterHorizontalPadding,
                ),
                child: _PowerSaveContent(),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _PowerSaveContent extends StatelessWidget {
  const _PowerSaveContent();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: NeoDimensions.arStateCardWidth(context),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: NeoDimensions.arStateCardInnerHorizontalPadding,
          vertical: NeoDimensions.arStateCardInnerVerticalPadding,
        ),
        decoration: BoxDecoration(
          color: NeoColors.chatBackground,
          borderRadius: BorderRadius.circular(
            NeoDimensions.arStateCardBorderRadius,
          ),
          border: Border.all(color: NeoColors.black, width: 2),
          boxShadow: const [
            BoxShadow(
              color: NeoColors.black,
              offset: NeoDimensions.arStateCardBoxShadowOffset,
              blurRadius: 0,
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: NeoDimensions.arStateCardIconCellSize,
              height: NeoDimensions.arStateCardIconCellSize,
              decoration: BoxDecoration(
                color: const Color(0xFF1A1A1E),
                borderRadius: BorderRadius.circular(
                  NeoDimensions.arStateCardIconCellRadius,
                ),
              ),
              child: const Icon(
                Icons.battery_saver_rounded,
                color: Colors.white54,
                size: NeoDimensions.arStateCardIconGlyphSize,
              ),
            ),
            const SizedBox(height: NeoDimensions.arStateCardGapAfterIcon),
            Text(
              'Power saver active',
              style: GoogleFonts.spaceGrotesk(
                fontSize: NeoDimensions.arStateCardTitleFontSize,
                fontWeight: FontWeight.w700,
                color: NeoColors.black,
              ),
            ),
            const SizedBox(height: NeoDimensions.arStateCardGapTitleBody),
            Text(
              'Raise your phone to resume\nthe AR camera.',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: NeoDimensions.arStateCardBodyFontSize,
                color: NeoColors.textSecondary,
                height: 1.45,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
