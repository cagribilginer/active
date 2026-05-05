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
    // Nearby Search API does not return weekday_text — left empty here;
    // it is populated from CachedPoi when the record goes through the cache.
    openingWeekdayText: const [],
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

  /// Places types fanned out in parallel to guarantee each pillar is
  /// represented in the results.
  ///
  /// A single unscoped Places Nearby call ranks by prominence, which in
  /// many areas surfaces offices / hardware stores / logistics firms ahead
  /// of the cafés, restaurants, bars, and museums the Discovery pillars
  /// actually care about. Querying each pillar's anchor types directly
  /// and merging by `placeId` sidesteps that bias.
  ///
  /// Food sub-categories (`bakery`, `meal_takeaway`, `meal_delivery`, `food`)
  /// are queried explicitly so that dense dining areas (e.g. Taksim, Beyoğlu)
  /// surface the full set of establishments — not just the top-20 restaurants
  /// returned by the unscoped "restaurant" query.
  static const List<String> pillarTypes = [
    // Dining & Cafes
    'restaurant',
    'cafe',
    'bakery',
    'meal_takeaway',
    'meal_delivery',
    'food',
    // Social & Nightlife
    'bar',
    'night_club',
    // Cultural Landmarks
    'museum',
    'tourist_attraction',
    'art_gallery',
  ];

  /// Search radius in metres — matches the "walkable neighbourhood" scope
  /// surfaced in the Nearby Places sheet. The AR layer downselects this set
  /// to the closest anchors within [kMaxBeaconRenderMeters] (see
  /// [ArSessionService]); the full set is what populates the list UI.
  static const int defaultRadiusMeters = 500;

  /// Upper bound on POIs returned per fetch. With 11 queried types and full
  /// pagination (up to 60 results per type), the merged set can exceed 200
  /// unique places in a dense area. This cap keeps the list navigable while
  /// ensuring all nearby dining options are covered. The AR layer further
  /// reduces on-screen anchors via [kMaxActiveBeacons].
  static const int maxPois = 120;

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
  ///   2. If a fresh set exists within [defaultRadiusMeters]:
  ///      - For single-page requests ([maxPages] == 1): always serve from
  ///        cache — avoids unnecessary API calls on every AR session start.
  ///      - For multi-page requests ([maxPages] > 1): serve from cache only
  ///        when a full-pagination run already completed
  ///        ([PoiCache.isFullyPaginated] == true).  Otherwise fall through so
  ///        pages 2–3 are fetched and the flag is persisted for future calls.
  ///   3. Otherwise hit Places Nearby Search, persist each result, update the
  ///      origin (recording whether full pagination was done), and return the
  ///      top N by distance.
  Future<List<ArPoi>> fetchAround({
    required double lat,
    required double lng,
    int maxPages = 1,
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
        // Multi-page callers need the full paginated set.  Skip the cache hit
        // when pagination hasn't been run yet so pages 2–3 are fetched exactly
        // once and the isFullyPaginated flag is persisted.
        final needsPagination = maxPages > 1 && !_cache.isFullyPaginated;
        if (!needsPagination) {
          debugPrint('[NearbyPoiService] cache hit — ${cached.length} POIs');
          return cached.take(maxPois).map((c) {
            final km = haversineDistance(lat, lng, c.lat, c.lng) / 1000.0;
            return ArPoi.fromCache(c, distanceKm: km);
          }).toList();
        }
        debugPrint(
          '[NearbyPoiService] cache present but not fully paginated — '
          'fetching pages 2–3',
        );
      }
    }

    debugPrint(
      '[NearbyPoiService] cache miss — fanning out Places Nearby Search '
      '(${pillarTypes.length} types, radius=$defaultRadiusMeters m, '
      'maxPages=${maxPages.clamp(1, 3)})',
    );

    // Fan out one Places Nearby call per pillar type in parallel. We
    // swallow individual failures so a single bad request (e.g. 429) doesn't
    // starve the whole batch; the merged result is whatever succeeded.
    final batches = await Future.wait(
      pillarTypes.map((t) async {
        try {
          return await _places.fetchNearby(
            lat: lat,
            lng: lng,
            radiusMeters: defaultRadiusMeters,
            type: t,
            maxPages: maxPages,
          );
        } catch (e) {
          debugPrint('[NearbyPoiService] Places($t) failed: $e');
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
