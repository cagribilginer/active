// This is a generated file - do not edit.
//
// Generated from google/cloud/texttospeech/v1/cloud_tts.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports
// ignore_for_file: unused_import

import 'dart:convert' as $convert;
import 'dart:core' as $core;
import 'dart:typed_data' as $typed_data;

@$core.Deprecated('Use ssmlVoiceGenderDescriptor instead')
const SsmlVoiceGender$json = {
  '1': 'SsmlVoiceGender',
  '2': [
    {'1': 'SSML_VOICE_GENDER_UNSPECIFIED', '2': 0},
    {'1': 'MALE', '2': 1},
    {'1': 'FEMALE', '2': 2},
    {'1': 'NEUTRAL', '2': 3},
  ],
};

/// Descriptor for `SsmlVoiceGender`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List ssmlVoiceGenderDescriptor = $convert.base64Decode(
    'Cg9Tc21sVm9pY2VHZW5kZXISIQodU1NNTF9WT0lDRV9HRU5ERVJfVU5TUEVDSUZJRUQQABIICg'
    'RNQUxFEAESCgoGRkVNQUxFEAISCwoHTkVVVFJBTBAD');

@$core.Deprecated('Use audioEncodingDescriptor instead')
const AudioEncoding$json = {
  '1': 'AudioEncoding',
  '2': [
    {'1': 'AUDIO_ENCODING_UNSPECIFIED', '2': 0},
    {'1': 'LINEAR16', '2': 1},
    {'1': 'MP3', '2': 2},
    {'1': 'OGG_OPUS', '2': 3},
    {'1': 'MULAW', '2': 5},
    {'1': 'ALAW', '2': 6},
    {'1': 'PCM', '2': 7},
    {'1': 'M4A', '2': 8},
  ],
};

/// Descriptor for `AudioEncoding`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List audioEncodingDescriptor = $convert.base64Decode(
    'Cg1BdWRpb0VuY29kaW5nEh4KGkFVRElPX0VOQ09ESU5HX1VOU1BFQ0lGSUVEEAASDAoITElORU'
    'FSMTYQARIHCgNNUDMQAhIMCghPR0dfT1BVUxADEgkKBU1VTEFXEAUSCAoEQUxBVxAGEgcKA1BD'
    'TRAHEgcKA000QRAI');

@$core.Deprecated('Use listVoicesRequestDescriptor instead')
const ListVoicesRequest$json = {
  '1': 'ListVoicesRequest',
  '2': [
    {
      '1': 'language_code',
      '3': 1,
      '4': 1,
      '5': 9,
      '8': {},
      '10': 'languageCode'
    },
  ],
};

/// Descriptor for `ListVoicesRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listVoicesRequestDescriptor = $convert.base64Decode(
    'ChFMaXN0Vm9pY2VzUmVxdWVzdBIoCg1sYW5ndWFnZV9jb2RlGAEgASgJQgPgQQFSDGxhbmd1YW'
    'dlQ29kZQ==');

@$core.Deprecated('Use listVoicesResponseDescriptor instead')
const ListVoicesResponse$json = {
  '1': 'ListVoicesResponse',
  '2': [
    {
      '1': 'voices',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.google.cloud.texttospeech.v1.Voice',
      '10': 'voices'
    },
  ],
};

/// Descriptor for `ListVoicesResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listVoicesResponseDescriptor = $convert.base64Decode(
    'ChJMaXN0Vm9pY2VzUmVzcG9uc2USOwoGdm9pY2VzGAEgAygLMiMuZ29vZ2xlLmNsb3VkLnRleH'
    'R0b3NwZWVjaC52MS5Wb2ljZVIGdm9pY2Vz');

@$core.Deprecated('Use voiceDescriptor instead')
const Voice$json = {
  '1': 'Voice',
  '2': [
    {'1': 'language_codes', '3': 1, '4': 3, '5': 9, '10': 'languageCodes'},
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {
      '1': 'ssml_gender',
      '3': 3,
      '4': 1,
      '5': 14,
      '6': '.google.cloud.texttospeech.v1.SsmlVoiceGender',
      '10': 'ssmlGender'
    },
    {
      '1': 'natural_sample_rate_hertz',
      '3': 4,
      '4': 1,
      '5': 5,
      '10': 'naturalSampleRateHertz'
    },
  ],
};

/// Descriptor for `Voice`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List voiceDescriptor = $convert.base64Decode(
    'CgVWb2ljZRIlCg5sYW5ndWFnZV9jb2RlcxgBIAMoCVINbGFuZ3VhZ2VDb2RlcxISCgRuYW1lGA'
    'IgASgJUgRuYW1lEk4KC3NzbWxfZ2VuZGVyGAMgASgOMi0uZ29vZ2xlLmNsb3VkLnRleHR0b3Nw'
    'ZWVjaC52MS5Tc21sVm9pY2VHZW5kZXJSCnNzbWxHZW5kZXISOQoZbmF0dXJhbF9zYW1wbGVfcm'
    'F0ZV9oZXJ0ehgEIAEoBVIWbmF0dXJhbFNhbXBsZVJhdGVIZXJ0eg==');

