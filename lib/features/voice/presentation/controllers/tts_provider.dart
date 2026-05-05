import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:active/core/di/service_locator.dart';
import 'package:active/features/voice/data/audio/tts_audio_session.dart';
import 'package:active/features/voice/data/datasources/gemini_tts_datasource.dart';
import 'package:active/features/voice/data/repositories/google_cloud_tts_repository_impl.dart';
import 'package:active/features/voice/domain/models/gemini_voice.dart';
import 'package:active/features/voice/domain/repositories/tts_repository.dart';
import 'package:active/features/voice/domain/usecases/speak_text_usecase.dart';

// ─── Repository & use-case providers ────────────────────────────────────────

/// Exposes the [TtsRepository] singleton registered in GetIt.
final ttsRepositoryProvider = Provider<TtsRepository>(
  (ref) => getIt<TtsRepository>(),
);

/// Same TTS stack as [ttsRepositoryProvider], typed as [GoogleCloudTtsRepositoryImpl]
/// so callers can use [GoogleCloudTtsRepositoryImpl.streamTextToSpeech].
final googleCloudTtsRepositoryProvider = Provider<GoogleCloudTtsRepositoryImpl>(
  (ref) => getIt<GoogleCloudTtsRepositoryImpl>(),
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

  Future<void> speak(
    String text, {
    GeminiVoice voice = GeminiVoice.defaultVoice,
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
      await _speakUseCase(SpeakTextParams(text: text, voice: voice));
      await _repository.setPlaybackVolume(state.isMuted ? 0.0 : 1.0);
      state = state.copyWith(phase: const TtsStateIdle());
    } on GeminiTtsException catch (e) {
      // ignore: avoid_print
      print('❌ TTS ERROR: $e');
      state = state.copyWith(phase: TtsStateError(e.message));
    } on GoogleCloudTtsException catch (e) {
      // ignore: avoid_print
      print('❌ TTS ERROR: $e');
      state = state.copyWith(phase: TtsStateError(e.message));
    } catch (e) {
      // ignore: avoid_print
      print('❌ TTS ERROR: $e');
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

  /// Sets volume to 0 when [isMuted] is true, or restores it to 1.0 when false.
  ///
  /// Playback and background synthesis are intentionally unaffected — the
  /// [AudioPlayer] keeps running at zero volume (TV-style mute). Calling this
  /// while [TtsStateSpeaking] is active leaves the state as [TtsStateSpeaking].
  Future<void> toggleMute(bool isMuted) async {
    state = state.copyWith(isMuted: isMuted);
    await _repository.setPlaybackVolume(isMuted ? 0.0 : 1.0);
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
