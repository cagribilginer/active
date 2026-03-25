// lib/features/ar_experience/domain/entities/vps_availability_result.dart
import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';

/// Mirrors the ARCore VpsAvailability enum (Android) and
/// ARGeoTrackingConfiguration availability (iOS).
enum VpsAvailabilityStatus {
  /// VPS data is available; Geospatial anchors will be high-accuracy.
  available,

  /// VPS is not available at this location.
  unavailable,

  /// Device appears to be far from Earth's surface.
  tooFarFromEarth,

  /// An internal ARCore / ARKit error occurred.
  errorInternal,

  /// Status could not be determined (no internet, unsupported OS, etc.).
  unknown,
}

@immutable
class VpsAvailabilityResult extends Equatable {
  const VpsAvailabilityResult({
    required this.status,
    required this.latitude,
    required this.longitude,
  });

  final VpsAvailabilityStatus status;
  final double latitude;
  final double longitude;

  bool get isAvailable => status == VpsAvailabilityStatus.available;

  @override
  List<Object?> get props => [status, latitude, longitude];
}
