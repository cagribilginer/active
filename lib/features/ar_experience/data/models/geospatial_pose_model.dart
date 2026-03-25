// lib/features/ar_experience/data/models/geospatial_pose_model.dart
import 'package:active/features/ar_experience/domain/entities/geospatial_pose.dart';

class GeospatialPoseModel extends GeospatialPose {
  const GeospatialPoseModel({
    required super.latitude,
    required super.longitude,
    required super.altitude,
    required super.heading,
    super.horizontalAccuracy,
    super.verticalAccuracy,
    super.headingAccuracy,
  });

  factory GeospatialPoseModel.fromMap(Map<String, dynamic> map) {
    return GeospatialPoseModel(
      latitude:           _toDouble(map['latitude']),
      longitude:          _toDouble(map['longitude']),
      altitude:           _toDouble(map['altitude']),
      heading:            _toDouble(map['heading']),
      horizontalAccuracy: _toDouble(map['horizontalAccuracy']),
      verticalAccuracy:   _toDouble(map['verticalAccuracy']),
      headingAccuracy:    _toDouble(map['headingAccuracy']),
    );
  }

  Map<String, dynamic> toMap() => {
        'latitude':           latitude,
        'longitude':          longitude,
        'altitude':           altitude,
        'heading':            heading,
        'horizontalAccuracy': horizontalAccuracy,
        'verticalAccuracy':   verticalAccuracy,
        'headingAccuracy':    headingAccuracy,
      };

  static double _toDouble(dynamic v) => (v as num?)?.toDouble() ?? 0.0;
}
