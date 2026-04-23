// lib/features/ar_experience/domain/entities/geospatial_pose.dart
import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';

/// Real-world pose resolved by ARCore's Earth / VPS system.
///
/// Accuracy values represent the 68th-percentile (1-sigma) error.
@immutable
class GeospatialPose extends Equatable {
  const GeospatialPose({
    required this.latitude,
    required this.longitude,
    required this.altitude,
    required this.heading,
    this.horizontalAccuracy = 0.0,
    this.verticalAccuracy   = 0.0,
    this.headingAccuracy    = 0.0,
  });

  /// WGS-84 decimal degrees.
  final double latitude;
  final double longitude;

  /// Metres above the WGS-84 ellipsoid.
  final double altitude;

  /// Clockwise degrees from true North (0–360).
  final double heading;

  /// 1-sigma horizontal accuracy in metres.
  final double horizontalAccuracy;

  /// 1-sigma vertical accuracy in metres.
  final double verticalAccuracy;

  /// 1-sigma heading accuracy in degrees.
  final double headingAccuracy;

  @override
  List<Object?> get props => [
        latitude, longitude, altitude, heading,
        horizontalAccuracy, verticalAccuracy, headingAccuracy,
      ];
}
