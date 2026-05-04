// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'input_model.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_$InputModelImpl _$$InputModelImplFromJson(Map<String, dynamic> json) =>
    _$InputModelImpl(
      modality: json['modality'] as String,
      text: json['text'] as String,
      language: json['language'] as String? ?? 'en',
      placeId: json['place_id'] as String?,
    );

Map<String, dynamic> _$$InputModelImplToJson(_$InputModelImpl instance) =>
    <String, dynamic>{
      'modality': instance.modality,
      'text': instance.text,
      'language': instance.language,
      'place_id': instance.placeId,
    };
