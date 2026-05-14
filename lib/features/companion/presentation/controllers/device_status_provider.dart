import 'package:active/features/companion/domain/entities/device_status_entity.dart';
import 'package:active/features/health/presentation/providers/step_count_provider.dart';
import 'package:battery_plus/battery_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

// DeviceStatusData is defined in:
//   lib/features/companion/domain/entities/device_status_entity.dart
// Re-exported here for widgets that only import this provider file.
export 'package:active/features/companion/domain/entities/device_status_entity.dart'
    show DeviceStatusData;

// ---------------------------------------------------------------------------
// DeviceStatusNotifier
// ---------------------------------------------------------------------------

/// Fetches battery level, wall-clock time, and today's step count, combining
/// them into a [DeviceStatusData] snapshot that feeds [PhysicalModel].
///
/// ## Battery
/// Uses [battery_plus] which is platform-safe on iOS, Android and web.
/// On web the battery API is unsupported in most browsers; we fall back to
/// a sentinel value of `1.0` (full) so the context packet is never blocked.
///
/// ## Time-of-day
/// Sampled at fetch time using the device's local timezone.  The string
/// format "HH:MM" (e.g. "09:03") matches what the FastAPI backend expects.
///
/// ## Step count
/// Read from the already-resolved [stepCountProvider] cache (no extra
/// HealthKit call). Falls back to `0` if permission was denied or the
/// provider hasn't resolved yet.
///
/// ## Usage
/// ```dart
/// final statusState = ref.watch(deviceStatusNotifierProvider);
///
/// statusState.when(
///   loading: () => const CircularProgressIndicator(),
///   error:   (e, _) => Text('$e'),
///   data:    (s)    => Text('Battery ${s.batteryLevel}, time ${s.timeOfDay}'),
/// );
///
/// // Refresh before building a new ContextPacket:
/// await ref.read(deviceStatusNotifierProvider.notifier).fetch();
/// ```
class DeviceStatusNotifier extends StateNotifier<AsyncValue<DeviceStatusData>> {
  DeviceStatusNotifier(this._ref, {Battery? battery})
      : _battery = battery ?? Battery(),
        super(const AsyncValue.loading());

  final Ref _ref;
  final Battery _battery;

  // -------------------------------------------------------------------------
  // Public API
  // -------------------------------------------------------------------------

  /// Samples battery, wall-clock time, and today's step count, then emits
  /// a [DeviceStatusData].
  Future<void> fetch() async {
    state = const AsyncValue.loading();
    try {
      final batteryLevel = await _readBatteryLevel();
      final timeOfDay = _currentTimeOfDay();
      final stepCountAsync = _ref.read(stepCountProvider);
      debugPrint('=== DEBUG: DeviceStatusNotifier.fetch ===');
      debugPrint('Provider state: $stepCountAsync');
      debugPrint('valueOrNull: ${stepCountAsync.valueOrNull}');
      final stepCount = stepCountAsync.valueOrNull ?? 0;

      final data = DeviceStatusData(
        batteryLevel: batteryLevel,
        timeOfDay: timeOfDay,
        stepCount: stepCount,
      );

      state = AsyncValue.data(data);
      debugPrint('[DeviceStatus] $data');
    } catch (e, st) {
      debugPrint('[DeviceStatus] error reading device status: $e');
      state = AsyncValue.error(e, st);
    }
  }

  // -------------------------------------------------------------------------
  // Private helpers
  // -------------------------------------------------------------------------

  /// Returns battery level as a fraction 0.0–1.0.
  ///
  /// [Battery.batteryLevel] returns an integer 0–100.
  /// On platforms where the battery API is unavailable (web, some desktops)
  /// the plugin throws; we catch and return `1.0` as a safe fallback.
  Future<double> _readBatteryLevel() async {
    try {
      final level = await _battery.batteryLevel.timeout(
        const Duration(seconds: 3),
        onTimeout: () => 100,
      );
      // Clamp defensively — the plugin guarantees 0-100 but hardware can lie.
      return (level.clamp(0, 100) / 100.0);
    } catch (_) {
      // Web / unsupported platform: treat device as fully charged.
      return 1.0;
    }
  }

  /// Returns the current local time formatted as "HH:MM" (24-hour clock).
  String _currentTimeOfDay() {
    return DateFormat('HH:mm').format(DateTime.now());
  }
}

// ---------------------------------------------------------------------------
// Provider
// ---------------------------------------------------------------------------

final deviceStatusNotifierProvider =
    StateNotifierProvider<DeviceStatusNotifier, AsyncValue<DeviceStatusData>>(
  (ref) => DeviceStatusNotifier(ref),
);
