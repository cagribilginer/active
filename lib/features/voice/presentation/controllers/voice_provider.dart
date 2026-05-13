import 'dart:async';

import 'package:active/core/di/service_locator.dart';
import 'package:active/features/voice/domain/entities/transcript_entity.dart';
import 'package:active/features/voice/domain/repositories/voice_repository.dart';
import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';

// ---------------------------------------------------------------------------
// Repository provider
// ---------------------------------------------------------------------------

final voiceRepositoryProvider = Provider<VoiceRepository>(
  (ref) => getIt<VoiceRepository>(),
);

// ---------------------------------------------------------------------------
// StateNotifier
// ---------------------------------------------------------------------------

/// Manages voice interaction state for both hold-to-talk and tap-to-talk.
///
/// ## Hold-to-talk (chat input bar mic button)
///
///   VoiceStateIdle
///     ──[onPointerDown]──> VoiceStateListening
///     ──[onPointerUp]────> VoiceStateProcessing → VoiceStateTranscribed
///
/// ## Tap-to-talk with auto-stop (Speak nav-bar button)
///
///   VoiceStateIdle
///     ──[tap]───────────> VoiceStateListening
///     ──[silence 2 s OR second tap]──> VoiceStateProcessing → VoiceStateTranscribed
///
/// ## Native stop path
/// `stopAudioStream()` stops the recorder, POSTs buffered PCM to Google Cloud
/// STT, and returns the [TranscriptEntity] directly. The notifier does **not**
/// rely on a sync-stream side-channel; the result flows through the return
/// value, eliminating the `_onTranscript` guard / state-reading race.
///
/// ## Silence detection (native only)
/// Amplitude is polled every [_kPollInterval]. When [_kSilentSamplesNeeded]
/// consecutive samples fall below [_kSilenceDbfs] the mic stops automatically.
/// On web a [_kWebMaxDuration] hard-stop timer is used instead.
class VoiceControllerNotifier extends StateNotifier<VoiceState> {
  VoiceControllerNotifier(this._repository) : super(const VoiceStateIdle());

  final VoiceRepository _repository;

  // ── Tap-to-talk silence detection constants ──────────────────────────────
  static const double _kSilenceDbfs      = -40.0;
  static const Duration _kPollInterval   = Duration(milliseconds: 250);
  static const int _kSilentSamplesNeeded = 8;   // 8 × 250 ms = 2.0 s
  static const Duration _kStartDelay     = Duration(milliseconds: 400);
  static const Duration _kWebMaxDuration = Duration(seconds: 15);

  Timer? _amplitudePoller;
  Timer? _webStopTimer;
  int _silentCount = 0;

  // True only after startRealTimeTranscription() fully completes.
  // Guards stopHoldToTalk() from racing with an in-progress start.
  bool _recordingStarted = false;

  // -------------------------------------------------------------------------
  // Public API
  // -------------------------------------------------------------------------

  Future<void> startHoldToTalk() async {
    _recordingStarted = false;
    state = const VoiceStateListening(interimText: '', finalText: '');

    if (kIsWeb) {
      try {
        await _repository.startRecording();
      } catch (e) {
        state = VoiceStateError(message: _friendly(e));
      }
    } else {
      try {
        await _repository.startRealTimeTranscription();
        _recordingStarted = true;
        debugPrint('[VOICE] startHoldToTalk: recording started ✅');
      } catch (e) {
        debugPrint('[VOICE] startHoldToTalk: ERROR starting recording — $e');
        state = VoiceStateError(message: _friendly(e));
      }
    }
  }

  Future<void> stopHoldToTalk() async {
    if (kIsWeb) {
      state = const VoiceStateProcessing();
      try {
        final transcript = await _repository.stopAndTranscribe();
        state = VoiceStateTranscribed(transcript: transcript);
      } catch (e) {
        state = VoiceStateError(message: _friendly(e));
      }
    } else {
      // Guard: if the user released before startRealTimeTranscription()
      // completed (quick tap), the recorder was never opened.
      if (!_recordingStarted) {
        debugPrint('[VOICE] stopHoldToTalk: guard fired — recording never started (quick tap), returning Idle');
        state = const VoiceStateIdle();
        return;
      }
      _recordingStarted = false;
      state = const VoiceStateProcessing();
      debugPrint('[VOICE] stopHoldToTalk: state=Processing — awaiting STT result…');
      try {
        final transcript = await _repository.stopAudioStream();
        debugPrint(
          '[VOICE] stopHoldToTalk: transcript='
          '${transcript == null ? 'null' : '"${transcript.text}" (${transcript.text.length} chars)'}',
        );
        if (transcript != null && transcript.text.isNotEmpty) {
          state = VoiceStateTranscribed(transcript: transcript);
        } else {
          state = const VoiceStateError(
            message: 'No speech detected. Try speaking closer to the mic.',
          );
        }
        debugPrint('[VOICE] stopHoldToTalk: final state → ${state.runtimeType}');
      } catch (e) {
        debugPrint('[VOICE] stopHoldToTalk: ERROR — $e');
        state = VoiceStateError(message: _friendly(e));
      }
    }
  }

