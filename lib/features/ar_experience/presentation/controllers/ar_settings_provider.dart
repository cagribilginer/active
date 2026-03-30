import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:active/features/ar_experience/domain/entities/ar_settings_entity.dart';

class ArSettingsNotifier extends StateNotifier<ArSettingsEntity> {
  ArSettingsNotifier() : super(const ArSettingsEntity());

  void setSearchRadius(double meters) {
    state = state.copyWith(searchRadiusMeters: meters);
  }

  void toggleLandmarks(bool value) {
    state = state.copyWith(showLandmarks: value);
  }

  void toggleRestaurants(bool value) {
    state = state.copyWith(showRestaurants: value);
  }

  void toggleShopping(bool value) {
    state = state.copyWith(showShopping: value);
  }

  void toggleServices(bool value) {
    state = state.copyWith(showServices: value);
  }

  void toggleStatus(bool value) {
    state = state.copyWith(showStatus: value);
  }

  void toggleRatings(bool value) {
    state = state.copyWith(showRatings: value);
  }

  void toggleCrowdData(bool value) {
    state = state.copyWith(showCrowdData: value);
  }

  void toggleRecommendedPath(bool value) {
    state = state.copyWith(showRecommendedPath: value);
  }

  void reset() {
    state = const ArSettingsEntity();
  }
}

final arSettingsProvider =
    StateNotifierProvider<ArSettingsNotifier, ArSettingsEntity>(
  (ref) => ArSettingsNotifier(),
);