@$core.Deprecated('Use advancedVoiceOptionsDescriptor instead')
const AdvancedVoiceOptions$json = {
  '1': 'AdvancedVoiceOptions',
  '2': [
    {
      '1': 'low_latency_journey_synthesis',
      '3': 1,
      '4': 1,
      '5': 8,
      '9': 0,
      '10': 'lowLatencyJourneySynthesis',
      '17': true
    },
    {
      '1': 'relax_safety_filters',
      '3': 8,
      '4': 1,
      '5': 8,
      '8': {'3': true},
      '10': 'relaxSafetyFilters',
    },
    {
      '1': 'safety_settings',
      '3': 9,
      '4': 1,
      '5': 11,
      '6': '.google.cloud.texttospeech.v1.AdvancedVoiceOptions.SafetySettings',
      '8': {},
      '10': 'safetySettings'
    },
    {
      '1': 'enable_textnorm',
      '3': 2,
      '4': 1,
      '5': 8,
      '8': {},
      '9': 1,
      '10': 'enableTextnorm',
      '17': true
    },
  ],
  '3': [
    AdvancedVoiceOptions_SafetySetting$json,
    AdvancedVoiceOptions_SafetySettings$json
  ],
  '4': [
    AdvancedVoiceOptions_HarmCategory$json,
    AdvancedVoiceOptions_HarmBlockThreshold$json
  ],
  '8': [
    {'1': '_low_latency_journey_synthesis'},
    {'1': '_enable_textnorm'},
  ],
};

@$core.Deprecated('Use advancedVoiceOptionsDescriptor instead')
const AdvancedVoiceOptions_SafetySetting$json = {
  '1': 'SafetySetting',
  '2': [
    {
      '1': 'category',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.google.cloud.texttospeech.v1.AdvancedVoiceOptions.HarmCategory',
      '10': 'category'
    },
    {
      '1': 'threshold',
      '3': 2,
      '4': 1,
      '5': 14,
      '6':
          '.google.cloud.texttospeech.v1.AdvancedVoiceOptions.HarmBlockThreshold',
      '10': 'threshold'
    },
  ],
};

@$core.Deprecated('Use advancedVoiceOptionsDescriptor instead')
const AdvancedVoiceOptions_SafetySettings$json = {
  '1': 'SafetySettings',
  '2': [
    {
      '1': 'settings',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.google.cloud.texttospeech.v1.AdvancedVoiceOptions.SafetySetting',
      '10': 'settings'
    },
  ],
};

@$core.Deprecated('Use advancedVoiceOptionsDescriptor instead')
const AdvancedVoiceOptions_HarmCategory$json = {
  '1': 'HarmCategory',
  '2': [
    {'1': 'HARM_CATEGORY_UNSPECIFIED', '2': 0},
    {'1': 'HARM_CATEGORY_HATE_SPEECH', '2': 1},
    {'1': 'HARM_CATEGORY_DANGEROUS_CONTENT', '2': 2},
    {'1': 'HARM_CATEGORY_HARASSMENT', '2': 3},
    {'1': 'HARM_CATEGORY_SEXUALLY_EXPLICIT', '2': 4},
  ],
};

@$core.Deprecated('Use advancedVoiceOptionsDescriptor instead')
const AdvancedVoiceOptions_HarmBlockThreshold$json = {
  '1': 'HarmBlockThreshold',
  '2': [
    {'1': 'HARM_BLOCK_THRESHOLD_UNSPECIFIED', '2': 0},
    {'1': 'BLOCK_LOW_AND_ABOVE', '2': 1},
    {'1': 'BLOCK_MEDIUM_AND_ABOVE', '2': 2},
    {'1': 'BLOCK_ONLY_HIGH', '2': 3},
    {'1': 'BLOCK_NONE', '2': 4},
    {'1': 'OFF', '2': 5},
  ],
};

