// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'location_model.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

T _$identity<T>(T value) => value;

final _privateConstructorUsedError = UnsupportedError(
  'It seems like you constructed your class using `MyClass._()`. This constructor is only meant to be used by freezed and you are not supposed to need it nor use it.\nPlease check the documentation here for more information: https://github.com/rrousselGit/freezed#adding-getters-and-methods-to-our-models',
);

LocationModel _$LocationModelFromJson(Map<String, dynamic> json) {
  return _LocationModel.fromJson(json);
}

/// @nodoc
mixin _$LocationModel {
  /// WGS-84 latitude in decimal degrees.
  double get latitude => throw _privateConstructorUsedError;

  /// WGS-84 longitude in decimal degrees.
  double get longitude => throw _privateConstructorUsedError;

  /// Estimated horizontal accuracy radius in metres.
  @JsonKey(name: 'accuracy_meters')
  double get accuracyMeters => throw _privateConstructorUsedError;

  /// True-north compass heading in degrees (0–360).
  double get heading => throw _privateConstructorUsedError;

  /// Ground speed in metres per second.
  @JsonKey(name: 'speed_mps')
  double get speedMps => throw _privateConstructorUsedError;

  /// Serializes this LocationModel to a JSON map.
  Map<String, dynamic> toJson() => throw _privateConstructorUsedError;

  /// Create a copy of LocationModel
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  $LocationModelCopyWith<LocationModel> get copyWith =>
      throw _privateConstructorUsedError;
}

/// @nodoc
abstract class $LocationModelCopyWith<$Res> {
  factory $LocationModelCopyWith(
    LocationModel value,
    $Res Function(LocationModel) then,
  ) = _$LocationModelCopyWithImpl<$Res, LocationModel>;
  @useResult
  $Res call({
    double latitude,
    double longitude,
    @JsonKey(name: 'accuracy_meters') double accuracyMeters,
    double heading,
    @JsonKey(name: 'speed_mps') double speedMps,
  });
}

/// @nodoc
class _$LocationModelCopyWithImpl<$Res, $Val extends LocationModel>
    implements $LocationModelCopyWith<$Res> {
  _$LocationModelCopyWithImpl(this._value, this._then);

  // ignore: unused_field
  final $Val _value;
  // ignore: unused_field
  final $Res Function($Val) _then;

  /// Create a copy of LocationModel
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? latitude = null,
    Object? longitude = null,
    Object? accuracyMeters = null,
    Object? heading = null,
    Object? speedMps = null,
  }) {
    return _then(
      _value.copyWith(
            latitude: null == latitude
                ? _value.latitude
                : latitude // ignore: cast_nullable_to_non_nullable
                      as double,
            longitude: null == longitude
                ? _value.longitude
                : longitude // ignore: cast_nullable_to_non_nullable
                      as double,
            accuracyMeters: null == accuracyMeters
                ? _value.accuracyMeters
                : accuracyMeters // ignore: cast_nullable_to_non_nullable
                      as double,
            heading: null == heading
                ? _value.heading
                : heading // ignore: cast_nullable_to_non_nullable
                      as double,
            speedMps: null == speedMps
                ? _value.speedMps
                : speedMps // ignore: cast_nullable_to_non_nullable
                      as double,
          )
          as $Val,
    );
  }
}

/// @nodoc
abstract class _$$LocationModelImplCopyWith<$Res>
    implements $LocationModelCopyWith<$Res> {
  factory _$$LocationModelImplCopyWith(
    _$LocationModelImpl value,
    $Res Function(_$LocationModelImpl) then,
  ) = __$$LocationModelImplCopyWithImpl<$Res>;
  @override
  @useResult
  $Res call({
    double latitude,
    double longitude,
    @JsonKey(name: 'accuracy_meters') double accuracyMeters,
    double heading,
    @JsonKey(name: 'speed_mps') double speedMps,
  });
}

