import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:active/features/places/domain/place_category.dart';

/// Holds the set of [PlaceCategory] pillars currently visible in the AR
/// Discovery view. A POI is shown iff its [PlaceCategory] is in this set.
///
/// Default: all four user-facing pillars enabled, [PlaceCategory.other] off —
/// so unclassified noise stays out of the scene until the user opts in.
class PoiCategoryFilterNotifier extends StateNotifier<Set<PlaceCategory>> {
  PoiCategoryFilterNotifier()
      : super({...PlaceCategory.pillars});

  /// Toggle a category on/off.
  void toggle(PlaceCategory category) {
    final next = {...state};
    if (!next.remove(category)) next.add(category);
    state = next;
  }

  /// Replace the entire active set.
  void setAll(Set<PlaceCategory> categories) {
    state = {...categories};
  }

  /// Enable every pillar (reset to default).
  void enableAll() {
    state = {...PlaceCategory.pillars};
  }

  bool isEnabled(PlaceCategory category) => state.contains(category);
}

final poiCategoryFilterProvider =
    StateNotifierProvider<PoiCategoryFilterNotifier, Set<PlaceCategory>>((ref) {
  return PoiCategoryFilterNotifier();
});
