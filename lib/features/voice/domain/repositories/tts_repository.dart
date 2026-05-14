import 'package:active/features/voice/domain/models/gemini_voice.dart';

/// Abstract repository for Text-to-Speech operations.
///
/// Kept deliberately separate from [VoiceRepository] so that STT (Google Cloud
/// Speech v2) and TTS (Gemini) can evolve independently — different API
/// providers, different credentials, different playback lifecycles.
abstract class TtsRepository {
  /// Returns `true` when a TTS API key is configured and the service is ready.
  bool get isConfigured;

  /// Starts a fresh queued-speech session for streamed response segments.
  ///
  /// Stops any in-progress playback and resets the internal queue so the next
  /// [enqueueSpeechSegment] call begins a new utterance.
  Future<void> startQueuedSpeech();

  /// Synthesizes [text] as a single Gemini call and appends the resulting
  /// audio to the active queued-speech session. Must not stop existing
  /// playback. Throws [GeminiTtsException] on API errors.
  Future<void> enqueueSpeechSegment(
    String text, {
    GeminiVoice voice = GeminiVoice.defaultVoice,
    String performancePrompt = kDefaultGeminiTtsPerformancePrompt,
  });

  /// Waits for queued synthesis/playback to finish.
  Future<void> finishQueuedSpeech();

  /// Stops any in-progress audio playback immediately.
  Future<void> stop();

  /// Sets output level on the underlying player (`0.0` … `1.0`).
  Future<void> setPlaybackVolume(double volume);

  /// Releases the underlying audio player and any held resources.
  Future<void> dispose();
}
