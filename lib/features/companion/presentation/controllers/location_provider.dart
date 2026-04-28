import 'dart:async';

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

  StreamSubscription<Position>? _streamSub;

  // -------------------------------------------------------------------------
  // Public API
  // -------------------------------------------------------------------------

  /// The most recently resolved location, or null if not yet available.
  LocationModel? get currentLocation => state.valueOrNull;

  /// Requests the current GPS position and starts a continuous position stream
  /// that keeps the state fresh while the app is in the foreground.
  ///
  /// Safe to call multiple times — cancels any existing stream subscription
  /// before starting a new one.
  Future<void> fetch() async {
    state = const AsyncValue.loading();
    try {
      await _ensurePermission();

      // Seed with a one-shot fix so state resolves immediately.
      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );
      if (mounted) state = AsyncValue.data(_positionToModel(pos));
      debugPrint('[Location] fetched: ${pos.latitude}, ${pos.longitude}');

      // Start passive stream — updates the state on every position event so
      // the mini-map and rerouting have a live position even when AR is off.
      await _streamSub?.cancel();
      _streamSub = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 3, // emit only when moved ≥3 m to save battery
        ),
      ).listen(
        (p) {
          if (mounted) state = AsyncValue.data(_positionToModel(p));
        },
        onError: (Object e, StackTrace st) {
          debugPrint('[Location] stream error (non-fatal): $e');
        },
        cancelOnError: false,
      );
    } on LocationServicesDisabledException catch (e, st) {
      debugPrint('[Location] services disabled: $e');
      if (mounted) state = AsyncValue.error(e, st);
    } on LocationPermissionPermanentlyDeniedException catch (e, st) {
      debugPrint('[Location] permission permanently denied');
      if (mounted) state = AsyncValue.error(e, st);
    } on LocationPermissionDeniedException catch (e, st) {
      debugPrint('[Location] permission denied');
      if (mounted) state = AsyncValue.error(e, st);
    } catch (e, st) {
      debugPrint('[Location] unexpected error: $e');
      if (mounted) state = AsyncValue.error(e, st);
    }
  }

  @override
  void dispose() {
    _streamSub?.cancel();
    super.dispose();
  }

  // -------------------------------------------------------------------------
  // Private helpers
  // -------------------------------------------------------------------------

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
