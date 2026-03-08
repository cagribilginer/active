/// API endpoint constants
class ApiEndpoints {
  // Base paths
  static const String users = '/users';
  static const String pois = '/pois';
  static const String journeys = '/journeys';
  static const String companion = '/companion';
  static const String analytics = '/analytics';

  // User endpoints
  static const String userProfile = '$users/profile';
  static const String userHealthMetrics = '$users/health-metrics';
  static const String userJourneyHistory = '$users/journey-history';

  // POI endpoints
  static const String nearbyPois = '$pois/nearby';
  static const String poiDetails = '$pois/{poiId}';
  static const String poiRecommendations = '$pois/recommendations';

  // Journey endpoints
  static const String journeyStart = '$journeys/start';
  static const String journeyEnd = '$journeys/{journeyId}/end';
  static const String journeyStats = '$journeys/{journeyId}/stats';

  // Companion/AI endpoints
  static const String companionChat = '$companion/chat';
  static const String companionContext = '$companion/context';
  static const String companionRag = '$companion/rag-query';

  // Analytics endpoints
  static const String logCognitiveLoad = '$analytics/cognitive-load';
  static const String logInteraction = '$analytics/interaction';
  static const String logFatigue = '$analytics/fatigue';
}