/// Descriptor for `AdvancedVoiceOptions`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List advancedVoiceOptionsDescriptor = $convert.base64Decode(
    'ChRBZHZhbmNlZFZvaWNlT3B0aW9ucxJGCh1sb3dfbGF0ZW5jeV9qb3VybmV5X3N5bnRoZXNpcx'
    'gBIAEoCEgAUhpsb3dMYXRlbmN5Sm91cm5leVN5bnRoZXNpc4gBARI6ChRyZWxheF9zYWZldHlf'
    'ZmlsdGVycxgIIAEoCEIIGAHgQQTgQQFSEnJlbGF4U2FmZXR5RmlsdGVycxJyCg9zYWZldHlfc2'
    'V0dGluZ3MYCSABKAsyQS5nb29nbGUuY2xvdWQudGV4dHRvc3BlZWNoLnYxLkFkdmFuY2VkVm9p'
    'Y2VPcHRpb25zLlNhZmV0eVNldHRpbmdzQgbgQQTgQQFSDnNhZmV0eVNldHRpbmdzEjEKD2VuYW'
    'JsZV90ZXh0bm9ybRgCIAEoCEID4EEBSAFSDmVuYWJsZVRleHRub3JtiAEBGtEBCg1TYWZldHlT'
    'ZXR0aW5nElsKCGNhdGVnb3J5GAEgASgOMj8uZ29vZ2xlLmNsb3VkLnRleHR0b3NwZWVjaC52MS'
    '5BZHZhbmNlZFZvaWNlT3B0aW9ucy5IYXJtQ2F0ZWdvcnlSCGNhdGVnb3J5EmMKCXRocmVzaG9s'
    'ZBgCIAEoDjJFLmdvb2dsZS5jbG91ZC50ZXh0dG9zcGVlY2gudjEuQWR2YW5jZWRWb2ljZU9wdG'
    'lvbnMuSGFybUJsb2NrVGhyZXNob2xkUgl0aHJlc2hvbGQabgoOU2FmZXR5U2V0dGluZ3MSXAoI'
    'c2V0dGluZ3MYASADKAsyQC5nb29nbGUuY2xvdWQudGV4dHRvc3BlZWNoLnYxLkFkdmFuY2VkVm'
    '9pY2VPcHRpb25zLlNhZmV0eVNldHRpbmdSCHNldHRpbmdzIrQBCgxIYXJtQ2F0ZWdvcnkSHQoZ'
    'SEFSTV9DQVRFR09SWV9VTlNQRUNJRklFRBAAEh0KGUhBUk1fQ0FURUdPUllfSEFURV9TUEVFQ0'
    'gQARIjCh9IQVJNX0NBVEVHT1JZX0RBTkdFUk9VU19DT05URU5UEAISHAoYSEFSTV9DQVRFR09S'
    'WV9IQVJBU1NNRU5UEAMSIwofSEFSTV9DQVRFR09SWV9TRVhVQUxMWV9FWFBMSUNJVBAEIp0BCh'
    'JIYXJtQmxvY2tUaHJlc2hvbGQSJAogSEFSTV9CTE9DS19USFJFU0hPTERfVU5TUEVDSUZJRUQQ'
    'ABIXChNCTE9DS19MT1dfQU5EX0FCT1ZFEAESGgoWQkxPQ0tfTUVESVVNX0FORF9BQk9WRRACEh'
    'MKD0JMT0NLX09OTFlfSElHSBADEg4KCkJMT0NLX05PTkUQBBIHCgNPRkYQBUIgCh5fbG93X2xh'
    'dGVuY3lfam91cm5leV9zeW50aGVzaXNCEgoQX2VuYWJsZV90ZXh0bm9ybQ==');

@$core.Deprecated('Use synthesizeSpeechRequestDescriptor instead')
const SynthesizeSpeechRequest$json = {
  '1': 'SynthesizeSpeechRequest',
  '2': [
    {
      '1': 'input',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.google.cloud.texttospeech.v1.SynthesisInput',
      '8': {},
      '10': 'input'
    },
    {
      '1': 'voice',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.google.cloud.texttospeech.v1.VoiceSelectionParams',
      '8': {},
      '10': 'voice'
    },
    {
      '1': 'audio_config',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.google.cloud.texttospeech.v1.AudioConfig',
      '8': {},
      '10': 'audioConfig'
    },
    {
      '1': 'advanced_voice_options',
      '3': 8,
      '4': 1,
      '5': 11,
      '6': '.google.cloud.texttospeech.v1.AdvancedVoiceOptions',
      '8': {},
      '9': 0,
      '10': 'advancedVoiceOptions',
      '17': true
    },
  ],
  '8': [
    {'1': '_advanced_voice_options'},
  ],
};

/// Descriptor for `SynthesizeSpeechRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List synthesizeSpeechRequestDescriptor = $convert.base64Decode(
    'ChdTeW50aGVzaXplU3BlZWNoUmVxdWVzdBJHCgVpbnB1dBgBIAEoCzIsLmdvb2dsZS5jbG91ZC'
    '50ZXh0dG9zcGVlY2gudjEuU3ludGhlc2lzSW5wdXRCA+BBAlIFaW5wdXQSTQoFdm9pY2UYAiAB'
    'KAsyMi5nb29nbGUuY2xvdWQudGV4dHRvc3BlZWNoLnYxLlZvaWNlU2VsZWN0aW9uUGFyYW1zQg'
    'PgQQJSBXZvaWNlElEKDGF1ZGlvX2NvbmZpZxgDIAEoCzIpLmdvb2dsZS5jbG91ZC50ZXh0dG9z'
    'cGVlY2gudjEuQXVkaW9Db25maWdCA+BBAlILYXVkaW9Db25maWcScgoWYWR2YW5jZWRfdm9pY2'
    'Vfb3B0aW9ucxgIIAEoCzIyLmdvb2dsZS5jbG91ZC50ZXh0dG9zcGVlY2gudjEuQWR2YW5jZWRW'
    'b2ljZU9wdGlvbnNCA+BBAUgAUhRhZHZhbmNlZFZvaWNlT3B0aW9uc4gBAUIZChdfYWR2YW5jZW'
    'Rfdm9pY2Vfb3B0aW9ucw==');

@$core.Deprecated('Use customPronunciationParamsDescriptor instead')
const CustomPronunciationParams$json = {
  '1': 'CustomPronunciationParams',
  '2': [
    {'1': 'phrase', '3': 1, '4': 1, '5': 9, '9': 0, '10': 'phrase', '17': true},
    {
      '1': 'phonetic_encoding',
      '3': 2,
      '4': 1,
      '5': 14,
      '6':
          '.google.cloud.texttospeech.v1.CustomPronunciationParams.PhoneticEncoding',
      '9': 1,
      '10': 'phoneticEncoding',
      '17': true
    },
    {
      '1': 'pronunciation',
      '3': 3,
      '4': 1,
      '5': 9,
      '9': 2,
      '10': 'pronunciation',
      '17': true
    },
  ],
  '4': [CustomPronunciationParams_PhoneticEncoding$json],
  '8': [
    {'1': '_phrase'},
    {'1': '_phonetic_encoding'},
    {'1': '_pronunciation'},
  ],
};