  // ── Tap-to-talk public API ───────────────────────────────────────────────

  /// Single-tap to start; tapping again (or silence) stops automatically.
  Future<void> startTapToTalk() async {
    if (state is VoiceStateListening) {
      await stopTapToTalk();
      return;
    }

    _recordingStarted = false;
    state = const VoiceStateListening(interimText: '', finalText: '');

    if (kIsWeb) {
      try {
        await _repository.startRecording();
        _webStopTimer = Timer(_kWebMaxDuration, stopTapToTalk);
      } catch (e) {
        state = VoiceStateError(message: _friendly(e));
      }
    } else {
      try {
        await _repository.startRealTimeTranscription();
        _recordingStarted = true;
        // Brief delay so the mic initialises before we start reading amplitude.
        await Future<void>.delayed(_kStartDelay);
        _startAmplitudePolling();
      } catch (e) {
        state = VoiceStateError(message: _friendly(e));
      }
    }
  }

  /// Stops a tap-to-talk session, cancels timers, delegates to [stopHoldToTalk].
  Future<void> stopTapToTalk() async {
    _amplitudePoller?.cancel();
    _amplitudePoller = null;
    _webStopTimer?.cancel();
    _webStopTimer = null;
    await stopHoldToTalk();
  }

  // ── Silence detection ────────────────────────────────────────────────────

  void _startAmplitudePolling() {
    _silentCount = 0;
    _amplitudePoller?.cancel();
    _amplitudePoller = Timer.periodic(_kPollInterval, (_) async {
      if (state is! VoiceStateListening) {
        _amplitudePoller?.cancel();
        return;
      }
      final dBfs = await _repository.getCurrentAmplitude();
      if (dBfs == null) return;

      if (dBfs < _kSilenceDbfs) {
        _silentCount++;
        if (_silentCount >= _kSilentSamplesNeeded) {
          _amplitudePoller?.cancel();
          _amplitudePoller = null;
          await stopTapToTalk();
        }
      } else {
        _silentCount = 0;
      }
    });
  }

  // ── Reset ────────────────────────────────────────────────────────────────

  void reset() {
    _amplitudePoller?.cancel();
    _amplitudePoller = null;
    _webStopTimer?.cancel();
    _webStopTimer = null;
    _recordingStarted = false;
    state = const VoiceStateIdle();
  }

  // ── Helpers ──────────────────────────────────────────────────────────────

  String _friendly(Object e) {
    final msg = e.toString();
    return msg.startsWith('Exception: ') ? msg.substring(11) : msg;
  }

  @override
  void dispose() {
    _amplitudePoller?.cancel();
    _webStopTimer?.cancel();
    super.dispose();
  }
}

// ---------------------------------------------------------------------------
// VoiceState — public sealed class hierarchy
//
// All subclasses are declared in the same file (required by `sealed`).
// Public names allow the UI layer to use `is`, `as`, and switch expressions
// directly without needing re-exports.
// ---------------------------------------------------------------------------

sealed class VoiceState {
  const VoiceState();
}

/// No recording in progress.
final class VoiceStateIdle extends VoiceState {
  const VoiceStateIdle();
}

/// Microphone is active and audio is being captured.
///
/// On web (batch path) [interimText] / [finalText] remain empty until the
/// HTTP response arrives.  On native (streaming path) they update live.
final class VoiceStateListening extends VoiceState {
  final String interimText;
  final String finalText;

  const VoiceStateListening({
    required this.interimText,
    required this.finalText,
  });
}

/// Recording has stopped; audio is being sent to Google Cloud STT v2 for
/// transcription (batch — native and web).
final class VoiceStateProcessing extends VoiceState {
  const VoiceStateProcessing();
}

/// Transcription is complete and the result is available.
final class VoiceStateTranscribed extends VoiceState {
  final TranscriptEntity transcript;

  const VoiceStateTranscribed({required this.transcript});
}

/// An unrecoverable error occurred (permission denied, network failure, etc.).
final class VoiceStateError extends VoiceState {
  final String message;

  const VoiceStateError({required this.message});
}

// ---------------------------------------------------------------------------
// Provider
// ---------------------------------------------------------------------------

final voiceControllerNotifierProvider =
    StateNotifierProvider<VoiceControllerNotifier, VoiceState>(
  (ref) => VoiceControllerNotifier(ref.watch(voiceRepositoryProvider)),
);
