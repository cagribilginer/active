import 'package:active/features/voice/domain/models/gemini_voice.dart';
import 'package:active/features/voice/domain/repositories/tts_repository.dart';

/// Synthesises and plays [params.text] via the configured TTS provider.
///
/// Follows the same callable use-case pattern used throughout the project
/// (e.g. [PlaceGeospatialAnchorUsecase]):
///   • Constructor accepts the repository.
///   • `call()` operator accepts typed [SpeakTextParams].
///   • Error handling is delegated to the repository implementation.
class SpeakTextUseCase {
  const SpeakTextUseCase(this._repository);

  final TtsRepository _repository;

  Future<void> call(SpeakTextParams params) => _repository.speak(
        params.text,
        voice: params.voice,
        performancePrompt: params.performancePrompt,
      );
}

class SpeakTextParams {
  const SpeakTextParams({
    required this.text,
    this.voice = GeminiVoice.defaultVoice,
    this.performancePrompt = kDefaultGeminiTtsPerformancePrompt,
  });

  final String text;

  /// The Gemini voice to use for this utterance.
  final GeminiVoice voice;

  /// Tone / character instructions (Gemini TTS `prompt` field).
  final String performancePrompt;
}
