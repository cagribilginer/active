// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'physical_model.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

T _$identity<T>(T value) => value;

final _privateConstructorUsedError = UnsupportedError(
  'It seems like you constructed your class using `MyClass._()`. This constructor is only meant to be used by freezed and you are not supposed to need it nor use it.\nPlease check the documentation here for more information: https://github.com/rrousselGit/freezed#adding-getters-and-methods-to-our-models',
);

PhysicalModel _$PhysicalModelFromJson(Map<String, dynamic> json) {
  return _PhysicalModel.fromJson(json);
}

/// @nodoc
mixin _$PhysicalModel {
  /// Pedometer step count since last reset.
  /// CRITICAL: defaults to 0 to bypass backend validation when
  /// pedometer data is unavailable.
  @JsonKey(name: 'step_count')
  int get stepCount => throw _privateConstructorUsedError;

  /// Local time of day in HH:MM format (24-hour clock).
  @JsonKey(name: 'time_of_day')
  String get timeOfDay => throw _privateConstructorUsedError;

  /// Current weather at the user's location.
  WeatherModel get weather => throw _privateConstructorUsedError;

  /// Device battery level as a fraction 0.0 (empty) to 1.0 (full).
  @JsonKey(name: 'battery_level')
  double get batteryLevel => throw _privateConstructorUsedError;

  /// Serializes this PhysicalModel to a JSON map.
  Map<String, dynamic> toJson() => throw _privateConstructorUsedError;

  /// Create a copy of PhysicalModel
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  $PhysicalModelCopyWith<PhysicalModel> get copyWith =>
      throw _privateConstructorUsedError;
}

/// @nodoc
abstract class $PhysicalModelCopyWith<$Res> {
  factory $PhysicalModelCopyWith(
    PhysicalModel value,
    $Res Function(PhysicalModel) then,
  ) = _$PhysicalModelCopyWithImpl<$Res, PhysicalModel>;
  @useResult
  $Res call({
    @JsonKey(name: 'step_count') int stepCount,
    @JsonKey(name: 'time_of_day') String timeOfDay,
    WeatherModel weather,
    @JsonKey(name: 'battery_level') double batteryLevel,
  });

  $WeatherModelCopyWith<$Res> get weather;
}

/// @nodoc
class _$PhysicalModelCopyWithImpl<$Res, $Val extends PhysicalModel>
    implements $PhysicalModelCopyWith<$Res> {
  _$PhysicalModelCopyWithImpl(this._value, this._then);

  // ignore: unused_field
  final $Val _value;
  // ignore: unused_field
  final $Res Function($Val) _then;

  /// Create a copy of PhysicalModel
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? stepCount = null,
    Object? timeOfDay = null,
    Object? weather = null,
    Object? batteryLevel = null,
  }) {
    return _then(
      _value.copyWith(
            stepCount: null == stepCount
                ? _value.stepCount
                : stepCount // ignore: cast_nullable_to_non_nullable
                      as int,
            timeOfDay: null == timeOfDay
                ? _value.timeOfDay
                : timeOfDay // ignore: cast_nullable_to_non_nullable
                      as String,
            weather: null == weather
                ? _value.weather
                : weather // ignore: cast_nullable_to_non_nullable
                      as WeatherModel,
            batteryLevel: null == batteryLevel
                ? _value.batteryLevel
                : batteryLevel // ignore: cast_nullable_to_non_nullable
                      as double,
          )
          as $Val,
    );
  }

  /// Create a copy of PhysicalModel
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $WeatherModelCopyWith<$Res> get weather {
    return $WeatherModelCopyWith<$Res>(_value.weather, (value) {
      return _then(_value.copyWith(weather: value) as $Val);
    });
  }
}

/// @nodoc
abstract class _$$PhysicalModelImplCopyWith<$Res>
    implements $PhysicalModelCopyWith<$Res> {
  factory _$$PhysicalModelImplCopyWith(
    _$PhysicalModelImpl value,
    $Res Function(_$PhysicalModelImpl) then,
  ) = __$$PhysicalModelImplCopyWithImpl<$Res>;
  @override
  @useResult
  $Res call({
    @JsonKey(name: 'step_count') int stepCount,
    @JsonKey(name: 'time_of_day') String timeOfDay,
    WeatherModel weather,
    @JsonKey(name: 'battery_level') double batteryLevel,
  });

  @override
  $WeatherModelCopyWith<$Res> get weather;
}

