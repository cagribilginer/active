import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:active/features/ar_experience/domain/repositories/ar_repository.dart';
import 'package:active/features/ar_experience/domain/entities/ar_anchor_entity.dart';
import 'package:active/features/ar_experience/domain/entities/geospatial_location_entity.dart';
import 'package:active/core/di/service_locator.dart';

/// Provider for ArRepository
final arRepositoryProvider = Provider<ArRepository>((ref) {
  return getIt<ArRepository>();
});

/// Provider for checking ARCore availability
final arCoreAvailableProvider = FutureProvider<bool>((ref) async {
  final repo = ref.watch(arRepositoryProvider);
  return repo.isArCoreAvailable();
});

/// Provider for streaming nearby AR anchors
final nearbyArAnchorsProvider = StreamProvider.family<List<ArAnchorEntity>, double>(
  (ref, radiusMeters) {
    final repo = ref.watch(arRepositoryProvider);
    return repo.getNearbyArAnchors(radiusMeters);
  },
);

/// StateNotifier for managing AR experience state
class ArExperienceStateNotifier extends StateNotifier<ArExperienceState> {
  final ArRepository _repository;

  ArExperienceStateNotifier(this._repository)
      : super(const ArExperienceState.initial());

  /// Initialize AR session
  Future<void> initializeArSession() async {
    state = const ArExperienceState.loading();
    try {
      await _repository.initializeArSession();
      state = const ArExperienceState.ready();
    } catch (e) {
      state = ArExperienceState.error(message: e.toString());
    }
  }

  /// Place AR anchor at location
  Future<void> placeArAnchor({
    required GeospatialLocationEntity location,
    required String poiId,
    required String poiName,
  }) async {
    try {
      await _repository.placeArAnchor(
        location: location,
        poiId: poiId,
        poiName: poiName,
      );
      state = const ArExperienceState.anchorPlaced();
    } catch (e) {
      state = ArExperienceState.error(message: e.toString());
    }
  }

  /// Update user location
  Future<void> updateUserLocation(GeospatialLocationEntity location) async {
    await _repository.updateUserLocation(location);
  }

  /// Remove AR anchor
  Future<void> removeArAnchor(String anchorId) async {
    await _repository.removeArAnchor(anchorId);
  }
}

/// AR Experience State
sealed class ArExperienceState {
  const ArExperienceState();

  const factory ArExperienceState.initial() = _Initial;
  const factory ArExperienceState.loading() = _Loading;
  const factory ArExperienceState.ready() = _Ready;
  const factory ArExperienceState.anchorPlaced() = _AnchorPlaced;
  const factory ArExperienceState.error({required String message}) = _Error;
}

class _Initial extends ArExperienceState {
  const _Initial();
}

class _Loading extends ArExperienceState {
  const _Loading();
}

class _Ready extends ArExperienceState {
  const _Ready();
}

class _AnchorPlaced extends ArExperienceState {
  const _AnchorPlaced();
}

class _Error extends ArExperienceState {
  final String message;
  const _Error({required this.message});
}

/// Provider for ArExperienceStateNotifier
final arExperienceNotifierProvider =
    StateNotifierProvider<ArExperienceStateNotifier, ArExperienceState>(
  (ref) => ArExperienceStateNotifier(ref.watch(arRepositoryProvider)),
);
