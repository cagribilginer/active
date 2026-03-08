import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:active/features/user_profile/domain/repositories/user_profile_repository.dart';
import 'package:active/features/user_profile/domain/entities/health_metrics_entity.dart';
import 'package:active/core/di/service_locator.dart';

/// Provider for UserProfileRepository
final userProfileRepositoryProvider = Provider<UserProfileRepository>((ref) {
  return getIt<UserProfileRepository>();
});

/// Provider for streaming health metrics
final healthMetricsStreamProvider =
    StreamProvider<HealthMetricsEntity>((ref) {
  final repo = ref.watch(userProfileRepositoryProvider);
  return repo.streamHealthMetrics();
});

/// Provider for current health metrics (async)
final currentHealthMetricsProvider =
    FutureProvider<HealthMetricsEntity>((ref) async {
  final repo = ref.watch(userProfileRepositoryProvider);
  return repo.getCurrentHealthMetrics();
});

/// Provider for streaming fatigue level
final fatigeLevelStreamProvider =
    StreamProvider<FatigueLevel>((ref) {
  final repo = ref.watch(userProfileRepositoryProvider);
  return repo.streamFatigueLevel();
});

/// Provider for NASA-TLX cognitive load score
final nasaTlxScoreProvider = FutureProvider<double>((ref) async {
  final repo = ref.watch(userProfileRepositoryProvider);
  return repo.getNasaTlxScore();
});

/// StateNotifier for managing user profile state
class UserProfileStateNotifier extends StateNotifier<UserProfileState> {
  final UserProfileRepository _repository;

  UserProfileStateNotifier(this._repository)
      : super(const UserProfileState.initial());

  /// Load user profile
  Future<void> loadUserProfile() async {
    state = const UserProfileState.loading();
    try {
      final user = await _repository.getUserProfile();
      state = UserProfileState.success(user: user);
    } catch (e) {
      state = UserProfileState.error(message: e.toString());
    }
  }

  /// Update user profile
  Future<void> updateProfile({
    required String name,
    required String email,
  }) async {
    // Implementation
  }
}

/// User Profile State
sealed class UserProfileState {
  const UserProfileState();

  const factory UserProfileState.initial() = _Initial;
  const factory UserProfileState.loading() = _Loading;
  const factory UserProfileState.success({required user}) = _Success;
  const factory UserProfileState.error({required String message}) = _Error;
}

class _Initial extends UserProfileState {
  const _Initial();
}

class _Loading extends UserProfileState {
  const _Loading();
}

class _Success extends UserProfileState {
  final user;
  const _Success({required this.user});
}

class _Error extends UserProfileState {
  final String message;
  const _Error({required this.message});
}

/// Provider for UserProfileStateNotifier
final userProfileNotifierProvider =
    StateNotifierProvider<UserProfileStateNotifier, UserProfileState>(
  (ref) => UserProfileStateNotifier(ref.watch(userProfileRepositoryProvider)),
);
