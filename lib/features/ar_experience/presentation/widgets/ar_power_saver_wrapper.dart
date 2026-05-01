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
// Consecutive dropped frames before thermal throttle activates.
// At 30 FPS a 500 ms stall = ~15 missed frames.
const int _kThermalDropFrameThreshold = 12;
// FPS target in normal mode (vsync-limited by Flutter engine, just a label).
const int kArNormalFps = 60;
// FPS target communicated to native side when thermal throttle is active.
const int kArThrottledFps = 30;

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

  /// Called when frame-drop detection toggles thermal throttle state.
  /// [isThrottled] = true → drop to [kArThrottledFps] and simplify rendering.
  /// [isThrottled] = false → restore normal rendering.
  final void Function(bool isThrottled)? onThermalThrottle;

  const ArPowerSaverWrapper({
    super.key,
    required this.child,
    this.enabled = true,
    this.onPowerSaveStart,
    this.onPowerSaveEnd,
    this.onThermalThrottle,
  });

  @override
  State<ArPowerSaverWrapper> createState() => _ArPowerSaverWrapperState();
}

class _ArPowerSaverWrapperState extends State<ArPowerSaverWrapper>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  // ── Sensor ────────────────────────────────────────────────────────────────
  StreamSubscription<AccelerometerEvent>? _accelSub;

  // ── Debounce ──────────────────────────────────────────────────────────────
  /// Timestamp of the first sample in the current unbroken run of the pending
  /// condition (enter-power-save OR exit-power-save). Null when no run is
  /// in progress.
  DateTime? _conditionSince;

  // ── State ─────────────────────────────────────────────────────────────────
  bool _isPowerSaving = false;

  // ── Thermal throttling ────────────────────────────────────────────────────
  bool _isThermalThrottled = false;
  // Frame-drop counter: incremented when a vsync callback is delayed >40 ms
  // (i.e. the device skipped a frame at 30 FPS pace). Reset on a good frame.
  int _droppedFrameRun = 0;
  Duration? _lastFrameTimestamp;

  // ── Overlay animation ─────────────────────────────────────────────────────
  late final AnimationController _fade;

  // ── Lifecycle ─────────────────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _fade = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
    );
    if (widget.enabled) _startListening();
    WidgetsBinding.instance.addPersistentFrameCallback(_onFrameTick);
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
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // iOS/Android signal thermal pressure via the hidden/paused state before
    // triggering an OS-level kill. Activate throttle preemptively.
    if (state == AppLifecycleState.hidden && widget.enabled) {
      _setThermalThrottle(true);
    } else if (state == AppLifecycleState.resumed) {
      _setThermalThrottle(false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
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

  // ── Frame-drop / thermal detection ────────────────────────────────────────

  void _onFrameTick(Duration timestamp) {
    if (!widget.enabled || _isPowerSaving) {
      _lastFrameTimestamp = null;
      _droppedFrameRun = 0;
      return;
    }
    final last = _lastFrameTimestamp;
    _lastFrameTimestamp = timestamp;
    if (last == null) return;

    final gap = timestamp - last;
    // A gap > 40 ms at 60 Hz (normal: ~16 ms) means a frame was dropped.
    // At 30 Hz a gap > 66 ms indicates a double-drop under thermal pressure.
    if (gap.inMilliseconds > 40) {
      _droppedFrameRun++;
      if (_droppedFrameRun >= _kThermalDropFrameThreshold &&
          !_isThermalThrottled) {
        _setThermalThrottle(true);
      }
    } else {
      _droppedFrameRun = 0;
      if (_isThermalThrottled) _setThermalThrottle(false);
    }
  }

  void _setThermalThrottle(bool throttled) {
    if (_isThermalThrottled == throttled) return;
    _isThermalThrottled = throttled;
    debugPrint(
      '[ArPowerSaverWrapper] thermal throttle → '
      '${throttled ? '$kArThrottledFps FPS (throttled)' : '$kArNormalFps FPS (normal)'}',
    );
    widget.onThermalThrottle?.call(throttled);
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

class _PowerSaveOverlay extends StatelessWidget {
  const _PowerSaveOverlay();

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.black,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.battery_saver_outlined,
              color: Color(0x66FFFFFF),
              size: 52,
            ),
            const SizedBox(height: 16),
            Text(
              'Power Saver Active',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: const Color(0x99FFFFFF),
                    letterSpacing: 0.5,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              'Raise your phone to resume AR',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: const Color(0x4DFFFFFF),
                  ),
            ),
          ],
        ),
      ),
    );
  }
}
