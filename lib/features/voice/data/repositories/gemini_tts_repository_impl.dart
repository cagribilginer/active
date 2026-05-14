// StreamAudioSource and StreamAudioResponse are marked @experimental by
// just_audio but have been stable across all 0.9.x releases. The annotation
// reflects API-evolution risk, not instability — we suppress the warning here
// rather than fall back to a temp-file approach that breaks on web.
// ignore_for_file: experimental_member_use

import 'dart:async';

import 'package:active/features/voice/data/datasources/gemini_tts_datasource.dart';
import 'package:active/features/voice/domain/models/gemini_voice.dart';
import 'package:active/features/voice/domain/repositories/tts_repository.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

/// Concrete [TtsRepository] that synthesises speech via [GeminiTtsDatasource]
/// and plays WAV segments through [just_audio].
///
/// Streaming pipeline (low time-to-first-audio):
/// 1. The backend's StreamingTextSegmenter emits each sentence/phrase as a
///    `tts_text` SSE event. The Flutter side does NOT re-chunk.
/// 2. Each [enqueueSpeechSegment] fires a Gemini REST synthesis call
///    **immediately** (concurrent with all other in-flight segments).
/// 3. The append chain ([_queuedAppendTail]) is strictly serial so audio plays
///    in the order segments were received — but synthesis latency is absorbed
///    in parallel, not stacked. Total audio lag ≈ one synthesis call, not N.
/// 4. A generation counter ([_generation]) is incremented by [startQueuedSpeech]
///    and [stop]. Any in-flight synthesis result whose generation no longer
///    matches is silently discarded, preventing stale audio from a previous
///    turn bleeding into a new one.
/// 5. [setPlaybackVolume] applies to the single [AudioPlayer], so mute (`0.0`)
///    affects the whole queue without stopping synthesis.
class GeminiTtsRepositoryImpl implements TtsRepository {
  GeminiTtsRepositoryImpl({required GeminiTtsDatasource datasource})
      : _datasource = datasource,
        _player = AudioPlayer();

  final GeminiTtsDatasource _datasource;
  final AudioPlayer _player;
  ConcatenatingAudioSource? _queuedSource;
  Future<void>? _queuedPlayFuture;
  Future<void> _queuedAppendTail = Future.value();

  /// Incremented on every [startQueuedSpeech] and [stop] call.
  /// In-flight synthesis results whose generation doesn't match are discarded.
  int _generation = 0;

  @override
  bool get isConfigured => true;

  @override
  Future<void> startQueuedSpeech() async {
    _generation++;
    await _player.stop();
    _queuedSource = null;
    _queuedPlayFuture = null;
    _queuedAppendTail = Future.value();
    debugPrint('[Gemini TTS] Streaming queue reset (gen=$_generation).');
  }

  @override
  Future<void> enqueueSpeechSegment(
    String text, {
    GeminiVoice voice = GeminiVoice.defaultVoice,
    String performancePrompt = kDefaultGeminiTtsPerformancePrompt,
  }) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return Future.value();

    debugPrint(
      '[Gemini TTS] Queue segment (gen=$_generation): "${_logSnippet(trimmed)}", '
      'speaker=${voice.apiName}',
    );

    // Fire the synthesis REST call immediately — concurrent with other segments.
    final capturedGen = _generation;
    final synthFuture = _datasource.synthesize(
      trimmed,
      voice: voice,
      performancePrompt: performancePrompt,
    );

    // Only the append step is chained serially so playback order is preserved.
    _queuedAppendTail = _queuedAppendTail.then(
      (_) => _appendAudio(synthFuture, capturedGen),
    );
    return _queuedAppendTail;
  }

  @override
  Future<void> finishQueuedSpeech() async {
    await _queuedAppendTail;
    await _queuedPlayFuture;
    debugPrint('[Gemini TTS] Streaming queue finished playback.');
  }

  Future<void> _appendAudio(
    Future<Uint8List?> synthFuture,
    int generation,
  ) async {
    if (generation != _generation) {
      debugPrint('[Gemini TTS] Stale segment discarded before synthesis await.');
      return;
    }

    Uint8List? wavBytes;
    try {
      wavBytes = await synthFuture;
    } catch (e) {
      debugPrint('[Gemini TTS] Queued segment synthesis failed, skipping: $e');
      return;
    }

    // Re-check after the await — stop() may have been called during synthesis.
    if (generation != _generation) {
      debugPrint('[Gemini TTS] Stale segment discarded after synthesis.');
      return;
    }

    if (wavBytes == null || wavBytes.isEmpty) {
      debugPrint('[Gemini TTS] Queued segment produced empty audio, skipping.');
      return;
    }

    final src = _BytesAudioSource(wavBytes);
    if (_queuedSource == null) {
      _queuedSource = ConcatenatingAudioSource(children: [src]);
      await _player.setAudioSource(_queuedSource!);
      _queuedPlayFuture = _player.play();
    } else {
      await _queuedSource!.add(src);
      if (_player.processingState == ProcessingState.completed) {
        unawaited(
          _player.seek(Duration.zero, index: _queuedSource!.length - 1),
        );
        _queuedPlayFuture = _player.play();
      }
    }
  }

  @override
  Future<void> setPlaybackVolume(double volume) async {
    try {
      await _player.setVolume(volume.clamp(0.0, 1.0));
    } catch (e) {
      debugPrint('[Gemini TTS] setPlaybackVolume error: $e');
    }
  }

  @override
  Future<void> stop() async {
    _generation++;
    try {
      await _player.stop();
      _queuedSource = null;
      _queuedPlayFuture = null;
      _queuedAppendTail = Future.value();
    } catch (e) {
      debugPrint('[Gemini TTS] Error stopping playback: $e');
    }
  }

  @override
  Future<void> dispose() => _player.dispose();
}

String _logSnippet(String s, {int maxChars = 72}) {
  final t = s.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (t.length <= maxChars) return t;
  return '${t.substring(0, maxChars)}…';
}

/// In-memory [StreamAudioSource] that serves pre-fetched audio bytes directly
/// to [AudioPlayer] without writing a temporary file.
class _BytesAudioSource extends StreamAudioSource {
  _BytesAudioSource(this._bytes);

  final Uint8List _bytes;

  @override
  Future<StreamAudioResponse> request([int? start, int? end]) async {
    start ??= 0;
    end ??= _bytes.length;
    return StreamAudioResponse(
      sourceLength: _bytes.length,
      contentLength: end - start,
      offset: start,
      stream: Stream.value(_bytes.sublist(start, end)),
      contentType: 'audio/wav',
    );
  }
}
