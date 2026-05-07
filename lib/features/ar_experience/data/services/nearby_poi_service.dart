import 'package:flutter/foundation.dart';

import 'package:active/features/ar_experience/data/models/cached_poi.dart';
import 'package:active/features/ar_experience/data/models/opening_status.dart';
import 'package:active/features/ar_experience/data/services/poi_cache.dart';
import 'package:active/features/ar_experience/data/services/poi_service.dart';
import 'package:active/features/places/data/models/place_model.dart';
import 'package:active/features/places/data/services/places_service.dart';
import 'package:active/features/places/domain/place_category.dart';

/// Light-weight AR-ready POI record.  Built from either a fresh Places result
/// or a cached [CachedPoi] record — the AR layer doesn't care which.
class ArPoi {
  final String placeId;
  final String name;
  final double lat;
  final double lng;
  final double? rating;
  final int? userRatingsTotal;
  final bool? openNow;
  final List<String> types;
  final int? priceLevel;
  final double? distanceKm;

  /// Weekly opening-hours strings returned by the Places Details endpoint,
  /// e.g. ["Monday: 9:00 AM – 10:00 PM", …].  Empty when the venue was
  /// sourced from a Nearby Search result (which does not return weekday_text).
  /// Populated when the record came from [CachedPoi] that was previously
  /// enriched with details.
  final List<String> openingWeekdayText;

  const ArPoi({
    required this.placeId,
    required this.name,
    required this.lat,
    required this.lng,
    this.rating,
    this.userRatingsTotal,
    this.openNow,
    this.types = const [],
    this.priceLevel,
    this.distanceKm,
    this.openingWeekdayText = const [],
  });

  factory ArPoi.fromPlaceModel(PlaceModel m) => ArPoi(
    placeId: m.placeId,
    name: m.name,
    lat: m.lat,
    lng: m.lng,
    rating: m.rating,
    userRatingsTotal: m.userRatingsTotal,
    openNow: m.openNow,
    types: m.types,
    priceLevel: m.priceLevel,
    distanceKm: m.distanceKm,
    // Opening hours now come from Nearby Search (regularOpeningHours.weekdayDescriptions)
    // instead of being populated later via Details enrichment.
    openingWeekdayText: m.openingWeekdayText,
  );

  factory ArPoi.fromCache(CachedPoi c, {double? distanceKm}) => ArPoi(
    placeId: c.placeId,
    name: c.name,
    lat: c.lat,
    lng: c.lng,
    rating: c.rating,
    userRatingsTotal: c.userRatingsTotal,
    openNow: c.openNow,
    types: c.types,
    priceLevel: c.priceLevel,
    distanceKm: distanceKm,
    openingWeekdayText: c.openingWeekdayText,
  );

  PlaceCategory get category => PlaceCategory.fromTypes(types);

  /// Derives the venue's current [OpeningEval] (status + today's hours).
  ///
  /// Uses [openingWeekdayText] for precise 30-minute thresholds when available;
  /// falls back to the [openNow] boolean otherwise.
  OpeningEval get openingEval => OpeningStatusHelper.evaluate(
    weekdayText: openingWeekdayText,
    openNow: openNow,
  );

  /// Very rough proxy — Places doesn't expose live crowd density, so we
  /// approximate from `userRatingsTotal` as a popularity signal.
  String get estimatedCrowdLevel {
    final n = userRatingsTotal ?? 0;
    if (n >= 1000) return 'High';
    if (n >= 200) return 'Moderate';
    return 'Low';
  }
}

/// Fetches real-world POIs around the user using Google Places Nearby Search,
/// transparently backed by [PoiCache] (24 h freshness, >1 km movement
/// invalidation).
class NearbyPoiService {
  final PlacesService _places;
  final PoiCache _cache;

  /// Discovery pillar type groups fanned out in parallel.
  ///
  /// The New Places API accepts multiple `includedTypes` per request (unlike
  /// the legacy API which accepted only one).  Grouping related types into a
  /// single call reduces the request count from 11 → 3 while still
  /// guaranteeing each pillar is represented in the results.
  ///
  /// Types within a group are OR-filtered: a venue matching any of them is
  /// included.  Results per group are still capped at 20 by the API, so three
  /// groups of broadly similar venues (dining, nightlife, culture) keep the
  /// top-20 rankings meaningful within each category.
  static const List<List<String>> pillarTypeGroups = [
    // Dining & Cafes — kept together; even at 20 results this covers the most
    // popular dining venues in walkable areas.
    ['restaurant', 'cafe', 'bakery', 'meal_takeaway'],
    // Social & Nightlife
    ['bar', 'night_club'],
    // Cultural Landmarks
    ['museum', 'tourist_attraction', 'art_gallery'],
  ];

  /// Search radius in metres — matches the "walkable neighbourhood" scope
  /// surfaced in the Nearby Places sheet. The AR layer downselects this set
  /// to the closest anchors within [kMaxBeaconRenderMeters] (see
  /// [ArSessionService]); the full set is what populates the list UI.
  static const int defaultRadiusMeters = 500;

