import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:active/features/voice/domain/repositories/voice_repository.dart';
import 'package:active/features/voice/domain/entities/audio_entity.dart';
import 'package:active/features/voice/domain/entities/transcript_entity.dart';
import 'package:active/core/di/service_locator.dart';

/// Provider for VoiceRepository
final voiceRepositoryProvider = Provider<VoiceRepository>((ref) {
  return getIt<VoiceRepository>();
});

/// StateNotifier for managing voice interaction state
class VoiceControllerNotifier extends StateNotifier<VoiceState> {
  final VoiceRepository _repository;

  VoiceControllerNotifier(this._repository)
      : super(const VoiceState.idle());

  /// Start listening for audio
  Future<void> startListening() async {
    state = const VoiceState.listening();
    try {
      // Stream audio input
      await _repository.streamAudioInput().listen(
        (audio) {
          // Handle audio chunks
        },
      ).asFuture();
    } catch (e) {
      state = VoiceState.error(message: e.toString());
    }
  }

  /// Stop audio stream
  Future<void> stopListening() async {
    await _repository.stopAudioStream();
    state = const VoiceState.processingTranscript();
  }

  /// Transcribe audio
  Future<void> transcribeAudio(AudioEntity audio) async {
    state = const VoiceState.transcribing();
    try {
      final transcript = await _repository.transcribeAudio(audio);
      state = VoiceState.transcribed(transcript: transcript);
    } catch (e) {
      state = VoiceState.error(message: e.toString());
    }
  }

  /// Synthesize and play speech
  Future<void> synthesizeSpeech({
    required String text,
    required String voiceId,
    String? emotionalTone,
  }) async {
    state = const VoiceState.synthesizing();
    try {
      final audio = await _repository.synthesizeSpeech(
        text: text,
        voiceId: voiceId,
        emotionalTone: emotionalTone,
      );
      await _repository.playAudio(audio);
      state = const VoiceState.playing();
    } catch (e) {
      state = VoiceState.error(message: e.toString());
    }
  }

  /// Stop playback
  Future<void> stopPlayback() async {
    await _repository.stopPlayback();
    state = const VoiceState.idle();
  }
}

/// Voice State
sealed class VoiceState {
  const VoiceState();

  const factory VoiceState.idle() = _Idle;
  const factory VoiceState.listening() = _Listening;
  const factory VoiceState.processingTranscript() = _ProcessingTranscript;
  const factory VoiceState.transcribing() = _Transcribing;
  const factory VoiceState.transcribed({required TranscriptEntity transcript}) = _Transcribed;
  const factory VoiceState.synthesizing() = _Synthesizing;
  const factory VoiceState.playing() = _Playing;
  const factory VoiceState.error({required String message}) = _Error;
}

class _Idle extends VoiceState {
  const _Idle();
}

class _Listening extends VoiceState {
  const _Listening();
}

class _ProcessingTranscript extends VoiceState {
  const _ProcessingTranscript();
}

class _Transcribing extends VoiceState {
  const _Transcribing();
}

class _Transcribed extends VoiceState {
  final TranscriptEntity transcript;
  const _Transcribed({required this.transcript});
}

class _Synthesizing extends VoiceState {
  const _Synthesizing();
}

class _Playing extends VoiceState {
  const _Playing();
}

class _Error extends VoiceState {
  final String message;
  const _Error({required this.message});
}

/// Provider for VoiceControllerNotifier
final voiceControllerNotifierProvider =
    StateNotifierProvider<VoiceControllerNotifier, VoiceState>(
  (ref) => VoiceControllerNotifier(ref.watch(voiceRepositoryProvider)),
);
