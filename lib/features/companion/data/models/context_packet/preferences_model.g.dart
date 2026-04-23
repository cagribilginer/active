// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'preferences_model.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_$PreferencesModelImpl _$$PreferencesModelImplFromJson(
        Map<String, dynamic> json) =>
    _$PreferencesModelImpl(
      interests:
          (json['interests'] as List<dynamic>).map((e) => e as String).toList(),
      avoidances: (json['avoidances'] as List<dynamic>)
          .map((e) => e as String)
          .toList(),
      pace: json['pace'] as String,
    );

Map<String, dynamic> _$$PreferencesModelImplToJson(
        _$PreferencesModelImpl instance) =>
    <String, dynamic>{
      'interests': instance.interests,
      'avoidances': instance.avoidances,
      'pace': instance.pace,
    };
