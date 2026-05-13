// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'history_turn_model.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

T _$identity<T>(T value) => value;

final _privateConstructorUsedError = UnsupportedError(
  'It seems like you constructed your class using `MyClass._()`. This constructor is only meant to be used by freezed and you are not supposed to need it nor use it.\nPlease check the documentation here for more information: https://github.com/rrousselGit/freezed#adding-getters-and-methods-to-our-models',
);

HistoryTurnModel _$HistoryTurnModelFromJson(Map<String, dynamic> json) {
  return _HistoryTurnModel.fromJson(json);
}

/// @nodoc
mixin _$HistoryTurnModel {
  /// Speaker role: "user" or "assistant".
  String get role => throw _privateConstructorUsedError;

  /// Message content for this turn.
  String get text => throw _privateConstructorUsedError;

  /// Serializes this HistoryTurnModel to a JSON map.
  Map<String, dynamic> toJson() => throw _privateConstructorUsedError;

  /// Create a copy of HistoryTurnModel
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  $HistoryTurnModelCopyWith<HistoryTurnModel> get copyWith =>
      throw _privateConstructorUsedError;
}

/// @nodoc
abstract class $HistoryTurnModelCopyWith<$Res> {
  factory $HistoryTurnModelCopyWith(
    HistoryTurnModel value,
    $Res Function(HistoryTurnModel) then,
  ) = _$HistoryTurnModelCopyWithImpl<$Res, HistoryTurnModel>;
  @useResult
  $Res call({String role, String text});
}

/// @nodoc
class _$HistoryTurnModelCopyWithImpl<$Res, $Val extends HistoryTurnModel>
    implements $HistoryTurnModelCopyWith<$Res> {
  _$HistoryTurnModelCopyWithImpl(this._value, this._then);

  // ignore: unused_field
  final $Val _value;
  // ignore: unused_field
  final $Res Function($Val) _then;

  /// Create a copy of HistoryTurnModel
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? role = null, Object? text = null}) {
    return _then(
      _value.copyWith(
            role: null == role
                ? _value.role
                : role // ignore: cast_nullable_to_non_nullable
                      as String,
            text: null == text
                ? _value.text
                : text // ignore: cast_nullable_to_non_nullable
                      as String,
          )
          as $Val,
    );
  }
}

/// @nodoc
abstract class _$$HistoryTurnModelImplCopyWith<$Res>
    implements $HistoryTurnModelCopyWith<$Res> {
  factory _$$HistoryTurnModelImplCopyWith(
    _$HistoryTurnModelImpl value,
    $Res Function(_$HistoryTurnModelImpl) then,
  ) = __$$HistoryTurnModelImplCopyWithImpl<$Res>;
  @override
  @useResult
  $Res call({String role, String text});
}

/// @nodoc
class __$$HistoryTurnModelImplCopyWithImpl<$Res>
    extends _$HistoryTurnModelCopyWithImpl<$Res, _$HistoryTurnModelImpl>
    implements _$$HistoryTurnModelImplCopyWith<$Res> {
  __$$HistoryTurnModelImplCopyWithImpl(
    _$HistoryTurnModelImpl _value,
    $Res Function(_$HistoryTurnModelImpl) _then,
  ) : super(_value, _then);

  /// Create a copy of HistoryTurnModel
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? role = null, Object? text = null}) {
    return _then(
      _$HistoryTurnModelImpl(
        role: null == role
            ? _value.role
            : role // ignore: cast_nullable_to_non_nullable
                  as String,
        text: null == text
            ? _value.text
            : text // ignore: cast_nullable_to_non_nullable
                  as String,
      ),
    );
  }
}

/// @nodoc
@JsonSerializable()
class _$HistoryTurnModelImpl implements _HistoryTurnModel {
  const _$HistoryTurnModelImpl({required this.role, required this.text});

  factory _$HistoryTurnModelImpl.fromJson(Map<String, dynamic> json) =>
      _$$HistoryTurnModelImplFromJson(json);

  /// Speaker role: "user" or "assistant".
  @override
  final String role;

  /// Message content for this turn.
  @override
  final String text;

  @override
  String toString() {
    return 'HistoryTurnModel(role: $role, text: $text)';
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _$HistoryTurnModelImpl &&
            (identical(other.role, role) || other.role == role) &&
            (identical(other.text, text) || other.text == text));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode => Object.hash(runtimeType, role, text);

  /// Create a copy of HistoryTurnModel
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  @pragma('vm:prefer-inline')
  _$$HistoryTurnModelImplCopyWith<_$HistoryTurnModelImpl> get copyWith =>
      __$$HistoryTurnModelImplCopyWithImpl<_$HistoryTurnModelImpl>(
        this,
        _$identity,
      );

  @override
  Map<String, dynamic> toJson() {
    return _$$HistoryTurnModelImplToJson(this);
  }
}

abstract class _HistoryTurnModel implements HistoryTurnModel {
  const factory _HistoryTurnModel({
    required final String role,
    required final String text,
  }) = _$HistoryTurnModelImpl;

  factory _HistoryTurnModel.fromJson(Map<String, dynamic> json) =
      _$HistoryTurnModelImpl.fromJson;

  /// Speaker role: "user" or "assistant".
  @override
  String get role;

  /// Message content for this turn.
  @override
  String get text;

  /// Create a copy of HistoryTurnModel
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  _$$HistoryTurnModelImplCopyWith<_$HistoryTurnModelImpl> get copyWith =>
      throw _privateConstructorUsedError;
}
