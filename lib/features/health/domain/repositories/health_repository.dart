abstract class HealthRepository {
  /// Request HealthKit read permissions for steps.
  /// Returns true if authorization was granted or previously granted.
  Future<bool> requestPermissions();

  /// Returns the total step count from midnight today to [DateTime.now()].
  /// Returns 0 if data is unavailable or permissions were denied.
  Future<int> getTodayStepCount();
}
