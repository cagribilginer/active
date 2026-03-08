import 'package:active/features/adaptive_ui/domain/entities/tone_preference_entity.dart';
import 'package:active/features/adaptive_ui/domain/entities/ui_density_entity.dart';

/// Abstract repository for adaptive UI operations
abstract class AdaptiveUiRepository {
  /// Calculate optimal UI density based on user fatigue and cognitive load
  Future<UiDensityEntity> calculateOptimalUiDensity({
    required double fatigueLevel,
    required double cognitiveLoadIndex,
    required int interactionFrequency,
  });

  /// Apply tone modulation to companion responses
  /// Adjusts verbosity, emotional tone, and detail level
  Future<TonePreferenceEntity> getModulatedTone({
    required double fatigueLevel,
    required String userPreference,
  });

  /// Save user adaptation preferences
  Future<void> saveAdaptationPreferences(String userId, Map<String, dynamic> preferences);

  /// Get saved adaptation preferences
  Future<Map<String, dynamic>> getAdaptationPreferences(String userId);

  /// Stream UI density recommendations in real-time
  Stream<UiDensityEntity> streamUiDensityRecommendations();

  /// Stream tone preference updates
  Stream<TonePreferenceEntity> streamTonePreferences();
}
