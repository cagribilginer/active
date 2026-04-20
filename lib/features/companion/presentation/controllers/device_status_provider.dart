import 'package:battery_plus/battery_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

// ---------------------------------------------------------------------------
// DeviceStatusData — plain immutable value object
// ---------------------------------------------------------------------------

/// Snapshot of the device state fields needed by [PhysicalModel].
///
/// ## Mapping to [PhysicalModel]
/// ```dart
/// final status = ref.read(deviceStatusNotifierProvider).valueOrNull;
/// if (status != null) {
///   final physical = PhysicalModel(
///     timeOfDay:    status.timeOfDay,
///     batteryLevel: status.batteryLevel,
///     weather:      weatherModel,   // assembled separately
///     // stepCount defaults to 0 via @Default(0) on PhysicalModel
///   );
/// }
/// ```
class DeviceStatusData {
  const DeviceStatusData({
    required this.batteryLevel,
    required this.timeOfDay,
  });

  /// Battery charge fraction from 0.0 (empty) to 1.0 (full).
  final double batteryLevel;

  /// Current local time in HH:MM 24-hour format, e.g. "14:05".
  final String timeOfDay;

  @override
  String toString() =>
      'DeviceStatusData(battery: ${(batteryLevel * 100).toStringAsFixed(0)}%, '
      'time: $timeOfDay)';
}

// ---------------------------------------------------------------------------
// DeviceStatusNotifier
// ---------------------------------------------------------------------------

/// Fetches battery level and wall-clock time, combining them into a
/// [DeviceStatusData] snapshot that feeds [PhysicalModel].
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
  DeviceStatusNotifier({Battery? battery})
      : _battery = battery ?? Battery(),
        super(const AsyncValue.loading()) {
    fetch();
  }

  final Battery _battery;

  // -------------------------------------------------------------------------
  // Public API
  // -------------------------------------------------------------------------

  /// Samples battery and wall-clock time, then emits a [DeviceStatusData].
  Future<void> fetch() async {
    state = const AsyncValue.loading();
    try {
      final batteryLevel = await _readBatteryLevel();
      final timeOfDay = _currentTimeOfDay();

      final data = DeviceStatusData(
        batteryLevel: batteryLevel,
        timeOfDay: timeOfDay,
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
      final level = await _battery.batteryLevel;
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
  (ref) => DeviceStatusNotifier(),
);
