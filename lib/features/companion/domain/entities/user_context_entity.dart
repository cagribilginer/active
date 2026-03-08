import 'package:active/features/ar_experience/domain/entities/geospatial_location_entity.dart';
import 'package:active/features/user_profile/domain/repositories/user_profile_repository.dart';

/// Represents contextual information about the user for AI reasoning
class UserContextEntity {
  final String userId;
  final GeospatialLocationEntity currentLocation;
  final FatigueLevel fatigueLevel;
  final int stepCount;
  final int heartRate;
  final Duration travelDuration;
  final String? currentActivity;
  final List<String>? recentLocations;
  final String? preferredTone;
  final double? cognitiveLoadIndex;
  final Map<String, dynamic>? additionalMetadata;
  final DateTime timestamp;

  UserContextEntity({
    required this.userId,
    required this.currentLocation,
    required this.fatigueLevel,
    required this.stepCount,
    required this.heartRate,
    required this.travelDuration,
    this.currentActivity,
    this.recentLocations,
    this.preferredTone,
    this.cognitiveLoadIndex,
    this.additionalMetadata,
    required this.timestamp,
  });
}
