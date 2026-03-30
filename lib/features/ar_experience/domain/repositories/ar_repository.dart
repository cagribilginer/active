import 'package:active/features/ar_experience/domain/entities/ar_anchor_entity.dart';
import 'package:active/features/ar_experience/domain/entities/geospatial_location_entity.dart';
import 'package:active/features/ar_experience/domain/entities/vps_availability_result.dart';

/// Abstract repository for AR experience operations following the Repository Pattern
abstract class ArRepository {
  /// Initialize ARCore session with geospatial capabilities
  Future<void> initializeArSession();

  /// Place an AR anchor at a specific geospatial location.
  ///
  /// [description] is stored in [ArAnchorEntity.description] for display.
  /// [altitudeAboveTerrain] enables terrain-relative anchoring when > 0.
  Future<ArAnchorEntity> placeArAnchor({
    required GeospatialLocationEntity location,
    required String poiId,
    required String poiName,
    String? description,
    double altitudeAboveTerrain = 0.0,
  });

  /// Update user's current geospatial location
  Future<void> updateUserLocation(GeospatialLocationEntity location);

  /// Stream of nearby POIs rendered in AR
  Stream<List<ArAnchorEntity>> getNearbyArAnchors(double radiusMeters);

  /// Remove AR anchor by ID
  Future<void> removeArAnchor(String anchorId);

  /// Check ARCore availability on device
  Future<bool> isArCoreAvailable();

  /// Get current camera pose
  Future<Map<String, double>> getCameraPose();

  /// Returns [true] if the device supports ARCore Geospatial API.
  Future<bool> isGeospatialSupported();

  /// Checks VPS availability at the given coordinates via the ARCore service.
  Future<VpsAvailabilityResult> checkVpsAvailability({
    required double latitude,
    required double longitude,
  });
}
