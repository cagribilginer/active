import 'package:active/features/voice/domain/entities/audio_entity.dart';
import 'package:active/features/voice/domain/entities/transcript_entity.dart';

/// Abstract repository for voice interaction operations (STT/TTS)
abstract class VoiceRepository {
  /// Initialize speech recognition and synthesis engines
  Future<void> initializeVoiceEngine();

  /// Stream audio input from microphone
  Stream<AudioEntity> streamAudioInput();

  /// Stop current audio stream
  Future<void> stopAudioStream();

  /// Transcribe audio using Whisper STT API
  Future<TranscriptEntity> transcribeAudio(AudioEntity audio);

  /// Stream real-time transcription during recording
  Stream<TranscriptEntity> streamRealTimeTranscription();

  /// Synthesize speech from text using ElevenLabs
  /// [text]: Text to synthesize
  /// [voiceId]: ElevenLabs voice ID (can be modulated based on user state)
  /// [emotionalTone]: Optional tone parameter (calm, energetic, empathetic)
  Future<AudioEntity> synthesizeSpeech({
    required String text,
    required String voiceId,
    String? emotionalTone,
  });

  /// Play synthesized audio
  Future<void> playAudio(AudioEntity audio);

  /// Stop current audio playback
  Future<void> stopPlayback();

  /// Check microphone permissions
  Future<bool> hasMicrophonePermission();

  /// Request microphone permission
  Future<bool> requestMicrophonePermission();

  /// Get available ElevenLabs voice IDs for adaptation
  Future<List<String>> getAvailableVoiceIds();

  /// Adjust speech rate (for cognitive load adaptation)
  Future<void> setSpeechRate(double rate);

  /// Clear audio resources
  Future<void> dispose();
}
