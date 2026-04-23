/// Audio capture configuration shared by all STT datasources.
///
/// ## Platform audio strategy
///
/// | Platform | Capture                  | Encoding                       |
/// |----------|--------------------------|--------------------------------|
/// | Web      | dart:html MediaRecorder  | webm/opus  (self-describing)   |
/// | Native   | record AudioRecorder     | LINEAR16 raw PCM @ 16 kHz mono |
///
/// On web the webm/opus container produced by MediaRecorder is self-describing
/// — the STT backend auto-detects format, channels, and sample-rate from its
/// headers so [webSampleRate] is informational only.
///
/// On native raw PCM has no container, so [nativeSampleRate] and [channels]
/// must be declared explicitly in both the recorder config and the STT request.
class VoiceConfig {
  VoiceConfig._();

  /// PCM sample rate for native platforms (Android / iOS / desktop).
  static const int nativeSampleRate = 16000;

  /// MediaRecorder default sample rate for Chrome / Edge.
  static const int webSampleRate = 48000;

  /// Mono channel — used for native PCM recorder config and STT requests.
  static const int channels = 1;
}
