// lib/core/constants/ar_constants.dart

/// Platform-channel name shared across Flutter ↔ Android/iOS native code.
const String kArGeospatialChannel = 'com.ku.activeapp/ar_geospatial';

// ── Method names ─────────────────────────────────────────────────────────────
const String kMethodInitSession = 'initArSession';
const String kMethodCheckGeospatialSupport = 'checkGeospatialSupport';
const String kMethodCheckVpsAvailability = 'checkVpsAvailability';
const String kMethodPlaceGeospatialAnchor = 'placeGeospatialAnchor';
const String kMethodRemoveAnchor = 'removeAnchor';
const String kMethodGetGeospatialAccuracy = 'getGeospatialAccuracy';

// ── VPS thresholds ───────────────────────────────────────────────────────────

/// Horizontal accuracy below which the user is considered VPS-localized
/// (only when VPS is also geographically available).
const double kVpsLocalizedHAccThreshold = 10.0;

/// Horizontal accuracy above which the "please scan buildings" hint is shown
/// even when VPS is available in the area.
const double kVpsCalibratingHAccThreshold = 15.0;

// ── Placement gate ────────────────────────────────────────────────────────────
/// Horizontal accuracy threshold (metres).
///
/// The Neon Beacon is placed exactly once per session when
/// [horizontalAccuracy] drops below this value.
const double kPlacementHAccThreshold = 10.0;

/// How often to poll the native layer for geospatial accuracy data.
/// The tick drives pose/heading freshness for the AR mini-map, so it runs at
/// ~30 Hz. Confidence-transition logic (logs, VPS re-checks) is gated
/// internally by [kAccuracyTransitionInterval] to avoid spam.
const Duration kAccuracyPollInterval = Duration(milliseconds: 33);

/// Minimum gap between the heavier confidence/VPS bookkeeping passes inside
/// the accuracy poll loop — see [ArSessionService._pollGeospatialAccuracy].
const Duration kAccuracyTransitionInterval = Duration(seconds: 2);

/// Method name for querying an anchor's current AR world-space pose.
const String kMethodGetAnchorPose = 'getAnchorPose';

/// Toggles the LiDAR-based per-pixel occlusion shader on iPhone Pro / iPad Pro.
const String kMethodSetSceneDepthOcclusion = 'setSceneDepthOcclusion';

/// Re-resolve the terrain anchor when horizontal accuracy improves by at
/// least this many metres since the last placement.
const double kReanchorImprovementThreshold = 5.0;

/// Max distance (metres) from the device at which a real-world POI is
/// rendered as an AR sphere. POIs beyond this cutoff are skipped during
/// placement and removed during proximity refresh, so the scene only shows
/// beacons that feel connected to the user's immediate surroundings.
/// Nodes beyond this threshold are also evicted to free native scene memory.
const double kMaxBeaconRenderMeters = 50.0;

/// Upper bound on simultaneously live AR anchors.
///
/// The Nearby Places sheet surfaces the full 500 m POI set, but the AR
/// camera view stays limited to the closest N within [kMaxBeaconRenderMeters]
/// to prevent visual clutter and hit-testing overhead in dense urban areas.
const int kMaxActiveBeacons = 10;

/// Device drift (metres) from the last placement position that triggers a
/// proximity refresh — far beacons removed, newly-nearby POIs added.
const double kProximityRefreshMeters = 10.0;

/// Movement threshold (metres) for re-emitting the discovered-POIs stream
/// so UI surfaces (Nearby Places sheet, compass overlay) recompute their
/// "X m away" labels as the user walks. Cheaper than the full proximity
/// refresh — no Places fetch, no anchor mutation, just a fresh snapshot
/// with distances computed from the current GPS position.
const double kDiscoveredDistanceEmitMeters = 5.0;

/// Constant visual-size factor.
///
/// The beacon's scale is set to `distance × kConstantScaleFactor` every poll
/// cycle so that the pillar occupies roughly the same solid angle on screen
/// regardless of how far the user is from the POI.
///
/// At kConstantScaleFactor = 0.02:
///   10 m  → scale 0.20  (20 m visual height)
///   50 m  → scale 1.00  (100 m visual height)
///  500 m  → scale 10.0  (1 000 m visual height)
const double kConstantScaleFactor = 0.02;

/// Minimum beacon scale — prevents the pillar from becoming invisibly small
/// when the user is standing directly on top of the POI.
const double kMinBeaconScale = 0.1;
