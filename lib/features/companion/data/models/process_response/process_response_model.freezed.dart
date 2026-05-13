// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'process_response_model.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

T _$identity<T>(T value) => value;

final _privateConstructorUsedError = UnsupportedError(
  'It seems like you constructed your class using `MyClass._()`. This constructor is only meant to be used by freezed and you are not supposed to need it nor use it.\nPlease check the documentation here for more information: https://github.com/rrousselGit/freezed#adding-getters-and-methods-to-our-models',
);

ProcessResponseModel _$ProcessResponseModelFromJson(Map<String, dynamic> json) {
  return _ProcessResponseModel.fromJson(json);
}

/// @nodoc
mixin _$ProcessResponseModel {
  @JsonKey(name: 'request_id')
  String get requestId => throw _privateConstructorUsedError;

  /// Either "informational" or "companion".
  String get mode => throw _privateConstructorUsedError;

  /// Full reply text (may include markdown) — for chat display.
  @JsonKey(name: 'reply_text')
  String get replyText => throw _privateConstructorUsedError;

  /// Markdown-stripped, TTS-safe version of the reply.
  @JsonKey(name: 'tts_text')
  String get ttsText => throw _privateConstructorUsedError;

  /// Optional backend-selected voice preset for TTS.
  @JsonKey(name: 'voice')
  String? get voice => throw _privateConstructorUsedError;

  /// Optional natural-language tone instruction for Gemini TTS, derived
  /// per-turn from mode + ContextRulesTool signals + user preference.
  @JsonKey(name: 'performance_prompt')
  String? get performancePrompt => throw _privateConstructorUsedError;

  /// Places the agent mentioned or discovered; destined for the map.
  @JsonKey(name: 'map_pins')
  List<MapPinModel> get mapPins => throw _privateConstructorUsedError;

  /// When true, the monitor agent decided there is nothing worth saying.
  /// The client must treat this as a no-op: no chat bubble, no TTS.
  bool get suppress => throw _privateConstructorUsedError;
  @JsonKey(name: 'processing_time_ms')
  int get processingTimeMs => throw _privateConstructorUsedError;

  /// ISO 8601 UTC timestamp generated server-side.
  String get timestamp => throw _privateConstructorUsedError;

  /// Serializes this ProcessResponseModel to a JSON map.
  Map<String, dynamic> toJson() => throw _privateConstructorUsedError;

  /// Create a copy of ProcessResponseModel
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  $ProcessResponseModelCopyWith<ProcessResponseModel> get copyWith =>
      throw _privateConstructorUsedError;
}

/// @nodoc
abstract class $ProcessResponseModelCopyWith<$Res> {
  factory $ProcessResponseModelCopyWith(
    ProcessResponseModel value,
    $Res Function(ProcessResponseModel) then,
  ) = _$ProcessResponseModelCopyWithImpl<$Res, ProcessResponseModel>;
  @useResult
  $Res call({
    @JsonKey(name: 'request_id') String requestId,
    String mode,
    @JsonKey(name: 'reply_text') String replyText,
    @JsonKey(name: 'tts_text') String ttsText,
    @JsonKey(name: 'voice') String? voice,
    @JsonKey(name: 'performance_prompt') String? performancePrompt,
    @JsonKey(name: 'map_pins') List<MapPinModel> mapPins,
    bool suppress,
    @JsonKey(name: 'processing_time_ms') int processingTimeMs,
    String timestamp,
  });
}

/// @nodoc
class _$ProcessResponseModelCopyWithImpl<
  $Res,
  $Val extends ProcessResponseModel
