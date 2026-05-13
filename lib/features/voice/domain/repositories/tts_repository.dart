import 'package:active/features/voice/domain/models/gemini_voice.dart';

/// Abstract repository for Text-to-Speech operations.
///
/// Kept deliberately separate from [VoiceRepository] so that STT (Google Cloud
/// Speech v2) and TTS (Gemini) can evolve independently — different API
/// providers, different credentials, different playback lifecycles.
abstract class TtsRepository {
  /// Returns `true` when a TTS API key is configured and the service is ready.
  bool get isConfigured;

  /// Synthesizes [text] with [voice] and plays the resulting audio immediately.
  ///
  /// [voice] defaults to [GeminiVoice.defaultVoice] when omitted.
  /// No-ops when [isConfigured] is `false` or [text] is blank.
  /// Throws [GeminiTtsException] (or a subtype) on API errors so callers
  /// may surface the error in the UI via [TtsState.error].
  Future<void> speak(
    String text, {
    GeminiVoice voice = GeminiVoice.defaultVoice,
    String performancePrompt = kDefaultGeminiTtsPerformancePrompt,
  });

  /// Starts a fresh queued-speech session for streamed response segments.
  Future<void> startQueuedSpeech();

  /// Synthesizes [text] and appends it to the active queued-speech session.
  ///
  /// Unlike [speak], this must not stop existing playback.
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
