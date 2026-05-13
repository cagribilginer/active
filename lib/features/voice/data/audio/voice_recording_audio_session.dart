import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;

/// Puts the OS audio graph into a mode suitable for **microphone capture**
/// while coexisting with AR / camera and prior TTS playback sessions.
///
/// ### Why this is needed
/// TTS playback calls [ensureTtsPlaybackThroughSilentSwitch] which sets the
/// iOS AVAudioSession to a `speech` configuration and may leave it in a
/// deactivated state when playback ends. Without this call the `record`
/// package's AVAudioEngine opens successfully but the tap delivers no PCM
/// data, leaving the audio buffer empty.
///
/// ### Mode choice
/// [AVAudioSessionMode.voiceChat] is used instead of `measurement`.
/// `measurement` bypasses the device's voice-processing DSP (AGC, noise
/// suppression, echo cancellation). While that is appropriate for SPL meters,
/// it is counterproductive for cloud STT in an outdoor urban environment:
/// - Google Chirp 2 is trained on phone-DSP-processed audio — feeding it raw
///   unprocessed signal degrades accuracy in noisy conditions (traffic, wind).
/// - Without AGC, quiet speech stays too quiet for reliable recognition.
/// - Without echo cancellation, residual TTS speaker output can be picked up
///   by the mic and sent to the recogniser.
/// `voiceChat` keeps Apple's voice-processing pipeline active, which is exactly
/// what a speech-recognition application should use.
Future<void> ensureVoiceRecordingAudioSession() async {
  if (kIsWeb) return;
  try {
    final session = await AudioSession.instance;
    await session.configure(
      AudioSessionConfiguration(
        avAudioSessionCategory: AVAudioSessionCategory.playAndRecord,
        avAudioSessionMode: AVAudioSessionMode.voiceChat,
        avAudioSessionCategoryOptions:
            AVAudioSessionCategoryOptions.defaultToSpeaker |
            AVAudioSessionCategoryOptions.allowBluetooth |
            AVAudioSessionCategoryOptions.mixWithOthers,
        androidAudioAttributes: const AndroidAudioAttributes(
          contentType: AndroidAudioContentType.speech,
          usage: AndroidAudioUsage.voiceCommunication,
        ),
        androidAudioFocusGainType: AndroidAudioFocusGainType.gainTransientMayDuck,
        androidWillPauseWhenDucked: false,
      ),
    );
    // Explicitly activate the session. configure() sets the category/mode but
    // does NOT call setActive(true). TTS may have called setActive(false) when
    // its player stopped, so we must re-activate before opening the mic.
    await session.setActive(true);
  } catch (e, st) {
    debugPrint('[Voice STT] ensureVoiceRecordingAudioSession failed: $e\n$st');
  }
}
