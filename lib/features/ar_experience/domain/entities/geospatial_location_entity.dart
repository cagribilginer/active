/// Represents geospatial location with precision metadata
class GeospatialLocationEntity {
  final double latitude;
  final double longitude;
  final double altitude;
  final double accuracy;
  final double? heading;
  final double? speed;
  final DateTime timestamp;

  GeospatialLocationEntity({
    required this.latitude,
    required this.longitude,
    required this.altitude,
    required this.accuracy,
    this.heading,
    this.speed,
    required this.timestamp,
  });
}
