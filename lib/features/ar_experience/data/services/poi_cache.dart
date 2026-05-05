import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';

import 'package:active/features/ar_experience/data/models/cached_poi.dart';

/// Thin wrapper around two Hive boxes implementing the POI-cache contract:
///   • **Key**: Google Place ID.
///   • **Freshness**: 24 h — older records are ignored and re-fetched.
///   • **Origin invalidation**: the last Nearby-Search origin is stored in a
///     separate meta box.  When the device drifts >1 km from that origin the
///     entire cache is wiped so the next fetch re-hydrates from scratch.
///
/// All Hive access is async-safe because [Hive.openBox] returns an already
/// opened box handle after the first call.
class PoiCache {
  // Version history
  //   v1: radius 100 m, single Places call, no type filter.
  //   v2: radius 500 m, single Places call, no type filter (retail-heavy).
  //   v3: radius 500 m, per-pillar type fan-out (dining/nightlife/culture).
  //
  // Each bump wipes the previous generation so the stale, differently-shaped
  // cache entries can't short-circuit the new fetch logic in
  // [NearbyPoiService.fetchAround].
  static const String _poiBoxName = 'poi_cache_v3';
  static const String _metaBoxName = 'poi_cache_meta_v3';
  static const String _metaKey = 'origin';

  // Previous box names — deleted on init so old generations don't linger on
  // disk forever.
  static const List<String> _legacyPoiBoxNames = [
    'poi_cache_v1',
    'poi_cache_v2',
  ];
  static const List<String> _legacyMetaBoxNames = [
    'poi_cache_meta_v1',
    'poi_cache_meta_v2',
  ];

  Box<CachedPoi>? _poiBox;
  Box<PoiCacheMeta>? _metaBox;

  /// Opens both boxes.  Safe to call multiple times.
  ///
  /// If either box fails to open (e.g. stale adapter schema from a previous
  /// install), the boxes are deleted from disk and recreated empty so the app
  /// can continue without the cache — data will be re-fetched on next use.
  Future<void> init() async {
    // One-shot cleanup of older cache generations. Safe to run every launch:
    // [deleteBoxFromDisk] is a no-op if the box doesn't exist.
    for (final name in _legacyPoiBoxNames) {
      try {
        await Hive.deleteBoxFromDisk(name);
      } catch (e) {
        debugPrint('[PoiCache] legacy delete $name non-fatal: $e');
      }
    }
    for (final name in _legacyMetaBoxNames) {
      try {
        await Hive.deleteBoxFromDisk(name);
      } catch (e) {
        debugPrint('[PoiCache] legacy delete $name non-fatal: $e');
      }
    }

    try {
      _poiBox ??= await Hive.openBox<CachedPoi>(_poiBoxName);
      _metaBox ??= await Hive.openBox<PoiCacheMeta>(_metaBoxName);
    } catch (e) {
      debugPrint(
        '[PoiCache] init failed ($e) — wiping stale boxes and rebuilding',
      );
      await Hive.deleteBoxFromDisk(_poiBoxName);
      await Hive.deleteBoxFromDisk(_metaBoxName);
      _poiBox = await Hive.openBox<CachedPoi>(_poiBoxName);
      _metaBox = await Hive.openBox<PoiCacheMeta>(_metaBoxName);
    }
    debugPrint(
      '[PoiCache] ready — ${_poiBox!.length} POIs, '
      'origin=${_metaBox!.get(_metaKey)?.originLat ?? '—'}',
    );
  }

  Box<CachedPoi> get _pois {
    final box = _poiBox;
    if (box == null) {
      throw StateError('PoiCache.init() must be called before use.');
    }
    return box;
  }

  Box<PoiCacheMeta> get _meta {
    final box = _metaBox;
    if (box == null) {
      throw StateError('PoiCache.init() must be called before use.');
    }
    return box;
  }

  // ── Reads ──────────────────────────────────────────────────────────────────

  /// Returns the cached record iff present and still fresh.
  CachedPoi? get(String placeId) {
    final rec = _pois.get(placeId);
    if (rec == null) return null;
    if (!rec.isFresh()) {
      debugPrint('[PoiCache] stale: $placeId (cachedAt=${rec.cachedAt})');
      return null;
    }
    return rec;
  }

  /// Returns every fresh record within [radiusMeters] of the given point.
  /// Sorted by ascending distance from ([nearLat], [nearLng]).
  List<CachedPoi> getAllFresh({
    required double nearLat,
    required double nearLng,
    required int radiusMeters,
  }) {
    final out = <_RankedPoi>[];
    for (final rec in _pois.values) {
      if (!rec.isFresh()) continue;
      final d = _haversineMeters(nearLat, nearLng, rec.lat, rec.lng);
      if (d <= radiusMeters) out.add(_RankedPoi(rec, d));
    }
    out.sort((a, b) => a.distance.compareTo(b.distance));
    return out.map((r) => r.poi).toList();
  }

  // ── Writes ─────────────────────────────────────────────────────────────────

  Future<void> put(CachedPoi poi) async {
    await _pois.put(poi.placeId, poi);
  }

  Future<void> putAll(Iterable<CachedPoi> pois) async {
    final map = {for (final p in pois) p.placeId: p};
    await _pois.putAll(map);
  }

  /// Returns `true` when the last fetch run was a full-pagination pass
  /// (maxPages=3), meaning the cache already contains the largest possible
  /// result set and additional pagination requests are unnecessary.
  bool get isFullyPaginated =>
      _meta.get(_metaKey)?.isFullyPaginated ?? false;

  Future<void> updateOrigin(
    double lat,
    double lng, {
    bool isFullyPaginated = false,
  }) async {
    await _meta.put(
      _metaKey,
      PoiCacheMeta(
        originLat: lat,
        originLng: lng,
        recordedAt: DateTime.now(),
        isFullyPaginated: isFullyPaginated,
      ),
    );
  }

  /// Clears both boxes.
  Future<void> clear() async {
    final poiCount = _pois.length;
    await _pois.clear();
    await _meta.clear();
    debugPrint('[PoiCache] cleared ($poiCount POIs)');
  }

  /// Wipes the cache if the device has moved more than [km] kilometres from
  /// the last recorded origin.  Returns `true` if an invalidation occurred.
  Future<bool> invalidateIfMovedMoreThan({
    required double km,
    required double fromLat,
    required double fromLng,
  }) async {
    final origin = _meta.get(_metaKey);
    if (origin == null) return false;
    final distKm =
        _haversineMeters(origin.originLat, origin.originLng, fromLat, fromLng) /
        1000.0;
    if (distKm > km) {
      debugPrint(
        '[PoiCache] movement invalidation — ${distKm.toStringAsFixed(2)} km '
        '(> ${km.toStringAsFixed(2)} km)',
      );
      await clear();
      return true;
    }
    return false;
  }
}

class _RankedPoi {
  final CachedPoi poi;
  final double distance;
  const _RankedPoi(this.poi, this.distance);
}

double _haversineMeters(double lat1, double lng1, double lat2, double lng2) {
  const r = 6371000.0;
  final phi1 = lat1 * math.pi / 180.0;
  final phi2 = lat2 * math.pi / 180.0;
  final dPhi = (lat2 - lat1) * math.pi / 180.0;
  final dLam = (lng2 - lng1) * math.pi / 180.0;
  final a =
      math.sin(dPhi / 2) * math.sin(dPhi / 2) +
      math.cos(phi1) * math.cos(phi2) * math.sin(dLam / 2) * math.sin(dLam / 2);
  return r * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
}