>
    implements $ProcessResponseModelCopyWith<$Res> {
  _$ProcessResponseModelCopyWithImpl(this._value, this._then);

  // ignore: unused_field
  final $Val _value;
  // ignore: unused_field
  final $Res Function($Val) _then;

  /// Create a copy of ProcessResponseModel
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? requestId = null,
    Object? mode = null,
    Object? replyText = null,
    Object? ttsText = null,
    Object? voice = freezed,
    Object? performancePrompt = freezed,
    Object? mapPins = null,
    Object? suppress = null,
    Object? processingTimeMs = null,
    Object? timestamp = null,
  }) {
    return _then(
      _value.copyWith(
            requestId: null == requestId
                ? _value.requestId
                : requestId // ignore: cast_nullable_to_non_nullable
                      as String,
            mode: null == mode
                ? _value.mode
                : mode // ignore: cast_nullable_to_non_nullable
                      as String,
            replyText: null == replyText
                ? _value.replyText
                : replyText // ignore: cast_nullable_to_non_nullable
                      as String,
            ttsText: null == ttsText
                ? _value.ttsText
                : ttsText // ignore: cast_nullable_to_non_nullable
                      as String,
            voice: freezed == voice
                ? _value.voice
                : voice // ignore: cast_nullable_to_non_nullable
                      as String?,
            performancePrompt: freezed == performancePrompt
                ? _value.performancePrompt
                : performancePrompt // ignore: cast_nullable_to_non_nullable
                      as String?,
            mapPins: null == mapPins
                ? _value.mapPins
                : mapPins // ignore: cast_nullable_to_non_nullable
                      as List<MapPinModel>,
            suppress: null == suppress
                ? _value.suppress
                : suppress // ignore: cast_nullable_to_non_nullable
                      as bool,
            processingTimeMs: null == processingTimeMs
                ? _value.processingTimeMs
                : processingTimeMs // ignore: cast_nullable_to_non_nullable
                      as int,
            timestamp: null == timestamp
                ? _value.timestamp
                : timestamp // ignore: cast_nullable_to_non_nullable
                      as String,
          )
          as $Val,
    );
  }
}

/// @nodoc
abstract class _$$ProcessResponseModelImplCopyWith<$Res>
    implements $ProcessResponseModelCopyWith<$Res> {
  factory _$$ProcessResponseModelImplCopyWith(
    _$ProcessResponseModelImpl value,
    $Res Function(_$ProcessResponseModelImpl) then,
  ) = __$$ProcessResponseModelImplCopyWithImpl<$Res>;
  @override
  @useResult
  $Res call({
    @JsonKey(name: 'request_id') String requestId,
    String mode,
    @JsonKey(name: 'reply_text') String replyText,
    @JsonKey(name: 'tts_text') String ttsText,
    @JsonKey(name: 'voice') String? voice,
    @JsonKey(name: 'performance_prompt') String? performancePrompt,
    @JsonKey(name: 'map_pins') List<MapPinModel> mapPins,
    bool suppress,
    @JsonKey(name: 'processing_time_ms') int processingTimeMs,
    String timestamp,
  });
}

/// @nodoc
class __$$ProcessResponseModelImplCopyWithImpl<$Res>
    extends _$ProcessResponseModelCopyWithImpl<$Res, _$ProcessResponseModelImpl>
    implements _$$ProcessResponseModelImplCopyWith<$Res> {
  __$$ProcessResponseModelImplCopyWithImpl(
    _$ProcessResponseModelImpl _value,
    $Res Function(_$ProcessResponseModelImpl) _then,
  ) : super(_value, _then);

  /// Create a copy of ProcessResponseModel
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? requestId = null,
    Object? mode = null,
    Object? replyText = null,
    Object? ttsText = null,
    Object? voice = freezed,
    Object? performancePrompt = freezed,
    Object? mapPins = null,
    Object? suppress = null,
    Object? processingTimeMs = null,
    Object? timestamp = null,
  }) {
    return _then(
      _$ProcessResponseModelImpl(
        requestId: null == requestId
            ? _value.requestId
            : requestId // ignore: cast_nullable_to_non_nullable
                  as String,
        mode: null == mode
            ? _value.mode
            : mode // ignore: cast_nullable_to_non_nullable
                  as String,
        replyText: null == replyText
            ? _value.replyText
            : replyText // ignore: cast_nullable_to_non_nullable
                  as String,
        ttsText: null == ttsText
            ? _value.ttsText
            : ttsText // ignore: cast_nullable_to_non_nullable
                  as String,
        voice: freezed == voice
            ? _value.voice
            : voice // ignore: cast_nullable_to_non_nullable
                  as String?,
        performancePrompt: freezed == performancePrompt
            ? _value.performancePrompt
            : performancePrompt // ignore: cast_nullable_to_non_nullable
                  as String?,
        mapPins: null == mapPins
            ? _value._mapPins
            : mapPins // ignore: cast_nullable_to_non_nullable
                  as List<MapPinModel>,
        suppress: null == suppress
            ? _value.suppress
            : suppress // ignore: cast_nullable_to_non_nullable
                  as bool,
        processingTimeMs: null == processingTimeMs
            ? _value.processingTimeMs
            : processingTimeMs // ignore: cast_nullable_to_non_nullable
                  as int,
        timestamp: null == timestamp
            ? _value.timestamp
            : timestamp // ignore: cast_nullable_to_non_nullable
                  as String,
      ),
    );
  }
}

