import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import 'package:active/core/config/app_env.dart';
import 'package:active/features/places/data/models/place_model.dart';
import 'package:active/features/places/data/services/places_service.dart';

final nearbyPlacesProvider = StateNotifierProvider<NearbyPlacesNotifier,
    AsyncValue<List<PlaceModel>>>(
  (ref) => NearbyPlacesNotifier(),
);

class NearbyPlacesNotifier
    extends StateNotifier<AsyncValue<List<PlaceModel>>> {
  NearbyPlacesNotifier() : super(const AsyncValue.data([]));

  Future<void> fetchNearby({int radiusMeters = 1000}) async {
    state = const AsyncValue.loading();
    try {
      final position = await _currentPosition();
      final service = PlacesService(apiKey: resolveRoutesApiKey());
      final places = await service.fetchNearby(
        lat: position.latitude,
        lng: position.longitude,
        radiusMeters: radiusMeters,
      );
      // Log to console for easy inspection during development.
      debugPrint('[Places] Found ${places.length} nearby places:');
      for (final p in places) {
        debugPrint('  $p');
      }
      state = AsyncValue.data(places);
    } catch (e, st) {
      debugPrint('[Places] Error: $e');
      state = AsyncValue.error(e, st);
    }
  }

  Future<Position> _currentPosition() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw Exception('Location services are disabled.');
    }

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        throw Exception('Location permission denied.');
      }
    }
    if (permission == LocationPermission.deniedForever) {
      throw Exception('Location permission permanently denied.');
    }

    return Geolocator.getCurrentPosition(
      desiredAccuracy: LocationAccuracy.high,
    );
  }
}
