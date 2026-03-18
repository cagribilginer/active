import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:active/core/di/service_locator.dart';
import 'package:active/features/ar_experience/domain/entities/ar_anchor_entity.dart';
import 'package:active/features/ar_experience/domain/entities/geospatial_location_entity.dart';
import 'package:active/features/ar_experience/domain/repositories/ar_repository.dart';

/// Provider for ArRepository dependency injection
/// 
/// This provider retrieves the ArRepository instance from the service locator.
/// It's used as a dependency for all AR-related providers.
final arRepositoryProvider = Provider<ArRepository>((ref) {
  return getIt<ArRepository>();
});

/// Provider for streaming nearby AR anchors
/// 
/// Watches streaming updates of AR anchors within a specified radius.
/// Parameters: radiusMeters - search radius in meters
final nearbyArAnchorsProvider = 
    StreamProvider.family<List<ArAnchorEntity>, double>((ref, radiusMeters) {
  final repo = ref.watch(arRepositoryProvider);
  return repo.getNearbyArAnchors(radiusMeters);
});

/// Provider for checking ARCore availability
/// 
/// Determines if the device supports ARCore functionality.
final arCoreAvailabilityProvider = FutureProvider<bool>((ref) async {
  final repo = ref.watch(arRepositoryProvider);
  return repo.isArCoreAvailable();
});

/// Provider for getting current camera pose
/// 
/// Retrieves the current camera transformation matrix (position + rotation).
final cameraPoseProvider = FutureProvider<Map<String, double>>((ref) async {
  final repo = ref.watch(arRepositoryProvider);
  return repo.getCameraPose();
});

/// StateNotifier for managing AR experience state
class ArExperienceStateNotifier extends StateNotifier<ArExperienceState> {
  final ArRepository _repository;

  ArExperienceStateNotifier(this._repository)
      : super(const ArExperienceState.initial());

  /// Initialize AR session
  Future<void> initializeArSession() async {
    state = const ArExperienceState.initializing();
    try {
      await _repository.initializeArSession();
      state = const ArExperienceState.ready();
    } catch (e) {
      state = ArExperienceState.error(message: e.toString());
    }
  }

  /// Place an AR anchor at a location
  Future<void> placeAnchor({
    required GeospatialLocationEntity location,
    required String poiId,
    required String poiName,
  }) async {
    state = const ArExperienceState.placingAnchor();
    try {
      final anchor = await _repository.placeArAnchor(
        location: location,
        poiId: poiId,
        poiName: poiName,
      );
      state = ArExperienceState.anchorPlaced(anchor: anchor);
    } catch (e) {
      state = ArExperienceState.error(message: e.toString());
    }
  }

  /// Update user's current location
  Future<void> updateLocation(GeospatialLocationEntity location) async {
    try {
      await _repository.updateUserLocation(location);
      state = const ArExperienceState.locationUpdated();
    } catch (e) {
      state = ArExperienceState.error(message: e.toString());
    }
  }

  /// Remove an AR anchor
  Future<void> removeAnchor(String anchorId) async {
    try {
      await _repository.removeArAnchor(anchorId);
      state = const ArExperienceState.anchorRemoved();
    } catch (e) {
      state = ArExperienceState.error(message: e.toString());
    }
  }

  /// Reset to initial state
  void reset() {
    state = const ArExperienceState.initial();
  }
}

/// AR Experience State (sealed class)
/// 
/// Represents all possible states for the AR experience feature
sealed class ArExperienceState {
  const ArExperienceState();

  const factory ArExperienceState.initial() = _Initial;
  const factory ArExperienceState.initializing() = _Initializing;
  const factory ArExperienceState.ready() = _Ready;
  const factory ArExperienceState.placingAnchor() = _PlacingAnchor;
  const factory ArExperienceState.anchorPlaced({required ArAnchorEntity anchor}) = _AnchorPlaced;
  const factory ArExperienceState.locationUpdated() = _LocationUpdated;
  const factory ArExperienceState.anchorRemoved() = _AnchorRemoved;
  const factory ArExperienceState.error({required String message}) = _Error;

  /// Check if AR is currently active
  bool get isActive {
    return this is _Ready ||
        this is _PlacingAnchor ||
        this is _AnchorPlaced ||
        this is _LocationUpdated;
  }

  /// Check if AR is in error state
  bool get isError => this is _Error;

  /// Check if AR is initializing
  bool get isInitializing => this is _Initializing;

  /// Get error message if in error state
  String? get errorMessage {
    if (this is _Error) {
      return (this as _Error).message;
    }
    return null;
  }

  /// Get anchor if in anchorPlaced state
  ArAnchorEntity? get placedAnchor {
    if (this is _AnchorPlaced) {
      return (this as _AnchorPlaced).anchor;
    }
    return null;
  }
}

// State implementations
class _Initial extends ArExperienceState {
  const _Initial();
}

class _Initializing extends ArExperienceState {
  const _Initializing();
}

class _Ready extends ArExperienceState {
  const _Ready();
}

class _PlacingAnchor extends ArExperienceState {
  const _PlacingAnchor();
}

class _AnchorPlaced extends ArExperienceState {
  final ArAnchorEntity anchor;
  const _AnchorPlaced({required this.anchor});
}

class _LocationUpdated extends ArExperienceState {
  const _LocationUpdated();
}

class _AnchorRemoved extends ArExperienceState {
  const _AnchorRemoved();
}

class _Error extends ArExperienceState {
  final String message;
  const _Error({required this.message});
}

/// Provider for ArExperienceStateNotifier
/// 
/// This is the main provider for AR experience state management.
/// Widgets watch this to react to AR state changes.
/// 
/// Usage:
/// ```dart
/// class MyArWidget extends ConsumerWidget {
///   @override
///   Widget build(BuildContext context, WidgetRef ref) {
///     final state = ref.watch(arExperienceNotifierProvider);
///     final notifier = ref.read(arExperienceNotifierProvider.notifier);
///     
///     return state.maybeMap(
///       ready: (_) => PlaceAnchorButton(onPress: () => 
///         notifier.placeAnchor(...)
///       ),
///       error: (error) => ErrorWidget(error: error.message),
///       orElse: () => LoadingWidget(),
///     );
///   }
/// }
/// ```
final arExperienceNotifierProvider =
    StateNotifierProvider<ArExperienceStateNotifier, ArExperienceState>(
  (ref) => ArExperienceStateNotifier(ref.watch(arRepositoryProvider)),
);
