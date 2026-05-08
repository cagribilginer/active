import 'package:flutter/foundation.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';

class LocationService {
  /// Requests permission if needed, then returns the country name at the
  /// device's current position.  Returns null if permission is denied or the
  /// placemark lookup fails.
  Future<String?> detectCurrentCountry() async {
    try {
      final permission = await _ensurePermission();
      if (!permission) return null;

      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.low,
      );

      final placemarks = await placemarkFromCoordinates(
        position.latitude,
        position.longitude,
      );

      if (placemarks.isEmpty) return null;

      final country = placemarks.first.country;
      return (country != null && country.isNotEmpty) ? country : null;
    } catch (e) {
      debugPrint('LocationService.detectCurrentCountry error: $e');
      return null;
    }
  }

  Future<bool> _ensurePermission() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return false;

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    return permission == LocationPermission.whileInUse ||
        permission == LocationPermission.always;
  }
}