/// @nodoc
class __$$LocationModelImplCopyWithImpl<$Res>
    extends _$LocationModelCopyWithImpl<$Res, _$LocationModelImpl>
    implements _$$LocationModelImplCopyWith<$Res> {
  __$$LocationModelImplCopyWithImpl(
    _$LocationModelImpl _value,
    $Res Function(_$LocationModelImpl) _then,
  ) : super(_value, _then);

  /// Create a copy of LocationModel
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? latitude = null,
    Object? longitude = null,
    Object? accuracyMeters = null,
    Object? heading = null,
    Object? speedMps = null,
  }) {
    return _then(
      _$LocationModelImpl(
        latitude: null == latitude
            ? _value.latitude
            : latitude // ignore: cast_nullable_to_non_nullable
                  as double,
        longitude: null == longitude
            ? _value.longitude
            : longitude // ignore: cast_nullable_to_non_nullable
                  as double,
        accuracyMeters: null == accuracyMeters
            ? _value.accuracyMeters
            : accuracyMeters // ignore: cast_nullable_to_non_nullable
                  as double,
        heading: null == heading
            ? _value.heading
            : heading // ignore: cast_nullable_to_non_nullable
                  as double,
        speedMps: null == speedMps
            ? _value.speedMps
            : speedMps // ignore: cast_nullable_to_non_nullable
                  as double,
      ),
    );
  }
}

/// @nodoc
@JsonSerializable()
class _$LocationModelImpl implements _LocationModel {
  const _$LocationModelImpl({
    required this.latitude,
    required this.longitude,
    @JsonKey(name: 'accuracy_meters') required this.accuracyMeters,
    required this.heading,
    @JsonKey(name: 'speed_mps') required this.speedMps,
  });

  factory _$LocationModelImpl.fromJson(Map<String, dynamic> json) =>
      _$$LocationModelImplFromJson(json);

  /// WGS-84 latitude in decimal degrees.
  @override
  final double latitude;

  /// WGS-84 longitude in decimal degrees.
  @override
  final double longitude;

  /// Estimated horizontal accuracy radius in metres.
  @override
  @JsonKey(name: 'accuracy_meters')
  final double accuracyMeters;

  /// True-north compass heading in degrees (0–360).
  @override
  final double heading;

  /// Ground speed in metres per second.
  @override
  @JsonKey(name: 'speed_mps')
  final double speedMps;

  @override
  String toString() {
    return 'LocationModel(latitude: $latitude, longitude: $longitude, accuracyMeters: $accuracyMeters, heading: $heading, speedMps: $speedMps)';
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _$LocationModelImpl &&
            (identical(other.latitude, latitude) ||
                other.latitude == latitude) &&
            (identical(other.longitude, longitude) ||
                other.longitude == longitude) &&
            (identical(other.accuracyMeters, accuracyMeters) ||
                other.accuracyMeters == accuracyMeters) &&
            (identical(other.heading, heading) || other.heading == heading) &&
            (identical(other.speedMps, speedMps) ||
                other.speedMps == speedMps));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode => Object.hash(
    runtimeType,
    latitude,
    longitude,
    accuracyMeters,
    heading,
    speedMps,
  );

  /// Create a copy of LocationModel
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  @pragma('vm:prefer-inline')
  _$$LocationModelImplCopyWith<_$LocationModelImpl> get copyWith =>
      __$$LocationModelImplCopyWithImpl<_$LocationModelImpl>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$$LocationModelImplToJson(this);
  }
}

abstract class _LocationModel implements LocationModel {
  const factory _LocationModel({
    required final double latitude,
    required final double longitude,
    @JsonKey(name: 'accuracy_meters') required final double accuracyMeters,
    required final double heading,
    @JsonKey(name: 'speed_mps') required final double speedMps,
  }) = _$LocationModelImpl;

  factory _LocationModel.fromJson(Map<String, dynamic> json) =
      _$LocationModelImpl.fromJson;

  /// WGS-84 latitude in decimal degrees.
  @override
  double get latitude;

  /// WGS-84 longitude in decimal degrees.
  @override
  double get longitude;

  /// Estimated horizontal accuracy radius in metres.
  @override
  @JsonKey(name: 'accuracy_meters')
  double get accuracyMeters;

  /// True-north compass heading in degrees (0–360).
  @override
  double get heading;

  /// Ground speed in metres per second.
  @override
  @JsonKey(name: 'speed_mps')
  double get speedMps;

  /// Create a copy of LocationModel
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  _$$LocationModelImplCopyWith<_$LocationModelImpl> get copyWith =>
      throw _privateConstructorUsedError;
}
