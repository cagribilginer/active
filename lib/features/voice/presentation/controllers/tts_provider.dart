import 'package:active/core/di/service_locator.dart';
import 'package:active/features/voice/data/datasources/gemini_tts_datasource.dart';
import 'package:active/features/voice/domain/models/gemini_voice.dart';
import 'package:active/features/voice/domain/repositories/tts_repository.dart';
import 'package:active/features/voice/domain/usecases/speak_text_usecase.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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

/// The Gemini TTS API has been called and audio is playing.
final class TtsStateSpeaking extends TtsState {
  const TtsStateSpeaking();
}

/// An error occurred during synthesis or playback.
final class TtsStateError extends TtsState {
  final String message;
  const TtsStateError(this.message);
}

// ─── Notifier ────────────────────────────────────────────────────────────────

/// Manages the TTS lifecycle and exposes [speak] / [stop] to the UI layer.
///
/// ## Usage from any widget or other notifier
/// ```dart
/// // Speak text:
/// ref.read(ttsProvider.notifier).speak('Welcome to ACTIVE!');
///
/// // Stop playback:
/// ref.read(ttsProvider.notifier).stop();
///
/// // Observe state:
/// final ttsState = ref.watch(ttsProvider);
/// if (ttsState is TtsStateSpeaking) { … }
/// ```
class TtsNotifier extends StateNotifier<TtsState> {
  TtsNotifier({
    required SpeakTextUseCase speakUseCase,
    required TtsRepository repository,
  })  : _speakUseCase = speakUseCase,
        _repository   = repository,
        super(const TtsStateIdle());

  final SpeakTextUseCase _speakUseCase;
  final TtsRepository    _repository;

  /// Synthesises and plays [text] via Gemini TTS.
  ///
  /// [voice] selects the Gemini pre-built voice; defaults to
  /// [GeminiVoice.defaultVoice] when omitted.
  ///
  /// If audio is already playing, it is stopped before starting the new
  /// request so back-to-back calls never overlap.
  ///
  /// Usage:
  /// ```dart
  /// // Default voice (Kore):
  /// ref.read(ttsProvider.notifier).speak('Hello!');
  ///
  /// // Specific voice:
  /// ref.read(ttsProvider.notifier).speak('Hello!', voice: GeminiVoice.aoede);
  /// ```
  Future<void> speak(
    String text, {
    GeminiVoice voice = GeminiVoice.defaultVoice,
  }) async {
    if (state is TtsStateSpeaking) {
      await _repository.stop();
    }

    state = const TtsStateSpeaking();
    try {
      await _speakUseCase(SpeakTextParams(text: text, voice: voice));
      state = const TtsStateIdle();
    } on GeminiTtsException catch (e) {
      state = TtsStateError(e.message);
    } catch (e) {
      state = TtsStateError(e.toString());
    }
  }

  /// Stops any active playback immediately.
  Future<void> stop() async {
    try {
      await _repository.stop();
    } finally {
      state = const TtsStateIdle();
    }
  }
}

// ─── Provider ─────────────────────────────────────────────────────────────────

/// Main entry point for TTS in the Riverpod widget tree.
final ttsProvider = StateNotifierProvider<TtsNotifier, TtsState>(
  (ref) => TtsNotifier(
    speakUseCase: ref.watch(speakTextUseCaseProvider),
    repository:   ref.watch(ttsRepositoryProvider),
  ),
);
