// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'map_pin_model.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_$MapPinModelImpl _$$MapPinModelImplFromJson(Map<String, dynamic> json) =>
    _$MapPinModelImpl(
      placeId: json['place_id'] as String,
      label: json['label'] as String,
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
    );

Map<String, dynamic> _$$MapPinModelImplToJson(_$MapPinModelImpl instance) =>
    <String, dynamic>{
      'place_id': instance.placeId,
      'label': instance.label,
      'latitude': instance.latitude,
      'longitude': instance.longitude,
    };
