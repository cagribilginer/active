// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'context_packet_model.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

T _$identity<T>(T value) => value;

final _privateConstructorUsedError = UnsupportedError(
  'It seems like you constructed your class using `MyClass._()`. This constructor is only meant to be used by freezed and you are not supposed to need it nor use it.\nPlease check the documentation here for more information: https://github.com/rrousselGit/freezed#adding-getters-and-methods-to-our-models',
);

ContextPacketModel _$ContextPacketModelFromJson(Map<String, dynamic> json) {
  return _ContextPacketModel.fromJson(json);
}

/// @nodoc
mixin _$ContextPacketModel {
  /// Stable user identifier (UUID or equivalent).
  @JsonKey(name: 'user_id')
  String get userId => throw _privateConstructorUsedError;

  /// Groups related requests into a single conversation session.
  @JsonKey(name: 'session_id')
  String get sessionId => throw _privateConstructorUsedError;

  /// Unique ID for this individual request (used for de-duplication).
  @JsonKey(name: 'request_id')
  String get requestId => throw _privateConstructorUsedError;

  /// ISO 8601 UTC timestamp, e.g. "2025-04-20T14:30:00.000Z".
  String get timestamp => throw _privateConstructorUsedError;

  /// How the user sent this message and the raw text content.
  InputModel get input => throw _privateConstructorUsedError;

  /// User's GPS position and movement state.
  LocationModel get location => throw _privateConstructorUsedError;

  /// Physical / sensor context (steps, time, weather, battery).
  PhysicalModel get physical => throw _privateConstructorUsedError;

  /// Prior turns in the conversation for multi-turn context.
  List<HistoryTurnModel> get history => throw _privateConstructorUsedError;

  /// User-declared travel preferences.
  PreferencesModel get preferences => throw _privateConstructorUsedError;

  /// Serializes this ContextPacketModel to a JSON map.
  Map<String, dynamic> toJson() => throw _privateConstructorUsedError;

  /// Create a copy of ContextPacketModel
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  $ContextPacketModelCopyWith<ContextPacketModel> get copyWith =>
      throw _privateConstructorUsedError;
}

/// @nodoc
abstract class $ContextPacketModelCopyWith<$Res> {
  factory $ContextPacketModelCopyWith(
    ContextPacketModel value,
    $Res Function(ContextPacketModel) then,
  ) = _$ContextPacketModelCopyWithImpl<$Res, ContextPacketModel>;
  @useResult
  $Res call({
    @JsonKey(name: 'user_id') String userId,
    @JsonKey(name: 'session_id') String sessionId,
    @JsonKey(name: 'request_id') String requestId,
    String timestamp,
    InputModel input,
    LocationModel location,
    PhysicalModel physical,
    List<HistoryTurnModel> history,
    PreferencesModel preferences,
  });

  $InputModelCopyWith<$Res> get input;
  $LocationModelCopyWith<$Res> get location;
  $PhysicalModelCopyWith<$Res> get physical;
  $PreferencesModelCopyWith<$Res> get preferences;
}

/// @nodoc
class _$ContextPacketModelCopyWithImpl<$Res, $Val extends ContextPacketModel>
    implements $ContextPacketModelCopyWith<$Res> {
  _$ContextPacketModelCopyWithImpl(this._value, this._then);

  // ignore: unused_field
  final $Val _value;
  // ignore: unused_field
  final $Res Function($Val) _then;

  /// Create a copy of ContextPacketModel
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? userId = null,
    Object? sessionId = null,
    Object? requestId = null,
    Object? timestamp = null,
    Object? input = null,
    Object? location = null,
    Object? physical = null,
    Object? history = null,
    Object? preferences = null,
  }) {
    return _then(
      _value.copyWith(
            userId: null == userId
                ? _value.userId
                : userId // ignore: cast_nullable_to_non_nullable
                      as String,
            sessionId: null == sessionId
                ? _value.sessionId
                : sessionId // ignore: cast_nullable_to_non_nullable
                      as String,
            requestId: null == requestId
                ? _value.requestId
                : requestId // ignore: cast_nullable_to_non_nullable
                      as String,
            timestamp: null == timestamp
                ? _value.timestamp
                : timestamp // ignore: cast_nullable_to_non_nullable
                      as String,
            input: null == input
                ? _value.input
                : input // ignore: cast_nullable_to_non_nullable
                      as InputModel,
            location: null == location
                ? _value.location
                : location // ignore: cast_nullable_to_non_nullable
                      as LocationModel,
            physical: null == physical
                ? _value.physical
                : physical // ignore: cast_nullable_to_non_nullable
                      as PhysicalModel,
            history: null == history
                ? _value.history
                : history // ignore: cast_nullable_to_non_nullable
                      as List<HistoryTurnModel>,
            preferences: null == preferences
                ? _value.preferences
                : preferences // ignore: cast_nullable_to_non_nullable
                      as PreferencesModel,
          )
          as $Val,
    );
  }

  /// Create a copy of ContextPacketModel
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $InputModelCopyWith<$Res> get input {
    return $InputModelCopyWith<$Res>(_value.input, (value) {
      return _then(_value.copyWith(input: value) as $Val);
    });
  }

  /// Create a copy of ContextPacketModel
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $LocationModelCopyWith<$Res> get location {
    return $LocationModelCopyWith<$Res>(_value.location, (value) {
      return _then(_value.copyWith(location: value) as $Val);
    });
  }

  /// Create a copy of ContextPacketModel
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $PhysicalModelCopyWith<$Res> get physical {
    return $PhysicalModelCopyWith<$Res>(_value.physical, (value) {
      return _then(_value.copyWith(physical: value) as $Val);
    });
  }

  /// Create a copy of ContextPacketModel
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $PreferencesModelCopyWith<$Res> get preferences {
    return $PreferencesModelCopyWith<$Res>(_value.preferences, (value) {
      return _then(_value.copyWith(preferences: value) as $Val);
    });
  }
}

