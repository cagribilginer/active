/// Application route constants
/// Define all route names used throughout the application
class Routes {
  static const String splash = '/';
  static const String home = '/home';
  static const String navigation = '/navigation';
  static const String arExperience = '/ar-experience';
  static const String companion = '/companion';
  static const String voiceInteraction = '/voice-interaction';
  static const String userProfile = '/profile';
  static const String settings = '/settings';
  static const String tripSummary = '/trip-summary';
  static const String onboarding = '/onboarding';
  static const String mainCompanion = '/main-companion';
  static const String auth = '/auth';
}

/// Navigation argument classes
class NavigationArgs {
  final Map<String, dynamic> parameters;

  NavigationArgs({required this.parameters});
}

/// AR Experience navigation arguments
class ArExperienceArgs extends NavigationArgs {
  final double latitude;
  final double longitude;
  final String? poiId;

  ArExperienceArgs({
    required this.latitude,
    required this.longitude,
    this.poiId,
  }) : super(parameters: {
    'latitude': latitude,
    'longitude': longitude,
    'poiId': poiId,
  });
}

/// Companion chat navigation arguments
class CompanionArgs extends NavigationArgs {
  final String userId;
  final String? conversationContext;

  CompanionArgs({
    required this.userId,
    this.conversationContext,
  }) : super(parameters: {
    'userId': userId,
    'conversationContext': conversationContext,
  });
}

/// Trip summary navigation arguments
class TripSummaryArgs extends NavigationArgs {
  final String tripId;
  final DateTime startTime;
  final DateTime endTime;

  TripSummaryArgs({
    required this.tripId,
    required this.startTime,
    required this.endTime,
  }) : super(parameters: {
    'tripId': tripId,
    'startTime': startTime.toIso8601String(),
    'endTime': endTime.toIso8601String(),
  });
}
