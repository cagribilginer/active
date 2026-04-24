// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'preferences_model.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

T _$identity<T>(T value) => value;

final _privateConstructorUsedError = UnsupportedError(
  'It seems like you constructed your class using `MyClass._()`. This constructor is only meant to be used by freezed and you are not supposed to need it nor use it.\nPlease check the documentation here for more information: https://github.com/rrousselGit/freezed#adding-getters-and-methods-to-our-models',
);

PreferencesModel _$PreferencesModelFromJson(Map<String, dynamic> json) {
  return _PreferencesModel.fromJson(json);
}

/// @nodoc
mixin _$PreferencesModel {
  /// Topics or place types the user enjoys, e.g. ["history", "food"].
  List<String> get interests => throw _privateConstructorUsedError;

  /// Topics or place types the user wants to avoid, e.g. ["crowds"].
  List<String> get avoidances => throw _privateConstructorUsedError;

  /// Desired travel tempo: "slow" | "moderate" | "fast".
  String get pace => throw _privateConstructorUsedError;

  /// Serializes this PreferencesModel to a JSON map.
  Map<String, dynamic> toJson() => throw _privateConstructorUsedError;

  /// Create a copy of PreferencesModel
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  $PreferencesModelCopyWith<PreferencesModel> get copyWith =>
      throw _privateConstructorUsedError;
}

/// @nodoc
abstract class $PreferencesModelCopyWith<$Res> {
  factory $PreferencesModelCopyWith(
    PreferencesModel value,
    $Res Function(PreferencesModel) then,
  ) = _$PreferencesModelCopyWithImpl<$Res, PreferencesModel>;
  @useResult
  $Res call({List<String> interests, List<String> avoidances, String pace});
}

/// @nodoc
class _$PreferencesModelCopyWithImpl<$Res, $Val extends PreferencesModel>
    implements $PreferencesModelCopyWith<$Res> {
  _$PreferencesModelCopyWithImpl(this._value, this._then);

  // ignore: unused_field
  final $Val _value;
  // ignore: unused_field
  final $Res Function($Val) _then;

  /// Create a copy of PreferencesModel
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? interests = null,
    Object? avoidances = null,
    Object? pace = null,
  }) {
    return _then(
      _value.copyWith(
            interests: null == interests
                ? _value.interests
                : interests // ignore: cast_nullable_to_non_nullable
                      as List<String>,
            avoidances: null == avoidances
                ? _value.avoidances
                : avoidances // ignore: cast_nullable_to_non_nullable
                      as List<String>,
            pace: null == pace
                ? _value.pace
                : pace // ignore: cast_nullable_to_non_nullable
                      as String,
          )
          as $Val,
    );
  }
}

/// @nodoc
abstract class _$$PreferencesModelImplCopyWith<$Res>
    implements $PreferencesModelCopyWith<$Res> {
  factory _$$PreferencesModelImplCopyWith(
    _$PreferencesModelImpl value,
    $Res Function(_$PreferencesModelImpl) then,
  ) = __$$PreferencesModelImplCopyWithImpl<$Res>;
  @override
  @useResult
  $Res call({List<String> interests, List<String> avoidances, String pace});
}

/// @nodoc
class __$$PreferencesModelImplCopyWithImpl<$Res>
    extends _$PreferencesModelCopyWithImpl<$Res, _$PreferencesModelImpl>
    implements _$$PreferencesModelImplCopyWith<$Res> {
  __$$PreferencesModelImplCopyWithImpl(
    _$PreferencesModelImpl _value,
    $Res Function(_$PreferencesModelImpl) _then,
  ) : super(_value, _then);

  /// Create a copy of PreferencesModel
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? interests = null,
    Object? avoidances = null,
    Object? pace = null,
  }) {
    return _then(
      _$PreferencesModelImpl(
        interests: null == interests
            ? _value._interests
            : interests // ignore: cast_nullable_to_non_nullable
                  as List<String>,
        avoidances: null == avoidances
            ? _value._avoidances
            : avoidances // ignore: cast_nullable_to_non_nullable
                  as List<String>,
        pace: null == pace
            ? _value.pace
            : pace // ignore: cast_nullable_to_non_nullable
                  as String,
      ),
    );
  }
}

/// @nodoc
@JsonSerializable()
class _$PreferencesModelImpl implements _PreferencesModel {
  const _$PreferencesModelImpl({
    required final List<String> interests,
    required final List<String> avoidances,
    required this.pace,
  }) : _interests = interests,
       _avoidances = avoidances;

  factory _$PreferencesModelImpl.fromJson(Map<String, dynamic> json) =>
      _$$PreferencesModelImplFromJson(json);

  /// Topics or place types the user enjoys, e.g. ["history", "food"].
  final List<String> _interests;

  /// Topics or place types the user enjoys, e.g. ["history", "food"].
  @override
  List<String> get interests {
    if (_interests is EqualUnmodifiableListView) return _interests;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_interests);
  }

  /// Topics or place types the user wants to avoid, e.g. ["crowds"].
  final List<String> _avoidances;

  /// Topics or place types the user wants to avoid, e.g. ["crowds"].
  @override
  List<String> get avoidances {
    if (_avoidances is EqualUnmodifiableListView) return _avoidances;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_avoidances);
  }

  /// Desired travel tempo: "slow" | "moderate" | "fast".
  @override
  final String pace;

  @override
  String toString() {
    return 'PreferencesModel(interests: $interests, avoidances: $avoidances, pace: $pace)';
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _$PreferencesModelImpl &&
            const DeepCollectionEquality().equals(
              other._interests,
              _interests,
            ) &&
            const DeepCollectionEquality().equals(
              other._avoidances,
              _avoidances,
            ) &&
            (identical(other.pace, pace) || other.pace == pace));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode => Object.hash(
    runtimeType,
    const DeepCollectionEquality().hash(_interests),
    const DeepCollectionEquality().hash(_avoidances),
    pace,
  );

  /// Create a copy of PreferencesModel
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  @pragma('vm:prefer-inline')
  _$$PreferencesModelImplCopyWith<_$PreferencesModelImpl> get copyWith =>
      __$$PreferencesModelImplCopyWithImpl<_$PreferencesModelImpl>(
        this,
        _$identity,
      );

  @override
  Map<String, dynamic> toJson() {
    return _$$PreferencesModelImplToJson(this);
  }
}

abstract class _PreferencesModel implements PreferencesModel {
  const factory _PreferencesModel({
    required final List<String> interests,
    required final List<String> avoidances,
    required final String pace,
  }) = _$PreferencesModelImpl;

  factory _PreferencesModel.fromJson(Map<String, dynamic> json) =
      _$PreferencesModelImpl.fromJson;

  /// Topics or place types the user enjoys, e.g. ["history", "food"].
  @override
  List<String> get interests;

  /// Topics or place types the user wants to avoid, e.g. ["crowds"].
  @override
  List<String> get avoidances;

  /// Desired travel tempo: "slow" | "moderate" | "fast".
  @override
  String get pace;

  /// Create a copy of PreferencesModel
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  _$$PreferencesModelImplCopyWith<_$PreferencesModelImpl> get copyWith =>
      throw _privateConstructorUsedError;
}
