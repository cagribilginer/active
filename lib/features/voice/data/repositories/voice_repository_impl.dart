import 'package:active/features/voice/data/datasources/google_cloud_stt_datasource.dart';
import 'package:active/features/voice/domain/entities/audio_entity.dart';
import 'package:active/features/voice/domain/entities/transcript_entity.dart';
import 'package:active/features/voice/domain/repositories/voice_repository.dart';

/// Concrete implementation of [VoiceRepository].
///
/// STT is delegated to [GoogleCloudSttDatasource] which posts recorded audio
/// to the Google Cloud Speech-to-Text v1 REST API.
/// TTS is handled separately via [GeminiTtsRepositoryImpl] / [ttsProvider].
class VoiceRepositoryImpl implements VoiceRepository {
  VoiceRepositoryImpl({required GoogleCloudSttDatasource stt}) : _stt = stt;

  final GoogleCloudSttDatasource _stt;

  // ---------------------------------------------------------------------------
  // STT — Google Cloud Speech-to-Text
  // ---------------------------------------------------------------------------

  @override
  Future<void> initializeVoiceEngine() async {
    // No setup required; connection is established on first transcription call.
  }

  @override
  Future<void> startRealTimeTranscription() => _stt.startStreaming();

  @override
  Stream<TranscriptEntity> streamRealTimeTranscription() =>
      _stt.transcriptStream;

  @override
  Future<TranscriptEntity?> stopAudioStream() => _stt.stopStreaming();

  // Web batch path -----------------------------------------------------------

  @override
  Future<void> startRecording() => _stt.startRecording();

  @override
  Future<TranscriptEntity> stopAndTranscribe() => _stt.stopAndTranscribe();

  @override
  Stream<AudioEntity> streamAudioInput() => const Stream.empty();

  @override
  Future<TranscriptEntity> transcribeAudio(AudioEntity audio) {
    throw UnimplementedError('Use stopAndTranscribe() for the web batch path.');
  }

  // ---------------------------------------------------------------------------
  // TTS — handled by GeminiTtsRepositoryImpl / ttsProvider (separate layer)
  // ---------------------------------------------------------------------------

  @override
  Future<AudioEntity> synthesizeSpeech({
    required String text,
    required String voiceId,
    String? emotionalTone,
  }) {
    throw UnimplementedError('Use ttsProvider for speech synthesis.');
  }

  @override
  Future<void> playAudio(AudioEntity audio) async {}

  @override
  Future<void> stopPlayback() async {}

  // ---------------------------------------------------------------------------
  // Permissions
  // ---------------------------------------------------------------------------

  @override
  Future<bool> hasMicrophonePermission() async => true;

  @override
  Future<bool> requestMicrophonePermission() async => true;

  // ---------------------------------------------------------------------------
  // Misc
  // ---------------------------------------------------------------------------

  @override
  Future<List<String>> getAvailableVoiceIds() async => const [];

  @override
  Future<void> setSpeechRate(double rate) async {}

  @override
  Future<double?> getCurrentAmplitude() => _stt.getAmplitude();

  @override
  Future<void> dispose() => _stt.dispose();
}
