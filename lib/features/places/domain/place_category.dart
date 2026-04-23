import 'package:flutter/material.dart';

/// Category-Driven Discovery taxonomy.
///
/// Each pillar has a locked hex color and a Material Icon chosen so the four
/// palettes are instantly distinguishable at AR distance and all read cleanly
/// on dark overlays.
///
///   Cultural Landmarks    — Royal Gold       #F5B301   account_balance
///   Dining & Cafes        — Warm Terracotta  #E85D3B   restaurant
///   Social & Nightlife    — Electric Magenta #D81B60   nightlife
///   Retail & Convenience  — Bright Teal      #00BFA5   shopping_bag
///   Other (fallback)      — Neutral Grey     #9E9E9E   place
enum PlaceCategory {
  culturalLandmark,
  diningCafe,
  socialNightlife,
  retailConvenience,
  other;

  Color get color {
    switch (this) {
      case PlaceCategory.culturalLandmark:
        return const Color(0xFFF5B301);
      case PlaceCategory.diningCafe:
        return const Color(0xFFE85D3B);
      case PlaceCategory.socialNightlife:
        return const Color(0xFFD81B60);
      case PlaceCategory.retailConvenience:
        return const Color(0xFF00BFA5);
      case PlaceCategory.other:
        return const Color(0xFF9E9E9E);
    }
  }

  /// RGB hex string (`#RRGGBB`) matching [color]. Sent across the
  /// `placeTerrainAnchor` MethodChannel so native AR renderers can tint
  /// spheres per category without duplicating the palette.
  String get colorHex {
    switch (this) {
      case PlaceCategory.culturalLandmark:
        return '#F5B301';
      case PlaceCategory.diningCafe:
        return '#E85D3B';
      case PlaceCategory.socialNightlife:
        return '#D81B60';
      case PlaceCategory.retailConvenience:
        return '#00BFA5';
      case PlaceCategory.other:
        return '#9E9E9E';
    }
  }

  IconData get icon {
    switch (this) {
      case PlaceCategory.culturalLandmark:
        return Icons.account_balance;
      case PlaceCategory.diningCafe:
        return Icons.restaurant;
      case PlaceCategory.socialNightlife:
        return Icons.nightlife;
      case PlaceCategory.retailConvenience:
        return Icons.shopping_bag;
      case PlaceCategory.other:
        return Icons.place;
    }
  }

  /// Human-readable English label (used in filter pills and detail sheets).
  String get label {
    switch (this) {
      case PlaceCategory.culturalLandmark:
        return 'Cultural Landmarks';
      case PlaceCategory.diningCafe:
        return 'Dining & Cafes';
      case PlaceCategory.socialNightlife:
        return 'Social & Nightlife';
      case PlaceCategory.retailConvenience:
        return 'Retail & Convenience';
      case PlaceCategory.other:
        return 'Other';
    }
  }

  /// Compact label (single word-ish) for tight UI like filter chips.
  String get shortLabel {
    switch (this) {
      case PlaceCategory.culturalLandmark:
        return 'Culture';
      case PlaceCategory.diningCafe:
        return 'Dining';
      case PlaceCategory.socialNightlife:
        return 'Nightlife';
      case PlaceCategory.retailConvenience:
        return 'Retail';
      case PlaceCategory.other:
        return 'Other';
    }
  }

  /// Classifies a Google Places `types` array into a single pillar.
  /// First-match wins, in pillar priority order. Returns [other] if no
  /// meaningful type is recognised.
  static PlaceCategory fromTypes(List<String> types) {
    for (final t in types) {
      final match = _typeToCategory[t];
      if (match != null) return match;
    }
    return PlaceCategory.other;
  }

  /// The user-facing pillars, in display order.
  ///
  /// Intentionally excludes [PlaceCategory.retailConvenience] and
  /// [PlaceCategory.other]: retail adds a lot of low-signal noise
  /// (every shop, bank, ATM), and `other` is a catch-all fallback with no
  /// meaningful semantic. Both stay in the enum for classification purposes
  /// but are hidden from the filter chips and from both the AR scene and
  /// the Nearby Places list.
  static const List<PlaceCategory> pillars = [
    PlaceCategory.culturalLandmark,
    PlaceCategory.diningCafe,
    PlaceCategory.socialNightlife,
  ];
}

// Google Places `type` → pillar. Order of insertion matters only within a
// pillar; the `fromTypes` iterator walks the caller's types in order and
// takes the first recognised match.
const Map<String, PlaceCategory> _typeToCategory = {
  // ── Cultural Landmarks ──────────────────────────────────────────────────
  'museum': PlaceCategory.culturalLandmark,
  'art_gallery': PlaceCategory.culturalLandmark,
  'tourist_attraction': PlaceCategory.culturalLandmark,
  'church': PlaceCategory.culturalLandmark,
  'mosque': PlaceCategory.culturalLandmark,
  'hindu_temple': PlaceCategory.culturalLandmark,
  'synagogue': PlaceCategory.culturalLandmark,
  'place_of_worship': PlaceCategory.culturalLandmark,
  'library': PlaceCategory.culturalLandmark,
  'zoo': PlaceCategory.culturalLandmark,
  'aquarium': PlaceCategory.culturalLandmark,
  'park': PlaceCategory.culturalLandmark,
  'amusement_park': PlaceCategory.culturalLandmark,
  'city_hall': PlaceCategory.culturalLandmark,
  'courthouse': PlaceCategory.culturalLandmark,
  'embassy': PlaceCategory.culturalLandmark,
  'monument': PlaceCategory.culturalLandmark,
  'landmark': PlaceCategory.culturalLandmark,

  // ── Dining & Cafes ──────────────────────────────────────────────────────
  'restaurant': PlaceCategory.diningCafe,
  'cafe': PlaceCategory.diningCafe,
  'bakery': PlaceCategory.diningCafe,
  'meal_takeaway': PlaceCategory.diningCafe,
  'meal_delivery': PlaceCategory.diningCafe,
  'food': PlaceCategory.diningCafe,

  // ── Social & Nightlife ──────────────────────────────────────────────────
  'bar': PlaceCategory.socialNightlife,
  'night_club': PlaceCategory.socialNightlife,
  'casino': PlaceCategory.socialNightlife,
  'movie_theater': PlaceCategory.socialNightlife,
  'bowling_alley': PlaceCategory.socialNightlife,

  // ── Retail & Convenience ────────────────────────────────────────────────
  'shopping_mall': PlaceCategory.retailConvenience,
  'store': PlaceCategory.retailConvenience,
  'supermarket': PlaceCategory.retailConvenience,
  'convenience_store': PlaceCategory.retailConvenience,
  'grocery_or_supermarket': PlaceCategory.retailConvenience,
  'clothing_store': PlaceCategory.retailConvenience,
  'shoe_store': PlaceCategory.retailConvenience,
  'jewelry_store': PlaceCategory.retailConvenience,
  'department_store': PlaceCategory.retailConvenience,
  'pharmacy': PlaceCategory.retailConvenience,
  'bank': PlaceCategory.retailConvenience,
  'atm': PlaceCategory.retailConvenience,
  'electronics_store': PlaceCategory.retailConvenience,
  'book_store': PlaceCategory.retailConvenience,
  'florist': PlaceCategory.retailConvenience,
  'furniture_store': PlaceCategory.retailConvenience,
  'hardware_store': PlaceCategory.retailConvenience,
  'home_goods_store': PlaceCategory.retailConvenience,
};
