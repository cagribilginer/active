/// Officially supported Gemini pre-built TTS voices.
///
/// Pass to [SpeakTextParams.voice] / [TtsNotifier.speak] to override the
/// default.  The [apiName] getter returns the exact string expected by the
/// Gemini `prebuiltVoiceConfig.voiceName` field.
///
/// Source: https://ai.google.dev/gemini-api/docs/speech-generation
enum GeminiVoice {
  puck,
  charon,
  kore,
  fenrir,
  aoede;

  /// The voice identifier sent to the Gemini API.
  String get apiName {
    return switch (this) {
      GeminiVoice.puck   => 'Puck',
      GeminiVoice.charon => 'Charon',
      GeminiVoice.kore   => 'Kore',
      GeminiVoice.fenrir => 'Fenrir',
      GeminiVoice.aoede  => 'Aoede',
    };
  }

  /// The default voice used when none is explicitly specified.
  static const defaultVoice = GeminiVoice.kore;
}
