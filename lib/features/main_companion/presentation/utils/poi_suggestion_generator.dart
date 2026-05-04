import 'package:active/features/ar_experience/data/services/place_details_service.dart';
import 'package:active/features/places/domain/place_category.dart';

/// Generates contextual AI question suggestions for a tapped Point-of-Interest.
///
/// Suggestions are picked from the place's [PlaceCategory] (derived from its
/// Google Places `types` array). When [details] is null, or the category does
/// not match one of the three pillars the backend specialises in, a generic
/// fallback set is returned.
///
/// The generator deliberately surfaces the [PlaceDetails.placeId] via
/// [placeIdFor] so callers can attach it to outbound chat messages — this lets
/// the backend companion call `get_place_details(placeId)` directly without a
/// preliminary `search_nearby_places` round-trip.
class PoiSuggestionGenerator {
  const PoiSuggestionGenerator._();

  static const List<String> _culturalLandmark = [
    "What's the history?",
    'Why is this famous?',
    'What are the highlights?',
  ];

  static const List<String> _diningCafe = [
    "What's the specialty?",
    'Is it good for groups?',
    "What's the vibe?",
  ];

  static const List<String> _socialNightlife = [
    "What's the atmosphere?",
    'Best time to visit?',
    "What's the dress code?",
  ];

  static const List<String> _other = [
    'Tell me about this',
    'What should I know?',
    'Any recommendations?',
  ];

  /// Returns 3 question pills tailored to the category of [details].
  ///
  /// Falls back to the generic [_other] set when [details] is null or its
  /// category is not one of the three first-class pillars.
  static List<String> generateSuggestions(PlaceDetails? details) {
    if (details == null) return _other;

    switch (details.category) {
      case PlaceCategory.culturalLandmark:
        return _culturalLandmark;
      case PlaceCategory.diningCafe:
        return _diningCafe;
      case PlaceCategory.socialNightlife:
        return _socialNightlife;
      case PlaceCategory.retailConvenience:
      case PlaceCategory.other:
        return _other;
    }
  }

  /// Convenience accessor — returns the Google `place_id` if known. Callers
  /// can forward this to the message controller so the backend skips its
  /// nearby-search step.
  static String? placeIdFor(PlaceDetails? details) => details?.placeId;
}
