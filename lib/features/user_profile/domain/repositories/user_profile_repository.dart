import 'package:active/features/user_profile/domain/entities/health_metrics_entity.dart';
import 'package:active/features/user_profile/domain/entities/user_entity.dart';

/// Enum for fatigue levels (NASA-TLX compatible)
enum FatigueLevel {
  rested(0),
  lowFatigue(1),
  moderate(2),
  high(3),
  severe(4);

  final int level;
  const FatigueLevel(this.level);
}

/// Abstract repository for user profile operations
abstract class UserProfileRepository {
  /// Get current user profile
  Future<UserEntity> getUserProfile();

  /// Update user profile information
  Future<void> updateUserProfile(UserEntity user);

  /// Stream health metrics (heart rate, steps, etc.) from device or HealthKit
  Stream<HealthMetricsEntity> streamHealthMetrics();

  /// Get current health metrics
  Future<HealthMetricsEntity> getCurrentHealthMetrics();

  /// Calculate fatigue level based on NASA-TLX factors
  /// Considers: heart rate variability, step count, duration, interaction frequency
  Future<FatigueLevel> calculateFatigueLevel({
    required HealthMetricsEntity metrics,
    required Duration travelDuration,
    required int interactionCount,
  });

  /// Stream fatigue level changes in real-time
  Stream<FatigueLevel> streamFatigueLevel();

  /// Get user journey statistics
  Future<Map<String, dynamic>> getJourneyStats();

  /// Log user action for analytics (cognitive load measurement)
  Future<void> logUserInteraction({
    required String actionType,
    required Duration responseTime,
    required bool success,
  });

  /// Get NASA-TLX score (cognitive load index)
  Future<double> getNasaTlxScore();

  /// Check if user has HealthKit/Google Fit permissions
  Future<bool> hasHealthPermissions();

  /// Request health data permissions
  Future<bool> requestHealthPermissions();

  /// Save user preferences (tone, UI density, etc.)
  Future<void> saveAdaptationPreferences({
    required String preferredVoiceId,
    required String uiDensity,
  });
}
