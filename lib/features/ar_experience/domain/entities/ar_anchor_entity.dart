/// Represents a point of interest anchor in AR space
class ArAnchorEntity {
  final String id;
  final String poiId;
  final String poiName;
  final double latitude;
  final double longitude;
  final double altitude;
  final String? description;
  final Map<String, dynamic>? metadata;
  final DateTime createdAt;

  ArAnchorEntity({
    required this.id,
    required this.poiId,
    required this.poiName,
    required this.latitude,
    required this.longitude,
    required this.altitude,
    this.description,
    this.metadata,
    required this.createdAt,
  });
}
