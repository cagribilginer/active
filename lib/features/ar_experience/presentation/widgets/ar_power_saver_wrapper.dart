import 'dart:async';

import 'package:flutter/material.dart';
import 'package:sensors_plus/sensors_plus.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Orientation thresholds  (accelerometer Y-axis, m/s²)
//
// Coordinate frame – phone held upright in portrait mode:
//   x: positive → right edge
//   y: positive → top edge  (gravity reaction ≈ +9.81 when upright)
//   z: positive → screen face (gravity ≈ −9.81 when face-down / in pocket)
//
//  y ≈ +9.81  phone is vertical  (normal AR use)
//  y ≈  0     phone is horizontal (face-up flat or tilted 90° forward)
//  z ≈ −9.81  phone is face-down  (in pocket, on desk)
//
// Suspend AR when:  y < _kSuspendThreshold  OR  z < _kFaceDownZ
// Resume  AR when:  y > _kResumeThreshold   AND z > _kFaceDownZ
//
// The gap between the two Y thresholds is the hysteresis band — it prevents
// the widget from toggling rapidly when the phone hovers at the boundary.
// ─────────────────────────────────────────────────────────────────────────────
const double _kSuspendThreshold = 3.5; // tilt > ~69° from vertical → suspend
const double _kResumeThreshold = 5.0; // tilt < ~59° from vertical → resume
const double _kFaceDownZ = -7.0; // z below this → face-down / in-pocket
const Duration _kDebounce = Duration(seconds: 1);

/// Wraps an AR view and automatically enters **Power Saver Mode** when the
/// device is tilted downward or placed face-down (e.g. put in a pocket).
///
/// ### Orientation logic
/// The primary signal is the **Y-axis gravity component**:
/// | Orientation             | y (approx) |
/// |-------------------------|------------|
/// | Upright portrait        | +9.81      |
/// | Tilted 45° forward      | +6.9       |
/// | Tilted 60° forward      | +4.9       |
/// | Horizontal (face-up)    |  0         |
/// | Face-down / in pocket   |  0, z≈−9.8 |
///
/// A **1-second debounce** prevents flickering while walking. A
/// **hysteresis band** (different suspend / resume thresholds) prevents
/// oscillation at the boundary.
///
/// ### AR session preservation
/// The [child] is kept in the widget tree via [Offstage] during power-save,
/// preserving the underlying camera / AR session state. Use the callbacks to
/// pause and resume the hardware sensor:
///
/// ```dart
/// ArPowerSaverWrapper(
///   enabled: _isArActive && _cameraInitialized,
///   onPowerSaveStart: () => _cameraController?.pausePreview(),
///   onPowerSaveEnd:   () => _cameraController?.resumePreview(),
///   child: CameraPreview(_cameraController!),
/// )
/// ```
class ArPowerSaverWrapper extends StatefulWidget {
  /// The AR view to conditionally render.
  final Widget child;

  /// Set to `false` when the AR session is not running so the widget stops
  /// sampling the accelerometer and immediately exits power-save mode.
  final bool enabled;

  /// Fired when power-save mode is entered (after the debounce delay).
  /// Ideal place to call [CameraController.pausePreview()].
  final VoidCallback? onPowerSaveStart;

  /// Fired when power-save mode is exited (after the debounce delay).
  /// Ideal place to call [CameraController.resumePreview()].
  final VoidCallback? onPowerSaveEnd;

  const ArPowerSaverWrapper({
    super.key,
    required this.child,
    this.enabled = true,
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

  /// `true` when the phone is not in a usable AR orientation.
  bool _phoneIsDown(AccelerometerEvent e) =>
      e.y < _kSuspendThreshold || e.z < _kFaceDownZ;

  /// `true` when the phone has returned to a usable AR orientation.
  /// Uses a stricter threshold than [_phoneIsDown] to create hysteresis.
  bool _phoneIsUp(AccelerometerEvent e) =>
      e.y > _kResumeThreshold && e.z > _kFaceDownZ;

  // ── Accelerometer handler ─────────────────────────────────────────────────

  void _onAccelerometer(AccelerometerEvent event) {
    if (!widget.enabled) return;
    final now = DateTime.now();

    if (!_isPowerSaving) {
      // Looking to enter power-save ─────────────────────────────────────────
      if (_phoneIsDown(event)) {
        _conditionSince ??= now; // start timing this run
        if (now.difference(_conditionSince!) >= _kDebounce) {
          _enterPowerSave();
        }
      } else {
        _conditionSince = null; // phone back up — reset run
      }
    } else {
      // In power-save — looking to exit ─────────────────────────────────────
      if (_phoneIsUp(event)) {
        _conditionSince ??= now;
        if (now.difference(_conditionSince!) >= _kDebounce) {
          _exitPowerSave();
        }
      } else {
        _conditionSince = null; // phone went down again — reset run
      }
    }
  }

  // ── State transitions ─────────────────────────────────────────────────────

  void _enterPowerSave() {
    if (!mounted || _isPowerSaving) return;
    _conditionSince = null;
    setState(() => _isPowerSaving = true);
    _fade.forward();
    widget.onPowerSaveStart?.call();
  }

  void _exitPowerSave() {
    if (!mounted || !_isPowerSaving) return;
    _conditionSince = null;
    setState(() => _isPowerSaving = false);
    _fade.reverse();
    widget.onPowerSaveEnd?.call();
  }

  /// Immediately exits power-save without animation (used when [enabled]
  /// flips to `false`, e.g. user manually stops AR).
  void _forceExitPowerSave() {
    if (!mounted || !_isPowerSaving) return;
    _conditionSince = null;
    _fade.value = 0.0;
    setState(() => _isPowerSaving = false);
    widget.onPowerSaveEnd?.call();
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
          child: const _PowerSaveOverlay(),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Power-save overlay
// ─────────────────────────────────────────────────────────────────────────────

class _PowerSaveOverlay extends StatefulWidget {
  const _PowerSaveOverlay();

  @override
  State<_PowerSaveOverlay> createState() => _PowerSaveOverlayState();
}

class _PowerSaveOverlayState extends State<_PowerSaveOverlay> {
  @override
  Widget build(BuildContext context) {
    return const ColoredBox(
      // OLED black for maximum power saving
      color: Color(0xFF000000),
      child: Center(
        child: _PowerSaveContent(),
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