/// @nodoc

@JsonSerializable(explicitToJson: true)
class _$ProcessResponseModelImpl implements _ProcessResponseModel {
  const _$ProcessResponseModelImpl({
    @JsonKey(name: 'request_id') required this.requestId,
    required this.mode,
    @JsonKey(name: 'reply_text') required this.replyText,
    @JsonKey(name: 'tts_text') required this.ttsText,
    @JsonKey(name: 'voice') this.voice,
    @JsonKey(name: 'performance_prompt') this.performancePrompt,
    @JsonKey(name: 'map_pins')
    final List<MapPinModel> mapPins = const <MapPinModel>[],
    this.suppress = false,
    @JsonKey(name: 'processing_time_ms') required this.processingTimeMs,
    required this.timestamp,
  }) : _mapPins = mapPins;

  factory _$ProcessResponseModelImpl.fromJson(Map<String, dynamic> json) =>
      _$$ProcessResponseModelImplFromJson(json);

  @override
  @JsonKey(name: 'request_id')
  final String requestId;

  /// Either "informational" or "companion".
  @override
  final String mode;

  /// Full reply text (may include markdown) — for chat display.
  @override
  @JsonKey(name: 'reply_text')
  final String replyText;

  /// Markdown-stripped, TTS-safe version of the reply.
  @override
  @JsonKey(name: 'tts_text')
  final String ttsText;

  /// Optional backend-selected voice preset for TTS.
  @override
  @JsonKey(name: 'voice')
  final String? voice;

  /// Optional natural-language tone instruction for Gemini TTS, derived
  /// per-turn from mode + ContextRulesTool signals + user preference.
  @override
  @JsonKey(name: 'performance_prompt')
  final String? performancePrompt;

  /// Places the agent mentioned or discovered; destined for the map.
  final List<MapPinModel> _mapPins;

