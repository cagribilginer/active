// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'physical_model.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_$PhysicalModelImpl _$$PhysicalModelImplFromJson(Map<String, dynamic> json) =>
    _$PhysicalModelImpl(
      stepCount: (json['step_count'] as num?)?.toInt() ?? 0,
      timeOfDay: json['time_of_day'] as String,
      weather: WeatherModel.fromJson(json['weather'] as Map<String, dynamic>),
      batteryLevel: (json['battery_level'] as num).toDouble(),
    );

Map<String, dynamic> _$$PhysicalModelImplToJson(_$PhysicalModelImpl instance) =>
    <String, dynamic>{
      'step_count': instance.stepCount,
      'time_of_day': instance.timeOfDay,
      'weather': instance.weather.toJson(),
      'battery_level': instance.batteryLevel,
    };
