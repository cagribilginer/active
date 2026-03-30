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

/// Manages the full hold-to-talk lifecycle.
///
/// ## Web (Chrome) — HTTP batch path
///
///   VoiceStateIdle
///     ──[tap down]──> VoiceStateListening  (mic recording via MediaRecorder)
///     ──[tap up]────> VoiceStateProcessing (bytes POSTed to Deepgram REST)
///     ──[response]──> VoiceStateTranscribed
///     ──[error]─────> VoiceStateError
///
/// ## Native — WebSocket streaming path
///
///   VoiceStateIdle
///     ──[tap down]──> VoiceStateListening  (interim results streamed)
///     ──[tap up]────> VoiceStateTranscribed
///     ──[error]─────> VoiceStateError
class VoiceControllerNotifier extends StateNotifier<VoiceState> {
  VoiceControllerNotifier(this._repository) : super(const VoiceStateIdle());

  final VoiceRepository _repository;
  StreamSubscription<TranscriptEntity>? _transcriptSub;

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

  void reset() {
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