@$core.Deprecated('Use customPronunciationParamsDescriptor instead')
const CustomPronunciationParams_PhoneticEncoding$json = {
  '1': 'PhoneticEncoding',
  '2': [
    {'1': 'PHONETIC_ENCODING_UNSPECIFIED', '2': 0},
    {'1': 'PHONETIC_ENCODING_IPA', '2': 1},
    {'1': 'PHONETIC_ENCODING_X_SAMPA', '2': 2},
    {'1': 'PHONETIC_ENCODING_JAPANESE_YOMIGANA', '2': 3},
    {'1': 'PHONETIC_ENCODING_PINYIN', '2': 4},
  ],
};

/// Descriptor for `CustomPronunciationParams`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List customPronunciationParamsDescriptor = $convert.base64Decode(
    'ChlDdXN0b21Qcm9udW5jaWF0aW9uUGFyYW1zEhsKBnBocmFzZRgBIAEoCUgAUgZwaHJhc2WIAQ'
    'ESegoRcGhvbmV0aWNfZW5jb2RpbmcYAiABKA4ySC5nb29nbGUuY2xvdWQudGV4dHRvc3BlZWNo'
    'LnYxLkN1c3RvbVByb251bmNpYXRpb25QYXJhbXMuUGhvbmV0aWNFbmNvZGluZ0gBUhBwaG9uZX'
    'RpY0VuY29kaW5niAEBEikKDXByb251bmNpYXRpb24YAyABKAlIAlINcHJvbnVuY2lhdGlvbogB'
    'ASK2AQoQUGhvbmV0aWNFbmNvZGluZxIhCh1QSE9ORVRJQ19FTkNPRElOR19VTlNQRUNJRklFRB'
    'AAEhkKFVBIT05FVElDX0VOQ09ESU5HX0lQQRABEh0KGVBIT05FVElDX0VOQ09ESU5HX1hfU0FN'
    'UEEQAhInCiNQSE9ORVRJQ19FTkNPRElOR19KQVBBTkVTRV9ZT01JR0FOQRADEhwKGFBIT05FVE'
    'lDX0VOQ09ESU5HX1BJTllJThAEQgkKB19waHJhc2VCFAoSX3Bob25ldGljX2VuY29kaW5nQhAK'
    'Dl9wcm9udW5jaWF0aW9u');

@$core.Deprecated('Use customPronunciationsDescriptor instead')
const CustomPronunciations$json = {
  '1': 'CustomPronunciations',
  '2': [
    {
      '1': 'pronunciations',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.google.cloud.texttospeech.v1.CustomPronunciationParams',
      '10': 'pronunciations'
    },
  ],
};

/// Descriptor for `CustomPronunciations`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List customPronunciationsDescriptor = $convert.base64Decode(
    'ChRDdXN0b21Qcm9udW5jaWF0aW9ucxJfCg5wcm9udW5jaWF0aW9ucxgBIAMoCzI3Lmdvb2dsZS'
    '5jbG91ZC50ZXh0dG9zcGVlY2gudjEuQ3VzdG9tUHJvbnVuY2lhdGlvblBhcmFtc1IOcHJvbnVu'
    'Y2lhdGlvbnM=');

@$core.Deprecated('Use multiSpeakerMarkupDescriptor instead')
const MultiSpeakerMarkup$json = {
  '1': 'MultiSpeakerMarkup',
  '2': [
    {
      '1': 'turns',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.google.cloud.texttospeech.v1.MultiSpeakerMarkup.Turn',
      '8': {},
      '10': 'turns'
    },
  ],
  '3': [MultiSpeakerMarkup_Turn$json],
};

@$core.Deprecated('Use multiSpeakerMarkupDescriptor instead')
const MultiSpeakerMarkup_Turn$json = {
  '1': 'Turn',
  '2': [
    {'1': 'speaker', '3': 1, '4': 1, '5': 9, '8': {}, '10': 'speaker'},
    {'1': 'text', '3': 2, '4': 1, '5': 9, '8': {}, '10': 'text'},
  ],
};

/// Descriptor for `MultiSpeakerMarkup`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List multiSpeakerMarkupDescriptor = $convert.base64Decode(
    'ChJNdWx0aVNwZWFrZXJNYXJrdXASUAoFdHVybnMYASADKAsyNS5nb29nbGUuY2xvdWQudGV4dH'
    'Rvc3BlZWNoLnYxLk11bHRpU3BlYWtlck1hcmt1cC5UdXJuQgPgQQJSBXR1cm5zGj4KBFR1cm4S'
    'HQoHc3BlYWtlchgBIAEoCUID4EECUgdzcGVha2VyEhcKBHRleHQYAiABKAlCA+BBAlIEdGV4dA'
    '==');

@$core.Deprecated('Use multispeakerPrebuiltVoiceDescriptor instead')
const MultispeakerPrebuiltVoice$json = {
  '1': 'MultispeakerPrebuiltVoice',
  '2': [
    {
      '1': 'speaker_alias',
      '3': 1,
      '4': 1,
      '5': 9,
      '8': {},
      '10': 'speakerAlias'
    },
    {'1': 'speaker_id', '3': 2, '4': 1, '5': 9, '8': {}, '10': 'speakerId'},
  ],
};

