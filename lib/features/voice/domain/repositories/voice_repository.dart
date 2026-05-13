import 'package:active/features/voice/domain/entities/audio_entity.dart';
import 'package:active/features/voice/domain/entities/transcript_entity.dart';

/// Abstract repository for voice interaction operations (STT/TTS)
abstract class VoiceRepository {
  /// Initialize speech recognition and synthesis engines
  Future<void> initializeVoiceEngine();

  /// Stream audio input from microphone
  Stream<AudioEntity> streamAudioInput();

  /// Stop current audio stream and return the transcript (native path).
  ///
  /// Returns `null` when no audio was captured.
  /// Throws on transcription errors so callers can surface them in the UI.
  Future<TranscriptEntity?> stopAudioStream();

  /// Transcribe audio using Whisper STT API
  Future<TranscriptEntity> transcribeAudio(AudioEntity audio);

  /// Open the microphone and start buffering PCM audio for STT (native)
  Future<void> startRealTimeTranscription();

  /// Stream real-time transcription during recording (native)
  Stream<TranscriptEntity> streamRealTimeTranscription();

  /// Start accumulating audio in memory — no WebSocket opened (web batch path)
  Future<void> startRecording();

  /// Stop recording, POST audio to Google Cloud STT v2, return transcript (web batch path)
  Future<TranscriptEntity> stopAndTranscribe();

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

  /// Returns the current microphone amplitude in dBFS while recording.
  ///
  /// Returns `null` on web or when the microphone is not active.
  /// Typical range: –160 (silence) … 0 (clip). Speech is usually > –40 dBFS.
  Future<double?> getCurrentAmplitude();
}
