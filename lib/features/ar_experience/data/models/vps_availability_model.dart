// lib/features/ar_experience/data/models/vps_availability_model.dart
import 'package:active/features/ar_experience/domain/entities/vps_availability_result.dart';

class VpsAvailabilityModel extends VpsAvailabilityResult {
  const VpsAvailabilityModel({
    required super.status,
    required super.latitude,
    required super.longitude,
  });

  factory VpsAvailabilityModel.fromMap(Map<String, dynamic> map) {
    final raw = (map['status'] as String?)?.toUpperCase() ?? 'UNKNOWN';
    final status = switch (raw) {
      'AVAILABLE'          => VpsAvailabilityStatus.available,
      'UNAVAILABLE'        => VpsAvailabilityStatus.unavailable,
      'TOO_FAR_FROM_EARTH' => VpsAvailabilityStatus.tooFarFromEarth,
      'ERROR_INTERNAL'     => VpsAvailabilityStatus.errorInternal,
      _                    => VpsAvailabilityStatus.unknown,
    };
    return VpsAvailabilityModel(
      status:    status,
      latitude:  (map['latitude']  as num?)?.toDouble() ?? 0.0,
      longitude: (map['longitude'] as num?)?.toDouble() ?? 0.0,
    );
  }
}
