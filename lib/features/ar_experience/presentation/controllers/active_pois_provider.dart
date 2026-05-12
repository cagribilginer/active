import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:active/core/di/service_locator.dart';
import 'package:active/features/ar_experience/data/services/ar_session_service.dart';
import 'package:active/features/ar_experience/data/services/nearby_poi_service.dart';
import 'package:active/features/ar_experience/data/services/place_details_service.dart';
import 'package:active/features/ar_experience/presentation/controllers/poi_category_filter_provider.dart';

/// Reactive mirror of [ArSessionService.activePoisStream].
///
/// Single source of truth for every UI surface that wants to reflect what is
/// currently rendered as a 3D AR anchor (compass overlay, Nearby Places
/// sheet, etc.). Seeded with the service's current snapshot so consumers
/// don't flash empty while the first event is in flight.
final activePoisProvider = StreamProvider.autoDispose<List<ArPoi>>((ref) async* {
  final service = getIt<ArSessionService>();

  // Seed with whatever the service already has placed so the UI never has to
  // render an empty state while the first stream event is in flight.
  yield List<ArPoi>.unmodifiable(service.activePois.values);

  await for (final list in service.activePoisStream) {
    yield List<ArPoi>.unmodifiable(list);
  }
});

/// Filtered view of [activePoisProvider] — applies the current
/// [poiCategoryFilterProvider] set.
///
/// Callers that need the already-filtered list (Nearby Places sheet, compass
/// overlay, etc.) can watch a single provider instead of re-implementing the
/// filter on every surface.
final filteredActivePoisProvider = Provider.autoDispose<List<ArPoi>>((ref) {
  final asyncPois = ref.watch(activePoisProvider);
  final enabled = ref.watch(poiCategoryFilterProvider);
  final pois = asyncPois.asData?.value ?? const <ArPoi>[];
  return List<ArPoi>.unmodifiable(
    pois.where((p) => enabled.contains(p.category)),
  );
});

/// Reactive mirror of [ArSessionService.discoveredPoisStream].
///
/// Surfaces every POI discovered within the Places fetch radius (see
/// [NearbyPoiService.defaultRadiusMeters]) — regardless of whether it is
/// currently rendered as an AR anchor. Feeds the Nearby Places sheet so the
/// list can show the full walkable set while the AR camera view stays
/// capped to the closest anchors.
final discoveredPoisProvider =
    StreamProvider.autoDispose<List<ArPoi>>((ref) async* {
  final service = getIt<ArSessionService>();
  yield List<ArPoi>.unmodifiable(service.discoveredPois.values);
  await for (final list in service.discoveredPoisStream) {
    yield List<ArPoi>.unmodifiable(list);
  }
});

/// Filtered + distance-sorted view of [discoveredPoisProvider].
///
/// Applies [poiCategoryFilterProvider] so the Nearby Places sheet respects
/// the same global category filter that drives AR anchor placement. Only
/// entries whose category is one of [PlaceCategory.pillars] are surfaced;
/// retail and `other` are intentionally hidden to keep the list focused on
/// the three experiential pillars (culture / dining / nightlife).
final filteredDiscoveredPoisProvider =
    Provider.autoDispose<List<ArPoi>>((ref) {
  final asyncPois = ref.watch(discoveredPoisProvider);
  final enabled = ref.watch(poiCategoryFilterProvider);
  final pois = asyncPois.asData?.value ?? const <ArPoi>[];
  final filtered = pois.where((p) => enabled.contains(p.category)).toList()
    ..sort((a, b) {
      // Primary key: opening-status sort weight (Open → ClosingSoon → OpeningSoon
      // → Closed-soon → Closed-long / unknown).
      final wA = a.openingEval.sortWeight;
      final wB = b.openingEval.sortWeight;
      if (wA != wB) return wA.compareTo(wB);
      // Secondary key: distance ascending.
      return (a.distanceKm ?? double.infinity)
          .compareTo(b.distanceKm ?? double.infinity);
    });
  return List<ArPoi>.unmodifiable(filtered);
});

/// The [PlaceDetails] of the POI card currently open on screen, or null when
/// no card is showing. Written by [MainCompanionScreen] whenever the card
/// appears or is dismissed, so any widget (notably the mic button flow) can
/// read the focused place without prop-drilling.
final activePOICardProvider = StateProvider<PlaceDetails?>((ref) => null);