/// @nodoc
abstract class _$$ContextPacketModelImplCopyWith<$Res>
    implements $ContextPacketModelCopyWith<$Res> {
  factory _$$ContextPacketModelImplCopyWith(
    _$ContextPacketModelImpl value,
    $Res Function(_$ContextPacketModelImpl) then,
  ) = __$$ContextPacketModelImplCopyWithImpl<$Res>;
  @override
  @useResult
  $Res call({
    @JsonKey(name: 'user_id') String userId,
    @JsonKey(name: 'session_id') String sessionId,
    @JsonKey(name: 'request_id') String requestId,
    String timestamp,
    InputModel input,
    LocationModel location,
    PhysicalModel physical,
    List<HistoryTurnModel> history,
    PreferencesModel preferences,
  });

  @override
  $InputModelCopyWith<$Res> get input;
  @override
  $LocationModelCopyWith<$Res> get location;
  @override
  $PhysicalModelCopyWith<$Res> get physical;
  @override
  $PreferencesModelCopyWith<$Res> get preferences;
}

/// @nodoc
class __$$ContextPacketModelImplCopyWithImpl<$Res>
    extends _$ContextPacketModelCopyWithImpl<$Res, _$ContextPacketModelImpl>
    implements _$$ContextPacketModelImplCopyWith<$Res> {
  __$$ContextPacketModelImplCopyWithImpl(
    _$ContextPacketModelImpl _value,
    $Res Function(_$ContextPacketModelImpl) _then,
  ) : super(_value, _then);

  /// Create a copy of ContextPacketModel
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? userId = null,
    Object? sessionId = null,
    Object? requestId = null,
    Object? timestamp = null,
    Object? input = null,
    Object? location = null,
    Object? physical = null,
    Object? history = null,
    Object? preferences = null,
  }) {
    return _then(
      _$ContextPacketModelImpl(
        userId: null == userId
            ? _value.userId
            : userId // ignore: cast_nullable_to_non_nullable
                  as String,
        sessionId: null == sessionId
            ? _value.sessionId
            : sessionId // ignore: cast_nullable_to_non_nullable
                  as String,
        requestId: null == requestId
            ? _value.requestId
            : requestId // ignore: cast_nullable_to_non_nullable
                  as String,
        timestamp: null == timestamp
            ? _value.timestamp
            : timestamp // ignore: cast_nullable_to_non_nullable
                  as String,
        input: null == input
            ? _value.input
            : input // ignore: cast_nullable_to_non_nullable
                  as InputModel,
        location: null == location
            ? _value.location
            : location // ignore: cast_nullable_to_non_nullable
                  as LocationModel,
        physical: null == physical
            ? _value.physical
            : physical // ignore: cast_nullable_to_non_nullable
                  as PhysicalModel,
        history: null == history
            ? _value._history
            : history // ignore: cast_nullable_to_non_nullable
                  as List<HistoryTurnModel>,
        preferences: null == preferences
            ? _value.preferences
            : preferences // ignore: cast_nullable_to_non_nullable
                  as PreferencesModel,
      ),
    );
  }
}

/// @nodoc

@JsonSerializable(explicitToJson: true)
class _$ContextPacketModelImpl implements _ContextPacketModel {
  const _$ContextPacketModelImpl({
    @JsonKey(name: 'user_id') required this.userId,
    @JsonKey(name: 'session_id') required this.sessionId,
    @JsonKey(name: 'request_id') required this.requestId,
    required this.timestamp,
    required this.input,
    required this.location,
    required this.physical,
    required final List<HistoryTurnModel> history,
    required this.preferences,
  }) : _history = history;

