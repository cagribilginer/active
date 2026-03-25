/// User preferences for the AR experience.
///
/// Controls what POI data is displayed, how far to search,
/// and which categories are visible.
class ArSettingsEntity {
  // --- Discovery ---

  /// Radius in meters to search for nearby POIs
  final double searchRadiusMeters;

  /// Which POI categories to show
  final bool showLandmarks;
  final bool showRestaurants;
  final bool showShopping;
  final bool showServices;

  // --- Display ---

  /// Show open/closed status on cards
  final bool showStatus;

  /// Show star ratings on cards
  final bool showRatings;

  /// Show crowd estimate on cards
  final bool showCrowdData;

  /// Show recommended entry path on cards
  final bool showRecommendedPath;

  const ArSettingsEntity({
    this.searchRadiusMeters = 500,
    this.showLandmarks = true,
    this.showRestaurants = true,
    this.showShopping = true,
    this.showServices = false,
    this.showStatus = true,
    this.showRatings = true,
    this.showCrowdData = true,
    this.showRecommendedPath = true,
  });

  ArSettingsEntity copyWith({
    double? searchRadiusMeters,
    bool? showLandmarks,
    bool? showRestaurants,
    bool? showShopping,
    bool? showServices,
    bool? showStatus,
    bool? showRatings,
    bool? showCrowdData,
    bool? showRecommendedPath,
  }) {
    return ArSettingsEntity(
      searchRadiusMeters: searchRadiusMeters ?? this.searchRadiusMeters,
      showLandmarks: showLandmarks ?? this.showLandmarks,
      showRestaurants: showRestaurants ?? this.showRestaurants,
      showShopping: showShopping ?? this.showShopping,
      showServices: showServices ?? this.showServices,
      showStatus: showStatus ?? this.showStatus,
      showRatings: showRatings ?? this.showRatings,
      showCrowdData: showCrowdData ?? this.showCrowdData,
      showRecommendedPath: showRecommendedPath ?? this.showRecommendedPath,
    );
  }

  String get searchRadiusLabel {
    if (searchRadiusMeters < 200) return '100 m';
    if (searchRadiusMeters < 750) return '500 m';
    if (searchRadiusMeters < 2500) return '1 km';
    return '5 km';
  }

  int get activeCategoryCount {
    int count = 0;
    if (showLandmarks) count++;
    if (showRestaurants) count++;
    if (showShopping) count++;
    if (showServices) count++;
    return count;
  }
}
