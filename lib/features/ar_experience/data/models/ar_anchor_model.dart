/// Data model representing an AR anchor (Point of Interest).
/// 
/// This model encapsulates all data related to an AR anchor including its
/// geospatial coordinates, metadata, and 3D model information.
/// It serves as the bridge between raw API responses and domain entities.
class ArAnchorModel {
  /// Unique identifier for the AR anchor
  final String id;

  /// Latitude of the anchor location
  final double latitude;

  /// Longitude of the anchor location
  final double longitude;

  /// Altitude in meters (optional, defaults to ground level)
  final double? altitude;

  /// Name or title of the AR anchor/POI
  final String name;

  /// Description of the AR anchor
  final String? description;

  /// Type/category of the anchor (e.g., 'landmark', 'warning', 'information')
  final String type;

  /// URL to 3D model asset for rendering
  final String? modelUrl;

  /// Compass rotation in degrees (0-360) for model orientation
  final double? modelRotation;

  /// Scale factor for 3D model (default: 1.0)
  final double? modelScale;

  /// Custom metadata as key-value pairs
  final Map<String, dynamic>? metadata;

  /// Timestamp when the anchor was created (ISO 8601 format)
  final String createdAt;

  /// Timestamp of last modification (ISO 8601 format)
  final String? updatedAt;

  /// Distance from user's current location in meters (computed value, not persisted)
  final double? distanceMeters;

  /// Bearing from user to anchor in degrees (computed value, not persisted)
  final double? bearing;

  /// Constructor for ArAnchorModel
  ArAnchorModel({
    required this.id,
    required this.latitude,
    required this.longitude,
    this.altitude,
    required this.name,
    this.description,
    required this.type,
    this.modelUrl,
    this.modelRotation,
    this.modelScale,
    this.metadata,
    required this.createdAt,
    this.updatedAt,
    this.distanceMeters,
    this.bearing,
  });

  /// Creates an ArAnchorModel from a JSON map (API response)
  factory ArAnchorModel.fromJson(Map<String, dynamic> json) {
    return ArAnchorModel(
      id: json['id'] as String,
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
      altitude: json['altitude'] != null ? (json['altitude'] as num).toDouble() : null,
      name: json['name'] as String,
      description: json['description'] as String?,
      type: json['type'] as String? ?? 'default',
      modelUrl: json['modelUrl'] as String?,
      modelRotation: json['modelRotation'] != null ? (json['modelRotation'] as num).toDouble() : null,
      modelScale: json['modelScale'] != null ? (json['modelScale'] as num).toDouble() : 1.0,
      metadata: json['metadata'] as Map<String, dynamic>?,
      createdAt: json['createdAt'] as String,
      updatedAt: json['updatedAt'] as String?,
      distanceMeters: json['distanceMeters'] != null ? (json['distanceMeters'] as num).toDouble() : null,
      bearing: json['bearing'] != null ? (json['bearing'] as num).toDouble() : null,
    );
  }

  /// Converts the ArAnchorModel to a JSON map
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'latitude': latitude,
      'longitude': longitude,
      'altitude': altitude,
      'name': name,
      'description': description,
      'type': type,
      'modelUrl': modelUrl,
      'modelRotation': modelRotation,
      'modelScale': modelScale,
      'metadata': metadata,
      'createdAt': createdAt,
      'updatedAt': updatedAt,
      'distanceMeters': distanceMeters,
      'bearing': bearing,
    };
  }

  /// Creates a copy of this model with optionally updated fields
  ArAnchorModel copyWith({
    String? id,
    double? latitude,
    double? longitude,
    double? altitude,
    String? name,
    String? description,
    String? type,
    String? modelUrl,
    double? modelRotation,
    double? modelScale,
    Map<String, dynamic>? metadata,
    String? createdAt,
    String? updatedAt,
    double? distanceMeters,
    double? bearing,
  }) {
    return ArAnchorModel(
      id: id ?? this.id,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      altitude: altitude ?? this.altitude,
      name: name ?? this.name,
      description: description ?? this.description,
      type: type ?? this.type,
      modelUrl: modelUrl ?? this.modelUrl,
      modelRotation: modelRotation ?? this.modelRotation,
      modelScale: modelScale ?? this.modelScale,
      metadata: metadata ?? this.metadata,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      distanceMeters: distanceMeters ?? this.distanceMeters,
      bearing: bearing ?? this.bearing,
    );
  }

  @override
  String toString() =>
      'ArAnchorModel(id: $id, name: $name, lat: $latitude, lon: $longitude, type: $type)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ArAnchorModel &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          latitude == other.latitude &&
          longitude == other.longitude &&
          name == other.name;

  @override
  int get hashCode => id.hashCode ^ latitude.hashCode ^ longitude.hashCode ^ name.hashCode;
}
