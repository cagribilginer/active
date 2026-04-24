import 'package:freezed_annotation/freezed_annotation.dart';

part 'map_pin_model.freezed.dart';
part 'map_pin_model.g.dart';

/// A single place the agent referenced or discovered, destined for the map.
///
/// Mirrors the backend `MapPin` model in `app/models/agent_response.py`.
/// `latitude`/`longitude` may be null when the Places API did not return
/// coordinates for a given entry.
@freezed
class MapPinModel with _$MapPinModel {
  @JsonSerializable(explicitToJson: true)
  const factory MapPinModel({
    @JsonKey(name: 'place_id') required String placeId,
    required String label,
    double? latitude,
    double? longitude,
  }) = _MapPinModel;

  factory MapPinModel.fromJson(Map<String, dynamic> json) =>
      _$MapPinModelFromJson(json);
}
