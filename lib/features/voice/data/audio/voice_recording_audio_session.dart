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
/// [AVAudioSessionMode.measurement] is Apple's recommended mode for apps that
/// capture raw microphone input (e.g. speech recognisers, meters). It bypasses
/// automatic gain control and noise-reduction DSP that [spokenAudio] (a
/// playback-oriented mode) applies — making it the correct choice here.
Future<void> ensureVoiceRecordingAudioSession() async {
  if (kIsWeb) return;
  try {
    final session = await AudioSession.instance;
    await session.configure(
      AudioSessionConfiguration(
        avAudioSessionCategory: AVAudioSessionCategory.playAndRecord,
        avAudioSessionMode: AVAudioSessionMode.measurement,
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
