import 'package:flutter/foundation.dart';
import 'package:health/health.dart';

/// Wraps the [Health] plugin to fetch step data from Apple HealthKit (iOS).
///
/// Permissions are requested lazily on first use and are cached by the OS —
/// subsequent calls to [requestPermissions] are no-ops if already granted.
class HealthKitDatasource {
  static const _types = [HealthDataType.STEPS];
  static const _permissions = [HealthDataAccess.READ];

  final Health _health;

  HealthKitDatasource({Health? health}) : _health = health ?? Health();

  /// Requests HealthKit READ authorisation for [HealthDataType.STEPS].
  ///
  /// iOS will only show the system permission sheet the first time. On
  /// subsequent calls the OS silently returns the cached decision.
  Future<bool> requestPermissions() async {
    try {
      await _health.configure();
      return await _health.requestAuthorization(_types, permissions: _permissions);
    } catch (e) {
      debugPrint('[HealthKit] requestPermissions failed: $e');
      return false;
    }
  }

  /// Returns today's cumulative step count (midnight → now).
  ///
  /// Returns 0 when HealthKit returns null or throws.
  Future<int> getTodayStepCount() async {
    try {
      final now = DateTime.now();
      final midnight = DateTime(now.year, now.month, now.day);
      final steps = await _health.getTotalStepsInInterval(midnight, now);
      return steps ?? 0;
    } catch (e) {
      debugPrint('[HealthKit] getTodayStepCount failed: $e');
      return 0;
    }
  }
}
