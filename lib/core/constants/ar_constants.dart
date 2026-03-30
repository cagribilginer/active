// lib/core/constants/ar_constants.dart

/// Platform-channel name shared across Flutter ↔ Android/iOS native code.
const String kArGeospatialChannel = 'com.example.active/ar_geospatial';

// ── Method names ─────────────────────────────────────────────────────────────
const String kMethodInitSession            = 'initArSession';
const String kMethodCheckGeospatialSupport = 'checkGeospatialSupport';
const String kMethodCheckVpsAvailability   = 'checkVpsAvailability';
const String kMethodPlaceGeospatialAnchor  = 'placeGeospatialAnchor';
const String kMethodRemoveAnchor           = 'removeAnchor';
const String kMethodGetGeospatialAccuracy  = 'getGeospatialAccuracy';

// ── Sphere generator ──────────────────────────────────────────────────────────
/// Radius of the procedural blue POI sphere in metres.
const double kPoiSphereRadius = 0.10;

/// Uniform scale applied to the AR node for outdoor distance visibility.
/// 2.0 ensures the sphere is visible at typical POI distances (5-50 m).
const double kPoiSphereNodeScale = 2.0;

// ── Geospatial confidence gate ────────────────────────────────────────────────
/// Maximum horizontal accuracy (metres) before nodes are allowed to render.
///
/// If horizontalAccuracy > this value the session has poor GPS lock and
/// rendered nodes would 'teleport' as positioning converges.  Hold back
/// all nodes until we reach this threshold.
const double kConfidenceGateMaxHorizontalAccuracyMeters = 15.0;

/// Height above terrain for terrain-relative anchor placement (metres).
///
/// Adds +3.5 m to the geospatial anchor so the sphere sits on a building
/// facade or at eye-level rather than on the sidewalk surface.
const double kPoiTerrainVerticalOffsetMeters = 3.5;

/// How often to poll the native layer for geospatial accuracy data.
const Duration kAccuracyPollInterval = Duration(seconds: 2);
