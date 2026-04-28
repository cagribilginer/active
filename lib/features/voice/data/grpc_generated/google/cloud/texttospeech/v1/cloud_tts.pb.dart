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

import 'cloud_tts.pbenum.dart';

export 'package:protobuf/protobuf.dart' show GeneratedMessageGenericExtensions;

export 'cloud_tts.pbenum.dart';

/// The top-level message sent by the client for the `ListVoices` method.
class ListVoicesRequest extends $pb.GeneratedMessage {
  factory ListVoicesRequest({
    $core.String? languageCode,
  }) {
    final result = create();
    if (languageCode != null) result.languageCode = languageCode;
    return result;
  }

  ListVoicesRequest._();

  factory ListVoicesRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ListVoicesRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListVoicesRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'google.cloud.texttospeech.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'languageCode')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListVoicesRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListVoicesRequest copyWith(void Function(ListVoicesRequest) updates) =>
      super.copyWith((message) => updates(message as ListVoicesRequest))
          as ListVoicesRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ListVoicesRequest create() => ListVoicesRequest._();
  @$core.override
  ListVoicesRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ListVoicesRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListVoicesRequest>(create);
  static ListVoicesRequest? _defaultInstance;

  /// Optional. Recommended.
  /// [BCP-47](https://www.rfc-editor.org/rfc/bcp/bcp47.txt) language tag.
  /// If not specified, the API will return all supported voices.
  /// If specified, the ListVoices call will only return voices that can be used
  /// to synthesize this language_code. For example, if you specify `"en-NZ"`,
  /// all `"en-NZ"` voices will be returned. If you specify `"no"`, both
  /// `"no-\*"` (Norwegian) and `"nb-\*"` (Norwegian Bokmal) voices will be
  /// returned.
  @$pb.TagNumber(1)
  $core.String get languageCode => $_getSZ(0);
  @$pb.TagNumber(1)
  set languageCode($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasLanguageCode() => $_has(0);
  @$pb.TagNumber(1)
  void clearLanguageCode() => $_clearField(1);
}

/// The message returned to the client by the `ListVoices` method.
class ListVoicesResponse extends $pb.GeneratedMessage {
  factory ListVoicesResponse({
    $core.Iterable<Voice>? voices,
  }) {
    final result = create();
    if (voices != null) result.voices.addAll(voices);
    return result;
  }

  ListVoicesResponse._();

  factory ListVoicesResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ListVoicesResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListVoicesResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'google.cloud.texttospeech.v1'),
      createEmptyInstance: create)
    ..pPM<Voice>(1, _omitFieldNames ? '' : 'voices', subBuilder: Voice.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListVoicesResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListVoicesResponse copyWith(void Function(ListVoicesResponse) updates) =>
      super.copyWith((message) => updates(message as ListVoicesResponse))
          as ListVoicesResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ListVoicesResponse create() => ListVoicesResponse._();
  @$core.override
  ListVoicesResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ListVoicesResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListVoicesResponse>(create);
  static ListVoicesResponse? _defaultInstance;

  /// The list of voices.
  @$pb.TagNumber(1)
  $pb.PbList<Voice> get voices => $_getList(0);
}

/// Description of a voice supported by the TTS service.
class Voice extends $pb.GeneratedMessage {
  factory Voice({
    $core.Iterable<$core.String>? languageCodes,
    $core.String? name,
    SsmlVoiceGender? ssmlGender,
    $core.int? naturalSampleRateHertz,
  }) {
    final result = create();
    if (languageCodes != null) result.languageCodes.addAll(languageCodes);
    if (name != null) result.name = name;
    if (ssmlGender != null) result.ssmlGender = ssmlGender;
    if (naturalSampleRateHertz != null)
      result.naturalSampleRateHertz = naturalSampleRateHertz;
    return result;
  }

  Voice._();

