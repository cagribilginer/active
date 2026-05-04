// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'context_packet_model.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_$ContextPacketModelImpl _$$ContextPacketModelImplFromJson(
        Map<String, dynamic> json) =>
    _$ContextPacketModelImpl(
      userId: json['user_id'] as String,
      sessionId: json['session_id'] as String,
      requestId: json['request_id'] as String,
      timestamp: json['timestamp'] as String,
      input: InputModel.fromJson(json['input'] as Map<String, dynamic>),
      location:
          LocationModel.fromJson(json['location'] as Map<String, dynamic>),
      physical:
          PhysicalModel.fromJson(json['physical'] as Map<String, dynamic>),
      history: (json['history'] as List<dynamic>)
          .map((e) => HistoryTurnModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      preferences: PreferencesModel.fromJson(
          json['preferences'] as Map<String, dynamic>),
    );

Map<String, dynamic> _$$ContextPacketModelImplToJson(
        _$ContextPacketModelImpl instance) =>
    <String, dynamic>{
      'user_id': instance.userId,
      'session_id': instance.sessionId,
      'request_id': instance.requestId,
      'timestamp': instance.timestamp,
      'input': instance.input.toJson(),
      'location': instance.location.toJson(),
      'physical': instance.physical.toJson(),
      'history': instance.history.map((e) => e.toJson()).toList(),
      'preferences': instance.preferences.toJson(),
    };
