/// Abstract interface for AR data source operations.
/// 
/// This datasource defines the contract for all AR-related data operations,
/// including geospatial queries, ARCore integration, and POI management.
abstract class ArDatasource {
  /// Retrieves nearby AR anchors (Points of Interest) based on user's current location.
  ///
  /// Parameters:
  ///   - latitude: User's current latitude
  ///   - longitude: User's current longitude
  ///   - radiusMeters: Search radius in meters (default: 500m)
  ///
  /// Returns: List of nearby AR anchor data
  /// 
  /// Throws: Exception if geospatial API call fails or network error occurs
  Future<List<Map<String, dynamic>>> getNearbyArAnchors({
    required double latitude,
    required double longitude,
    required double radiusMeters,
  });

  /// Places an AR anchor at a specific geospatial location.
  ///
  /// Parameters:
  ///   - latitude: Target latitude for anchor placement
  ///   - longitude: Target longitude for anchor placement
  ///   - altitude: Optional altitude in meters (defaults to ground level)
  ///   - anchorData: Metadata associated with the anchor (name, description, etc.)
  ///
  /// Returns: ID of the newly created anchor
  /// 
  /// Throws: Exception if ARCore initialization fails or anchor creation fails
  Future<String> placeArAnchor({
    required double latitude,
    required double longitude,
    double? altitude,
    required Map<String, dynamic> anchorData,
  });

  /// Updates the user's current location for AR tracking.
  ///
  /// Parameters:
  ///   - latitude: Updated latitude
  ///   - longitude: Updated longitude
  ///   - heading: Compass heading in degrees (0-360)
  ///   - accuracy: Location accuracy estimate in meters
  ///
  /// Returns: true if location update was successful
  /// 
  /// Throws: Exception if location service fails
  Future<bool> updateUserLocation({
    required double latitude,
    required double longitude,
    required double heading,
    required double accuracy,
  });

  /// Retrieves detailed information about a specific AR anchor.
  ///
  /// Parameters:
  ///   - anchorId: Unique identifier of the anchor
  ///
  /// Returns: Detailed anchor data including metadata and 3D model info
  /// 
  /// Throws: Exception if anchor not found or API call fails
  Future<Map<String, dynamic>> getArAnchorDetails(String anchorId);

  /// Deletes an AR anchor from the system.
  ///
  /// Parameters:
  ///   - anchorId: Unique identifier of the anchor to delete
  ///
  /// Returns: true if deletion was successful
  /// 
  /// Throws: Exception if anchor not found or deletion fails
  Future<bool> deleteArAnchor(String anchorId);

  /// Streams real-time AR anchor updates as user navigates.
  ///
  /// Returns: Stream of updated anchor data
  /// 
  /// Throws: Exception if streaming connection fails
  Stream<List<Map<String, dynamic>>> streamArAnchors();
}
