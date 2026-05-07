import 'package:hive/hive.dart';

import 'package:active/features/places/domain/place_category.dart';

/// Persisted POI record keyed by Google [placeId].
///
/// A single Hive row holds both Nearby-Search fields (name, lat/lng, rating,
/// userRatingsTotal, openNow) and Details-augmented fields (types, priceLevel,
/// openingWeekdayText) so the detail sheet can render the card without a second
/// network hop when the record is still fresh (<24 h old).
class CachedPoi {
  final String placeId;
  final String name;
  final double lat;
  final double lng;
  final double? rating;
  final int? userRatingsTotal;
  final bool? openNow;
  final List<String> types;
  final int? priceLevel;
  final List<String> openingWeekdayText;
  final DateTime cachedAt;

  const CachedPoi({
    required this.placeId,
    required this.name,
    required this.lat,
    required this.lng,
    required this.cachedAt,
    this.rating,
    this.userRatingsTotal,
    this.openNow,
    this.types = const [],
    this.priceLevel,
    this.openingWeekdayText = const [],
  });

  CachedPoi copyWith({
    double? rating,
    int? userRatingsTotal,
    bool? openNow,
    List<String>? types,
    int? priceLevel,
    List<String>? openingWeekdayText,
    DateTime? cachedAt,
  }) {
    return CachedPoi(
      placeId: placeId,
      name: name,
      lat: lat,
      lng: lng,
      rating: rating ?? this.rating,
      userRatingsTotal: userRatingsTotal ?? this.userRatingsTotal,
      openNow: openNow ?? this.openNow,
      types: types ?? this.types,
      priceLevel: priceLevel ?? this.priceLevel,
      openingWeekdayText: openingWeekdayText ?? this.openingWeekdayText,
      cachedAt: cachedAt ?? this.cachedAt,
    );
  }

  bool isFresh({Duration ttl = const Duration(hours: 24)}) =>
      DateTime.now().difference(cachedAt) < ttl;

  PlaceCategory get category => PlaceCategory.fromTypes(types);
}

/// Origin of the last Nearby-Search sweep — used to detect when the user has
/// drifted far enough that the cache should be invalidated.
class PoiCacheMeta {
  final double originLat;
  final double originLng;
  final DateTime recordedAt;

  /// `true` once a full-pagination run (maxPages=3) has been completed for
  /// this origin.  Used by [NearbyPoiService] to avoid redundant pagination
  /// fetches on every AR session start — previously gated by `bypassCache:
  /// true` which fired 33 API calls unconditionally.
  final bool isFullyPaginated;

  const PoiCacheMeta({
    required this.originLat,
    required this.originLng,
    required this.recordedAt,
    this.isFullyPaginated = false,
  });
}

// ── Hand-rolled Hive adapters (no build_runner dependency) ───────────────────

class CachedPoiAdapter extends TypeAdapter<CachedPoi> {
  @override
  final int typeId = 1;

  @override
  CachedPoi read(BinaryReader reader) {
    final fields = <int, dynamic>{
      for (var i = 0; i < reader.readByte(); i++)
        reader.readByte(): reader.read(),
    };
    return CachedPoi(
      placeId: fields[0] as String? ?? '',
      name: fields[1] as String? ?? '',
      lat: (fields[2] as num?)?.toDouble() ?? 0.0,
      lng: (fields[3] as num?)?.toDouble() ?? 0.0,
      rating: (fields[4] as num?)?.toDouble(),
      userRatingsTotal: (fields[5] as num?)?.toInt(),
      openNow: fields[6] as bool?,
      types: (fields[7] as List?)?.cast<String>() ?? const [],
      priceLevel: (fields[8] as num?)?.toInt(),
      openingWeekdayText: (fields[9] as List?)?.cast<String>() ?? const [],
      cachedAt:
          fields[10] as DateTime? ?? DateTime.fromMillisecondsSinceEpoch(0),
    );
  }

  @override
  void write(BinaryWriter writer, CachedPoi obj) {
    writer
      ..writeByte(11)
      ..writeByte(0)
      ..write(obj.placeId)
      ..writeByte(1)
      ..write(obj.name)
      ..writeByte(2)
      ..write(obj.lat)
      ..writeByte(3)
      ..write(obj.lng)
      ..writeByte(4)
      ..write(obj.rating)
      ..writeByte(5)
      ..write(obj.userRatingsTotal)
      ..writeByte(6)
      ..write(obj.openNow)
      ..writeByte(7)
      ..write(obj.types)
      ..writeByte(8)
      ..write(obj.priceLevel)
      ..writeByte(9)
      ..write(obj.openingWeekdayText)
      ..writeByte(10)
      ..write(obj.cachedAt);
  }
}

class PoiCacheMetaAdapter extends TypeAdapter<PoiCacheMeta> {
  @override
  final int typeId = 2;

  @override
  PoiCacheMeta read(BinaryReader reader) {
    final fields = <int, dynamic>{
      for (var i = 0; i < reader.readByte(); i++)
        reader.readByte(): reader.read(),
    };
    return PoiCacheMeta(
      // Be tolerant of schema drift / partial writes:
      // legacy meta rows have been observed with nulls here.
      originLat: (fields[0] as num?)?.toDouble() ?? 0.0,
      originLng: (fields[1] as num?)?.toDouble() ?? 0.0,
      recordedAt:
          fields[2] as DateTime? ?? DateTime.fromMillisecondsSinceEpoch(0),
      // Field 3 added in v3.1 — defaults to false so old records are treated
      // as not yet paginated and will perform one pagination run then persist
      // the flag.
      isFullyPaginated: fields[3] as bool? ?? false,
    );
  }

  @override
  void write(BinaryWriter writer, PoiCacheMeta obj) {
    writer
      ..writeByte(4)
      ..writeByte(0)
      ..write(obj.originLat)
      ..writeByte(1)
      ..write(obj.originLng)
      ..writeByte(2)
      ..write(obj.recordedAt)
      ..writeByte(3)
      ..write(obj.isFullyPaginated);
  }
}
