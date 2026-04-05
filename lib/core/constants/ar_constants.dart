// lib/core/constants/ar_constants.dart

/// Platform-channel name shared across Flutter ↔ Android/iOS native code.
const String kArGeospatialChannel = 'com.ku.activeapp/ar_geospatial';

// ── Method names ─────────────────────────────────────────────────────────────
const String kMethodInitSession            = 'initArSession';
const String kMethodCheckGeospatialSupport = 'checkGeospatialSupport';
const String kMethodCheckVpsAvailability   = 'checkVpsAvailability';
const String kMethodPlaceGeospatialAnchor  = 'placeGeospatialAnchor';
const String kMethodRemoveAnchor           = 'removeAnchor';
const String kMethodGetGeospatialAccuracy  = 'getGeospatialAccuracy';

// ── Placement gate ────────────────────────────────────────────────────────────
/// Horizontal accuracy threshold (metres).
///
/// The Neon Beacon is placed exactly once per session when
/// [horizontalAccuracy] drops below this value.
const double kPlacementHAccThreshold = 10.0;

/// How often to poll the native layer for geospatial accuracy data.
const Duration kAccuracyPollInterval = Duration(seconds: 2);
