import 'package:active/features/ar_experience/domain/entities/ar_anchor_entity.dart';
import 'package:active/features/ar_experience/domain/entities/geospatial_location_entity.dart';

/// Abstract repository for AR experience operations following the Repository Pattern
abstract class ArRepository {
  /// Initialize ARCore session with geospatial capabilities
  Future<void> initializeArSession();

  /// Place an AR anchor at a specific geospatial location
  Future<ArAnchorEntity> placeArAnchor({
    required GeospatialLocationEntity location,
    required String poiId,
    required String poiName,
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
}
