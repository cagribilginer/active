import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:active/features/adaptive_ui/domain/repositories/adaptive_ui_repository.dart';
import 'package:active/features/adaptive_ui/domain/entities/ui_density_entity.dart';
import 'package:active/features/adaptive_ui/domain/entities/tone_preference_entity.dart';
import 'package:active/core/di/service_locator.dart';

/// Provider for AdaptiveUiRepository
final adaptiveUiRepositoryProvider = Provider<AdaptiveUiRepository>((ref) {
  return getIt<AdaptiveUiRepository>();
});

/// StateNotifier for managing adaptive UI state
class AdaptiveUiStateNotifier extends StateNotifier<AdaptiveUiState> {
  final AdaptiveUiRepository _repository;

  AdaptiveUiStateNotifier(this._repository)
      : super(const AdaptiveUiState.initial());

  /// Calculate optimal UI density based on fatigue and cognitive load
  Future<void> calculateOptimalDensity({
    required double fatigueLevel,
    required double cognitiveLoadIndex,
    required int interactionFrequency,
  }) async {
    state = const AdaptiveUiState.calculating();
    try {
      final density = await _repository.calculateOptimalUiDensity(
        fatigueLevel: fatigueLevel,
        cognitiveLoadIndex: cognitiveLoadIndex,
        interactionFrequency: interactionFrequency,
      );
      state = AdaptiveUiState.densityCalculated(density: density);
    } catch (e) {
      state = AdaptiveUiState.error(message: e.toString());
    }
  }

  /// Get modulated tone for responses
  Future<void> getModulatedTone({
    required double fatigueLevel,
    required String userPreference,
  }) async {
    try {
      final tone = await _repository.getModulatedTone(
        fatigueLevel: fatigueLevel,
        userPreference: userPreference,
      );
      state = AdaptiveUiState.toneCalculated(tone: tone);
    } catch (e) {
      state = AdaptiveUiState.error(message: e.toString());
    }
  }

  /// Save adaptation preferences
  Future<void> savePreferences(
    String userId,
    Map<String, dynamic> preferences,
  ) async {
    await _repository.saveAdaptationPreferences(userId, preferences);
  }
}

/// Adaptive UI State
sealed class AdaptiveUiState {
  const AdaptiveUiState();

  const factory AdaptiveUiState.initial() = _Initial;
  const factory AdaptiveUiState.calculating() = _Calculating;
  const factory AdaptiveUiState.densityCalculated({
    required UiDensityEntity density,
  }) = _DensityCalculated;
  const factory AdaptiveUiState.toneCalculated({
    required TonePreferenceEntity tone,
  }) = _ToneCalculated;
  const factory AdaptiveUiState.error({required String message}) = _Error;
}

class _Initial extends AdaptiveUiState {
  const _Initial();
}

class _Calculating extends AdaptiveUiState {
  const _Calculating();
}

class _DensityCalculated extends AdaptiveUiState {
  final UiDensityEntity density;
  const _DensityCalculated({required this.density});
}

class _ToneCalculated extends AdaptiveUiState {
  final TonePreferenceEntity tone;
  const _ToneCalculated({required this.tone});
}

class _Error extends AdaptiveUiState {
  final String message;
  const _Error({required this.message});
}

/// Provider for AdaptiveUiStateNotifier
final adaptiveUiNotifierProvider =
    StateNotifierProvider<AdaptiveUiStateNotifier, AdaptiveUiState>(
  (ref) => AdaptiveUiStateNotifier(ref.watch(adaptiveUiRepositoryProvider)),
);

/// Stream provider for UI density recommendations
final uiDensityStreamProvider = StreamProvider<UiDensityEntity>((ref) {
  final repo = ref.watch(adaptiveUiRepositoryProvider);
  return repo.streamUiDensityRecommendations();
});

/// Stream provider for tone preferences
final tonePreferenceStreamProvider = StreamProvider<TonePreferenceEntity>((ref) {
  final repo = ref.watch(adaptiveUiRepositoryProvider);
  return repo.streamTonePreferences();
});
