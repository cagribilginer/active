import 'package:flutter_riverpod/flutter_riverpod.dart';

/// True while the AR camera feed has been auto-suspended by the device-tilt
/// power-saver: the user is pointing the phone at the ground (or has it
/// face-down in a pocket) and the camera view has been obscured.
///
/// Watch this provider from subsystems that should stand down while the
/// camera is dark — e.g. skip heading-fusion work, dim status chrome, or
/// throttle network calls that only matter when the user is actively looking
/// through the AR feed. Set/cleared from
/// [ArPowerSaverWrapper.onPowerSaveStart] / `onPowerSaveEnd` in the screen
/// that hosts the AR view.
final cameraTiltSuspendedProvider = StateProvider<bool>((ref) => false);
