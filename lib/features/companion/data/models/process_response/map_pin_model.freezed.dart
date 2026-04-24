// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'map_pin_model.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

T _$identity<T>(T value) => value;

final _privateConstructorUsedError = UnsupportedError(
  'It seems like you constructed your class using `MyClass._()`. This constructor is only meant to be used by freezed and you are not supposed to need it nor use it.\nPlease check the documentation here for more information: https://github.com/rrousselGit/freezed#adding-getters-and-methods-to-our-models',
);

MapPinModel _$MapPinModelFromJson(Map<String, dynamic> json) {
  return _MapPinModel.fromJson(json);
}

/// @nodoc
mixin _$MapPinModel {
  @JsonKey(name: 'place_id')
  String get placeId => throw _privateConstructorUsedError;
  String get label => throw _privateConstructorUsedError;
  double? get latitude => throw _privateConstructorUsedError;
  double? get longitude => throw _privateConstructorUsedError;

  /// Serializes this MapPinModel to a JSON map.
  Map<String, dynamic> toJson() => throw _privateConstructorUsedError;

  /// Create a copy of MapPinModel
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  $MapPinModelCopyWith<MapPinModel> get copyWith =>
      throw _privateConstructorUsedError;
}

/// @nodoc
abstract class $MapPinModelCopyWith<$Res> {
  factory $MapPinModelCopyWith(
    MapPinModel value,
    $Res Function(MapPinModel) then,
  ) = _$MapPinModelCopyWithImpl<$Res, MapPinModel>;
  @useResult
  $Res call({
    @JsonKey(name: 'place_id') String placeId,
    String label,
    double? latitude,
    double? longitude,
  });
}

/// @nodoc
class _$MapPinModelCopyWithImpl<$Res, $Val extends MapPinModel>
    implements $MapPinModelCopyWith<$Res> {
  _$MapPinModelCopyWithImpl(this._value, this._then);

  // ignore: unused_field
  final $Val _value;
  // ignore: unused_field
  final $Res Function($Val) _then;

  /// Create a copy of MapPinModel
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? placeId = null,
    Object? label = null,
    Object? latitude = freezed,
    Object? longitude = freezed,
  }) {
    return _then(
      _value.copyWith(
            placeId: null == placeId
                ? _value.placeId
                : placeId // ignore: cast_nullable_to_non_nullable
                      as String,
            label: null == label
                ? _value.label
                : label // ignore: cast_nullable_to_non_nullable
                      as String,
            latitude: freezed == latitude
                ? _value.latitude
                : latitude // ignore: cast_nullable_to_non_nullable
                      as double?,
            longitude: freezed == longitude
                ? _value.longitude
                : longitude // ignore: cast_nullable_to_non_nullable
                      as double?,
          )
          as $Val,
    );
  }
}

/// @nodoc
abstract class _$$MapPinModelImplCopyWith<$Res>
    implements $MapPinModelCopyWith<$Res> {
  factory _$$MapPinModelImplCopyWith(
    _$MapPinModelImpl value,
    $Res Function(_$MapPinModelImpl) then,
  ) = __$$MapPinModelImplCopyWithImpl<$Res>;
  @override
  @useResult
  $Res call({
    @JsonKey(name: 'place_id') String placeId,
    String label,
    double? latitude,
    double? longitude,
  });
}

/// @nodoc
class __$$MapPinModelImplCopyWithImpl<$Res>
    extends _$MapPinModelCopyWithImpl<$Res, _$MapPinModelImpl>
    implements _$$MapPinModelImplCopyWith<$Res> {
  __$$MapPinModelImplCopyWithImpl(
    _$MapPinModelImpl _value,
    $Res Function(_$MapPinModelImpl) _then,
  ) : super(_value, _then);

  /// Create a copy of MapPinModel
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? placeId = null,
    Object? label = null,
    Object? latitude = freezed,
    Object? longitude = freezed,
  }) {
    return _then(
      _$MapPinModelImpl(
        placeId: null == placeId
            ? _value.placeId
            : placeId // ignore: cast_nullable_to_non_nullable
                  as String,
        label: null == label
            ? _value.label
            : label // ignore: cast_nullable_to_non_nullable
                  as String,
        latitude: freezed == latitude
            ? _value.latitude
            : latitude // ignore: cast_nullable_to_non_nullable
                  as double?,
        longitude: freezed == longitude
            ? _value.longitude
            : longitude // ignore: cast_nullable_to_non_nullable
                  as double?,
      ),
    );
  }
}

/// @nodoc

@JsonSerializable(explicitToJson: true)
class _$MapPinModelImpl implements _MapPinModel {
  const _$MapPinModelImpl({
    @JsonKey(name: 'place_id') required this.placeId,
    required this.label,
    this.latitude,
    this.longitude,
  });

  factory _$MapPinModelImpl.fromJson(Map<String, dynamic> json) =>
      _$$MapPinModelImplFromJson(json);

  @override
  @JsonKey(name: 'place_id')
  final String placeId;
  @override
  final String label;
  @override
  final double? latitude;
  @override
  final double? longitude;

  @override
  String toString() {
    return 'MapPinModel(placeId: $placeId, label: $label, latitude: $latitude, longitude: $longitude)';
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _$MapPinModelImpl &&
            (identical(other.placeId, placeId) || other.placeId == placeId) &&
            (identical(other.label, label) || other.label == label) &&
            (identical(other.latitude, latitude) ||
                other.latitude == latitude) &&
            (identical(other.longitude, longitude) ||
                other.longitude == longitude));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode =>
      Object.hash(runtimeType, placeId, label, latitude, longitude);

  /// Create a copy of MapPinModel
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  @pragma('vm:prefer-inline')
  _$$MapPinModelImplCopyWith<_$MapPinModelImpl> get copyWith =>
      __$$MapPinModelImplCopyWithImpl<_$MapPinModelImpl>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$$MapPinModelImplToJson(this);
  }
}

abstract class _MapPinModel implements MapPinModel {
  const factory _MapPinModel({
    @JsonKey(name: 'place_id') required final String placeId,
    required final String label,
    final double? latitude,
    final double? longitude,
  }) = _$MapPinModelImpl;

  factory _MapPinModel.fromJson(Map<String, dynamic> json) =
      _$MapPinModelImpl.fromJson;

  @override
  @JsonKey(name: 'place_id')
  String get placeId;
  @override
  String get label;
  @override
  double? get latitude;
  @override
  double? get longitude;

  /// Create a copy of MapPinModel
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  _$$MapPinModelImplCopyWith<_$MapPinModelImpl> get copyWith =>
      throw _privateConstructorUsedError;
}