  factory Voice.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory Voice.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Voice',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'google.cloud.texttospeech.v1'),
      createEmptyInstance: create)
    ..pPS(1, _omitFieldNames ? '' : 'languageCodes')
    ..aOS(2, _omitFieldNames ? '' : 'name')
    ..aE<SsmlVoiceGender>(3, _omitFieldNames ? '' : 'ssmlGender',
        enumValues: SsmlVoiceGender.values)
    ..aI(4, _omitFieldNames ? '' : 'naturalSampleRateHertz')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Voice clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Voice copyWith(void Function(Voice) updates) =>
      super.copyWith((message) => updates(message as Voice)) as Voice;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static Voice create() => Voice._();
  @$core.override
  Voice createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static Voice getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<Voice>(create);
  static Voice? _defaultInstance;

  /// The languages that this voice supports, expressed as
  /// [BCP-47](https://www.rfc-editor.org/rfc/bcp/bcp47.txt) language tags (e.g.
  /// "en-US", "es-419", "cmn-tw").
  @$pb.TagNumber(1)
  $pb.PbList<$core.String> get languageCodes => $_getList(0);

  /// The name of this voice.  Each distinct voice has a unique name.
  @$pb.TagNumber(2)
  $core.String get name => $_getSZ(1);
  @$pb.TagNumber(2)
  set name($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasName() => $_has(1);
  @$pb.TagNumber(2)
  void clearName() => $_clearField(2);

  /// The gender of this voice.
  @$pb.TagNumber(3)
  SsmlVoiceGender get ssmlGender => $_getN(2);
  @$pb.TagNumber(3)
  set ssmlGender(SsmlVoiceGender value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasSsmlGender() => $_has(2);
  @$pb.TagNumber(3)
  void clearSsmlGender() => $_clearField(3);

  /// The natural sample rate (in hertz) for this voice.
  @$pb.TagNumber(4)
  $core.int get naturalSampleRateHertz => $_getIZ(3);
  @$pb.TagNumber(4)
  set naturalSampleRateHertz($core.int value) => $_setSignedInt32(3, value);
  @$pb.TagNumber(4)
  $core.bool hasNaturalSampleRateHertz() => $_has(3);
  @$pb.TagNumber(4)
  void clearNaturalSampleRateHertz() => $_clearField(4);
}

/// Safety setting for a single harm category.
class AdvancedVoiceOptions_SafetySetting extends $pb.GeneratedMessage {
  factory AdvancedVoiceOptions_SafetySetting({
    AdvancedVoiceOptions_HarmCategory? category,
    AdvancedVoiceOptions_HarmBlockThreshold? threshold,
  }) {
    final result = create();
    if (category != null) result.category = category;
    if (threshold != null) result.threshold = threshold;
    return result;
  }

  AdvancedVoiceOptions_SafetySetting._();

  factory AdvancedVoiceOptions_SafetySetting.fromBuffer(
          $core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory AdvancedVoiceOptions_SafetySetting.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'AdvancedVoiceOptions.SafetySetting',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'google.cloud.texttospeech.v1'),
      createEmptyInstance: create)
    ..aE<AdvancedVoiceOptions_HarmCategory>(
        1, _omitFieldNames ? '' : 'category',
        enumValues: AdvancedVoiceOptions_HarmCategory.values)
    ..aE<AdvancedVoiceOptions_HarmBlockThreshold>(
        2, _omitFieldNames ? '' : 'threshold',
        enumValues: AdvancedVoiceOptions_HarmBlockThreshold.values)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AdvancedVoiceOptions_SafetySetting clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AdvancedVoiceOptions_SafetySetting copyWith(
          void Function(AdvancedVoiceOptions_SafetySetting) updates) =>
      super.copyWith((message) =>
              updates(message as AdvancedVoiceOptions_SafetySetting))
          as AdvancedVoiceOptions_SafetySetting;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static AdvancedVoiceOptions_SafetySetting create() =>
      AdvancedVoiceOptions_SafetySetting._();
  @$core.override
  AdvancedVoiceOptions_SafetySetting createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static AdvancedVoiceOptions_SafetySetting getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<AdvancedVoiceOptions_SafetySetting>(
          create);
  static AdvancedVoiceOptions_SafetySetting? _defaultInstance;

  /// The harm category to apply the safety setting to.
  @$pb.TagNumber(1)
  AdvancedVoiceOptions_HarmCategory get category => $_getN(0);
  @$pb.TagNumber(1)
  set category(AdvancedVoiceOptions_HarmCategory value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasCategory() => $_has(0);
  @$pb.TagNumber(1)
  void clearCategory() => $_clearField(1);

  /// The harm block threshold for the safety setting.
  @$pb.TagNumber(2)
  AdvancedVoiceOptions_HarmBlockThreshold get threshold => $_getN(1);
  @$pb.TagNumber(2)
  set threshold(AdvancedVoiceOptions_HarmBlockThreshold value) =>
      $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasThreshold() => $_has(1);
  @$pb.TagNumber(2)
  void clearThreshold() => $_clearField(2);
}

/// Safety settings for the request.
class AdvancedVoiceOptions_SafetySettings extends $pb.GeneratedMessage {
  factory AdvancedVoiceOptions_SafetySettings({
    $core.Iterable<AdvancedVoiceOptions_SafetySetting>? settings,
  }) {
    final result = create();
    if (settings != null) result.settings.addAll(settings);
    return result;
  }

  AdvancedVoiceOptions_SafetySettings._();

  factory AdvancedVoiceOptions_SafetySettings.fromBuffer(
          $core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory AdvancedVoiceOptions_SafetySettings.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'AdvancedVoiceOptions.SafetySettings',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'google.cloud.texttospeech.v1'),
      createEmptyInstance: create)
    ..pPM<AdvancedVoiceOptions_SafetySetting>(
        1, _omitFieldNames ? '' : 'settings',
        subBuilder: AdvancedVoiceOptions_SafetySetting.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AdvancedVoiceOptions_SafetySettings clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AdvancedVoiceOptions_SafetySettings copyWith(
          void Function(AdvancedVoiceOptions_SafetySettings) updates) =>
      super.copyWith((message) =>
              updates(message as AdvancedVoiceOptions_SafetySettings))
          as AdvancedVoiceOptions_SafetySettings;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static AdvancedVoiceOptions_SafetySettings create() =>
      AdvancedVoiceOptions_SafetySettings._();
  @$core.override
  AdvancedVoiceOptions_SafetySettings createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static AdvancedVoiceOptions_SafetySettings getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<
          AdvancedVoiceOptions_SafetySettings>(create);
  static AdvancedVoiceOptions_SafetySettings? _defaultInstance;

  /// The safety settings for the request.
  @$pb.TagNumber(1)
  $pb.PbList<AdvancedVoiceOptions_SafetySetting> get settings => $_getList(0);
}

/// Used for advanced voice options.
class AdvancedVoiceOptions extends $pb.GeneratedMessage {
  factory AdvancedVoiceOptions({
    $core.bool? lowLatencyJourneySynthesis,
    $core.bool? enableTextnorm,
    @$core.Deprecated('This field is deprecated.')
    $core.bool? relaxSafetyFilters,
    AdvancedVoiceOptions_SafetySettings? safetySettings,
  }) {
    final result = create();
    if (lowLatencyJourneySynthesis != null)
      result.lowLatencyJourneySynthesis = lowLatencyJourneySynthesis;
    if (enableTextnorm != null) result.enableTextnorm = enableTextnorm;
    if (relaxSafetyFilters != null)
      result.relaxSafetyFilters = relaxSafetyFilters;
    if (safetySettings != null) result.safetySettings = safetySettings;
    return result;
  }

  AdvancedVoiceOptions._();

  factory AdvancedVoiceOptions.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory AdvancedVoiceOptions.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'AdvancedVoiceOptions',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'google.cloud.texttospeech.v1'),
      createEmptyInstance: create)
    ..aOB(1, _omitFieldNames ? '' : 'lowLatencyJourneySynthesis')
    ..aOB(2, _omitFieldNames ? '' : 'enableTextnorm')
    ..aOB(8, _omitFieldNames ? '' : 'relaxSafetyFilters')
    ..aOM<AdvancedVoiceOptions_SafetySettings>(
        9, _omitFieldNames ? '' : 'safetySettings',
        subBuilder: AdvancedVoiceOptions_SafetySettings.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AdvancedVoiceOptions clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AdvancedVoiceOptions copyWith(void Function(AdvancedVoiceOptions) updates) =>
      super.copyWith((message) => updates(message as AdvancedVoiceOptions))
          as AdvancedVoiceOptions;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static AdvancedVoiceOptions create() => AdvancedVoiceOptions._();
  @$core.override
  AdvancedVoiceOptions createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static AdvancedVoiceOptions getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<AdvancedVoiceOptions>(create);
  static AdvancedVoiceOptions? _defaultInstance;

  /// Only for Journey voices. If false, the synthesis is context aware
  /// and has a higher latency.
  @$pb.TagNumber(1)
  $core.bool get lowLatencyJourneySynthesis => $_getBF(0);
  @$pb.TagNumber(1)
  set lowLatencyJourneySynthesis($core.bool value) => $_setBool(0, value);
  @$pb.TagNumber(1)
  $core.bool hasLowLatencyJourneySynthesis() => $_has(0);
  @$pb.TagNumber(1)
  void clearLowLatencyJourneySynthesis() => $_clearField(1);

  /// Optional. If true, textnorm will be applied to text input. This feature is
  /// enabled by default. Only applies for Gemini TTS.
  @$pb.TagNumber(2)
  $core.bool get enableTextnorm => $_getBF(1);
  @$pb.TagNumber(2)
  set enableTextnorm($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasEnableTextnorm() => $_has(1);
  @$pb.TagNumber(2)
  void clearEnableTextnorm() => $_clearField(2);

  /// Optional. Input only. Deprecated, use safety_settings instead.
  /// If true, relaxes safety filters for Gemini TTS.
  @$core.Deprecated('This field is deprecated.')
  @$pb.TagNumber(8)
  $core.bool get relaxSafetyFilters => $_getBF(2);
  @$core.Deprecated('This field is deprecated.')
  @$pb.TagNumber(8)
  set relaxSafetyFilters($core.bool value) => $_setBool(2, value);
  @$core.Deprecated('This field is deprecated.')
  @$pb.TagNumber(8)
  $core.bool hasRelaxSafetyFilters() => $_has(2);
  @$core.Deprecated('This field is deprecated.')
  @$pb.TagNumber(8)
  void clearRelaxSafetyFilters() => $_clearField(8);

  /// Optional. Input only. This applies to Gemini TTS only. If set, the category
  /// specified in the safety setting will be blocked if the harm probability is
  /// above the threshold. Otherwise, the safety filter will be disabled by
  /// default.
  @$pb.TagNumber(9)
  AdvancedVoiceOptions_SafetySettings get safetySettings => $_getN(3);
  @$pb.TagNumber(9)
  set safetySettings(AdvancedVoiceOptions_SafetySettings value) =>
      $_setField(9, value);
  @$pb.TagNumber(9)
  $core.bool hasSafetySettings() => $_has(3);
  @$pb.TagNumber(9)
  void clearSafetySettings() => $_clearField(9);
  @$pb.TagNumber(9)
  AdvancedVoiceOptions_SafetySettings ensureSafetySettings() => $_ensure(3);
}

/// The top-level message sent by the client for the `SynthesizeSpeech` method.
class SynthesizeSpeechRequest extends $pb.GeneratedMessage {
  factory SynthesizeSpeechRequest({
    SynthesisInput? input,
    VoiceSelectionParams? voice,
    AudioConfig? audioConfig,
    AdvancedVoiceOptions? advancedVoiceOptions,
  }) {
    final result = create();
    if (input != null) result.input = input;
    if (voice != null) result.voice = voice;
    if (audioConfig != null) result.audioConfig = audioConfig;
    if (advancedVoiceOptions != null)
      result.advancedVoiceOptions = advancedVoiceOptions;
    return result;
  }

  SynthesizeSpeechRequest._();

  factory SynthesizeSpeechRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory SynthesizeSpeechRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SynthesizeSpeechRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'google.cloud.texttospeech.v1'),
      createEmptyInstance: create)
    ..aOM<SynthesisInput>(1, _omitFieldNames ? '' : 'input',
        subBuilder: SynthesisInput.create)
    ..aOM<VoiceSelectionParams>(2, _omitFieldNames ? '' : 'voice',
        subBuilder: VoiceSelectionParams.create)
    ..aOM<AudioConfig>(3, _omitFieldNames ? '' : 'audioConfig',
        subBuilder: AudioConfig.create)
    ..aOM<AdvancedVoiceOptions>(
        8, _omitFieldNames ? '' : 'advancedVoiceOptions',
        subBuilder: AdvancedVoiceOptions.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SynthesizeSpeechRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SynthesizeSpeechRequest copyWith(
          void Function(SynthesizeSpeechRequest) updates) =>
      super.copyWith((message) => updates(message as SynthesizeSpeechRequest))
          as SynthesizeSpeechRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static SynthesizeSpeechRequest create() => SynthesizeSpeechRequest._();
  @$core.override
  SynthesizeSpeechRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static SynthesizeSpeechRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SynthesizeSpeechRequest>(create);
  static SynthesizeSpeechRequest? _defaultInstance;

  /// Required. The Synthesizer requires either plain text or SSML as input.
  @$pb.TagNumber(1)
  SynthesisInput get input => $_getN(0);
  @$pb.TagNumber(1)
  set input(SynthesisInput value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasInput() => $_has(0);
  @$pb.TagNumber(1)
  void clearInput() => $_clearField(1);
  @$pb.TagNumber(1)
  SynthesisInput ensureInput() => $_ensure(0);

  /// Required. The desired voice of the synthesized audio.
  @$pb.TagNumber(2)
  VoiceSelectionParams get voice => $_getN(1);
  @$pb.TagNumber(2)
  set voice(VoiceSelectionParams value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasVoice() => $_has(1);
  @$pb.TagNumber(2)
  void clearVoice() => $_clearField(2);
  @$pb.TagNumber(2)
  VoiceSelectionParams ensureVoice() => $_ensure(1);

  /// Required. The configuration of the synthesized audio.
  @$pb.TagNumber(3)
  AudioConfig get audioConfig => $_getN(2);
  @$pb.TagNumber(3)
  set audioConfig(AudioConfig value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasAudioConfig() => $_has(2);
  @$pb.TagNumber(3)
  void clearAudioConfig() => $_clearField(3);
  @$pb.TagNumber(3)
  AudioConfig ensureAudioConfig() => $_ensure(2);

  /// Optional. Advanced voice options.
  @$pb.TagNumber(8)
  AdvancedVoiceOptions get advancedVoiceOptions => $_getN(3);
  @$pb.TagNumber(8)
  set advancedVoiceOptions(AdvancedVoiceOptions value) => $_setField(8, value);
  @$pb.TagNumber(8)
  $core.bool hasAdvancedVoiceOptions() => $_has(3);
  @$pb.TagNumber(8)
  void clearAdvancedVoiceOptions() => $_clearField(8);
  @$pb.TagNumber(8)
  AdvancedVoiceOptions ensureAdvancedVoiceOptions() => $_ensure(3);
}

/// Pronunciation customization for a phrase.
class CustomPronunciationParams extends $pb.GeneratedMessage {
  factory CustomPronunciationParams({
    $core.String? phrase,
    CustomPronunciationParams_PhoneticEncoding? phoneticEncoding,
    $core.String? pronunciation,
  }) {
    final result = create();
    if (phrase != null) result.phrase = phrase;
    if (phoneticEncoding != null) result.phoneticEncoding = phoneticEncoding;
    if (pronunciation != null) result.pronunciation = pronunciation;
    return result;
  }

  CustomPronunciationParams._();

  factory CustomPronunciationParams.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory CustomPronunciationParams.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CustomPronunciationParams',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'google.cloud.texttospeech.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'phrase')
    ..aE<CustomPronunciationParams_PhoneticEncoding>(
        2, _omitFieldNames ? '' : 'phoneticEncoding',
        enumValues: CustomPronunciationParams_PhoneticEncoding.values)
    ..aOS(3, _omitFieldNames ? '' : 'pronunciation')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CustomPronunciationParams clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CustomPronunciationParams copyWith(
          void Function(CustomPronunciationParams) updates) =>
      super.copyWith((message) => updates(message as CustomPronunciationParams))
          as CustomPronunciationParams;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static CustomPronunciationParams create() => CustomPronunciationParams._();
  @$core.override
  CustomPronunciationParams createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static CustomPronunciationParams getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CustomPronunciationParams>(create);
  static CustomPronunciationParams? _defaultInstance;

  /// The phrase to which the customization is applied.
  /// The phrase can be multiple words, such as proper nouns, but shouldn't span
  /// the length of the sentence.
  @$pb.TagNumber(1)
  $core.String get phrase => $_getSZ(0);
  @$pb.TagNumber(1)
  set phrase($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPhrase() => $_has(0);
  @$pb.TagNumber(1)
  void clearPhrase() => $_clearField(1);

  /// The phonetic encoding of the phrase.
  @$pb.TagNumber(2)
  CustomPronunciationParams_PhoneticEncoding get phoneticEncoding => $_getN(1);
  @$pb.TagNumber(2)
  set phoneticEncoding(CustomPronunciationParams_PhoneticEncoding value) =>
      $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasPhoneticEncoding() => $_has(1);
  @$pb.TagNumber(2)
  void clearPhoneticEncoding() => $_clearField(2);

  /// The pronunciation of the phrase. This must be in the phonetic encoding
  /// specified above.
  @$pb.TagNumber(3)
  $core.String get pronunciation => $_getSZ(2);
  @$pb.TagNumber(3)
  set pronunciation($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasPronunciation() => $_has(2);
  @$pb.TagNumber(3)
  void clearPronunciation() => $_clearField(3);
}

/// A collection of pronunciation customizations.
class CustomPronunciations extends $pb.GeneratedMessage {
  factory CustomPronunciations({
    $core.Iterable<CustomPronunciationParams>? pronunciations,
  }) {
    final result = create();
    if (pronunciations != null) result.pronunciations.addAll(pronunciations);
    return result;
  }

  CustomPronunciations._();

  factory CustomPronunciations.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory CustomPronunciations.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CustomPronunciations',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'google.cloud.texttospeech.v1'),
      createEmptyInstance: create)
    ..pPM<CustomPronunciationParams>(1, _omitFieldNames ? '' : 'pronunciations',
        subBuilder: CustomPronunciationParams.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CustomPronunciations clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CustomPronunciations copyWith(void Function(CustomPronunciations) updates) =>
      super.copyWith((message) => updates(message as CustomPronunciations))
          as CustomPronunciations;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static CustomPronunciations create() => CustomPronunciations._();
  @$core.override
  CustomPronunciations createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static CustomPronunciations getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CustomPronunciations>(create);
  static CustomPronunciations? _defaultInstance;

  /// The pronunciation customizations are applied.
  @$pb.TagNumber(1)
  $pb.PbList<CustomPronunciationParams> get pronunciations => $_getList(0);
}

/// A multi-speaker turn.
class MultiSpeakerMarkup_Turn extends $pb.GeneratedMessage {
  factory MultiSpeakerMarkup_Turn({
    $core.String? speaker,
    $core.String? text,
  }) {
    final result = create();
    if (speaker != null) result.speaker = speaker;
    if (text != null) result.text = text;
    return result;
  }

  MultiSpeakerMarkup_Turn._();

  factory MultiSpeakerMarkup_Turn.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory MultiSpeakerMarkup_Turn.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MultiSpeakerMarkup.Turn',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'google.cloud.texttospeech.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'speaker')
    ..aOS(2, _omitFieldNames ? '' : 'text')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MultiSpeakerMarkup_Turn clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MultiSpeakerMarkup_Turn copyWith(
          void Function(MultiSpeakerMarkup_Turn) updates) =>
      super.copyWith((message) => updates(message as MultiSpeakerMarkup_Turn))
          as MultiSpeakerMarkup_Turn;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static MultiSpeakerMarkup_Turn create() => MultiSpeakerMarkup_Turn._();
  @$core.override
  MultiSpeakerMarkup_Turn createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static MultiSpeakerMarkup_Turn getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<MultiSpeakerMarkup_Turn>(create);
  static MultiSpeakerMarkup_Turn? _defaultInstance;

  /// Required. The speaker of the turn, for example, 'O' or 'Q'. Please refer
  /// to documentation for available speakers.
  @$pb.TagNumber(1)
  $core.String get speaker => $_getSZ(0);
  @$pb.TagNumber(1)
  set speaker($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSpeaker() => $_has(0);
  @$pb.TagNumber(1)
  void clearSpeaker() => $_clearField(1);

  /// Required. The text to speak.
  @$pb.TagNumber(2)
  $core.String get text => $_getSZ(1);
  @$pb.TagNumber(2)
  set text($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasText() => $_has(1);
  @$pb.TagNumber(2)
  void clearText() => $_clearField(2);
}

/// A collection of turns for multi-speaker synthesis.
class MultiSpeakerMarkup extends $pb.GeneratedMessage {
  factory MultiSpeakerMarkup({
    $core.Iterable<MultiSpeakerMarkup_Turn>? turns,
  }) {
    final result = create();
    if (turns != null) result.turns.addAll(turns);
    return result;
  }

  MultiSpeakerMarkup._();

  factory MultiSpeakerMarkup.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory MultiSpeakerMarkup.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MultiSpeakerMarkup',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'google.cloud.texttospeech.v1'),
      createEmptyInstance: create)
    ..pPM<MultiSpeakerMarkup_Turn>(1, _omitFieldNames ? '' : 'turns',
        subBuilder: MultiSpeakerMarkup_Turn.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MultiSpeakerMarkup clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MultiSpeakerMarkup copyWith(void Function(MultiSpeakerMarkup) updates) =>
      super.copyWith((message) => updates(message as MultiSpeakerMarkup))
          as MultiSpeakerMarkup;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static MultiSpeakerMarkup create() => MultiSpeakerMarkup._();
  @$core.override
  MultiSpeakerMarkup createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static MultiSpeakerMarkup getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<MultiSpeakerMarkup>(create);
  static MultiSpeakerMarkup? _defaultInstance;

  /// Required. Speaker turns.
  @$pb.TagNumber(1)
  $pb.PbList<MultiSpeakerMarkup_Turn> get turns => $_getList(0);
}

/// Configuration for a single speaker in a Gemini TTS multi-speaker setup.
/// Enables dialogue between two speakers.
class MultispeakerPrebuiltVoice extends $pb.GeneratedMessage {
  factory MultispeakerPrebuiltVoice({
    $core.String? speakerAlias,
    $core.String? speakerId,
  }) {
    final result = create();
    if (speakerAlias != null) result.speakerAlias = speakerAlias;
    if (speakerId != null) result.speakerId = speakerId;
    return result;
  }

  MultispeakerPrebuiltVoice._();

  factory MultispeakerPrebuiltVoice.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory MultispeakerPrebuiltVoice.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MultispeakerPrebuiltVoice',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'google.cloud.texttospeech.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'speakerAlias')
    ..aOS(2, _omitFieldNames ? '' : 'speakerId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MultispeakerPrebuiltVoice clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MultispeakerPrebuiltVoice copyWith(
          void Function(MultispeakerPrebuiltVoice) updates) =>
      super.copyWith((message) => updates(message as MultispeakerPrebuiltVoice))
          as MultispeakerPrebuiltVoice;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static MultispeakerPrebuiltVoice create() => MultispeakerPrebuiltVoice._();
  @$core.override
  MultispeakerPrebuiltVoice createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static MultispeakerPrebuiltVoice getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<MultispeakerPrebuiltVoice>(create);
  static MultispeakerPrebuiltVoice? _defaultInstance;

  /// Required. The speaker alias of the voice. This is the user-chosen speaker
  /// name that is used in the multispeaker text input, such as "Speaker1".
  @$pb.TagNumber(1)
  $core.String get speakerAlias => $_getSZ(0);
  @$pb.TagNumber(1)
  set speakerAlias($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSpeakerAlias() => $_has(0);
  @$pb.TagNumber(1)
  void clearSpeakerAlias() => $_clearField(1);

  /// Required. The speaker ID of the voice. See
  /// https://cloud.google.com/text-to-speech/docs/gemini-tts#voice_options
  /// for available values.
  @$pb.TagNumber(2)
  $core.String get speakerId => $_getSZ(1);
  @$pb.TagNumber(2)
  set speakerId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasSpeakerId() => $_has(1);
  @$pb.TagNumber(2)
  void clearSpeakerId() => $_clearField(2);
}

/// Configuration for a multi-speaker text-to-speech setup. Enables the use of up
/// to two distinct voices in a single synthesis request.
class MultiSpeakerVoiceConfig extends $pb.GeneratedMessage {
  factory MultiSpeakerVoiceConfig({
    $core.Iterable<MultispeakerPrebuiltVoice>? speakerVoiceConfigs,
  }) {
    final result = create();
    if (speakerVoiceConfigs != null)
      result.speakerVoiceConfigs.addAll(speakerVoiceConfigs);
    return result;
  }

  MultiSpeakerVoiceConfig._();

  factory MultiSpeakerVoiceConfig.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory MultiSpeakerVoiceConfig.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MultiSpeakerVoiceConfig',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'google.cloud.texttospeech.v1'),
      createEmptyInstance: create)
    ..pPM<MultispeakerPrebuiltVoice>(
        2, _omitFieldNames ? '' : 'speakerVoiceConfigs',
        subBuilder: MultispeakerPrebuiltVoice.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MultiSpeakerVoiceConfig clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MultiSpeakerVoiceConfig copyWith(
          void Function(MultiSpeakerVoiceConfig) updates) =>
      super.copyWith((message) => updates(message as MultiSpeakerVoiceConfig))
          as MultiSpeakerVoiceConfig;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static MultiSpeakerVoiceConfig create() => MultiSpeakerVoiceConfig._();
  @$core.override
  MultiSpeakerVoiceConfig createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static MultiSpeakerVoiceConfig getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<MultiSpeakerVoiceConfig>(create);
  static MultiSpeakerVoiceConfig? _defaultInstance;

  /// Required. A list of configurations for the voices of the speakers. Exactly
  /// two speaker voice configurations must be provided.
  @$pb.TagNumber(2)
  $pb.PbList<MultispeakerPrebuiltVoice> get speakerVoiceConfigs => $_getList(0);
}

enum SynthesisInput_InputSource {
  text,
  ssml,
  multiSpeakerMarkup,
  markup,
  notSet
}

/// Contains text input to be synthesized. Either `text` or `ssml` must be
/// supplied. Supplying both or neither returns
/// [google.rpc.Code.INVALID_ARGUMENT][google.rpc.Code.INVALID_ARGUMENT]. The
/// input size is limited to 5000 bytes.
class SynthesisInput extends $pb.GeneratedMessage {
  factory SynthesisInput({
    $core.String? text,
    $core.String? ssml,
    CustomPronunciations? customPronunciations,
    MultiSpeakerMarkup? multiSpeakerMarkup,
    $core.String? markup,
    $core.String? prompt,
  }) {
    final result = create();
    if (text != null) result.text = text;
    if (ssml != null) result.ssml = ssml;
    if (customPronunciations != null)
      result.customPronunciations = customPronunciations;
    if (multiSpeakerMarkup != null)
      result.multiSpeakerMarkup = multiSpeakerMarkup;
    if (markup != null) result.markup = markup;
    if (prompt != null) result.prompt = prompt;
    return result;
  }

  SynthesisInput._();

  factory SynthesisInput.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory SynthesisInput.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, SynthesisInput_InputSource>
      _SynthesisInput_InputSourceByTag = {
    1: SynthesisInput_InputSource.text,
    2: SynthesisInput_InputSource.ssml,
    4: SynthesisInput_InputSource.multiSpeakerMarkup,
    5: SynthesisInput_InputSource.markup,
    0: SynthesisInput_InputSource.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SynthesisInput',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'google.cloud.texttospeech.v1'),
      createEmptyInstance: create)
    ..oo(0, [1, 2, 4, 5])
    ..aOS(1, _omitFieldNames ? '' : 'text')
    ..aOS(2, _omitFieldNames ? '' : 'ssml')
    ..aOM<CustomPronunciations>(
        3, _omitFieldNames ? '' : 'customPronunciations',
        subBuilder: CustomPronunciations.create)
    ..aOM<MultiSpeakerMarkup>(4, _omitFieldNames ? '' : 'multiSpeakerMarkup',
        subBuilder: MultiSpeakerMarkup.create)
    ..aOS(5, _omitFieldNames ? '' : 'markup')
    ..aOS(6, _omitFieldNames ? '' : 'prompt')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SynthesisInput clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SynthesisInput copyWith(void Function(SynthesisInput) updates) =>
      super.copyWith((message) => updates(message as SynthesisInput))
          as SynthesisInput;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static SynthesisInput create() => SynthesisInput._();
  @$core.override
  SynthesisInput createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static SynthesisInput getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SynthesisInput>(create);
  static SynthesisInput? _defaultInstance;

  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  @$pb.TagNumber(4)
  @$pb.TagNumber(5)
  SynthesisInput_InputSource whichInputSource() =>
      _SynthesisInput_InputSourceByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  @$pb.TagNumber(4)
  @$pb.TagNumber(5)
  void clearInputSource() => $_clearField($_whichOneof(0));

  /// The raw text to be synthesized.
  @$pb.TagNumber(1)
  $core.String get text => $_getSZ(0);
  @$pb.TagNumber(1)
  set text($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasText() => $_has(0);
  @$pb.TagNumber(1)
  void clearText() => $_clearField(1);

  /// The SSML document to be synthesized. The SSML document must be valid
  /// and well-formed. Otherwise the RPC will fail and return
  /// [google.rpc.Code.INVALID_ARGUMENT][google.rpc.Code.INVALID_ARGUMENT]. For
  /// more information, see
  /// [SSML](https://cloud.google.com/text-to-speech/docs/ssml).
  @$pb.TagNumber(2)
  $core.String get ssml => $_getSZ(1);
  @$pb.TagNumber(2)
  set ssml($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasSsml() => $_has(1);
  @$pb.TagNumber(2)
  void clearSsml() => $_clearField(2);

  /// Optional. The pronunciation customizations are applied to the input. If
  /// this is set, the input is synthesized using the given pronunciation
  /// customizations.
  ///
  /// The initial support is for en-us, with plans to expand to other locales in
  /// the future. Instant Clone voices aren't supported.
  ///
  /// In order to customize the pronunciation of a phrase, there must be an exact
  /// match of the phrase in the input types. If using SSML, the phrase must not
  /// be inside a phoneme tag.
  @$pb.TagNumber(3)
  CustomPronunciations get customPronunciations => $_getN(2);
  @$pb.TagNumber(3)
  set customPronunciations(CustomPronunciations value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasCustomPronunciations() => $_has(2);
  @$pb.TagNumber(3)
  void clearCustomPronunciations() => $_clearField(3);
  @$pb.TagNumber(3)
  CustomPronunciations ensureCustomPronunciations() => $_ensure(2);

  /// The multi-speaker input to be synthesized. Only applicable for
  /// multi-speaker synthesis.
  @$pb.TagNumber(4)
  MultiSpeakerMarkup get multiSpeakerMarkup => $_getN(3);
  @$pb.TagNumber(4)
  set multiSpeakerMarkup(MultiSpeakerMarkup value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasMultiSpeakerMarkup() => $_has(3);
  @$pb.TagNumber(4)
  void clearMultiSpeakerMarkup() => $_clearField(4);
  @$pb.TagNumber(4)
  MultiSpeakerMarkup ensureMultiSpeakerMarkup() => $_ensure(3);

  /// Markup for Chirp 3: HD voices specifically. This field may not be used
  /// with any other voices.
  @$pb.TagNumber(5)
  $core.String get markup => $_getSZ(4);
  @$pb.TagNumber(5)
  set markup($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasMarkup() => $_has(4);
  @$pb.TagNumber(5)
  void clearMarkup() => $_clearField(5);

  /// This system instruction is supported only for controllable/promptable voice
  /// models. If this system instruction is used, we pass the unedited text to
  /// Gemini-TTS. Otherwise, a default system instruction is used. AI Studio
  /// calls this system instruction, Style Instructions.
  @$pb.TagNumber(6)
  $core.String get prompt => $_getSZ(5);
  @$pb.TagNumber(6)
  set prompt($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasPrompt() => $_has(5);
  @$pb.TagNumber(6)
  void clearPrompt() => $_clearField(6);
}

/// Description of which voice to use for a synthesis request.
class VoiceSelectionParams extends $pb.GeneratedMessage {
  factory VoiceSelectionParams({
    $core.String? languageCode,
    $core.String? name,
    SsmlVoiceGender? ssmlGender,
    CustomVoiceParams? customVoice,
    VoiceCloneParams? voiceClone,
    $core.String? modelName,
    MultiSpeakerVoiceConfig? multiSpeakerVoiceConfig,
  }) {
    final result = create();
    if (languageCode != null) result.languageCode = languageCode;
    if (name != null) result.name = name;
    if (ssmlGender != null) result.ssmlGender = ssmlGender;
    if (customVoice != null) result.customVoice = customVoice;
    if (voiceClone != null) result.voiceClone = voiceClone;
    if (modelName != null) result.modelName = modelName;
    if (multiSpeakerVoiceConfig != null)
      result.multiSpeakerVoiceConfig = multiSpeakerVoiceConfig;
    return result;
  }

  VoiceSelectionParams._();

  factory VoiceSelectionParams.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory VoiceSelectionParams.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'VoiceSelectionParams',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'google.cloud.texttospeech.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'languageCode')
    ..aOS(2, _omitFieldNames ? '' : 'name')
    ..aE<SsmlVoiceGender>(3, _omitFieldNames ? '' : 'ssmlGender',
        enumValues: SsmlVoiceGender.values)
    ..aOM<CustomVoiceParams>(4, _omitFieldNames ? '' : 'customVoice',
        subBuilder: CustomVoiceParams.create)
    ..aOM<VoiceCloneParams>(5, _omitFieldNames ? '' : 'voiceClone',
        subBuilder: VoiceCloneParams.create)
    ..aOS(6, _omitFieldNames ? '' : 'modelName')
    ..aOM<MultiSpeakerVoiceConfig>(
        7, _omitFieldNames ? '' : 'multiSpeakerVoiceConfig',
        subBuilder: MultiSpeakerVoiceConfig.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  VoiceSelectionParams clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  VoiceSelectionParams copyWith(void Function(VoiceSelectionParams) updates) =>
      super.copyWith((message) => updates(message as VoiceSelectionParams))
          as VoiceSelectionParams;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static VoiceSelectionParams create() => VoiceSelectionParams._();
  @$core.override
  VoiceSelectionParams createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static VoiceSelectionParams getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<VoiceSelectionParams>(create);
  static VoiceSelectionParams? _defaultInstance;

  /// Required. The language (and potentially also the region) of the voice
  /// expressed as a [BCP-47](https://www.rfc-editor.org/rfc/bcp/bcp47.txt)
  /// language tag, e.g. "en-US". This should not include a script tag (e.g. use
  /// "cmn-cn" rather than "cmn-Hant-cn"), because the script will be inferred
  /// from the input provided in the SynthesisInput.  The TTS service
  /// will use this parameter to help choose an appropriate voice.  Note that
  /// the TTS service may choose a voice with a slightly different language code
  /// than the one selected; it may substitute a different region
  /// (e.g. using en-US rather than en-CA if there isn't a Canadian voice
  /// available), or even a different language, e.g. using "nb" (Norwegian
  /// Bokmal) instead of "no" (Norwegian)".
  @$pb.TagNumber(1)
  $core.String get languageCode => $_getSZ(0);
  @$pb.TagNumber(1)
  set languageCode($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasLanguageCode() => $_has(0);
  @$pb.TagNumber(1)
  void clearLanguageCode() => $_clearField(1);

  /// The name of the voice. If both the name and the gender are not set,
  /// the service will choose a voice based on the other parameters such as
  /// language_code.
  @$pb.TagNumber(2)
  $core.String get name => $_getSZ(1);
  @$pb.TagNumber(2)
  set name($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasName() => $_has(1);
  @$pb.TagNumber(2)
  void clearName() => $_clearField(2);

  /// The preferred gender of the voice. If not set, the service will
  /// choose a voice based on the other parameters such as language_code and
  /// name. Note that this is only a preference, not requirement; if a
  /// voice of the appropriate gender is not available, the synthesizer should
  /// substitute a voice with a different gender rather than failing the request.
  @$pb.TagNumber(3)
  SsmlVoiceGender get ssmlGender => $_getN(2);
  @$pb.TagNumber(3)
  set ssmlGender(SsmlVoiceGender value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasSsmlGender() => $_has(2);
  @$pb.TagNumber(3)
  void clearSsmlGender() => $_clearField(3);

  /// The configuration for a custom voice. If [CustomVoiceParams.model] is set,
  /// the service will choose the custom voice matching the specified
  /// configuration.
  @$pb.TagNumber(4)
  CustomVoiceParams get customVoice => $_getN(3);
  @$pb.TagNumber(4)
  set customVoice(CustomVoiceParams value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasCustomVoice() => $_has(3);
  @$pb.TagNumber(4)
  void clearCustomVoice() => $_clearField(4);
  @$pb.TagNumber(4)
  CustomVoiceParams ensureCustomVoice() => $_ensure(3);

  /// Optional. The configuration for a voice clone. If
  /// [VoiceCloneParams.voice_clone_key] is set, the service chooses the voice
  /// clone matching the specified configuration.
  @$pb.TagNumber(5)
  VoiceCloneParams get voiceClone => $_getN(4);
  @$pb.TagNumber(5)
  set voiceClone(VoiceCloneParams value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasVoiceClone() => $_has(4);
  @$pb.TagNumber(5)
  void clearVoiceClone() => $_clearField(5);
  @$pb.TagNumber(5)
  VoiceCloneParams ensureVoiceClone() => $_ensure(4);

  /// Optional. The name of the model. If set, the service will choose the model
  /// matching the specified configuration.
  @$pb.TagNumber(6)
  $core.String get modelName => $_getSZ(5);
  @$pb.TagNumber(6)
  set modelName($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasModelName() => $_has(5);
  @$pb.TagNumber(6)
  void clearModelName() => $_clearField(6);

  /// Optional. The configuration for a Gemini multi-speaker text-to-speech
  /// setup. Enables the use of two distinct voices in a single synthesis
  /// request.
  @$pb.TagNumber(7)
  MultiSpeakerVoiceConfig get multiSpeakerVoiceConfig => $_getN(6);
  @$pb.TagNumber(7)
  set multiSpeakerVoiceConfig(MultiSpeakerVoiceConfig value) =>
      $_setField(7, value);
  @$pb.TagNumber(7)
  $core.bool hasMultiSpeakerVoiceConfig() => $_has(6);
  @$pb.TagNumber(7)
  void clearMultiSpeakerVoiceConfig() => $_clearField(7);
  @$pb.TagNumber(7)
  MultiSpeakerVoiceConfig ensureMultiSpeakerVoiceConfig() => $_ensure(6);
}

/// Description of audio data to be synthesized.
class AudioConfig extends $pb.GeneratedMessage {
  factory AudioConfig({
    AudioEncoding? audioEncoding,
    $core.double? speakingRate,
    $core.double? pitch,
    $core.double? volumeGainDb,
    $core.int? sampleRateHertz,
    $core.Iterable<$core.String>? effectsProfileId,
  }) {
    final result = create();
    if (audioEncoding != null) result.audioEncoding = audioEncoding;
    if (speakingRate != null) result.speakingRate = speakingRate;
    if (pitch != null) result.pitch = pitch;
    if (volumeGainDb != null) result.volumeGainDb = volumeGainDb;
    if (sampleRateHertz != null) result.sampleRateHertz = sampleRateHertz;
    if (effectsProfileId != null)
      result.effectsProfileId.addAll(effectsProfileId);
    return result;
  }

  AudioConfig._();

  factory AudioConfig.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory AudioConfig.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'AudioConfig',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'google.cloud.texttospeech.v1'),
      createEmptyInstance: create)
    ..aE<AudioEncoding>(1, _omitFieldNames ? '' : 'audioEncoding',
        enumValues: AudioEncoding.values)
    ..aD(2, _omitFieldNames ? '' : 'speakingRate')
    ..aD(3, _omitFieldNames ? '' : 'pitch')
    ..aD(4, _omitFieldNames ? '' : 'volumeGainDb')
    ..aI(5, _omitFieldNames ? '' : 'sampleRateHertz')
    ..pPS(6, _omitFieldNames ? '' : 'effectsProfileId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AudioConfig clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AudioConfig copyWith(void Function(AudioConfig) updates) =>
      super.copyWith((message) => updates(message as AudioConfig))
          as AudioConfig;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static AudioConfig create() => AudioConfig._();
  @$core.override
  AudioConfig createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static AudioConfig getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<AudioConfig>(create);
  static AudioConfig? _defaultInstance;

  /// Required. The format of the audio byte stream.
  @$pb.TagNumber(1)
  AudioEncoding get audioEncoding => $_getN(0);
  @$pb.TagNumber(1)
  set audioEncoding(AudioEncoding value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasAudioEncoding() => $_has(0);
  @$pb.TagNumber(1)
  void clearAudioEncoding() => $_clearField(1);

  /// Optional. Input only. Speaking rate/speed, in the range [0.25, 2.0]. 1.0 is
  /// the normal native speed supported by the specific voice. 2.0 is twice as
  /// fast, and 0.5 is half as fast. If unset(0.0), defaults to the native 1.0
  /// speed. Any other values < 0.25 or > 2.0 will return an error.
  @$pb.TagNumber(2)
  $core.double get speakingRate => $_getN(1);
  @$pb.TagNumber(2)
  set speakingRate($core.double value) => $_setDouble(1, value);
  @$pb.TagNumber(2)
  $core.bool hasSpeakingRate() => $_has(1);
  @$pb.TagNumber(2)
  void clearSpeakingRate() => $_clearField(2);

  /// Optional. Input only. Speaking pitch, in the range [-20.0, 20.0]. 20 means
  /// increase 20 semitones from the original pitch. -20 means decrease 20
  /// semitones from the original pitch.
  @$pb.TagNumber(3)
  $core.double get pitch => $_getN(2);
  @$pb.TagNumber(3)
  set pitch($core.double value) => $_setDouble(2, value);
  @$pb.TagNumber(3)
  $core.bool hasPitch() => $_has(2);
  @$pb.TagNumber(3)
  void clearPitch() => $_clearField(3);

  /// Optional. Input only. Volume gain (in dB) of the normal native volume
  /// supported by the specific voice, in the range [-96.0, 16.0]. If unset, or
  /// set to a value of 0.0 (dB), will play at normal native signal amplitude. A
  /// value of -6.0 (dB) will play at approximately half the amplitude of the
  /// normal native signal amplitude. A value of +6.0 (dB) will play at
  /// approximately twice the amplitude of the normal native signal amplitude.
  /// Strongly recommend not to exceed +10 (dB) as there's usually no effective
  /// increase in loudness for any value greater than that.
  @$pb.TagNumber(4)
  $core.double get volumeGainDb => $_getN(3);
  @$pb.TagNumber(4)
  set volumeGainDb($core.double value) => $_setDouble(3, value);
  @$pb.TagNumber(4)
  $core.bool hasVolumeGainDb() => $_has(3);
  @$pb.TagNumber(4)
  void clearVolumeGainDb() => $_clearField(4);

  /// Optional. The synthesis sample rate (in hertz) for this audio. When this is
  /// specified in SynthesizeSpeechRequest, if this is different from the voice's
  /// natural sample rate, then the synthesizer will honor this request by
  /// converting to the desired sample rate (which might result in worse audio
  /// quality), unless the specified sample rate is not supported for the
  /// encoding chosen, in which case it will fail the request and return
  /// [google.rpc.Code.INVALID_ARGUMENT][google.rpc.Code.INVALID_ARGUMENT].
  @$pb.TagNumber(5)
  $core.int get sampleRateHertz => $_getIZ(4);
  @$pb.TagNumber(5)
  set sampleRateHertz($core.int value) => $_setSignedInt32(4, value);
  @$pb.TagNumber(5)
  $core.bool hasSampleRateHertz() => $_has(4);
  @$pb.TagNumber(5)
  void clearSampleRateHertz() => $_clearField(5);

  /// Optional. Input only. An identifier which selects 'audio effects' profiles
  /// that are applied on (post synthesized) text to speech. Effects are applied
  /// on top of each other in the order they are given. See
  /// [audio
  /// profiles](https://cloud.google.com/text-to-speech/docs/audio-profiles) for
  /// current supported profile ids.
  @$pb.TagNumber(6)
  $pb.PbList<$core.String> get effectsProfileId => $_getList(5);
}

/// Description of the custom voice to be synthesized.
class CustomVoiceParams extends $pb.GeneratedMessage {
  factory CustomVoiceParams({
    $core.String? model,
    @$core.Deprecated('This field is deprecated.')
    CustomVoiceParams_ReportedUsage? reportedUsage,
  }) {
    final result = create();
    if (model != null) result.model = model;
    if (reportedUsage != null) result.reportedUsage = reportedUsage;
    return result;
  }

  CustomVoiceParams._();

  factory CustomVoiceParams.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory CustomVoiceParams.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CustomVoiceParams',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'google.cloud.texttospeech.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'model')
    ..aE<CustomVoiceParams_ReportedUsage>(
        3, _omitFieldNames ? '' : 'reportedUsage',
        enumValues: CustomVoiceParams_ReportedUsage.values)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CustomVoiceParams clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CustomVoiceParams copyWith(void Function(CustomVoiceParams) updates) =>
      super.copyWith((message) => updates(message as CustomVoiceParams))
          as CustomVoiceParams;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static CustomVoiceParams create() => CustomVoiceParams._();
  @$core.override
  CustomVoiceParams createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static CustomVoiceParams getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CustomVoiceParams>(create);
  static CustomVoiceParams? _defaultInstance;

  /// Required. The name of the AutoML model that synthesizes the custom voice.
  @$pb.TagNumber(1)
  $core.String get model => $_getSZ(0);
  @$pb.TagNumber(1)
  set model($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasModel() => $_has(0);
  @$pb.TagNumber(1)
  void clearModel() => $_clearField(1);

  /// Optional. Deprecated. The usage of the synthesized audio to be reported.
  @$core.Deprecated('This field is deprecated.')
  @$pb.TagNumber(3)
  CustomVoiceParams_ReportedUsage get reportedUsage => $_getN(1);
  @$core.Deprecated('This field is deprecated.')
  @$pb.TagNumber(3)
  set reportedUsage(CustomVoiceParams_ReportedUsage value) =>
      $_setField(3, value);
  @$core.Deprecated('This field is deprecated.')
  @$pb.TagNumber(3)
  $core.bool hasReportedUsage() => $_has(1);
  @$core.Deprecated('This field is deprecated.')
  @$pb.TagNumber(3)
  void clearReportedUsage() => $_clearField(3);
}

/// The configuration of Voice Clone feature.
class VoiceCloneParams extends $pb.GeneratedMessage {
  factory VoiceCloneParams({
    $core.String? voiceCloningKey,
  }) {
    final result = create();
    if (voiceCloningKey != null) result.voiceCloningKey = voiceCloningKey;
    return result;
  }

  VoiceCloneParams._();

  factory VoiceCloneParams.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory VoiceCloneParams.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'VoiceCloneParams',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'google.cloud.texttospeech.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'voiceCloningKey')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  VoiceCloneParams clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  VoiceCloneParams copyWith(void Function(VoiceCloneParams) updates) =>
      super.copyWith((message) => updates(message as VoiceCloneParams))
          as VoiceCloneParams;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static VoiceCloneParams create() => VoiceCloneParams._();
  @$core.override
  VoiceCloneParams createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static VoiceCloneParams getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<VoiceCloneParams>(create);
  static VoiceCloneParams? _defaultInstance;

  /// Required. Created by GenerateVoiceCloningKey.
  @$pb.TagNumber(1)
  $core.String get voiceCloningKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set voiceCloningKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasVoiceCloningKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearVoiceCloningKey() => $_clearField(1);
}

/// The message returned to the client by the `SynthesizeSpeech` method.
class SynthesizeSpeechResponse extends $pb.GeneratedMessage {
  factory SynthesizeSpeechResponse({
    $core.List<$core.int>? audioContent,
  }) {
    final result = create();
    if (audioContent != null) result.audioContent = audioContent;
    return result;
  }

  SynthesizeSpeechResponse._();

  factory SynthesizeSpeechResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory SynthesizeSpeechResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SynthesizeSpeechResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'google.cloud.texttospeech.v1'),
      createEmptyInstance: create)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'audioContent', $pb.PbFieldType.OY)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SynthesizeSpeechResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SynthesizeSpeechResponse copyWith(
          void Function(SynthesizeSpeechResponse) updates) =>
      super.copyWith((message) => updates(message as SynthesizeSpeechResponse))
          as SynthesizeSpeechResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static SynthesizeSpeechResponse create() => SynthesizeSpeechResponse._();
  @$core.override
  SynthesizeSpeechResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static SynthesizeSpeechResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SynthesizeSpeechResponse>(create);
  static SynthesizeSpeechResponse? _defaultInstance;

  /// The audio data bytes encoded as specified in the request, including the
  /// header for encodings that are wrapped in containers (e.g. MP3, OGG_OPUS).
  /// For LINEAR16 audio, we include the WAV header. Note: as
  /// with all bytes fields, protobuffers use a pure binary representation,
  /// whereas JSON representations use base64.
  @$pb.TagNumber(1)
  $core.List<$core.int> get audioContent => $_getN(0);
  @$pb.TagNumber(1)
  set audioContent($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasAudioContent() => $_has(0);
  @$pb.TagNumber(1)
  void clearAudioContent() => $_clearField(1);
}

/// Description of the desired output audio data.
class StreamingAudioConfig extends $pb.GeneratedMessage {
  factory StreamingAudioConfig({
    AudioEncoding? audioEncoding,
    $core.int? sampleRateHertz,
    $core.double? speakingRate,
  }) {
    final result = create();
    if (audioEncoding != null) result.audioEncoding = audioEncoding;
    if (sampleRateHertz != null) result.sampleRateHertz = sampleRateHertz;
    if (speakingRate != null) result.speakingRate = speakingRate;
    return result;
  }

  StreamingAudioConfig._();

  factory StreamingAudioConfig.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory StreamingAudioConfig.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'StreamingAudioConfig',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'google.cloud.texttospeech.v1'),
      createEmptyInstance: create)
    ..aE<AudioEncoding>(1, _omitFieldNames ? '' : 'audioEncoding',
        enumValues: AudioEncoding.values)
    ..aI(2, _omitFieldNames ? '' : 'sampleRateHertz')
    ..aD(3, _omitFieldNames ? '' : 'speakingRate')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  StreamingAudioConfig clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  StreamingAudioConfig copyWith(void Function(StreamingAudioConfig) updates) =>
      super.copyWith((message) => updates(message as StreamingAudioConfig))
          as StreamingAudioConfig;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static StreamingAudioConfig create() => StreamingAudioConfig._();
  @$core.override
  StreamingAudioConfig createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static StreamingAudioConfig getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<StreamingAudioConfig>(create);
  static StreamingAudioConfig? _defaultInstance;

  /// Required. The format of the audio byte stream.
  /// Streaming supports PCM, ALAW, MULAW and OGG_OPUS. All other encodings
  /// return an error.
  @$pb.TagNumber(1)
  AudioEncoding get audioEncoding => $_getN(0);
  @$pb.TagNumber(1)
  set audioEncoding(AudioEncoding value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasAudioEncoding() => $_has(0);
  @$pb.TagNumber(1)
  void clearAudioEncoding() => $_clearField(1);

  /// Optional. The synthesis sample rate (in hertz) for this audio.
  @$pb.TagNumber(2)
  $core.int get sampleRateHertz => $_getIZ(1);
  @$pb.TagNumber(2)
  set sampleRateHertz($core.int value) => $_setSignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasSampleRateHertz() => $_has(1);
  @$pb.TagNumber(2)
  void clearSampleRateHertz() => $_clearField(2);

  /// Optional. Input only. Speaking rate/speed, in the range [0.25, 2.0]. 1.0 is
  /// the normal native speed supported by the specific voice. 2.0 is twice as
  /// fast, and 0.5 is half as fast. If unset(0.0), defaults to the native 1.0
  /// speed. Any other values < 0.25 or > 2.0 will return an error.
  @$pb.TagNumber(3)
  $core.double get speakingRate => $_getN(2);
  @$pb.TagNumber(3)
  set speakingRate($core.double value) => $_setDouble(2, value);
  @$pb.TagNumber(3)
  $core.bool hasSpeakingRate() => $_has(2);
  @$pb.TagNumber(3)
  void clearSpeakingRate() => $_clearField(3);
}

/// Provides configuration information for the StreamingSynthesize request.
class StreamingSynthesizeConfig extends $pb.GeneratedMessage {
  factory StreamingSynthesizeConfig({
    VoiceSelectionParams? voice,
    StreamingAudioConfig? streamingAudioConfig,
    CustomPronunciations? customPronunciations,
    AdvancedVoiceOptions? advancedVoiceOptions,
  }) {
    final result = create();
    if (voice != null) result.voice = voice;
    if (streamingAudioConfig != null)
      result.streamingAudioConfig = streamingAudioConfig;
    if (customPronunciations != null)
      result.customPronunciations = customPronunciations;
    if (advancedVoiceOptions != null)
      result.advancedVoiceOptions = advancedVoiceOptions;
    return result;
  }

  StreamingSynthesizeConfig._();

  factory StreamingSynthesizeConfig.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory StreamingSynthesizeConfig.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'StreamingSynthesizeConfig',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'google.cloud.texttospeech.v1'),
      createEmptyInstance: create)
    ..aOM<VoiceSelectionParams>(1, _omitFieldNames ? '' : 'voice',
        subBuilder: VoiceSelectionParams.create)
    ..aOM<StreamingAudioConfig>(
        4, _omitFieldNames ? '' : 'streamingAudioConfig',
        subBuilder: StreamingAudioConfig.create)
    ..aOM<CustomPronunciations>(
        5, _omitFieldNames ? '' : 'customPronunciations',
        subBuilder: CustomPronunciations.create)
    ..aOM<AdvancedVoiceOptions>(
        7, _omitFieldNames ? '' : 'advancedVoiceOptions',
        subBuilder: AdvancedVoiceOptions.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  StreamingSynthesizeConfig clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  StreamingSynthesizeConfig copyWith(
          void Function(StreamingSynthesizeConfig) updates) =>
      super.copyWith((message) => updates(message as StreamingSynthesizeConfig))
          as StreamingSynthesizeConfig;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static StreamingSynthesizeConfig create() => StreamingSynthesizeConfig._();
  @$core.override
  StreamingSynthesizeConfig createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static StreamingSynthesizeConfig getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<StreamingSynthesizeConfig>(create);
  static StreamingSynthesizeConfig? _defaultInstance;

  /// Required. The desired voice of the synthesized audio.
  @$pb.TagNumber(1)
  VoiceSelectionParams get voice => $_getN(0);
  @$pb.TagNumber(1)
  set voice(VoiceSelectionParams value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasVoice() => $_has(0);
  @$pb.TagNumber(1)
  void clearVoice() => $_clearField(1);
  @$pb.TagNumber(1)
  VoiceSelectionParams ensureVoice() => $_ensure(0);

  /// Optional. The configuration of the synthesized audio.
  @$pb.TagNumber(4)
  StreamingAudioConfig get streamingAudioConfig => $_getN(1);
  @$pb.TagNumber(4)
  set streamingAudioConfig(StreamingAudioConfig value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasStreamingAudioConfig() => $_has(1);
  @$pb.TagNumber(4)
  void clearStreamingAudioConfig() => $_clearField(4);
  @$pb.TagNumber(4)
  StreamingAudioConfig ensureStreamingAudioConfig() => $_ensure(1);

  /// Optional. The pronunciation customizations are applied to the input. If
  /// this is set, the input is synthesized using the given pronunciation
  /// customizations.
  ///
  /// The initial support is for en-us, with plans to expand to other locales in
  /// the future. Instant Clone voices aren't supported.
  ///
  /// In order to customize the pronunciation of a phrase, there must be an exact
  /// match of the phrase in the input types. If using SSML, the phrase must not
  /// be inside a phoneme tag.
  @$pb.TagNumber(5)
  CustomPronunciations get customPronunciations => $_getN(2);
  @$pb.TagNumber(5)
  set customPronunciations(CustomPronunciations value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasCustomPronunciations() => $_has(2);
  @$pb.TagNumber(5)
  void clearCustomPronunciations() => $_clearField(5);
  @$pb.TagNumber(5)
  CustomPronunciations ensureCustomPronunciations() => $_ensure(2);

  /// Optional. Advanced voice options.
  @$pb.TagNumber(7)
  AdvancedVoiceOptions get advancedVoiceOptions => $_getN(3);
  @$pb.TagNumber(7)
  set advancedVoiceOptions(AdvancedVoiceOptions value) => $_setField(7, value);
  @$pb.TagNumber(7)
  $core.bool hasAdvancedVoiceOptions() => $_has(3);
  @$pb.TagNumber(7)
  void clearAdvancedVoiceOptions() => $_clearField(7);
  @$pb.TagNumber(7)
  AdvancedVoiceOptions ensureAdvancedVoiceOptions() => $_ensure(3);
}

enum StreamingSynthesisInput_InputSource {
  text,
  markup,
  multiSpeakerMarkup,
  notSet
}

/// Input to be synthesized.
class StreamingSynthesisInput extends $pb.GeneratedMessage {
  factory StreamingSynthesisInput({
    $core.String? text,
    $core.String? markup,
    $core.String? prompt,
    MultiSpeakerMarkup? multiSpeakerMarkup,
  }) {
    final result = create();
    if (text != null) result.text = text;
    if (markup != null) result.markup = markup;
    if (prompt != null) result.prompt = prompt;
    if (multiSpeakerMarkup != null)
      result.multiSpeakerMarkup = multiSpeakerMarkup;
    return result;
  }

  StreamingSynthesisInput._();

  factory StreamingSynthesisInput.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory StreamingSynthesisInput.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, StreamingSynthesisInput_InputSource>
      _StreamingSynthesisInput_InputSourceByTag = {
    1: StreamingSynthesisInput_InputSource.text,
    5: StreamingSynthesisInput_InputSource.markup,
    7: StreamingSynthesisInput_InputSource.multiSpeakerMarkup,
    0: StreamingSynthesisInput_InputSource.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'StreamingSynthesisInput',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'google.cloud.texttospeech.v1'),
      createEmptyInstance: create)
    ..oo(0, [1, 5, 7])
    ..aOS(1, _omitFieldNames ? '' : 'text')
    ..aOS(5, _omitFieldNames ? '' : 'markup')
    ..aOS(6, _omitFieldNames ? '' : 'prompt')
    ..aOM<MultiSpeakerMarkup>(7, _omitFieldNames ? '' : 'multiSpeakerMarkup',
        subBuilder: MultiSpeakerMarkup.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  StreamingSynthesisInput clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  StreamingSynthesisInput copyWith(
          void Function(StreamingSynthesisInput) updates) =>
      super.copyWith((message) => updates(message as StreamingSynthesisInput))
          as StreamingSynthesisInput;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static StreamingSynthesisInput create() => StreamingSynthesisInput._();
  @$core.override
  StreamingSynthesisInput createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static StreamingSynthesisInput getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<StreamingSynthesisInput>(create);
  static StreamingSynthesisInput? _defaultInstance;

  @$pb.TagNumber(1)
  @$pb.TagNumber(5)
  @$pb.TagNumber(7)
  StreamingSynthesisInput_InputSource whichInputSource() =>
      _StreamingSynthesisInput_InputSourceByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(1)
  @$pb.TagNumber(5)
  @$pb.TagNumber(7)
  void clearInputSource() => $_clearField($_whichOneof(0));

  /// The raw text to be synthesized. It is recommended that each input
  /// contains complete, terminating sentences, which results in better prosody
  /// in the output audio.
  @$pb.TagNumber(1)
  $core.String get text => $_getSZ(0);
  @$pb.TagNumber(1)
  set text($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasText() => $_has(0);
  @$pb.TagNumber(1)
  void clearText() => $_clearField(1);

  /// Markup for Chirp 3: HD voices specifically. This field may not be used
  /// with any other voices.
  @$pb.TagNumber(5)
  $core.String get markup => $_getSZ(1);
  @$pb.TagNumber(5)
  set markup($core.String value) => $_setString(1, value);
  @$pb.TagNumber(5)
  $core.bool hasMarkup() => $_has(1);
  @$pb.TagNumber(5)
  void clearMarkup() => $_clearField(5);

  /// This is system instruction supported only for controllable voice models.
  @$pb.TagNumber(6)
  $core.String get prompt => $_getSZ(2);
  @$pb.TagNumber(6)
  set prompt($core.String value) => $_setString(2, value);
  @$pb.TagNumber(6)
  $core.bool hasPrompt() => $_has(2);
  @$pb.TagNumber(6)
  void clearPrompt() => $_clearField(6);

  /// Multi-speaker markup for Gemini TTS. This field may not
  /// be used with any other voices.
  @$pb.TagNumber(7)
  MultiSpeakerMarkup get multiSpeakerMarkup => $_getN(3);
  @$pb.TagNumber(7)
  set multiSpeakerMarkup(MultiSpeakerMarkup value) => $_setField(7, value);
  @$pb.TagNumber(7)
  $core.bool hasMultiSpeakerMarkup() => $_has(3);
  @$pb.TagNumber(7)
  void clearMultiSpeakerMarkup() => $_clearField(7);
  @$pb.TagNumber(7)
  MultiSpeakerMarkup ensureMultiSpeakerMarkup() => $_ensure(3);
}

enum StreamingSynthesizeRequest_StreamingRequest {
  streamingConfig,
  input,
  notSet
}

/// Request message for the `StreamingSynthesize` method. Multiple
/// `StreamingSynthesizeRequest` messages are sent in one call.
/// The first message must contain a `streaming_config` that
/// fully specifies the request configuration and must not contain `input`. All
/// subsequent messages must only have `input` set.
class StreamingSynthesizeRequest extends $pb.GeneratedMessage {
  factory StreamingSynthesizeRequest({
    StreamingSynthesizeConfig? streamingConfig,
    StreamingSynthesisInput? input,
  }) {
    final result = create();
    if (streamingConfig != null) result.streamingConfig = streamingConfig;
    if (input != null) result.input = input;
    return result;
  }

  StreamingSynthesizeRequest._();

  factory StreamingSynthesizeRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory StreamingSynthesizeRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, StreamingSynthesizeRequest_StreamingRequest>
      _StreamingSynthesizeRequest_StreamingRequestByTag = {
    1: StreamingSynthesizeRequest_StreamingRequest.streamingConfig,
    2: StreamingSynthesizeRequest_StreamingRequest.input,
    0: StreamingSynthesizeRequest_StreamingRequest.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'StreamingSynthesizeRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'google.cloud.texttospeech.v1'),
      createEmptyInstance: create)
    ..oo(0, [1, 2])
    ..aOM<StreamingSynthesizeConfig>(
        1, _omitFieldNames ? '' : 'streamingConfig',
        subBuilder: StreamingSynthesizeConfig.create)
    ..aOM<StreamingSynthesisInput>(2, _omitFieldNames ? '' : 'input',
        subBuilder: StreamingSynthesisInput.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  StreamingSynthesizeRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  StreamingSynthesizeRequest copyWith(
          void Function(StreamingSynthesizeRequest) updates) =>
      super.copyWith(
              (message) => updates(message as StreamingSynthesizeRequest))
          as StreamingSynthesizeRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static StreamingSynthesizeRequest create() => StreamingSynthesizeRequest._();
  @$core.override
  StreamingSynthesizeRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static StreamingSynthesizeRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<StreamingSynthesizeRequest>(create);
  static StreamingSynthesizeRequest? _defaultInstance;

  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  StreamingSynthesizeRequest_StreamingRequest whichStreamingRequest() =>
      _StreamingSynthesizeRequest_StreamingRequestByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  void clearStreamingRequest() => $_clearField($_whichOneof(0));

  /// StreamingSynthesizeConfig to be used in this streaming attempt. Only
  /// specified in the first message sent in a `StreamingSynthesize` call.
  @$pb.TagNumber(1)
  StreamingSynthesizeConfig get streamingConfig => $_getN(0);
  @$pb.TagNumber(1)
  set streamingConfig(StreamingSynthesizeConfig value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasStreamingConfig() => $_has(0);
  @$pb.TagNumber(1)
  void clearStreamingConfig() => $_clearField(1);
  @$pb.TagNumber(1)
  StreamingSynthesizeConfig ensureStreamingConfig() => $_ensure(0);

  /// Input to synthesize. Specified in all messages but the first in a
  /// `StreamingSynthesize` call.
  @$pb.TagNumber(2)
  StreamingSynthesisInput get input => $_getN(1);
  @$pb.TagNumber(2)
  set input(StreamingSynthesisInput value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasInput() => $_has(1);
  @$pb.TagNumber(2)
  void clearInput() => $_clearField(2);
  @$pb.TagNumber(2)
  StreamingSynthesisInput ensureInput() => $_ensure(1);
}

/// `StreamingSynthesizeResponse` is the only message returned to the
/// client by `StreamingSynthesize` method. A series of zero or more
/// `StreamingSynthesizeResponse` messages are streamed back to the client.
class StreamingSynthesizeResponse extends $pb.GeneratedMessage {
  factory StreamingSynthesizeResponse({
    $core.List<$core.int>? audioContent,
  }) {
    final result = create();
    if (audioContent != null) result.audioContent = audioContent;
    return result;
  }

  StreamingSynthesizeResponse._();

  factory StreamingSynthesizeResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory StreamingSynthesizeResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'StreamingSynthesizeResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'google.cloud.texttospeech.v1'),
      createEmptyInstance: create)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'audioContent', $pb.PbFieldType.OY)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  StreamingSynthesizeResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  StreamingSynthesizeResponse copyWith(
          void Function(StreamingSynthesizeResponse) updates) =>
      super.copyWith(
              (message) => updates(message as StreamingSynthesizeResponse))
          as StreamingSynthesizeResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static StreamingSynthesizeResponse create() =>
      StreamingSynthesizeResponse._();
  @$core.override
  StreamingSynthesizeResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static StreamingSynthesizeResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<StreamingSynthesizeResponse>(create);
  static StreamingSynthesizeResponse? _defaultInstance;

  /// The audio data bytes encoded as specified in the request. This is
  /// headerless LINEAR16 audio with a sample rate of 24000.
  @$pb.TagNumber(1)
  $core.List<$core.int> get audioContent => $_getN(0);
  @$pb.TagNumber(1)
  set audioContent($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasAudioContent() => $_has(0);
  @$pb.TagNumber(1)
  void clearAudioContent() => $_clearField(1);
}

const $core.bool _omitFieldNames =
    $core.bool.fromEnvironment('protobuf.omit_field_names');
const $core.bool _omitMessageNames =
    $core.bool.fromEnvironment('protobuf.omit_message_names');
