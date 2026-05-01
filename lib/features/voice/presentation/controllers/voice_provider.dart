import 'dart:async';

import 'package:active/core/di/service_locator.dart';
import 'package:active/features/voice/domain/entities/transcript_entity.dart';
import 'package:active/features/voice/domain/repositories/voice_repository.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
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
/// ## Hold-to-talk (existing — used in the chat input bar)
///
///   VoiceStateIdle
///     ──[onTapDown]──> VoiceStateListening
///     ──[onTapUp]────> VoiceStateProcessing → VoiceStateTranscribed
///
/// ## Tap-to-talk with auto-stop (used by the Speak nav-bar button)
///
///   VoiceStateIdle
///     ──[tap]───────> VoiceStateListening
///     ──[silence 2.0 s OR second tap]──> VoiceStateProcessing → VoiceStateTranscribed
///
/// ### Silence detection (native only)
/// Amplitude is polled every [_kPollInterval] via [VoiceRepository.getCurrentAmplitude].
/// When [_kSilentSamplesNeeded] consecutive samples fall below [_kSilenceDbfs],
/// recording stops automatically.  On web, a [_kWebMaxDuration] hard-stop timer
/// is used instead because the browser MediaRecorder does not expose amplitude.
class VoiceControllerNotifier extends StateNotifier<VoiceState> {
  VoiceControllerNotifier(this._repository) : super(const VoiceStateIdle());

  final VoiceRepository _repository;
  StreamSubscription<TranscriptEntity>? _transcriptSub;

  // ── Tap-to-talk silence detection constants ──────────────────────────────
  static const double _kSilenceDbfs       = -40.0;
  static const Duration _kPollInterval    = Duration(milliseconds: 250);
  static const int _kSilentSamplesNeeded  = 8;    //  8 × 250 ms = 2.0 s
  static const Duration _kStartDelay      = Duration(milliseconds: 400);
  static const Duration _kWebMaxDuration  = Duration(seconds: 15);

  Timer? _amplitudePoller;
  Timer? _webStopTimer;
  int _silentCount = 0;

  // -------------------------------------------------------------------------
  // Public API
  // -------------------------------------------------------------------------

  Future<void> startHoldToTalk() async {
    state = const VoiceStateListening(interimText: '', finalText: '');

    if (kIsWeb) {
      // Web: just start the MediaRecorder — no WebSocket opened here.
      try {
        await _repository.startRecording();
      } catch (e) {
        state = VoiceStateError(message: _friendly(e));
      }
    } else {
      // Native: open WebSocket + mic, subscribe to streaming transcript.
      try {
        await _repository.startRealTimeTranscription();
        await _transcriptSub?.cancel();
        _transcriptSub = _repository
            .streamRealTimeTranscription()
            .listen(_onTranscript, onError: _onError);
      } catch (e) {
        state = VoiceStateError(message: _friendly(e));
      }
    }
  }

  Future<void> stopHoldToTalk() async {
    if (kIsWeb) {
      // Web: stop MediaRecorder → HTTP POST → VoiceStateTranscribed.
      state = const VoiceStateProcessing();
      try {
        final transcript = await _repository.stopAndTranscribe();
        state = VoiceStateTranscribed(transcript: transcript);
      } catch (e) {
        state = VoiceStateError(message: _friendly(e));
      }
    } else {
      // Native: stop streaming, collect whatever was transcribed.
      await _repository.stopAudioStream();
      await _transcriptSub?.cancel();
      _transcriptSub = null;

      final current = state;
      if (current is VoiceStateListening) {
        final combined =
            '${current.finalText} ${current.interimText}'.trim();
        state = combined.isNotEmpty
            ? VoiceStateTranscribed(
                transcript: TranscriptEntity(
                  id: DateTime.now().millisecondsSinceEpoch.toString(),
                  text: combined,
                  confidence: 1.0,
                  isFinal: true,
                  timestamp: Duration.zero,
                  processingTime: Duration.zero,
                ),
              )
            : const VoiceStateIdle();
      } else {
        state = const VoiceStateIdle();
      }
    }
  }

  // ── Tap-to-talk public API ──────────────────────────────────────────────

  /// Single-tap to start; tapping again (or silence) stops automatically.
  ///
  /// On native: amplitude is polled every [_kPollInterval] — after
  /// [_kSilentSamplesNeeded] consecutive silent samples the mic is stopped.
  /// On web: a [_kWebMaxDuration] hard-stop timer fires automatically.
  Future<void> startTapToTalk() async {
    // Second tap → cancel active recording.
    if (state is VoiceStateListening) {
      await stopTapToTalk();
      return;
    }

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
        await _transcriptSub?.cancel();
        _transcriptSub = _repository
            .streamRealTimeTranscription()
            .listen(_onTranscript, onError: _onError);
        // Brief delay so the mic initialises before we start reading amplitude.
        await Future<void>.delayed(_kStartDelay);
        _startAmplitudePolling();
      } catch (e) {
        state = VoiceStateError(message: _friendly(e));
      }
    }
  }

  /// Stops a tap-to-talk session, cancels timers, and hands off to the
  /// existing [stopHoldToTalk] finalization (POST → transcript → state).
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
      if (dBfs == null) return; // web or mic not active

      if (dBfs < _kSilenceDbfs) {
        _silentCount++;
        if (_silentCount >= _kSilentSamplesNeeded) {
          _amplitudePoller?.cancel();
          _amplitudePoller = null;
          await stopTapToTalk();
        }
      } else {
        _silentCount = 0; // speech detected — reset counter
      }
    });
  }

  // ── Reset ────────────────────────────────────────────────────────────────

  void reset() {
    _amplitudePoller?.cancel();
    _amplitudePoller = null;
    _webStopTimer?.cancel();
    _webStopTimer = null;
    _transcriptSub?.cancel();
    _transcriptSub = null;
    state = const VoiceStateIdle();
  }

  // -------------------------------------------------------------------------
  // Private helpers
  // -------------------------------------------------------------------------

  void _onTranscript(TranscriptEntity t) {
    if (state is! VoiceStateListening) return;
    final current = state as VoiceStateListening;

    state = t.isFinal
        ? VoiceStateListening(
            interimText: '',
            finalText: '${current.finalText} ${t.text}'.trim(),
          )
        : VoiceStateListening(
            interimText: t.text,
            finalText: current.finalText,
          );
  }

  void _onError(Object e) {
    state = VoiceStateError(message: _friendly(e));
  }

  /// Strips the 'Exception: ' prefix for cleaner UI messages.
  String _friendly(Object e) {
    final msg = e.toString();
    return msg.startsWith('Exception: ') ? msg.substring(11) : msg;
  }

  @override
  void dispose() {
    _amplitudePoller?.cancel();
    _webStopTimer?.cancel();
    _transcriptSub?.cancel();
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

/// Recording has stopped; audio is being sent to Deepgram (web batch only).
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