/// Descriptor for `MultispeakerPrebuiltVoice`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List multispeakerPrebuiltVoiceDescriptor =
    $convert.base64Decode(
        'ChlNdWx0aXNwZWFrZXJQcmVidWlsdFZvaWNlEigKDXNwZWFrZXJfYWxpYXMYASABKAlCA+BBAl'
        'IMc3BlYWtlckFsaWFzEiIKCnNwZWFrZXJfaWQYAiABKAlCA+BBAlIJc3BlYWtlcklk');

@$core.Deprecated('Use multiSpeakerVoiceConfigDescriptor instead')
const MultiSpeakerVoiceConfig$json = {
  '1': 'MultiSpeakerVoiceConfig',
  '2': [
    {
      '1': 'speaker_voice_configs',
      '3': 2,
      '4': 3,
      '5': 11,
      '6': '.google.cloud.texttospeech.v1.MultispeakerPrebuiltVoice',
      '8': {},
      '10': 'speakerVoiceConfigs'
    },
  ],
};

/// Descriptor for `MultiSpeakerVoiceConfig`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List multiSpeakerVoiceConfigDescriptor = $convert.base64Decode(
    'ChdNdWx0aVNwZWFrZXJWb2ljZUNvbmZpZxJwChVzcGVha2VyX3ZvaWNlX2NvbmZpZ3MYAiADKA'
    'syNy5nb29nbGUuY2xvdWQudGV4dHRvc3BlZWNoLnYxLk11bHRpc3BlYWtlclByZWJ1aWx0Vm9p'
    'Y2VCA+BBAlITc3BlYWtlclZvaWNlQ29uZmlncw==');

@$core.Deprecated('Use synthesisInputDescriptor instead')
const SynthesisInput$json = {
  '1': 'SynthesisInput',
  '2': [
    {'1': 'text', '3': 1, '4': 1, '5': 9, '9': 0, '10': 'text'},
    {'1': 'markup', '3': 5, '4': 1, '5': 9, '9': 0, '10': 'markup'},
    {'1': 'ssml', '3': 2, '4': 1, '5': 9, '9': 0, '10': 'ssml'},
    {
      '1': 'multi_speaker_markup',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.google.cloud.texttospeech.v1.MultiSpeakerMarkup',
      '9': 0,
      '10': 'multiSpeakerMarkup'
    },
    {'1': 'prompt', '3': 6, '4': 1, '5': 9, '9': 1, '10': 'prompt', '17': true},
    {
      '1': 'custom_pronunciations',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.google.cloud.texttospeech.v1.CustomPronunciations',
      '8': {},
      '10': 'customPronunciations'
    },
  ],
  '8': [
    {'1': 'input_source'},
    {'1': '_prompt'},
  ],
};

/// Descriptor for `SynthesisInput`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List synthesisInputDescriptor = $convert.base64Decode(
    'Cg5TeW50aGVzaXNJbnB1dBIUCgR0ZXh0GAEgASgJSABSBHRleHQSGAoGbWFya3VwGAUgASgJSA'
    'BSBm1hcmt1cBIUCgRzc21sGAIgASgJSABSBHNzbWwSZAoUbXVsdGlfc3BlYWtlcl9tYXJrdXAY'
    'BCABKAsyMC5nb29nbGUuY2xvdWQudGV4dHRvc3BlZWNoLnYxLk11bHRpU3BlYWtlck1hcmt1cE'
    'gAUhJtdWx0aVNwZWFrZXJNYXJrdXASGwoGcHJvbXB0GAYgASgJSAFSBnByb21wdIgBARJsChVj'
    'dXN0b21fcHJvbnVuY2lhdGlvbnMYAyABKAsyMi5nb29nbGUuY2xvdWQudGV4dHRvc3BlZWNoLn'
    'YxLkN1c3RvbVByb251bmNpYXRpb25zQgPgQQFSFGN1c3RvbVByb251bmNpYXRpb25zQg4KDGlu'
    'cHV0X3NvdXJjZUIJCgdfcHJvbXB0');

@$core.Deprecated('Use voiceSelectionParamsDescriptor instead')
const VoiceSelectionParams$json = {
  '1': 'VoiceSelectionParams',
  '2': [
    {
      '1': 'language_code',
      '3': 1,
      '4': 1,
      '5': 9,
      '8': {},
      '10': 'languageCode'
    },
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {
      '1': 'ssml_gender',
      '3': 3,
      '4': 1,
      '5': 14,
      '6': '.google.cloud.texttospeech.v1.SsmlVoiceGender',
      '10': 'ssmlGender'
    },
    {
      '1': 'custom_voice',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.google.cloud.texttospeech.v1.CustomVoiceParams',
      '10': 'customVoice'
    },
    {
      '1': 'voice_clone',
      '3': 5,
      '4': 1,
      '5': 11,
      '6': '.google.cloud.texttospeech.v1.VoiceCloneParams',
      '8': {},
      '10': 'voiceClone'
    },
    {'1': 'model_name', '3': 6, '4': 1, '5': 9, '8': {}, '10': 'modelName'},
    {
      '1': 'multi_speaker_voice_config',
      '3': 7,
      '4': 1,
      '5': 11,
      '6': '.google.cloud.texttospeech.v1.MultiSpeakerVoiceConfig',
      '8': {},
      '10': 'multiSpeakerVoiceConfig'
    },
  ],
};