  /// Upper bound on POIs returned per fetch. With 3 pillar groups × 20
  /// results each (= 60 max), we cap at 50 to show all requested places
  /// while staying well below the Nearby Search hard limit per group.
  /// The AR layer further reduces on-screen anchors via [kMaxActiveBeacons].
  static const int maxPois = 50;

  /// Movement threshold in km that triggers a full cache wipe.
  static const double invalidateAfterKm = 1.0;

  NearbyPoiService({required PlacesService places, required PoiCache cache})
    : _places = places,
      _cache = cache;

  /// Returns up to [maxPois] POIs around ([lat], [lng]).
  ///
  /// Flow:
  ///   1. Invalidate the cache if the device has moved >[invalidateAfterKm]
  ///      from the last recorded origin.
  ///   2. If a fresh set exists in Hive, serve it directly (cache hit).
  ///   3. Otherwise fan out one Places Nearby Search call per
  ///      [pillarTypeGroups] entry in parallel, merge by `placeId`, persist
  ///      to Hive, and return the top N by distance.
  Future<List<ArPoi>> fetchAround({
    required double lat,
    required double lng,
    bool bypassCache = false,
  }) async {
    await _cache.invalidateIfMovedMoreThan(
      km: invalidateAfterKm,
      fromLat: lat,
      fromLng: lng,
    );

    if (!bypassCache) {
      final cached = _cache.getAllFresh(
        nearLat: lat,
        nearLng: lng,
        radiusMeters: defaultRadiusMeters,
      );
      if (cached.isNotEmpty) {
        debugPrint('[NearbyPoiService] cache hit — ${cached.length} POIs');
        return cached.take(maxPois).map((c) {
          final km = haversineDistance(lat, lng, c.lat, c.lng) / 1000.0;
          return ArPoi.fromCache(c, distanceKm: km);
        }).toList();
      }
    }

    debugPrint(
      '[NearbyPoiService] cache miss — fanning out Places Nearby Search '
      '(${pillarTypeGroups.length} groups, radius=$defaultRadiusMeters m)',
    );

    // Fan out one Places Nearby call per pillar group in parallel.
    // Each group passes multiple `includedTypes` in a single request
    // (New Places API feature), reducing total calls from 11 → 3.
    // Individual failures are swallowed so one bad request (e.g. 429)
    // doesn't starve the whole batch.
    final batches = await Future.wait(
      pillarTypeGroups.map((group) async {
        try {
          return await _places.fetchNearby(
            lat: lat,
            lng: lng,
            radiusMeters: defaultRadiusMeters,
            types: group,
          );
        } catch (e) {
          debugPrint('[NearbyPoiService] Places(${group.join(',')}) failed: $e');
          return const <PlaceModel>[];
        }
      }),
      eagerError: false,
    );

    // Merge by placeId so a POI tagged with two pillar types isn't counted
    // twice.
    final merged = <String, PlaceModel>{};
    for (final batch in batches) {
      for (final p in batch) {
        if (p.placeId.isEmpty) continue;
        merged[p.placeId] = p;
      }
    }

    if (merged.isEmpty) {
      debugPrint('[NearbyPoiService] fan-out returned 0 POIs');
      return const [];
    }

    final sorted = merged.values.toList()
      ..sort((a, b) => (a.distanceKm ?? 0).compareTo(b.distanceKm ?? 0));
    final topN = sorted.take(maxPois).toList();

    // Pagination beyond page 1 is not used in this project. Mark the cache as
    // fully paginated after any successful fetch so subsequent sessions always
    // get a cache hit and never trigger an unnecessary network pass.
    await _cache.updateOrigin(lat, lng, isFullyPaginated: true);
    final now = DateTime.now();
    await _cache.putAll(
      topN.map(
        (p) => CachedPoi(
          placeId: p.placeId,
          name: p.name,
          lat: p.lat,
          lng: p.lng,
          rating: p.rating,
          userRatingsTotal: p.userRatingsTotal,
          openNow: p.openNow,
          types: p.types,
          priceLevel: p.priceLevel,
          openingWeekdayText: p.openingWeekdayText,
          cachedAt: now,
        ),
      ),
    );

    debugPrint('[NearbyPoiService] persisted ${topN.length} POIs to cache');
    return topN.map(ArPoi.fromPlaceModel).toList();
  }

  /// Patches the cached record for [placeId] with enriched opening-hours data.
  ///
  /// Called after [PlaceDetailsService] returns a response with `weekday_text`
  /// so the Nearby Places list can subsequently show precise status badges
  /// ("Closing Soon", "Opening Soon") without a second network hop.
  ///
  /// No-ops when the POI is not in the cache (e.g. the cache was cleared
  /// between the Nearby Search and the beacon tap).
  Future<void> enrichCacheWithHours({
    required String placeId,
    required List<String> weekdayText,
    bool? openNow,
  }) async {
    final existing = _cache.get(placeId);
    if (existing == null) return;
    await _cache.put(
      existing.copyWith(
        openingWeekdayText: weekdayText,
        openNow: openNow ?? existing.openNow,
      ),
    );
    debugPrint(
      '[NearbyPoiService] cache enriched: $placeId '
      '(${weekdayText.length} days)',
    );
  }
}
