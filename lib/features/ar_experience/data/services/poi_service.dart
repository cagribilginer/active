// lib/features/ar_experience/data/services/poi_service.dart
import 'dart:math' as math;

import 'package:active/features/places/domain/place_category.dart';

/// A single Point of Interest with full geospatial data for AR anchoring.
///
/// [altitude] is the WGS84 ellipsoidal height used by the native ARCore/ARKit
/// `createAnchor` call.  In downtown San Francisco the geoid undulation is
/// approximately −28 m, so a ground-floor entrance at ≈5 m MSL corresponds
/// to a WGS84 altitude of roughly −23 m.
///
/// [altitudeAboveTerrain] is used when the native plugin supports terrain-
/// relative anchoring (ARCore `resolveAnchorOnTerrainAsync`, ARKit auto-
/// altitude). The visual sphere is also offset by this value on the Y axis
/// so the sphere appears at eye-level regardless of the absolute altitude.
class PoiData {
  final String id;
  final String name;
  final double latitude;
  final double longitude;

  /// WGS84 ellipsoidal altitude (absolute), approx −23 m for SF ground-floor.
  final double altitude;

  /// Height above terrain for terrain-relative anchoring (meters, default 1.5 m).
  final double altitudeAboveTerrain;

  final String description;

  /// Category-Driven Discovery pillar. Defaults to [PlaceCategory.other] for
  /// mock POIs that carry no Google Places types.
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

/// Returns real-world POIs including Mutlu Mini Market (Istanbul) and two
/// San Francisco storefronts used for development/testing.
///
/// When the device is in Istanbul, the San Francisco POIs are automatically
/// skipped by the 500 m distance guard in [ArSessionService.placeGeospatialNode].
/// When the device is in San Francisco the Istanbul POI is skipped the same way.
///
/// WGS84 altitudes: Istanbul ground ≈ 38–40 m MSL, EGM2008 geoid ≈ +35 m
/// → WGS84 ellipsoidal ≈ 3–5 m.  SF ground ≈ 5–10 m MSL, geoid ≈ −28 m
/// → WGS84 ≈ −20 m baseline.
List<PoiData> fetchMockPOIs() => const [
      // ── Istanbul ──────────────────────────────────────────────────────────
      PoiData(
        id:   'poi_mutlu_mini_market',
        name: 'Mutlu Mini Market',
        latitude:  41.08467562554491,
        longitude: 29.00239606279868,
        altitude:  3.5,
        altitudeAboveTerrain: 1.5,
        description:
            'Mutlu Mini Market — neighbourhood grocery and convenience store '
            'in the Beykoz district of Istanbul.',
      ),
      // ── San Francisco (dev / testing) ─────────────────────────────────────
      PoiData(
        id: 'poi_nintendo_sf',
        name: 'Nintendo San Francisco',
        latitude: 37.7873589,
        longitude: -122.408227,
        altitude: -25.0,
        altitudeAboveTerrain: 3.5,
        description:
            'Nintendo San Francisco flagship store on Market Street. '
            'Interactive gaming displays and Switch merchandise showcase.',
      ),
      PoiData(
        id: 'poi_shoe_palace',
        name: 'Shoe Palace',
        latitude: 37.78724953008481,
        longitude: -122.40836036770453,
        altitude: -20.0,
        altitudeAboveTerrain: 3.5,
        description:
            'Shoe Palace retail storefront on Market Street. '
            'Premium footwear and streetwear collection.',
      ),
    ];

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

// ── Dynamic POI generation ────────────────────────────────────────────────────

/// Generates test POIs at fixed offsets from [centerLat]/[centerLng].
///
/// Called automatically when all static POIs in [fetchMockPOIs] are more than
/// [kDynamicPoisFallbackThresholdMeters] away from the device — which happens
/// when the app is tested in a different city (e.g. Istanbul vs. San Francisco).
///
/// POIs are placed at 15 m NE and 28 m NW so both are visible within a single
/// camera sweep and at comfortable AR distances.
List<PoiData> generateDynamicPois({
  required double centerLat,
  required double centerLng,
  double centerAltitude = 0.0,
}) {
  const metersPerDegLat = 111000.0;
  final metersPerDegLng =
      metersPerDegLat * math.cos(centerLat * math.pi / 180.0);

  return [
    PoiData(
      id:          'poi_dynamic_a',
      name:        'Test Anchor A',
      latitude:    centerLat  + 11.0 / metersPerDegLat, // ~14 m north
      longitude:   centerLng  + 10.0 / metersPerDegLng, // ~10 m east → 15 m NE
      altitude:    centerAltitude,
      altitudeAboveTerrain: 0.0,
      description: 'Auto-generated test anchor 15 m NE of your position.',
    ),
    PoiData(
      id:          'poi_dynamic_b',
      name:        'Test Anchor B',
      latitude:    centerLat  + 18.0 / metersPerDegLat, // ~22 m north
      longitude:   centerLng  - 18.0 / metersPerDegLng, // ~18 m west → 28 m NW
      altitude:    centerAltitude,
      altitudeAboveTerrain: 0.0,
      description: 'Auto-generated test anchor 28 m NW of your position.',
    ),
  ];
}

/// Distance (metres) beyond which static POIs are considered "wrong city" and
/// [generateDynamicPois] is used instead.
const double kDynamicPoisFallbackThresholdMeters = 300.0;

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
