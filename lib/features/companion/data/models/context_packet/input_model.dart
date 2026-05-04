import 'package:freezed_annotation/freezed_annotation.dart';

part 'input_model.freezed.dart';
part 'input_model.g.dart';

/// Describes how the user sent this request.
@freezed
class InputModel with _$InputModel {
  const factory InputModel({
    /// Interaction modality: "voice" | "text" | "ar_tap" | "auto".
    required String modality,

    /// Transcribed or typed text from the user.
    required String text,

    /// BCP-47 language code of the input text. Defaults to English.
    @Default('en') String language,

    /// Google Places ID for the mentioned place, if any.
    /// Allows the backend to fetch place details directly.
    @JsonKey(name: 'place_id') String? placeId,
  }) = _InputModel;

  factory InputModel.fromJson(Map<String, dynamic> json) =>
      _$InputModelFromJson(json);
}
