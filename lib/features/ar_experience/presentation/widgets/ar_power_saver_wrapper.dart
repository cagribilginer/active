import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:sensors_plus/sensors_plus.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Orientation thresholds (pitch angle in degrees)
//
// Coordinate frame – phone held upright in portrait mode:
//   x: positive → right edge
//   y: positive → top edge  (gravity reaction ≈ +9.81 when upright)
//   z: positive → screen face (gravity ≈ −9.81 when face-down / in pocket)
//
// Pitch angle calculation from vertical (NOT from horizontal):
//   pitch = atan2(sqrt(x² + z²), y) * 180/π
//
//   0°   = phone is upright/vertical (normal AR use) ← ACTIVE
//   45°  = tilted forward 45 degrees from vertical
//   90°  = phone is horizontal (face-up flat) ← SUSPENDED
//   -90° = phone is upside down
//
// Suspend AR when pitch > _kSuspendPitchDegrees (tilted away from vertical)
// Resume  AR when pitch < _kResumePitchDegrees  (raised back to near-vertical)
//
// Hysteresis band prevents rapid toggling at the boundary.
// ─────────────────────────────────────────────────────────────────────────────
const double _kSuspendPitchDegrees = 45.0; // Suspend when tilted > 45° from vertical
const double _kResumePitchDegrees = 30.0;  // Resume when tilted < 30° from vertical
const double _kFaceDownThreshold = 0.0;    // Z-axis threshold for face-down detection
const Duration _kSuspendDebounce = Duration(milliseconds: 700); // Fast suspend
const Duration _kResumeDebounce = Duration(milliseconds: 200);  // Instant resume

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

  /// `true` when the phone is tilted downward past the suspend threshold.
  /// Triggers power saver mode when phone is at a resting angle (> 45° from vertical).
  bool _phoneIsDown(AccelerometerEvent e) {
    final pitch = _calculatePitchFromVertical(e);
    // Suspend if tilted > 45° from vertical OR face-down (z < 0)
    return pitch > _kSuspendPitchDegrees || e.z < _kFaceDownThreshold;
  }

  /// `true` when the phone has returned to a usable AR orientation.
  /// Uses a stricter threshold than [_phoneIsDown] to create hysteresis.
  bool _phoneIsUp(AccelerometerEvent e) {
    final pitch = _calculatePitchFromVertical(e);
    // Must be raised back to < 30° from vertical and not face-down
    return pitch < _kResumePitchDegrees && e.z > _kFaceDownThreshold;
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
        FadeTransition(
          opacity: _fade,
          child: _PowerSaveOverlay(
            liftForBottomMap: widget.liftContentForSmallMiniMap,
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
    return ColoredBox(
      // OLED black for maximum power saving
      color: const Color(0xFF000000),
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
              child: _PowerSaveContent(),
            ),
          );
        },
      ),
    );
  }
}

class _PowerSaveContent extends StatefulWidget {
  const _PowerSaveContent();

  @override
  State<_PowerSaveContent> createState() => _PowerSaveContentState();
}

class _PowerSaveContentState extends State<_PowerSaveContent>
    with SingleTickerProviderStateMixin {
  late final AnimationController _breathingController;
  late final Animation<double> _breathingAnimation;

  @override
  void initState() {
    super.initState();
    _breathingController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2500),
    )..repeat(reverse: true);

    _breathingAnimation = Tween<double>(
      begin: 0.85,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: _breathingController,
      curve: Curves.easeInOut,
    ));
  }

  @override
  void dispose() {
    _breathingController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 32),
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 32),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          // Subtle neon yellow-green glow
          color: const Color(0x2626D07C),
          width: 1.5,
        ),
        // Very subtle dark container
        color: const Color(0xFF0A0A0A),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1426D07C),
            blurRadius: 24,
            spreadRadius: 0,
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Modern stylized battery icon with breathing animation
          ScaleTransition(
            scale: _breathingAnimation,
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Color(0x1F26D07C),
              ),
              child: const Icon(
                Icons.battery_charging_full_rounded,
                color: Color(0xFF26D07C),
                size: 56,
              ),
            ),
          ),
          const SizedBox(height: 24),
          // Prominent headline with rounded style
          Text(
            'Power Saver Active',
            style: theme.textTheme.headlineMedium?.copyWith(
              color: const Color(0xFFFFFFFF),
              fontWeight: FontWeight.w600,
              letterSpacing: 0.3,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          // Softer subtitle with subtle opacity
          Text(
            'Raise your phone to resume AR',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: const Color(0x99FFFFFF),
              letterSpacing: 0.2,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
