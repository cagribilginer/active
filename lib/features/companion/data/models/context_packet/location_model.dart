import 'package:freezed_annotation/freezed_annotation.dart';

part 'location_model.freezed.dart';
part 'location_model.g.dart';

/// The user's current GPS position and movement state.
@freezed
class LocationModel with _$LocationModel {
  const factory LocationModel({
    /// WGS-84 latitude in decimal degrees.
    required double latitude,

    /// WGS-84 longitude in decimal degrees.
    required double longitude,

    /// Estimated horizontal accuracy radius in metres.
    @JsonKey(name: 'accuracy_meters') required double accuracyMeters,

    /// True-north compass heading in degrees (0–360).
    required double heading,

    /// Ground speed in metres per second.
    @JsonKey(name: 'speed_mps') required double speedMps,
  }) = _LocationModel;

  factory LocationModel.fromJson(Map<String, dynamic> json) =>
      _$LocationModelFromJson(json);
}
