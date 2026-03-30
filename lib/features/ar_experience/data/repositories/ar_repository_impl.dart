import 'package:flutter/foundation.dart';
import 'package:active/core/errors/exceptions.dart';
import 'package:active/core/errors/failure.dart';
import 'package:active/features/ar_experience/data/datasources/ar_datasource.dart';
import 'package:active/features/ar_experience/data/datasources/ar_native_datasource.dart';
import 'package:active/features/ar_experience/data/models/ar_anchor_model.dart';
import 'package:active/features/ar_experience/domain/entities/ar_anchor_entity.dart';
import 'package:active/features/ar_experience/domain/entities/geospatial_location_entity.dart';
import 'package:active/features/ar_experience/domain/entities/vps_availability_result.dart';
import 'package:active/features/ar_experience/domain/repositories/ar_repository.dart';

/// Concrete implementation of ArRepository
/// 
/// Handles AR operations by delegating to datasources and translating
/// between data models and domain entities.
class ArRepositoryImpl implements ArRepository {
  final ArDatasource arDatasource;
  final IArNativeDatasource? nativeDatasource;

  ArRepositoryImpl({
    required this.arDatasource,
    this.nativeDatasource,
  });

  @override
  Future<void> initializeArSession() async {
    try {
      // Placeholder for ARCore initialization logic
      // In a real implementation, this would initialize native AR capabilities
      await Future.delayed(const Duration(milliseconds: 500));
    } on AppException catch (e) {
      throw ServerFailure(message: e.message);
    } catch (e) {
      throw ServerFailure(message: 'Failed to initialize AR session: ${e.toString()}');
    }
  }

  @override
  Future<ArAnchorEntity> placeArAnchor({
    required GeospatialLocationEntity location,
    required String poiId,
    required String poiName,
    String? description,
    double altitudeAboveTerrain = 0.0,
  }) async {
    try {
      // ── 1. Create a true world-locked Geospatial anchor via the native plugin.
      //       This anchor pins the POI to real-world GPS coordinates so that if
      //       the user moves and returns, the sphere stays in place.
      String? nativeAnchorId;
      if (nativeDatasource != null) {
        try {
          final nativeResult = await nativeDatasource!.placeGeospatialAnchor(
            latitude:             location.latitude,
            longitude:            location.longitude,
            altitude:             location.altitude,
            heading:              location.heading ?? 0.0,
            label:                poiName,
            altitudeAboveTerrain: altitudeAboveTerrain,
          );
          nativeAnchorId = nativeResult['anchorId'] as String?;
        } catch (e) {
          final message = e.toString();
          if (message.contains('NO_SESSION')) {
            debugPrint('[AR] native placeGeospatialAnchor failed with NO_SESSION. Using immediate local fallback.');
          } else {
            // Earth may not be tracking yet; fall back to a local UUID.
            debugPrint('[AR] native placeGeospatialAnchor failed, using local id: $e');
          }
        }
      }

      // ── 2. Fall back to the local datasource for the anchor ID when native
      //       placement fails or is unavailable (simulator, non-AR device).
      final anchorId = nativeAnchorId ?? await arDatasource.placeArAnchor(
        latitude:   location.latitude,
        longitude:  location.longitude,
        altitude:   location.altitude,
        anchorData: {
          'poiId':   poiId,
          'poiName': poiName,
          'metadata': {
            'type':      'poi',
            'timestamp': DateTime.now().toIso8601String(),
          },
        },
      );

      return ArAnchorEntity(
        id:          anchorId,
        poiId:       poiId,
        poiName:     poiName,
        latitude:    location.latitude,
        longitude:   location.longitude,
        altitude:    location.altitude,
        description: description ?? 'POI at ${location.latitude.toStringAsFixed(5)}, ${location.longitude.toStringAsFixed(5)}',
        metadata: {
          'altitudeAboveTerrain': altitudeAboveTerrain,
          'nativeAnchorId':      nativeAnchorId,
        },
        createdAt: DateTime.now(),
      );
    } on AppException catch (e) {
      throw ServerFailure(message: e.message);
    } catch (e) {
      throw ServerFailure(message: 'Failed to place AR anchor: ${e.toString()}');
    }
  }

  @override
  Future<void> updateUserLocation(GeospatialLocationEntity location) async {
    try {
      await arDatasource.updateUserLocation(
        latitude: location.latitude,
        longitude: location.longitude,
        heading: location.heading ?? 0.0,
        accuracy: location.accuracy,
      );
    } on AppException catch (e) {
      throw ServerFailure(message: e.message);
    } catch (e) {
      throw ServerFailure(message: 'Failed to update user location: ${e.toString()}');
    }
  }

  @override
  Stream<List<ArAnchorEntity>> getNearbyArAnchors(double radiusMeters) async* {
    try {
      // This would typically stream from device location service
      // For now, returning empty stream as placeholder
      yield [];
    } catch (e) {
      throw ServerFailure(message: 'Failed to get nearby AR anchors: ${e.toString()}');
    }
  }

  @override
  Future<void> removeArAnchor(String anchorId) async {
    try {
      await arDatasource.deleteArAnchor(anchorId);
    } on AppException catch (e) {
      throw ServerFailure(message: e.message);
    } catch (e) {
      throw ServerFailure(message: 'Failed to remove AR anchor: ${e.toString()}');
    }
  }

  @override
  Future<bool> isArCoreAvailable() async {
    try {
      // Placeholder for ARCore availability check
      // In a real implementation, this would check native AR capabilities
      return true;
    } on AppException catch (e) {
      throw ServerFailure(message: e.message);
    } catch (e) {
      throw ServerFailure(message: 'Failed to check ARCore availability: ${e.toString()}');
    }
  }

  @override
  Future<Map<String, double>> getCameraPose() async {
    try {
      // Placeholder for camera pose retrieval
      // Returns default pose (identity transformation)
      return {
        'x': 0.0,
        'y': 0.0,
        'z': 0.0,
        'qx': 0.0,
        'qy': 0.0,
        'qz': 0.0,
        'qw': 1.0,
      };
    } on AppException catch (e) {
      throw ServerFailure(message: e.message);
    } catch (e) {
      throw ServerFailure(message: 'Failed to get camera pose: ${e.toString()}');
    }
  }

  @override
  Future<bool> isGeospatialSupported() async {
    try {
      return await nativeDatasource?.checkGeospatialSupport() ?? false;
    } catch (e) {
      throw HardwareFailure(
          message: 'Geospatial support check failed: ${e.toString()}');
    }
  }

  @override
  Future<VpsAvailabilityResult> checkVpsAvailability({
    required double latitude,
    required double longitude,
  }) async {
    try {
      return await nativeDatasource?.checkVpsAvailability(
              latitude, longitude) ??
          VpsAvailabilityResult(
            status:    VpsAvailabilityStatus.unknown,
            latitude:  latitude,
            longitude: longitude,
          );
    } catch (e) {
      throw ServerFailure(
          message: 'VPS availability check failed: ${e.toString()}');
    }
  }
}
