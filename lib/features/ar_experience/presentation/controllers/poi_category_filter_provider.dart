import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:active/core/di/service_locator.dart';
import 'package:active/features/ar_experience/data/services/ar_session_service.dart';
import 'package:active/features/places/domain/place_category.dart';

/// Holds the set of [PlaceCategory] pillars currently visible in the AR
/// Discovery view. A POI is shown iff its [PlaceCategory] is in this set.
///
/// Default: all four user-facing pillars enabled, [PlaceCategory.other] off —
/// so unclassified noise stays out of the scene until the user opts in.
///
/// Every state change is forwarded to [ArSessionService.applyCategoryFilter]
/// so the native AR layer adds / removes real terrain anchors in lockstep
/// with the filter bar — no more UI-only toggles.
class PoiCategoryFilterNotifier extends StateNotifier<Set<PlaceCategory>> {
  PoiCategoryFilterNotifier(this._arSessionService)
      : super({...PlaceCategory.pillars});

  final ArSessionService _arSessionService;

  /// Toggle a category on/off.
  void toggle(PlaceCategory category) {
    final next = {...state};
    if (!next.remove(category)) next.add(category);
    _commit(next);
  }

  /// Replace the entire active set.
  void setAll(Set<PlaceCategory> categories) {
    _commit({...categories});
  }

  /// Enable every pillar (reset to default).
  void enableAll() {
    _commit({...PlaceCategory.pillars});
  }

  bool isEnabled(PlaceCategory category) => state.contains(category);

  void _commit(Set<PlaceCategory> next) {
    state = next;
    // Fire-and-forget: the native add/remove pipeline is async, but the UI
    // has already reacted via the new [state]. Errors are logged inside the
    // service and must never crash the filter.
    unawaited(_arSessionService.applyCategoryFilter(next).catchError(
      (Object e, StackTrace st) {
        debugPrint('[poiCategoryFilterProvider] applyCategoryFilter failed: $e');
      },
    ));
  }
}

final poiCategoryFilterProvider =
    StateNotifierProvider<PoiCategoryFilterNotifier, Set<PlaceCategory>>((ref) {
  return PoiCategoryFilterNotifier(getIt<ArSessionService>());
});