/// Descriptor for `VoiceSelectionParams`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List voiceSelectionParamsDescriptor = $convert.base64Decode(
    'ChRWb2ljZVNlbGVjdGlvblBhcmFtcxIoCg1sYW5ndWFnZV9jb2RlGAEgASgJQgPgQQJSDGxhbm'
    'd1YWdlQ29kZRISCgRuYW1lGAIgASgJUgRuYW1lEk4KC3NzbWxfZ2VuZGVyGAMgASgOMi0uZ29v'
    'Z2xlLmNsb3VkLnRleHR0b3NwZWVjaC52MS5Tc21sVm9pY2VHZW5kZXJSCnNzbWxHZW5kZXISUg'
    'oMY3VzdG9tX3ZvaWNlGAQgASgLMi8uZ29vZ2xlLmNsb3VkLnRleHR0b3NwZWVjaC52MS5DdXN0'
    'b21Wb2ljZVBhcmFtc1ILY3VzdG9tVm9pY2USVAoLdm9pY2VfY2xvbmUYBSABKAsyLi5nb29nbG'
    'UuY2xvdWQudGV4dHRvc3BlZWNoLnYxLlZvaWNlQ2xvbmVQYXJhbXNCA+BBAVIKdm9pY2VDbG9u'
    'ZRIiCgptb2RlbF9uYW1lGAYgASgJQgPgQQFSCW1vZGVsTmFtZRJ3ChptdWx0aV9zcGVha2VyX3'
    'ZvaWNlX2NvbmZpZxgHIAEoCzI1Lmdvb2dsZS5jbG91ZC50ZXh0dG9zcGVlY2gudjEuTXVsdGlT'
    'cGVha2VyVm9pY2VDb25maWdCA+BBAVIXbXVsdGlTcGVha2VyVm9pY2VDb25maWc=');

@$core.Deprecated('Use audioConfigDescriptor instead')
const AudioConfig$json = {
  '1': 'AudioConfig',
  '2': [
    {
      '1': 'audio_encoding',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.google.cloud.texttospeech.v1.AudioEncoding',
      '8': {},
      '10': 'audioEncoding'
    },
    {
      '1': 'speaking_rate',
      '3': 2,
      '4': 1,
      '5': 1,
      '8': {},
      '10': 'speakingRate'
    },
    {'1': 'pitch', '3': 3, '4': 1, '5': 1, '8': {}, '10': 'pitch'},
    {
      '1': 'volume_gain_db',
      '3': 4,
      '4': 1,
      '5': 1,
      '8': {},
      '10': 'volumeGainDb'
    },
    {
      '1': 'sample_rate_hertz',
      '3': 5,
      '4': 1,
      '5': 5,
      '8': {},
      '10': 'sampleRateHertz'
    },
    {
      '1': 'effects_profile_id',
      '3': 6,
      '4': 3,
      '5': 9,
      '8': {},
      '10': 'effectsProfileId'
    },
  ],
};

/// Descriptor for `AudioConfig`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List audioConfigDescriptor = $convert.base64Decode(
    'CgtBdWRpb0NvbmZpZxJXCg5hdWRpb19lbmNvZGluZxgBIAEoDjIrLmdvb2dsZS5jbG91ZC50ZX'
    'h0dG9zcGVlY2gudjEuQXVkaW9FbmNvZGluZ0ID4EECUg1hdWRpb0VuY29kaW5nEisKDXNwZWFr'
    'aW5nX3JhdGUYAiABKAFCBuBBBOBBAVIMc3BlYWtpbmdSYXRlEhwKBXBpdGNoGAMgASgBQgbgQQ'
    'TgQQFSBXBpdGNoEiwKDnZvbHVtZV9nYWluX2RiGAQgASgBQgbgQQTgQQFSDHZvbHVtZUdhaW5E'
    'YhIvChFzYW1wbGVfcmF0ZV9oZXJ0ehgFIAEoBUID4EEBUg9zYW1wbGVSYXRlSGVydHoSNAoSZW'
    'ZmZWN0c19wcm9maWxlX2lkGAYgAygJQgbgQQTgQQFSEGVmZmVjdHNQcm9maWxlSWQ=');

@$core.Deprecated('Use customVoiceParamsDescriptor instead')
const CustomVoiceParams$json = {
  '1': 'CustomVoiceParams',
  '2': [
    {'1': 'model', '3': 1, '4': 1, '5': 9, '8': {}, '10': 'model'},
    {
      '1': 'reported_usage',
      '3': 3,
      '4': 1,
      '5': 14,
      '6': '.google.cloud.texttospeech.v1.CustomVoiceParams.ReportedUsage',
      '8': {'3': true},
      '10': 'reportedUsage',
    },
  ],
  '4': [CustomVoiceParams_ReportedUsage$json],
};

@$core.Deprecated('Use customVoiceParamsDescriptor instead')
const CustomVoiceParams_ReportedUsage$json = {
  '1': 'ReportedUsage',
  '2': [
    {'1': 'REPORTED_USAGE_UNSPECIFIED', '2': 0},
    {'1': 'REALTIME', '2': 1},
    {'1': 'OFFLINE', '2': 2},
  ],
};

