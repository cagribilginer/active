import 'package:active/features/voice/data/datasources/deepgram_realtime_datasource.dart';
import 'package:active/features/voice/domain/entities/audio_entity.dart';
import 'package:active/features/voice/domain/entities/transcript_entity.dart';
import 'package:active/features/voice/domain/repositories/voice_repository.dart';

/// Concrete implementation of [VoiceRepository].
///
/// STT is handled by [DeepgramRealtimeDataSource] (WebSocket streaming).
/// TTS is not yet implemented (placeholder stubs satisfy the interface).
class VoiceRepositoryImpl implements VoiceRepository {
  VoiceRepositoryImpl({required DeepgramRealtimeDataSource deepgram})
      : _deepgram = deepgram;

  final DeepgramRealtimeDataSource _deepgram;

  // ---------------------------------------------------------------------------
  // STT — real-time Deepgram path
  // ---------------------------------------------------------------------------

  @override
  Future<void> initializeVoiceEngine() async {
    // No setup required; connection is established on startRealTimeTranscription.
  }

  @override
  Future<void> startRealTimeTranscription() => _deepgram.startStreaming();

  @override
  Stream<TranscriptEntity> streamRealTimeTranscription() =>
      _deepgram.transcriptStream;

  @override
  Future<void> stopAudioStream() => _deepgram.stopStreaming();

  // Web batch path -----------------------------------------------------------

  @override
  Future<void> startRecording() => _deepgram.startRecording();

  @override
  Future<TranscriptEntity> stopAndTranscribe() =>
      _deepgram.stopAndTranscribe();

  @override
  Stream<AudioEntity> streamAudioInput() {
    // Not used in the real-time Deepgram path.
    return const Stream.empty();
  }

  @override
  Future<TranscriptEntity> transcribeAudio(AudioEntity audio) {
    throw UnimplementedError(
      'Use stopAndTranscribe() for the web batch path.',
    );
  }

  // ---------------------------------------------------------------------------
  // TTS — stubs (to be implemented with ElevenLabs in a later sprint)
  // ---------------------------------------------------------------------------

  @override
  Future<AudioEntity> synthesizeSpeech({
    required String text,
    required String voiceId,
    String? emotionalTone,
  }) {
    throw UnimplementedError('TTS not yet implemented.');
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
  Future<void> dispose() => _deepgram.dispose();
}
