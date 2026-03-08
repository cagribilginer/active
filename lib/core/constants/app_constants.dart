/// Application-wide constants
class AppConstants {
  // App metadata
  static const String appName = 'A.C.T.I.V.E';
  static const String appVersion = '1.0.0';
  static const String appDescription =
      'Adaptive Context-aware Travel Intelligent Virtual Explorer';

  // API Configuration
  static const String baseUrl = 'https://api.active-travel.com/v1';
  static const int requestTimeoutSeconds = 30;
  static const int maxRetries = 3;

  // AR Configuration
  static const double arDetailRadiusMeters = 100.0;
  static const double arMaxRenderDistance = 500.0;
  static const int arAnchorUpdateIntervalMs = 500;

  // LLM/AI Configuration
  static const String gptModelVersion = 'gpt-4o';
  static const int maxContextTokens = 4096;
  static const double conversationTemperature = 0.7;
  static const int maxCompanionResponseLength = 500;

  // Voice Configuration
  static const int audioSampleRate = 16000;
  static const int audioChannels = 1;
  static const String audioFormat = 'wav';
  static const double speechRateMin = 0.5;
  static const double speechRateMax = 2.0;
  static const double defaultSpeechRate = 1.0;

  // Health & Biometrics
  static const int healthDataUpdateIntervalSeconds = 10;
  static const int minHeartRate = 40;
  static const int maxHeartRate = 200;

  // UI Configuration
  static const double defaultPadding = 16.0;
  static const double defaultBorderRadius = 12.0;
  static const Duration animationDuration = Duration(milliseconds: 300);

  // NASA-TLX Factors
  static const double tlxWeightPhysical = 0.1; // Physical demand
  static const double tlxWeightMental = 0.3;   // Mental demand
  static const double tlxWeightTemporal = 0.1; // Temporal demand
  static const double tlxWeightPerformance = 0.2; // Performance
  static const double tlxWeightEffort = 0.2;   // Effort
  static const double tlxWeightFrustration = 0.1; // Frustration

  // Fatigue thresholds (0-100 scale)
  static const double fatigueThresholdLow = 25.0;
  static const double fatigueThresholdModerate = 50.0;
  static const double fatigueThresholdHigh = 75.0;

  // UI Density thresholds
  static const double densityThresholdMinimal = 25.0;
  static const double densityThresholdCompact = 50.0;
  static const double densityThresholdExpanded = 75.0;

  // Cache Configuration
  static const int cacheDurationMinutes = 60;
  static const int maxCacheSize = 50 * 1024 * 1024; // 50 MB

  // Permissions
  static const List<String> requiredPermissions = [
    'LOCATION',
    'MICROPHONE',
    'CAMERA',
    'HEALTH',
  ];

  // Feature flags
  static const bool enableOfflineMode = true;
  static const bool enableAnalytics = true;
  static const bool enableCrashReporting = true;
}