/// Descriptor for `CustomVoiceParams`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List customVoiceParamsDescriptor = $convert.base64Decode(
    'ChFDdXN0b21Wb2ljZVBhcmFtcxI5CgVtb2RlbBgBIAEoCUIj4EEC+kEdChthdXRvbWwuZ29vZ2'
    'xlYXBpcy5jb20vTW9kZWxSBW1vZGVsEmsKDnJlcG9ydGVkX3VzYWdlGAMgASgOMj0uZ29vZ2xl'
    'LmNsb3VkLnRleHR0b3NwZWVjaC52MS5DdXN0b21Wb2ljZVBhcmFtcy5SZXBvcnRlZFVzYWdlQg'
    'UYAeBBAVINcmVwb3J0ZWRVc2FnZSJKCg1SZXBvcnRlZFVzYWdlEh4KGlJFUE9SVEVEX1VTQUdF'
    'X1VOU1BFQ0lGSUVEEAASDAoIUkVBTFRJTUUQARILCgdPRkZMSU5FEAI=');

@$core.Deprecated('Use voiceCloneParamsDescriptor instead')
const VoiceCloneParams$json = {
  '1': 'VoiceCloneParams',
  '2': [
    {
      '1': 'voice_cloning_key',
      '3': 1,
      '4': 1,
      '5': 9,
      '8': {},
      '10': 'voiceCloningKey'
    },
  ],
};

/// Descriptor for `VoiceCloneParams`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List voiceCloneParamsDescriptor = $convert.base64Decode(
    'ChBWb2ljZUNsb25lUGFyYW1zEi8KEXZvaWNlX2Nsb25pbmdfa2V5GAEgASgJQgPgQQJSD3ZvaW'
    'NlQ2xvbmluZ0tleQ==');

@$core.Deprecated('Use synthesizeSpeechResponseDescriptor instead')
const SynthesizeSpeechResponse$json = {
  '1': 'SynthesizeSpeechResponse',
  '2': [
    {'1': 'audio_content', '3': 1, '4': 1, '5': 12, '10': 'audioContent'},
  ],
};

/// Descriptor for `SynthesizeSpeechResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List synthesizeSpeechResponseDescriptor =
    $convert.base64Decode(
        'ChhTeW50aGVzaXplU3BlZWNoUmVzcG9uc2USIwoNYXVkaW9fY29udGVudBgBIAEoDFIMYXVkaW'
        '9Db250ZW50');

@$core.Deprecated('Use streamingAudioConfigDescriptor instead')
const StreamingAudioConfig$json = {
  '1': 'StreamingAudioConfig',
  '2': [
    {
      '1': 'audio_encoding',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.google.cloud.texttospeech.v1.AudioEncoding',
      '8': {},
      '10': 'audioEncoding'
    },
    {
      '1': 'sample_rate_hertz',
      '3': 2,
      '4': 1,
      '5': 5,
      '8': {},
      '10': 'sampleRateHertz'
    },
    {
      '1': 'speaking_rate',
      '3': 3,
      '4': 1,
      '5': 1,
      '8': {},
      '10': 'speakingRate'
    },
  ],
};

/// Descriptor for `StreamingAudioConfig`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List streamingAudioConfigDescriptor = $convert.base64Decode(
    'ChRTdHJlYW1pbmdBdWRpb0NvbmZpZxJXCg5hdWRpb19lbmNvZGluZxgBIAEoDjIrLmdvb2dsZS'
    '5jbG91ZC50ZXh0dG9zcGVlY2gudjEuQXVkaW9FbmNvZGluZ0ID4EECUg1hdWRpb0VuY29kaW5n'
    'Ei8KEXNhbXBsZV9yYXRlX2hlcnR6GAIgASgFQgPgQQFSD3NhbXBsZVJhdGVIZXJ0ehIrCg1zcG'
    'Vha2luZ19yYXRlGAMgASgBQgbgQQTgQQFSDHNwZWFraW5nUmF0ZQ==');

@$core.Deprecated('Use streamingSynthesizeConfigDescriptor instead')
const StreamingSynthesizeConfig$json = {
  '1': 'StreamingSynthesizeConfig',
  '2': [
    {
      '1': 'voice',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.google.cloud.texttospeech.v1.VoiceSelectionParams',
      '8': {},
      '10': 'voice'
    },
    {
      '1': 'streaming_audio_config',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.google.cloud.texttospeech.v1.StreamingAudioConfig',
      '8': {},
      '10': 'streamingAudioConfig'
    },
    {
      '1': 'custom_pronunciations',
      '3': 5,
      '4': 1,
      '5': 11,
      '6': '.google.cloud.texttospeech.v1.CustomPronunciations',
      '8': {},
      '10': 'customPronunciations'
    },
    {
      '1': 'advanced_voice_options',
      '3': 7,
      '4': 1,
      '5': 11,
      '6': '.google.cloud.texttospeech.v1.AdvancedVoiceOptions',
      '8': {},
      '9': 0,
      '10': 'advancedVoiceOptions',
      '17': true
    },
  ],
  '8': [
    {'1': '_advanced_voice_options'},
  ],
};

