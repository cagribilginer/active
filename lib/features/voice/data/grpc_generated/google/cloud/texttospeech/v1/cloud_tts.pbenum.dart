// This is a generated file - do not edit.
//
// Generated from google/cloud/texttospeech/v1/cloud_tts.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:core' as $core;

import 'package:protobuf/protobuf.dart' as $pb;

/// Gender of the voice as described in
/// [SSML voice element](https://www.w3.org/TR/speech-synthesis11/#edef_voice).
class SsmlVoiceGender extends $pb.ProtobufEnum {
  /// An unspecified gender.
  /// In VoiceSelectionParams, this means that the client doesn't care which
  /// gender the selected voice will have. In the Voice field of
  /// ListVoicesResponse, this may mean that the voice doesn't fit any of the
  /// other categories in this enum, or that the gender of the voice isn't known.
  static const SsmlVoiceGender SSML_VOICE_GENDER_UNSPECIFIED =
      SsmlVoiceGender._(
          0, _omitEnumNames ? '' : 'SSML_VOICE_GENDER_UNSPECIFIED');

  /// A male voice.
  static const SsmlVoiceGender MALE =
      SsmlVoiceGender._(1, _omitEnumNames ? '' : 'MALE');

  /// A female voice.
  static const SsmlVoiceGender FEMALE =
      SsmlVoiceGender._(2, _omitEnumNames ? '' : 'FEMALE');

  /// A gender-neutral voice. This voice is not yet supported.
  static const SsmlVoiceGender NEUTRAL =
      SsmlVoiceGender._(3, _omitEnumNames ? '' : 'NEUTRAL');

  static const $core.List<SsmlVoiceGender> values = <SsmlVoiceGender>[
    SSML_VOICE_GENDER_UNSPECIFIED,
    MALE,
    FEMALE,
    NEUTRAL,
  ];

  static final $core.List<SsmlVoiceGender?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static SsmlVoiceGender? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const SsmlVoiceGender._(super.value, super.name);
}

/// Configuration to set up audio encoder. The encoding determines the output
/// audio format that we'd like.
class AudioEncoding extends $pb.ProtobufEnum {
  /// Not specified. Only used by GenerateVoiceCloningKey. Otherwise, will return
  /// result
  /// [google.rpc.Code.INVALID_ARGUMENT][google.rpc.Code.INVALID_ARGUMENT].
  static const AudioEncoding AUDIO_ENCODING_UNSPECIFIED =
      AudioEncoding._(0, _omitEnumNames ? '' : 'AUDIO_ENCODING_UNSPECIFIED');

  /// Uncompressed 16-bit signed little-endian samples (Linear PCM).
  /// Audio content returned as LINEAR16 also contains a WAV header.
  static const AudioEncoding LINEAR16 =
      AudioEncoding._(1, _omitEnumNames ? '' : 'LINEAR16');

  /// MP3 audio at 32kbps.
  static const AudioEncoding MP3 =
      AudioEncoding._(2, _omitEnumNames ? '' : 'MP3');

  /// Opus encoded audio wrapped in an ogg container. The result is a
  /// file which can be played natively on Android, and in browsers (at least
  /// Chrome and Firefox). The quality of the encoding is considerably higher
  /// than MP3 while using approximately the same bitrate.
  static const AudioEncoding OGG_OPUS =
      AudioEncoding._(3, _omitEnumNames ? '' : 'OGG_OPUS');

  /// 8-bit samples that compand 14-bit audio samples using G.711 PCMU/mu-law.
  /// Audio content returned as MULAW also contains a WAV header.
  static const AudioEncoding MULAW =
      AudioEncoding._(5, _omitEnumNames ? '' : 'MULAW');

  /// 8-bit samples that compand 14-bit audio samples using G.711 PCMU/A-law.
  /// Audio content returned as ALAW also contains a WAV header.
  static const AudioEncoding ALAW =
      AudioEncoding._(6, _omitEnumNames ? '' : 'ALAW');

  /// Uncompressed 16-bit signed little-endian samples (Linear PCM).
  /// Note that as opposed to LINEAR16, audio won't be wrapped in a WAV (or
  /// any other) header.
  static const AudioEncoding PCM =
      AudioEncoding._(7, _omitEnumNames ? '' : 'PCM');

  /// M4A audio.
  static const AudioEncoding M4A =
      AudioEncoding._(8, _omitEnumNames ? '' : 'M4A');

  static const $core.List<AudioEncoding> values = <AudioEncoding>[
    AUDIO_ENCODING_UNSPECIFIED,
    LINEAR16,
    MP3,
    OGG_OPUS,
    MULAW,
    ALAW,
    PCM,
    M4A,
  ];

  static final $core.List<AudioEncoding?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 8);
  static AudioEncoding? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const AudioEncoding._(super.value, super.name);
}

/// Harm categories that will block the content.
class AdvancedVoiceOptions_HarmCategory extends $pb.ProtobufEnum {
  /// Default value. This value is unused.
  static const AdvancedVoiceOptions_HarmCategory HARM_CATEGORY_UNSPECIFIED =
      AdvancedVoiceOptions_HarmCategory._(
          0, _omitEnumNames ? '' : 'HARM_CATEGORY_UNSPECIFIED');

