/// Default style / persona line for Gemini TTS (API `prompt` / tone field).
const kDefaultGeminiTtsPerformancePrompt = 'Friendly and casual friend.';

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
  aoede,
  leda,
  orus,
  callirrhoe,
  autonoe,
  enceladus,
  iapetus,
  umbriel,
  algenib,
  rasalgethi,
  laomedeia,
  achernar,
  alnilam,
  schedar,
  gachna,
  sulafat,
  despina,
  erinome,
  vindemiatrix,
  sadaltager,
  zephyr;

  /// The voice identifier sent to the Gemini API.
  String get apiName {
    return switch (this) {
      GeminiVoice.puck => 'Puck',
      GeminiVoice.charon => 'Charon',
      GeminiVoice.kore => 'Kore',
      GeminiVoice.fenrir => 'Fenrir',
      GeminiVoice.aoede => 'Aoede',
      GeminiVoice.leda => 'Leda',
      GeminiVoice.orus => 'Orus',
      GeminiVoice.callirrhoe => 'Callirrhoe',
      GeminiVoice.autonoe => 'Autonoe',
      GeminiVoice.enceladus => 'Enceladus',
      GeminiVoice.iapetus => 'Iapetus',
      GeminiVoice.umbriel => 'Umbriel',
      GeminiVoice.algenib => 'Algenib',
      GeminiVoice.rasalgethi => 'Rasalgethi',
      GeminiVoice.laomedeia => 'Laomedeia',
      GeminiVoice.achernar => 'Achernar',
      GeminiVoice.alnilam => 'Alnilam',
      GeminiVoice.schedar => 'Schedar',
      GeminiVoice.gachna => 'Gachna',
      GeminiVoice.sulafat => 'Sulafat',
      GeminiVoice.despina => 'Despina',
      GeminiVoice.erinome => 'Erinome',
      GeminiVoice.vindemiatrix => 'Vindemiatrix',
      GeminiVoice.sadaltager => 'Sadaltager',
      GeminiVoice.zephyr => 'Zephyr',
    };
  }

  /// Maps backend JSON voice strings to an enum value.
  ///
  /// Accepts both enum-style ("kore") and API-style ("Kore") names.
  static GeminiVoice fromBackend(String? raw) {
    if (raw == null || raw.trim().isEmpty) return defaultVoice;
    final normalized = raw.trim().toLowerCase();
    for (final voice in GeminiVoice.values) {
      if (voice.name.toLowerCase() == normalized ||
          voice.apiName.toLowerCase() == normalized) {
        return voice;
      }
    }
    return defaultVoice;
  }

  /// The default voice used when none is explicitly specified.
  static const defaultVoice = GeminiVoice.callirrhoe;
}