/// @nodoc
class __$$PhysicalModelImplCopyWithImpl<$Res>
    extends _$PhysicalModelCopyWithImpl<$Res, _$PhysicalModelImpl>
    implements _$$PhysicalModelImplCopyWith<$Res> {
  __$$PhysicalModelImplCopyWithImpl(
    _$PhysicalModelImpl _value,
    $Res Function(_$PhysicalModelImpl) _then,
  ) : super(_value, _then);

  /// Create a copy of PhysicalModel
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? stepCount = null,
    Object? timeOfDay = null,
    Object? weather = null,
    Object? batteryLevel = null,
  }) {
    return _then(
      _$PhysicalModelImpl(
        stepCount: null == stepCount
            ? _value.stepCount
            : stepCount // ignore: cast_nullable_to_non_nullable
                  as int,
        timeOfDay: null == timeOfDay
            ? _value.timeOfDay
            : timeOfDay // ignore: cast_nullable_to_non_nullable
                  as String,
        weather: null == weather
            ? _value.weather
            : weather // ignore: cast_nullable_to_non_nullable
                  as WeatherModel,
        batteryLevel: null == batteryLevel
            ? _value.batteryLevel
            : batteryLevel // ignore: cast_nullable_to_non_nullable
                  as double,
      ),
    );
  }
}

/// @nodoc

@JsonSerializable(explicitToJson: true)
class _$PhysicalModelImpl implements _PhysicalModel {
  const _$PhysicalModelImpl({
    @JsonKey(name: 'step_count') this.stepCount = 0,
    @JsonKey(name: 'time_of_day') required this.timeOfDay,
    required this.weather,
    @JsonKey(name: 'battery_level') required this.batteryLevel,
  });

  factory _$PhysicalModelImpl.fromJson(Map<String, dynamic> json) =>
      _$$PhysicalModelImplFromJson(json);

  /// Pedometer step count since last reset.
  /// CRITICAL: defaults to 0 to bypass backend validation when
  /// pedometer data is unavailable.
  @override
  @JsonKey(name: 'step_count')
  final int stepCount;

  /// Local time of day in HH:MM format (24-hour clock).
  @override
  @JsonKey(name: 'time_of_day')
  final String timeOfDay;

  /// Current weather at the user's location.
  @override
  final WeatherModel weather;

  /// Device battery level as a fraction 0.0 (empty) to 1.0 (full).
  @override
  @JsonKey(name: 'battery_level')
  final double batteryLevel;

  @override
  String toString() {
    return 'PhysicalModel(stepCount: $stepCount, timeOfDay: $timeOfDay, weather: $weather, batteryLevel: $batteryLevel)';
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _$PhysicalModelImpl &&
            (identical(other.stepCount, stepCount) ||
                other.stepCount == stepCount) &&
            (identical(other.timeOfDay, timeOfDay) ||
                other.timeOfDay == timeOfDay) &&
            (identical(other.weather, weather) || other.weather == weather) &&
            (identical(other.batteryLevel, batteryLevel) ||
                other.batteryLevel == batteryLevel));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode =>
      Object.hash(runtimeType, stepCount, timeOfDay, weather, batteryLevel);

  /// Create a copy of PhysicalModel
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  @pragma('vm:prefer-inline')
  _$$PhysicalModelImplCopyWith<_$PhysicalModelImpl> get copyWith =>
      __$$PhysicalModelImplCopyWithImpl<_$PhysicalModelImpl>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$$PhysicalModelImplToJson(this);
  }
}

abstract class _PhysicalModel implements PhysicalModel {
  const factory _PhysicalModel({
    @JsonKey(name: 'step_count') final int stepCount,
    @JsonKey(name: 'time_of_day') required final String timeOfDay,
    required final WeatherModel weather,
    @JsonKey(name: 'battery_level') required final double batteryLevel,
  }) = _$PhysicalModelImpl;

  factory _PhysicalModel.fromJson(Map<String, dynamic> json) =
      _$PhysicalModelImpl.fromJson;

  /// Pedometer step count since last reset.
  /// CRITICAL: defaults to 0 to bypass backend validation when
  /// pedometer data is unavailable.
  @override
  @JsonKey(name: 'step_count')
  int get stepCount;

  /// Local time of day in HH:MM format (24-hour clock).
  @override
  @JsonKey(name: 'time_of_day')
  String get timeOfDay;

  /// Current weather at the user's location.
  @override
  WeatherModel get weather;

  /// Device battery level as a fraction 0.0 (empty) to 1.0 (full).
  @override
  @JsonKey(name: 'battery_level')
  double get batteryLevel;

  /// Create a copy of PhysicalModel
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  _$$PhysicalModelImplCopyWith<_$PhysicalModelImpl> get copyWith =>
      throw _privateConstructorUsedError;
}
