// lib/features/ar_experience/data/services/poi_service.dart
import 'dart:math' as math;

import 'package:active/features/places/domain/place_category.dart';

/// A single Point of Interest with full geospatial data for AR anchoring.
///
/// [altitude] is the WGS84 ellipsoidal height used by the native ARCore/ARKit
/// `createAnchor` call.
///
/// [altitudeAboveTerrain] is used when the native plugin supports terrain-
/// relative anchoring. The visual sphere is offset by this value on the Y axis
/// so the sphere appears at eye-level regardless of the absolute altitude.
class PoiData {
  final String id;
  final String name;
  final double latitude;
  final double longitude;

  /// WGS84 ellipsoidal altitude (absolute).
  final double altitude;

  /// Height above terrain for terrain-relative anchoring (meters, default 1.5 m).
  final double altitudeAboveTerrain;

  final String description;

  final PlaceCategory category;

  const PoiData({
    required this.id,
    required this.name,
    required this.latitude,
    required this.longitude,
    required this.altitude,
    this.altitudeAboveTerrain = 1.5,
    required this.description,
    this.category = PlaceCategory.other,
  });
}

/// Converts a GPS delta (device → POI) into a 3D offset in AR world-space.
///
/// ARKit / ARCore world-space convention:
///   +X = east   |   +Y = up   |   −Z = north (right-hand, Y-up)
///
/// Uses an equirectangular approximation valid for distances < 10 km.
///
/// Returns `{'x': eastMeters, 'y': heightMeters, 'z': -northMeters}`.
Map<String, double> gpsOffsetToArPosition({
  required double deviceLat,
  required double deviceLng,
  required double poiLat,
  required double poiLng,
  double heightMeters = 1.5,
}) {
  const metersPerDegLat = 111000.0;
  final metersPerDegLng =
      metersPerDegLat * math.cos(deviceLat * math.pi / 180.0);

  final northMeters = (poiLat - deviceLat) * metersPerDegLat;
  final eastMeters  = (poiLng - deviceLng) * metersPerDegLng;

  return {
    'x': eastMeters,    // +east
    'y': heightMeters,  // +up (eye-level)
    'z': -northMeters,  // −north (AR convention)
  };
}

// ── Haversine distance ────────────────────────────────────────────────────────

/// Great-circle distance in metres between two GPS coordinates.
double haversineDistance(double lat1, double lng1, double lat2, double lng2) {
  const r = 6371000.0; // Earth radius in metres
  final phi1 = lat1 * math.pi / 180.0;
  final phi2 = lat2 * math.pi / 180.0;
  final deltaPhi = (lat2 - lat1) * math.pi / 180.0;
  final deltaLambda = (lng2 - lng1) * math.pi / 180.0;

  final a = math.sin(deltaPhi / 2) * math.sin(deltaPhi / 2) +
      math.cos(phi1) * math.cos(phi2) *
          math.sin(deltaLambda / 2) * math.sin(deltaLambda / 2);
  return r * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
}

// ── Compass bearing ───────────────────────────────────────────────────────────

/// Forward azimuth (degrees, 0–360 clockwise from True North) from
/// [fromLat]/[fromLng] to [toLat]/[toLng].
double compassBearing(
    double fromLat, double fromLng, double toLat, double toLng) {
  final phi1 = fromLat * math.pi / 180.0;
  final phi2 = toLat * math.pi / 180.0;
  final deltaLambda = (toLng - fromLng) * math.pi / 180.0;

  final y = math.sin(deltaLambda) * math.cos(phi2);
  final x = math.cos(phi1) * math.sin(phi2) -
      math.sin(phi1) * math.cos(phi2) * math.cos(deltaLambda);

  return (math.atan2(y, x) * 180.0 / math.pi + 360.0) % 360.0;
}

/// Relative bearing from the device's current [heading] to a POI.
///
/// Returns degrees in [−180, +180]:
///   positive → POI is to the RIGHT
///   negative → POI is to the LEFT
///   ~0       → POI is AHEAD
///   ±180     → POI is BEHIND
double relativeBearing(double headingDeg, double bearingToPoi) {
  var rel = (bearingToPoi - headingDeg + 360.0) % 360.0;
  if (rel > 180.0) rel -= 360.0;
  return rel;
}