  /// Content that promotes violence or incites hatred against individuals or
  /// groups based on certain attributes.
  static const AdvancedVoiceOptions_HarmCategory HARM_CATEGORY_HATE_SPEECH =
      AdvancedVoiceOptions_HarmCategory._(
          1, _omitEnumNames ? '' : 'HARM_CATEGORY_HATE_SPEECH');

  /// Content that promotes, facilitates, or enables dangerous activities.
  static const AdvancedVoiceOptions_HarmCategory
      HARM_CATEGORY_DANGEROUS_CONTENT = AdvancedVoiceOptions_HarmCategory._(
          2, _omitEnumNames ? '' : 'HARM_CATEGORY_DANGEROUS_CONTENT');

  /// Abusive, threatening, or content intended to bully, torment, or ridicule.
  static const AdvancedVoiceOptions_HarmCategory HARM_CATEGORY_HARASSMENT =
      AdvancedVoiceOptions_HarmCategory._(
          3, _omitEnumNames ? '' : 'HARM_CATEGORY_HARASSMENT');

  /// Content that contains sexually explicit material.
  static const AdvancedVoiceOptions_HarmCategory
      HARM_CATEGORY_SEXUALLY_EXPLICIT = AdvancedVoiceOptions_HarmCategory._(
          4, _omitEnumNames ? '' : 'HARM_CATEGORY_SEXUALLY_EXPLICIT');

  static const $core.List<AdvancedVoiceOptions_HarmCategory> values =
      <AdvancedVoiceOptions_HarmCategory>[
    HARM_CATEGORY_UNSPECIFIED,
    HARM_CATEGORY_HATE_SPEECH,
    HARM_CATEGORY_DANGEROUS_CONTENT,
    HARM_CATEGORY_HARASSMENT,
    HARM_CATEGORY_SEXUALLY_EXPLICIT,
  ];

  static final $core.List<AdvancedVoiceOptions_HarmCategory?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 4);
  static AdvancedVoiceOptions_HarmCategory? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const AdvancedVoiceOptions_HarmCategory._(super.value, super.name);
}

/// Harm block thresholds for the safety settings.
class AdvancedVoiceOptions_HarmBlockThreshold extends $pb.ProtobufEnum {
  /// The harm block threshold is unspecified.
  static const AdvancedVoiceOptions_HarmBlockThreshold
      HARM_BLOCK_THRESHOLD_UNSPECIFIED =
      AdvancedVoiceOptions_HarmBlockThreshold._(
          0, _omitEnumNames ? '' : 'HARM_BLOCK_THRESHOLD_UNSPECIFIED');

  /// Block content with a low harm probability or higher.
  static const AdvancedVoiceOptions_HarmBlockThreshold BLOCK_LOW_AND_ABOVE =
      AdvancedVoiceOptions_HarmBlockThreshold._(
          1, _omitEnumNames ? '' : 'BLOCK_LOW_AND_ABOVE');

  /// Block content with a medium harm probability or higher.
  static const AdvancedVoiceOptions_HarmBlockThreshold BLOCK_MEDIUM_AND_ABOVE =
      AdvancedVoiceOptions_HarmBlockThreshold._(
          2, _omitEnumNames ? '' : 'BLOCK_MEDIUM_AND_ABOVE');

  /// Block content with a high harm probability.
  static const AdvancedVoiceOptions_HarmBlockThreshold BLOCK_ONLY_HIGH =
      AdvancedVoiceOptions_HarmBlockThreshold._(
          3, _omitEnumNames ? '' : 'BLOCK_ONLY_HIGH');

  /// Do not block any content, regardless of its harm probability.
  static const AdvancedVoiceOptions_HarmBlockThreshold BLOCK_NONE =
      AdvancedVoiceOptions_HarmBlockThreshold._(
          4, _omitEnumNames ? '' : 'BLOCK_NONE');

  /// Turn off the safety filter entirely.
  static const AdvancedVoiceOptions_HarmBlockThreshold OFF =
      AdvancedVoiceOptions_HarmBlockThreshold._(5, _omitEnumNames ? '' : 'OFF');

  static const $core.List<AdvancedVoiceOptions_HarmBlockThreshold> values =
      <AdvancedVoiceOptions_HarmBlockThreshold>[
    HARM_BLOCK_THRESHOLD_UNSPECIFIED,
    BLOCK_LOW_AND_ABOVE,
    BLOCK_MEDIUM_AND_ABOVE,
    BLOCK_ONLY_HIGH,
    BLOCK_NONE,
    OFF,
  ];

  static final $core.List<AdvancedVoiceOptions_HarmBlockThreshold?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 5);
  static AdvancedVoiceOptions_HarmBlockThreshold? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const AdvancedVoiceOptions_HarmBlockThreshold._(super.value, super.name);
}

