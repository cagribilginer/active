import 'package:active/features/companion/data/models/context_packet/location_model.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

// ---------------------------------------------------------------------------
// Public exception types
// ---------------------------------------------------------------------------

/// Thrown when the device's location services are turned off.
class LocationServicesDisabledException implements Exception {
  const LocationServicesDisabledException();

  @override
  String toString() =>
      'Location services are disabled. Please enable them in device Settings.';
}

/// Thrown when the app has been permanently denied location access.
class LocationPermissionPermanentlyDeniedException implements Exception {
  const LocationPermissionPermanentlyDeniedException();

  @override
  String toString() =>
      'Location permission permanently denied. '
      'Open app Settings to re-enable it.';
}

/// Thrown when the user rejects the permission prompt.
class LocationPermissionDeniedException implements Exception {
  const LocationPermissionDeniedException();

  @override
  String toString() => 'Location permission denied.';
}

// ---------------------------------------------------------------------------
// LocationNotifier
// ---------------------------------------------------------------------------

/// Async state holder for the device's current GPS context.
///
/// ## Usage
/// ```dart
/// // In a widget:
/// final locationState = ref.watch(locationNotifierProvider);
///
/// locationState.when(
///   loading: () => const CircularProgressIndicator(),
///   error:   (e, _) => Text('$e'),
///   data:    (loc)  => Text('${loc.latitude}, ${loc.longitude}'),
/// );
///
/// // Trigger a refresh:
/// ref.read(locationNotifierProvider.notifier).fetch();
/// ```
///
/// ## Mapping to [LocationModel]
/// The emitted [LocationModel] can be passed directly to [ContextPacketModel]:
/// ```dart
/// final loc = ref.read(locationNotifierProvider).valueOrNull;
/// if (loc != null) {
///   packet = ContextPacketModel(..., location: loc, ...);
/// }
/// ```
class LocationNotifier extends StateNotifier<AsyncValue<LocationModel>> {
  LocationNotifier() : super(const AsyncValue.loading()) {
    fetch();
  }

  // -------------------------------------------------------------------------
  // Public API
  // -------------------------------------------------------------------------

  /// Requests current GPS position and updates state.
  ///
  /// Handles the full iOS / Android permission flow before reading hardware.
  /// On failure the state becomes [AsyncValue.error] with one of the typed
  /// exceptions above, making it easy for the UI to show actionable messages.
  Future<void> fetch() async {
    state = const AsyncValue.loading();
    try {
      await _ensurePermission();
      final pos = await Geolocator.getCurrentPosition(
        // High accuracy gives the best balance of precision vs. battery on
        // physical devices.  Use bestForNavigation only when heading matters.
        desiredAccuracy: LocationAccuracy.high,
      );
      state = AsyncValue.data(_positionToModel(pos));
      debugPrint('[Location] fetched: ${pos.latitude}, ${pos.longitude}');
    } on LocationServicesDisabledException catch (e, st) {
      debugPrint('[Location] services disabled: $e');
      state = AsyncValue.error(e, st);
    } on LocationPermissionPermanentlyDeniedException catch (e, st) {
      debugPrint('[Location] permission permanently denied');
      state = AsyncValue.error(e, st);
    } on LocationPermissionDeniedException catch (e, st) {
      debugPrint('[Location] permission denied');
      state = AsyncValue.error(e, st);
    } catch (e, st) {
      debugPrint('[Location] unexpected error: $e');
      state = AsyncValue.error(e, st);
    }
  }

  // -------------------------------------------------------------------------
  // Private helpers
  // -------------------------------------------------------------------------

  /// Runs the full permission gate before any hardware access.
  ///
  /// Order of checks matches the Geolocator docs and avoids the common iOS
  /// crash that occurs when [Geolocator.getCurrentPosition] is called while
  /// [LocationServiceEnabled] is false.
  Future<void> _ensurePermission() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) throw const LocationServicesDisabledException();

    var permission = await Geolocator.checkPermission();

    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        throw const LocationPermissionDeniedException();
      }
    }

    if (permission == LocationPermission.deniedForever) {
      throw const LocationPermissionPermanentlyDeniedException();
    }
  }

  /// Converts a [Position] from geolocator into our [LocationModel].
  ///
  /// Geolocator returns -1 for [heading] and [speed] when the hardware cannot
  /// provide a value (common on simulators and some Android devices).  We
  /// clamp those to 0.0 so the backend always receives a valid number.
  LocationModel _positionToModel(Position pos) {
    return LocationModel(
      latitude: pos.latitude,
      longitude: pos.longitude,
      accuracyMeters: pos.accuracy,
      heading: pos.heading < 0 ? 0.0 : pos.heading,
      speedMps: pos.speed < 0 ? 0.0 : pos.speed,
    );
  }
}

// ---------------------------------------------------------------------------
// Provider
// ---------------------------------------------------------------------------

final locationNotifierProvider =
    StateNotifierProvider<LocationNotifier, AsyncValue<LocationModel>>(
  (ref) => LocationNotifier(),
);
