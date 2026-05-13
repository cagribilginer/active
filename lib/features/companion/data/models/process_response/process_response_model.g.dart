// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'process_response_model.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_$ProcessResponseModelImpl _$$ProcessResponseModelImplFromJson(
  Map<String, dynamic> json,
) => _$ProcessResponseModelImpl(
  requestId: json['request_id'] as String,
  mode: json['mode'] as String,
  replyText: json['reply_text'] as String,
  ttsText: json['tts_text'] as String,
  voice: json['voice'] as String?,
  performancePrompt: json['performance_prompt'] as String?,
  mapPins:
      (json['map_pins'] as List<dynamic>?)
          ?.map((e) => MapPinModel.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const <MapPinModel>[],
  suppress: json['suppress'] as bool? ?? false,
  processingTimeMs: (json['processing_time_ms'] as num).toInt(),
  timestamp: json['timestamp'] as String,
);

Map<String, dynamic> _$$ProcessResponseModelImplToJson(
  _$ProcessResponseModelImpl instance,
) => <String, dynamic>{
  'request_id': instance.requestId,
  'mode': instance.mode,
  'reply_text': instance.replyText,
  'tts_text': instance.ttsText,
  'voice': instance.voice,
  'performance_prompt': instance.performancePrompt,
  'map_pins': instance.mapPins.map((e) => e.toJson()).toList(),
  'suppress': instance.suppress,
  'processing_time_ms': instance.processingTimeMs,
  'timestamp': instance.timestamp,
};
