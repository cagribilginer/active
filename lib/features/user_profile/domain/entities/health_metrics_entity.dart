/// Represents user health and biometric metrics
class HealthMetricsEntity {
  final int heartRate;
  final double heartRateVariability;
  final int stepCount;
  final int dailySteps;
  final double distanceTraveledKm;
  final int caloriesBurned;
  final DateTime timestamp;
  final bool isInitialized;

  HealthMetricsEntity({
    required this.heartRate,
    required this.heartRateVariability,
    required this.stepCount,
    required this.dailySteps,
    required this.distanceTraveledKm,
    required this.caloriesBurned,
    required this.timestamp,
    this.isInitialized = true,
  });
}
