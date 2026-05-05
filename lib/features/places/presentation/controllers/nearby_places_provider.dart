import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:get_it/get_it.dart';

import 'package:active/core/config/app_env.dart';
import 'package:active/features/ar_experience/data/services/nearby_poi_service.dart';
import 'package:active/features/places/data/models/place_model.dart';
import 'package:active/features/places/data/services/places_service.dart';

final nearbyPlacesProvider = StateNotifierProvider<NearbyPlacesNotifier,
    AsyncValue<List<PlaceModel>>>(
  (ref) => NearbyPlacesNotifier(),
);

class NearbyPlacesNotifier
    extends StateNotifier<AsyncValue<List<PlaceModel>>> {
  NearbyPlacesNotifier() : super(const AsyncValue.data([]));

  Future<void> fetchNearby({int radiusMeters = 1000, bool force = false}) async {
    // Avoid redundant calls within the same Riverpod lifetime unless forced.
    if (!force &&
        state is AsyncData &&
        (state as AsyncData<List<PlaceModel>>).value.isNotEmpty) {
      return;
    }

    state = const AsyncValue.loading();
    try {
      final position = await _currentPosition();

      // Prefer the DI-registered NearbyPoiService which is backed by a 24 h
      // Hive cache.  Falls back to a direct PlacesService call only when the
      // service isn't registered (e.g. standalone widget tests).
      final getIt = GetIt.instance;
      if (getIt.isRegistered<NearbyPoiService>()) {
        final pois = await getIt<NearbyPoiService>().fetchAround(
          lat: position.latitude,
          lng: position.longitude,
        );
        final places = pois
            .map(
              (p) => PlaceModel(
                placeId: p.placeId,
                name: p.name,
                lat: p.lat,
                lng: p.lng,
                rating: p.rating,
                userRatingsTotal: p.userRatingsTotal,
                openNow: p.openNow,
                types: p.types,
                priceLevel: p.priceLevel,
                distanceKm: p.distanceKm,
              ),
            )
            .toList();
        debugPrint('[Places] ${places.length} nearby places (via cache)');
        state = AsyncValue.data(places);
        return;
      }

      // Fallback: direct API call (development / isolated test environments).
      final service = PlacesService(apiKey: resolvePlacesApiKey());
      final places = await service.fetchNearby(
        lat: position.latitude,
        lng: position.longitude,
        radiusMeters: radiusMeters,
      );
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
