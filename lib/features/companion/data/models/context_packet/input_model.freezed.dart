// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'input_model.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

T _$identity<T>(T value) => value;

final _privateConstructorUsedError = UnsupportedError(
  'It seems like you constructed your class using `MyClass._()`. This constructor is only meant to be used by freezed and you are not supposed to need it nor use it.\nPlease check the documentation here for more information: https://github.com/rrousselGit/freezed#adding-getters-and-methods-to-our-models',
);

InputModel _$InputModelFromJson(Map<String, dynamic> json) {
  return _InputModel.fromJson(json);
}

/// @nodoc
mixin _$InputModel {
  /// Interaction modality: "voice" | "text" | "ar_tap" | "auto".
  String get modality => throw _privateConstructorUsedError;

  /// Transcribed or typed text from the user.
  String get text => throw _privateConstructorUsedError;

  /// BCP-47 language code of the input text. Defaults to English.
  String get language => throw _privateConstructorUsedError;

  /// Google Places ID for the mentioned place, if any.
  /// Allows the backend to fetch place details directly.
  @JsonKey(name: 'place_id')
  String? get placeId => throw _privateConstructorUsedError;

  /// Serializes this InputModel to a JSON map.
  Map<String, dynamic> toJson() => throw _privateConstructorUsedError;

  /// Create a copy of InputModel
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  $InputModelCopyWith<InputModel> get copyWith =>
      throw _privateConstructorUsedError;
}

/// @nodoc
abstract class $InputModelCopyWith<$Res> {
  factory $InputModelCopyWith(
    InputModel value,
    $Res Function(InputModel) then,
  ) = _$InputModelCopyWithImpl<$Res, InputModel>;
  @useResult
  $Res call({
    String modality,
    String text,
    String language,
    @JsonKey(name: 'place_id') String? placeId,
  });
}

/// @nodoc
class _$InputModelCopyWithImpl<$Res, $Val extends InputModel>
    implements $InputModelCopyWith<$Res> {
  _$InputModelCopyWithImpl(this._value, this._then);

  // ignore: unused_field
  final $Val _value;
  // ignore: unused_field
  final $Res Function($Val) _then;

  /// Create a copy of InputModel
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? modality = null,
    Object? text = null,
    Object? language = null,
    Object? placeId = freezed,
  }) {
    return _then(
      _value.copyWith(
            modality: null == modality
                ? _value.modality
                : modality // ignore: cast_nullable_to_non_nullable
                      as String,
            text: null == text
                ? _value.text
                : text // ignore: cast_nullable_to_non_nullable
                      as String,
            language: null == language
                ? _value.language
                : language // ignore: cast_nullable_to_non_nullable
                      as String,
            placeId: freezed == placeId
                ? _value.placeId
                : placeId // ignore: cast_nullable_to_non_nullable
                      as String?,
          )
          as $Val,
    );
  }
}

/// @nodoc
abstract class _$$InputModelImplCopyWith<$Res>
    implements $InputModelCopyWith<$Res> {
  factory _$$InputModelImplCopyWith(
    _$InputModelImpl value,
    $Res Function(_$InputModelImpl) then,
  ) = __$$InputModelImplCopyWithImpl<$Res>;
  @override
  @useResult
  $Res call({
    String modality,
    String text,
    String language,
    @JsonKey(name: 'place_id') String? placeId,
  });
}

/// @nodoc
class __$$InputModelImplCopyWithImpl<$Res>
    extends _$InputModelCopyWithImpl<$Res, _$InputModelImpl>
    implements _$$InputModelImplCopyWith<$Res> {
  __$$InputModelImplCopyWithImpl(
    _$InputModelImpl _value,
    $Res Function(_$InputModelImpl) _then,
  ) : super(_value, _then);

  /// Create a copy of InputModel
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? modality = null,
    Object? text = null,
    Object? language = null,
    Object? placeId = freezed,
  }) {
    return _then(
      _$InputModelImpl(
        modality: null == modality
            ? _value.modality
            : modality // ignore: cast_nullable_to_non_nullable
                  as String,
        text: null == text
            ? _value.text
            : text // ignore: cast_nullable_to_non_nullable
                  as String,
        language: null == language
            ? _value.language
            : language // ignore: cast_nullable_to_non_nullable
                  as String,
        placeId: freezed == placeId
            ? _value.placeId
            : placeId // ignore: cast_nullable_to_non_nullable
                  as String?,
      ),
    );
  }
}

/// @nodoc
@JsonSerializable()
class _$InputModelImpl implements _InputModel {
  const _$InputModelImpl({
    required this.modality,
    required this.text,
    this.language = 'en',
    @JsonKey(name: 'place_id') this.placeId,
  });

  factory _$InputModelImpl.fromJson(Map<String, dynamic> json) =>
      _$$InputModelImplFromJson(json);

  /// Interaction modality: "voice" | "text" | "ar_tap" | "auto".
  @override
  final String modality;

  /// Transcribed or typed text from the user.
  @override
  final String text;

  /// BCP-47 language code of the input text. Defaults to English.
  @override
  @JsonKey()
  final String language;

  /// Google Places ID for the mentioned place, if any.
  /// Allows the backend to fetch place details directly.
  @override
  @JsonKey(name: 'place_id')
  final String? placeId;

  @override
  String toString() {
    return 'InputModel(modality: $modality, text: $text, language: $language, placeId: $placeId)';
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _$InputModelImpl &&
            (identical(other.modality, modality) ||
                other.modality == modality) &&
            (identical(other.text, text) || other.text == text) &&
            (identical(other.language, language) ||
                other.language == language) &&
            (identical(other.placeId, placeId) || other.placeId == placeId));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode =>
      Object.hash(runtimeType, modality, text, language, placeId);

  /// Create a copy of InputModel
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  @pragma('vm:prefer-inline')
  _$$InputModelImplCopyWith<_$InputModelImpl> get copyWith =>
      __$$InputModelImplCopyWithImpl<_$InputModelImpl>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$$InputModelImplToJson(this);
  }
}

abstract class _InputModel implements InputModel {
  const factory _InputModel({
    required final String modality,
    required final String text,
    final String language,
    @JsonKey(name: 'place_id') final String? placeId,
  }) = _$InputModelImpl;

  factory _InputModel.fromJson(Map<String, dynamic> json) =
      _$InputModelImpl.fromJson;

  /// Interaction modality: "voice" | "text" | "ar_tap" | "auto".
  @override
  String get modality;

  /// Transcribed or typed text from the user.
  @override
  String get text;

  /// BCP-47 language code of the input text. Defaults to English.
  @override
  String get language;

  /// Google Places ID for the mentioned place, if any.
  /// Allows the backend to fetch place details directly.
  @override
  @JsonKey(name: 'place_id')
  String? get placeId;

  /// Create a copy of InputModel
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  _$$InputModelImplCopyWith<_$InputModelImpl> get copyWith =>
      throw _privateConstructorUsedError;
}