  factory _$ContextPacketModelImpl.fromJson(Map<String, dynamic> json) =>
      _$$ContextPacketModelImplFromJson(json);

  /// Stable user identifier (UUID or equivalent).
  @override
  @JsonKey(name: 'user_id')
  final String userId;

  /// Groups related requests into a single conversation session.
  @override
  @JsonKey(name: 'session_id')
  final String sessionId;

  /// Unique ID for this individual request (used for de-duplication).
  @override
  @JsonKey(name: 'request_id')
  final String requestId;

  /// ISO 8601 UTC timestamp, e.g. "2025-04-20T14:30:00.000Z".
  @override
  final String timestamp;

  /// How the user sent this message and the raw text content.
  @override
  final InputModel input;

  /// User's GPS position and movement state.
  @override
  final LocationModel location;

  /// Physical / sensor context (steps, time, weather, battery).
  @override
  final PhysicalModel physical;

  /// Prior turns in the conversation for multi-turn context.
  final List<HistoryTurnModel> _history;

  /// Prior turns in the conversation for multi-turn context.
  @override
  List<HistoryTurnModel> get history {
    if (_history is EqualUnmodifiableListView) return _history;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_history);
  }

  /// User-declared travel preferences.
  @override
  final PreferencesModel preferences;

  @override
  String toString() {
    return 'ContextPacketModel(userId: $userId, sessionId: $sessionId, requestId: $requestId, timestamp: $timestamp, input: $input, location: $location, physical: $physical, history: $history, preferences: $preferences)';
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _$ContextPacketModelImpl &&
            (identical(other.userId, userId) || other.userId == userId) &&
            (identical(other.sessionId, sessionId) ||
                other.sessionId == sessionId) &&
            (identical(other.requestId, requestId) ||
                other.requestId == requestId) &&
            (identical(other.timestamp, timestamp) ||
                other.timestamp == timestamp) &&
            (identical(other.input, input) || other.input == input) &&
            (identical(other.location, location) ||
                other.location == location) &&
            (identical(other.physical, physical) ||
                other.physical == physical) &&
            const DeepCollectionEquality().equals(other._history, _history) &&
            (identical(other.preferences, preferences) ||
                other.preferences == preferences));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode => Object.hash(
    runtimeType,
    userId,
    sessionId,
    requestId,
    timestamp,
    input,
    location,
    physical,
    const DeepCollectionEquality().hash(_history),
    preferences,
  );

  /// Create a copy of ContextPacketModel
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  @pragma('vm:prefer-inline')
  _$$ContextPacketModelImplCopyWith<_$ContextPacketModelImpl> get copyWith =>
      __$$ContextPacketModelImplCopyWithImpl<_$ContextPacketModelImpl>(
        this,
        _$identity,
      );

  @override
  Map<String, dynamic> toJson() {
    return _$$ContextPacketModelImplToJson(this);
  }
}

abstract class _ContextPacketModel implements ContextPacketModel {
  const factory _ContextPacketModel({
    @JsonKey(name: 'user_id') required final String userId,
    @JsonKey(name: 'session_id') required final String sessionId,
    @JsonKey(name: 'request_id') required final String requestId,
    required final String timestamp,
    required final InputModel input,
    required final LocationModel location,
    required final PhysicalModel physical,
    required final List<HistoryTurnModel> history,
    required final PreferencesModel preferences,
  }) = _$ContextPacketModelImpl;

  factory _ContextPacketModel.fromJson(Map<String, dynamic> json) =
      _$ContextPacketModelImpl.fromJson;

  /// Stable user identifier (UUID or equivalent).
  @override
  @JsonKey(name: 'user_id')
  String get userId;

  /// Groups related requests into a single conversation session.
  @override
  @JsonKey(name: 'session_id')
  String get sessionId;

  /// Unique ID for this individual request (used for de-duplication).
  @override
  @JsonKey(name: 'request_id')
  String get requestId;

  /// ISO 8601 UTC timestamp, e.g. "2025-04-20T14:30:00.000Z".
  @override
  String get timestamp;

  /// How the user sent this message and the raw text content.
  @override
  InputModel get input;

  /// User's GPS position and movement state.
  @override
  LocationModel get location;

  /// Physical / sensor context (steps, time, weather, battery).
  @override
  PhysicalModel get physical;

  /// Prior turns in the conversation for multi-turn context.
  @override
  List<HistoryTurnModel> get history;

  /// User-declared travel preferences.
  @override
  PreferencesModel get preferences;

  /// Create a copy of ContextPacketModel
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  _$$ContextPacketModelImplCopyWith<_$ContextPacketModelImpl> get copyWith =>
      throw _privateConstructorUsedError;
}
