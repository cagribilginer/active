import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:active/core/di/service_locator.dart';
import 'package:active/features/voice/data/audio/tts_audio_session.dart';
import 'package:active/features/voice/data/gemini_tts_exception.dart';
import 'package:active/features/voice/domain/models/gemini_voice.dart';
import 'package:active/features/voice/domain/repositories/tts_repository.dart';
import 'package:active/features/voice/domain/usecases/speak_text_usecase.dart';

// ─── Repository & use-case providers ────────────────────────────────────────

/// Exposes the [TtsRepository] singleton registered in GetIt.
final ttsRepositoryProvider = Provider<TtsRepository>(
  (ref) => getIt<TtsRepository>(),
);

/// Exposes [SpeakTextUseCase] backed by the [ttsRepositoryProvider].
final speakTextUseCaseProvider = Provider<SpeakTextUseCase>(
  (ref) => SpeakTextUseCase(ref.watch(ttsRepositoryProvider)),
);

// ─── State ───────────────────────────────────────────────────────────────────

/// Represents the current playback lifecycle of the TTS feature.
sealed class TtsState {
  const TtsState();
}

/// No synthesis or playback is in progress.
final class TtsStateIdle extends TtsState {
  const TtsStateIdle();
}

/// The TTS API has been called and audio is playing.
final class TtsStateSpeaking extends TtsState {
  const TtsStateSpeaking();
}

/// An error occurred during synthesis or playback.
final class TtsStateError extends TtsState {
  const TtsStateError(this.message);
  final String message;
}

/// Phase + UI flags for the TTS stack (mute applies to [just_audio] volume).
@immutable
class TtsControllerState {
  const TtsControllerState({
    required this.phase,
    this.isMuted = false,
  });

  final TtsState phase;
  final bool isMuted;

  TtsControllerState copyWith({
    TtsState? phase,
    bool? isMuted,
  }) {
    return TtsControllerState(
      phase: phase ?? this.phase,
      isMuted: isMuted ?? this.isMuted,
    );
  }
}

// ─── Notifier ────────────────────────────────────────────────────────────────

/// Manages the TTS lifecycle and exposes [speak] / [stop] / [toggleMute].
class TtsNotifier extends StateNotifier<TtsControllerState> {
  TtsNotifier({
    required SpeakTextUseCase speakUseCase,
    required TtsRepository repository,
  })  : _speakUseCase = speakUseCase,
        _repository = repository,
        super(const TtsControllerState(phase: TtsStateIdle()));

  final SpeakTextUseCase _speakUseCase;
  final TtsRepository _repository;

  /// Output level restored after unmute (mute forces `0.0` without stopping playback).
  double _volumeWhenAudible = 1.0;

  Future<void> speak(
    String text, {
    GeminiVoice voice = GeminiVoice.defaultVoice,
    String performancePrompt = kDefaultGeminiTtsPerformancePrompt,
  }) async {
    if (state.phase is TtsStateSpeaking) {
      await _repository.stop();
    }

    state = state.copyWith(phase: const TtsStateSpeaking());
    try {
      // ignore: avoid_print
      print('🎧 BEFORE ensureTtsPlaybackThroughSilentSwitch');
      await ensureTtsPlaybackThroughSilentSwitch();
      // ignore: avoid_print
      print('🎧 AFTER ensureTtsPlaybackThroughSilentSwitch');

      final effectiveVolume = state.isMuted ? 0.0 : _volumeWhenAudible;
      await _repository.setPlaybackVolume(effectiveVolume);
      debugPrint(
        '[Gemini TTS] TtsNotifier.speak: muted=${state.isMuted} '
        'playerVolume=$effectiveVolume',
      );

      await _speakUseCase(
        SpeakTextParams(
          text: text,
          voice: voice,
          performancePrompt: performancePrompt,
        ),
      );

      await _repository.setPlaybackVolume(effectiveVolume);
      state = state.copyWith(phase: const TtsStateIdle());
    } on GeminiTtsException catch (e) {
      // ignore: avoid_print
      print('❌ TTS ERROR: $e');
      state = state.copyWith(phase: TtsStateError(e.message));
    } catch (e) {
      // ignore: avoid_print
      print('❌ TTS ERROR: $e');
      state = state.copyWith(phase: TtsStateError(e.toString()));
    }
  }

  Future<void> startQueuedSpeech() async {
    state = state.copyWith(phase: const TtsStateSpeaking());
    await ensureTtsPlaybackThroughSilentSwitch();
    final effectiveVolume = state.isMuted ? 0.0 : _volumeWhenAudible;
    await _repository.setPlaybackVolume(effectiveVolume);
    await _repository.startQueuedSpeech();
    await _repository.setPlaybackVolume(effectiveVolume);
  }

  Future<void> enqueueSpeechSegment(
    String text, {
    GeminiVoice voice = GeminiVoice.defaultVoice,
    String performancePrompt = kDefaultGeminiTtsPerformancePrompt,
  }) async {
    final effectiveVolume = state.isMuted ? 0.0 : _volumeWhenAudible;
    await _repository.setPlaybackVolume(effectiveVolume);
    await _repository.enqueueSpeechSegment(
      text,
      voice: voice,
      performancePrompt: performancePrompt,
    );
  }

  Future<void> finishQueuedSpeech() async {
    try {
      await _repository.finishQueuedSpeech();
      state = state.copyWith(phase: const TtsStateIdle());
    } catch (e) {
      state = state.copyWith(phase: TtsStateError(e.toString()));
    }
  }

  /// Stops any active playback immediately.
  Future<void> stop() async {
    try {
      await _repository.stop();
    } finally {
      state = state.copyWith(phase: const TtsStateIdle());
    }
  }

  /// Sets player volume to `0.0` when muted without stopping synthesis or playback.
  ///
  /// Unmuting restores [_volumeWhenAudible] (default `1.0`) so dialogue continues
  /// from the current playback position.
  Future<void> toggleMute(bool isMuted) async {
    state = state.copyWith(isMuted: isMuted);
    final v = isMuted ? 0.0 : _volumeWhenAudible;
    await _repository.setPlaybackVolume(v);
    debugPrint(
      '[Gemini TTS] toggleMute: muted=$isMuted playerVolume=$v',
    );
  }

  /// Updates the level used when unmuted. Does not apply while muted.
  void setAudibleVolumeLevel(double volume) {
    _volumeWhenAudible = volume.clamp(0.0, 1.0);
    if (!state.isMuted) {
      _repository.setPlaybackVolume(_volumeWhenAudible).ignore();
    }
  }
}

// ─── Provider ─────────────────────────────────────────────────────────────────

/// Main entry point for TTS in the Riverpod widget tree.
final ttsProvider =
    StateNotifierProvider<TtsNotifier, TtsControllerState>(
  (ref) => TtsNotifier(
    speakUseCase: ref.watch(speakTextUseCaseProvider),
    repository: ref.watch(ttsRepositoryProvider),
  ),
);
