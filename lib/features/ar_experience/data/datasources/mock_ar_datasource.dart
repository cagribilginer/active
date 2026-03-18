import 'package:active/features/ar_experience/data/datasources/ar_datasource.dart';

/// Mock implementation of ArDatasource for testing and development
/// 
/// This provides placeholder implementations for all AR data operations.
/// In production, this would be replaced with actual implementations
/// (e.g., Google ARCore, backend API calls, local caching).
class MockArDatasource implements ArDatasource {
  @override
  Future<List<Map<String, dynamic>>> getNearbyArAnchors({
    required double latitude,
    required double longitude,
    required double radiusMeters,
  }) async {
    // Mock: Return empty list for now
    // In production: Query backend API or local cache
    await Future.delayed(const Duration(milliseconds: 500));
    return [];
  }

  @override
  Future<String> placeArAnchor({
    required double latitude,
    required double longitude,
    double? altitude,
    required Map<String, dynamic> anchorData,
  }) async {
    // Mock: Generate a unique ID
    await Future.delayed(const Duration(milliseconds: 300));
    return 'anchor_${DateTime.now().millisecondsSinceEpoch}';
  }

  @override
  Future<bool> updateUserLocation({
    required double latitude,
    required double longitude,
    required double heading,
    required double accuracy,
  }) async {
    // Mock: Always return true
    await Future.delayed(const Duration(milliseconds: 200));
    return true;
  }

  @override
  Future<Map<String, dynamic>> getArAnchorDetails(String anchorId) async {
    // Mock: Return placeholder details
    await Future.delayed(const Duration(milliseconds: 300));
    return {
      'id': anchorId,
      'name': 'Mock Anchor',
      'latitude': 0.0,
      'longitude': 0.0,
      'type': 'test',
    };
  }

  @override
  Future<bool> deleteArAnchor(String anchorId) async {
    // Mock: Always return true
    await Future.delayed(const Duration(milliseconds: 200));
    return true;
  }

  @override
  Stream<List<Map<String, dynamic>>> streamArAnchors() async* {
    // Mock: Yield empty list
    yield [];
  }
}