  /// Places the agent mentioned or discovered; destined for the map.
  @override
  @JsonKey(name: 'map_pins')
  List<MapPinModel> get mapPins {
    if (_mapPins is EqualUnmodifiableListView) return _mapPins;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_mapPins);
  }

  /// When true, the monitor agent decided there is nothing worth saying.
  /// The client must treat this as a no-op: no chat bubble, no TTS.
  @override
  @JsonKey()
  final bool suppress;
  @override
  @JsonKey(name: 'processing_time_ms')
  final int processingTimeMs;

  /// ISO 8601 UTC timestamp generated server-side.
  @override
  final String timestamp;

  @override
  String toString() {
    return 'ProcessResponseModel(requestId: $requestId, mode: $mode, replyText: $replyText, ttsText: $ttsText, voice: $voice, performancePrompt: $performancePrompt, mapPins: $mapPins, suppress: $suppress, processingTimeMs: $processingTimeMs, timestamp: $timestamp)';
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _$ProcessResponseModelImpl &&
            (identical(other.requestId, requestId) ||
                other.requestId == requestId) &&
            (identical(other.mode, mode) || other.mode == mode) &&
            (identical(other.replyText, replyText) ||
                other.replyText == replyText) &&
            (identical(other.ttsText, ttsText) || other.ttsText == ttsText) &&
            (identical(other.voice, voice) || other.voice == voice) &&
            (identical(other.performancePrompt, performancePrompt) ||
                other.performancePrompt == performancePrompt) &&
            const DeepCollectionEquality().equals(other._mapPins, _mapPins) &&
            (identical(other.suppress, suppress) ||
                other.suppress == suppress) &&
            (identical(other.processingTimeMs, processingTimeMs) ||
                other.processingTimeMs == processingTimeMs) &&
            (identical(other.timestamp, timestamp) ||
                other.timestamp == timestamp));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode => Object.hash(
    runtimeType,
    requestId,
    mode,
    replyText,
    ttsText,
    voice,
    performancePrompt,
    const DeepCollectionEquality().hash(_mapPins),
    suppress,
    processingTimeMs,
    timestamp,
  );

  /// Create a copy of ProcessResponseModel
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  @pragma('vm:prefer-inline')
  _$$ProcessResponseModelImplCopyWith<_$ProcessResponseModelImpl>
  get copyWith =>
      __$$ProcessResponseModelImplCopyWithImpl<_$ProcessResponseModelImpl>(
        this,
        _$identity,
      );

  @override
  Map<String, dynamic> toJson() {
    return _$$ProcessResponseModelImplToJson(this);
  }
}

abstract class _ProcessResponseModel implements ProcessResponseModel {
  const factory _ProcessResponseModel({
    @JsonKey(name: 'request_id') required final String requestId,
    required final String mode,
    @JsonKey(name: 'reply_text') required final String replyText,
    @JsonKey(name: 'tts_text') required final String ttsText,
    @JsonKey(name: 'voice') final String? voice,
    @JsonKey(name: 'performance_prompt') final String? performancePrompt,
    @JsonKey(name: 'map_pins') final List<MapPinModel> mapPins,
    final bool suppress,
    @JsonKey(name: 'processing_time_ms') required final int processingTimeMs,
    required final String timestamp,
  }) = _$ProcessResponseModelImpl;

  factory _ProcessResponseModel.fromJson(Map<String, dynamic> json) =
      _$ProcessResponseModelImpl.fromJson;

  @override
  @JsonKey(name: 'request_id')
  String get requestId;

  /// Either "informational" or "companion".
  @override
  String get mode;

  /// Full reply text (may include markdown) — for chat display.
  @override
  @JsonKey(name: 'reply_text')
  String get replyText;

  /// Markdown-stripped, TTS-safe version of the reply.
  @override
  @JsonKey(name: 'tts_text')
  String get ttsText;

  /// Optional backend-selected voice preset for TTS.
  @override
  @JsonKey(name: 'voice')
  String? get voice;

  /// Optional natural-language tone instruction for Gemini TTS, derived
  /// per-turn from mode + ContextRulesTool signals + user preference.
  @override
  @JsonKey(name: 'performance_prompt')
  String? get performancePrompt;

  /// Places the agent mentioned or discovered; destined for the map.
  @override
  @JsonKey(name: 'map_pins')
  List<MapPinModel> get mapPins;

  /// When true, the monitor agent decided there is nothing worth saying.
  /// The client must treat this as a no-op: no chat bubble, no TTS.
  @override
  bool get suppress;
  @override
  @JsonKey(name: 'processing_time_ms')
  int get processingTimeMs;

  /// ISO 8601 UTC timestamp generated server-side.
  @override
  String get timestamp;

  /// Create a copy of ProcessResponseModel
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  _$$ProcessResponseModelImplCopyWith<_$ProcessResponseModelImpl>
  get copyWith => throw _privateConstructorUsedError;
}