/// Descriptor for `StreamingSynthesizeConfig`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List streamingSynthesizeConfigDescriptor = $convert.base64Decode(
    'ChlTdHJlYW1pbmdTeW50aGVzaXplQ29uZmlnEk0KBXZvaWNlGAEgASgLMjIuZ29vZ2xlLmNsb3'
    'VkLnRleHR0b3NwZWVjaC52MS5Wb2ljZVNlbGVjdGlvblBhcmFtc0ID4EECUgV2b2ljZRJtChZz'
    'dHJlYW1pbmdfYXVkaW9fY29uZmlnGAQgASgLMjIuZ29vZ2xlLmNsb3VkLnRleHR0b3NwZWVjaC'
    '52MS5TdHJlYW1pbmdBdWRpb0NvbmZpZ0ID4EEBUhRzdHJlYW1pbmdBdWRpb0NvbmZpZxJsChVj'
    'dXN0b21fcHJvbnVuY2lhdGlvbnMYBSABKAsyMi5nb29nbGUuY2xvdWQudGV4dHRvc3BlZWNoLn'
    'YxLkN1c3RvbVByb251bmNpYXRpb25zQgPgQQFSFGN1c3RvbVByb251bmNpYXRpb25zEnIKFmFk'
    'dmFuY2VkX3ZvaWNlX29wdGlvbnMYByABKAsyMi5nb29nbGUuY2xvdWQudGV4dHRvc3BlZWNoLn'
    'YxLkFkdmFuY2VkVm9pY2VPcHRpb25zQgPgQQFIAFIUYWR2YW5jZWRWb2ljZU9wdGlvbnOIAQFC'
    'GQoXX2FkdmFuY2VkX3ZvaWNlX29wdGlvbnM=');

@$core.Deprecated('Use streamingSynthesisInputDescriptor instead')
const StreamingSynthesisInput$json = {
  '1': 'StreamingSynthesisInput',
  '2': [
    {'1': 'text', '3': 1, '4': 1, '5': 9, '9': 0, '10': 'text'},
    {'1': 'markup', '3': 5, '4': 1, '5': 9, '9': 0, '10': 'markup'},
    {
      '1': 'multi_speaker_markup',
      '3': 7,
      '4': 1,
      '5': 11,
      '6': '.google.cloud.texttospeech.v1.MultiSpeakerMarkup',
      '9': 0,
      '10': 'multiSpeakerMarkup'
    },
    {'1': 'prompt', '3': 6, '4': 1, '5': 9, '9': 1, '10': 'prompt', '17': true},
  ],
  '8': [
    {'1': 'input_source'},
    {'1': '_prompt'},
  ],
};

/// Descriptor for `StreamingSynthesisInput`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List streamingSynthesisInputDescriptor = $convert.base64Decode(
    'ChdTdHJlYW1pbmdTeW50aGVzaXNJbnB1dBIUCgR0ZXh0GAEgASgJSABSBHRleHQSGAoGbWFya3'
    'VwGAUgASgJSABSBm1hcmt1cBJkChRtdWx0aV9zcGVha2VyX21hcmt1cBgHIAEoCzIwLmdvb2ds'
    'ZS5jbG91ZC50ZXh0dG9zcGVlY2gudjEuTXVsdGlTcGVha2VyTWFya3VwSABSEm11bHRpU3BlYW'
    'tlck1hcmt1cBIbCgZwcm9tcHQYBiABKAlIAVIGcHJvbXB0iAEBQg4KDGlucHV0X3NvdXJjZUIJ'
    'CgdfcHJvbXB0');

@$core.Deprecated('Use streamingSynthesizeRequestDescriptor instead')
const StreamingSynthesizeRequest$json = {
  '1': 'StreamingSynthesizeRequest',
  '2': [
    {
      '1': 'streaming_config',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.google.cloud.texttospeech.v1.StreamingSynthesizeConfig',
      '9': 0,
      '10': 'streamingConfig'
    },
    {
      '1': 'input',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.google.cloud.texttospeech.v1.StreamingSynthesisInput',
      '9': 0,
      '10': 'input'
    },
  ],
  '8': [
    {'1': 'streaming_request'},
  ],
};

/// Descriptor for `StreamingSynthesizeRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List streamingSynthesizeRequestDescriptor = $convert.base64Decode(
    'ChpTdHJlYW1pbmdTeW50aGVzaXplUmVxdWVzdBJkChBzdHJlYW1pbmdfY29uZmlnGAEgASgLMj'
    'cuZ29vZ2xlLmNsb3VkLnRleHR0b3NwZWVjaC52MS5TdHJlYW1pbmdTeW50aGVzaXplQ29uZmln'
    'SABSD3N0cmVhbWluZ0NvbmZpZxJNCgVpbnB1dBgCIAEoCzI1Lmdvb2dsZS5jbG91ZC50ZXh0dG'
    '9zcGVlY2gudjEuU3RyZWFtaW5nU3ludGhlc2lzSW5wdXRIAFIFaW5wdXRCEwoRc3RyZWFtaW5n'
    'X3JlcXVlc3Q=');

@$core.Deprecated('Use streamingSynthesizeResponseDescriptor instead')
const StreamingSynthesizeResponse$json = {
  '1': 'StreamingSynthesizeResponse',
  '2': [
    {'1': 'audio_content', '3': 1, '4': 1, '5': 12, '10': 'audioContent'},
  ],
};

/// Descriptor for `StreamingSynthesizeResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List streamingSynthesizeResponseDescriptor =
    $convert.base64Decode(
        'ChtTdHJlYW1pbmdTeW50aGVzaXplUmVzcG9uc2USIwoNYXVkaW9fY29udGVudBgBIAEoDFIMYX'
        'VkaW9Db250ZW50');
