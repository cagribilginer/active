import 'package:flutter/foundation.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';

class LocationStats {
  const LocationStats({required this.country, required this.city});
  final String? country;
  final String? city;
}

class LocationService {
  Future<LocationStats?> detectCurrentLocationStats() async {
    try {
      debugPrint('📍 1. Starting location stats check...');

      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        debugPrint('📍 1a. Location services are DISABLED on device.');
        return null;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      debugPrint('📍 1b. Current permission status: $permission');

      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        debugPrint('📍 1c. Permission after request: $permission');
      }

      if (permission != LocationPermission.whileInUse &&
          permission != LocationPermission.always) {
        debugPrint('📍 1d. Permission NOT granted — aborting.');
        return null;
      }

      debugPrint('📍 2. Got location permissions — fetching position...');

      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.low,
      );

      debugPrint(
        '📍 2a. Position: lat=${position.latitude}, lng=${position.longitude}',
      );

      final placemarks = await placemarkFromCoordinates(
        position.latitude,
        position.longitude,
      );

      if (placemarks.isEmpty) {
        debugPrint('📍 2b. placemarkFromCoordinates returned empty list.');
        return null;
      }

      final placemark = placemarks.first;
      final country = placemark.country?.isNotEmpty == true
          ? placemark.country
          : null;

      // administrativeArea = province/state; fall back to locality (city/district)
      final city = (placemark.administrativeArea?.isNotEmpty == true
              ? placemark.administrativeArea
              : placemark.locality?.isNotEmpty == true
                  ? placemark.locality
                  : null);

      debugPrint('📍 3. Country detected: $country | Province/State detected: $city');

      return LocationStats(country: country, city: city);
    } catch (e) {
      debugPrint('📍 LocationService error: $e');
      return null;
    }
  }
}
