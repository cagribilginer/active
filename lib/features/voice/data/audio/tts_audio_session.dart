import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';

/// Configures the OS audio session so [just_audio] playback is treated as
/// **media / spoken audio**, not ambient-only output.
///
/// On **iOS**, uses [AVAudioSessionCategory.playback] +
/// [AVAudioSessionMode.spokenAudio] with **mixWithOthers** and **duckOthers**
/// so an active **ARKit / camera session** reconfiguring the shared audio
/// graph is less likely to exclusively seize or tear down our playback session.
///
/// On **Android**, keeps speech attributes but requests transient focus with
/// may-duck so AR / camera pipelines can coexist more gracefully than with
/// a hard exclusive `gain`.
///
/// **Web**: no-op (no `AudioSession` plugin support).
Future<void> ensureTtsPlaybackThroughSilentSwitch() async {
  if (kIsWeb) return;
  try {
    final session = await AudioSession.instance;
    await session.configure(
      const AudioSessionConfiguration.speech().copyWith(
        avAudioSessionCategoryOptions:
            AVAudioSessionCategoryOptions.mixWithOthers |
            AVAudioSessionCategoryOptions.duckOthers,
        androidAudioFocusGainType: AndroidAudioFocusGainType.gainTransientMayDuck,
        androidWillPauseWhenDucked: false,
      ),
    );
  } catch (e, st) {
    debugPrint('[TTS] ensureTtsPlaybackThroughSilentSwitch failed: $e\n$st');
  }
}