/// The phonetic encoding of the phrase.
class CustomPronunciationParams_PhoneticEncoding extends $pb.ProtobufEnum {
  /// Not specified.
  static const CustomPronunciationParams_PhoneticEncoding
      PHONETIC_ENCODING_UNSPECIFIED =
      CustomPronunciationParams_PhoneticEncoding._(
          0, _omitEnumNames ? '' : 'PHONETIC_ENCODING_UNSPECIFIED');

  /// IPA, such as apple -> ˈæpəl.
  /// https://en.wikipedia.org/wiki/International_Phonetic_Alphabet
  static const CustomPronunciationParams_PhoneticEncoding
      PHONETIC_ENCODING_IPA = CustomPronunciationParams_PhoneticEncoding._(
          1, _omitEnumNames ? '' : 'PHONETIC_ENCODING_IPA');

  /// X-SAMPA, such as apple -> "{p@l".
  /// https://en.wikipedia.org/wiki/X-SAMPA
  static const CustomPronunciationParams_PhoneticEncoding
      PHONETIC_ENCODING_X_SAMPA = CustomPronunciationParams_PhoneticEncoding._(
          2, _omitEnumNames ? '' : 'PHONETIC_ENCODING_X_SAMPA');

  /// For reading-to-pron conversion to work well, the `pronunciation` field
  ///  should only contain Kanji, Hiragana, and Katakana.
  ///
  /// The pronunciation can also contain pitch accents.
  /// The start of a pitch phrase is specified with `^` and the down-pitch
  /// position is specified with `!`, for example:
  ///
  ///     phrase:端  pronunciation:^はし
  ///     phrase:箸  pronunciation:^は!し
  ///     phrase:橋  pronunciation:^はし!
  ///
  /// We currently only support the Tokyo dialect, which allows at most one
  /// down-pitch per phrase (i.e. at most one `!` between `^`).
  static const CustomPronunciationParams_PhoneticEncoding
      PHONETIC_ENCODING_JAPANESE_YOMIGANA =
      CustomPronunciationParams_PhoneticEncoding._(
          3, _omitEnumNames ? '' : 'PHONETIC_ENCODING_JAPANESE_YOMIGANA');

  /// Used to specify pronunciations for Mandarin words. See
  /// https://en.wikipedia.org/wiki/Pinyin.
  ///
  /// For example: 朝阳, the pronunciation is "chao2 yang2". The number
  /// represents the tone, and there is a space between syllables. Neutral
  /// tones are represented by 5, for example 孩子 "hai2 zi5".
  static const CustomPronunciationParams_PhoneticEncoding
      PHONETIC_ENCODING_PINYIN = CustomPronunciationParams_PhoneticEncoding._(
          4, _omitEnumNames ? '' : 'PHONETIC_ENCODING_PINYIN');

  static const $core.List<CustomPronunciationParams_PhoneticEncoding> values =
      <CustomPronunciationParams_PhoneticEncoding>[
    PHONETIC_ENCODING_UNSPECIFIED,
    PHONETIC_ENCODING_IPA,
    PHONETIC_ENCODING_X_SAMPA,
    PHONETIC_ENCODING_JAPANESE_YOMIGANA,
    PHONETIC_ENCODING_PINYIN,
  ];

  static final $core.List<CustomPronunciationParams_PhoneticEncoding?>
      _byValue = $pb.ProtobufEnum.$_initByValueList(values, 4);
  static CustomPronunciationParams_PhoneticEncoding? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const CustomPronunciationParams_PhoneticEncoding._(super.value, super.name);
}

/// Deprecated. The usage of the synthesized audio. Usage does not affect
/// billing.
class CustomVoiceParams_ReportedUsage extends $pb.ProtobufEnum {
  /// Request with reported usage unspecified will be rejected.
  static const CustomVoiceParams_ReportedUsage REPORTED_USAGE_UNSPECIFIED =
      CustomVoiceParams_ReportedUsage._(
          0, _omitEnumNames ? '' : 'REPORTED_USAGE_UNSPECIFIED');

  /// For scenarios where the synthesized audio is not downloadable and can
  /// only be used once. For example, real-time request in IVR system.
  static const CustomVoiceParams_ReportedUsage REALTIME =
      CustomVoiceParams_ReportedUsage._(1, _omitEnumNames ? '' : 'REALTIME');

  /// For scenarios where the synthesized audio is downloadable and can be
  /// reused. For example, the synthesized audio is downloaded, stored in
  /// customer service system and played repeatedly.
  static const CustomVoiceParams_ReportedUsage OFFLINE =
      CustomVoiceParams_ReportedUsage._(2, _omitEnumNames ? '' : 'OFFLINE');

  static const $core.List<CustomVoiceParams_ReportedUsage> values =
      <CustomVoiceParams_ReportedUsage>[
    REPORTED_USAGE_UNSPECIFIED,
    REALTIME,
    OFFLINE,
  ];

  static final $core.List<CustomVoiceParams_ReportedUsage?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static CustomVoiceParams_ReportedUsage? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const CustomVoiceParams_ReportedUsage._(super.value, super.name);
}

const $core.bool _omitEnumNames =
    $core.bool.fromEnvironment('protobuf.omit_enum_names');
