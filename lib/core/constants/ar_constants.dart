// lib/core/constants/ar_constants.dart

/// Platform-channel name shared across Flutter ↔ Android/iOS native code.
const String kArGeospatialChannel =
    'com.example.active/ar_geospatial';

// ── Method names ────────────────────────────────────────────────────────────
const String kMethodInitSession            = 'initArSession';
const String kMethodCheckGeospatialSupport = 'checkGeospatialSupport';
const String kMethodCheckVpsAvailability   = 'checkVpsAvailability';
const String kMethodPlaceGeospatialAnchor  = 'placeGeospatialAnchor';
const String kMethodRemoveAnchor           = 'removeAnchor';

// ── Sphere generator ────────────────────────────────────────────────────────
// The POI marker is built at runtime by ArSphereGenerator — no GLB asset file
// needed.  The generated file is written to the platform app-folder so
// ar_flutter_plugin can load it via NodeType.fileSystemAppFolderGLTF2.

/// Radius of the procedural blue POI sphere in metres.
const double kPoiSphereRadius = 0.10;

/// Uniform scale multiplier applied on top of the radius when creating ARNode.
/// Keep at 1.0 unless you need a last-minute resize without regenerating.
const double kPoiSphereNodeScale = 1.0;
