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
/// 1. The backend's StreamingTextSegmenter (`active-backend/app/agent/runner.py`)
///    has already split the assistant reply into sentence/phrase segments and
///    emits each as a `tts_text` SSE event. The Flutter side does NOT re-chunk.
/// 2. Each call to [enqueueSpeechSegment] sends one segment to Gemini as a
///    single REST call, preserving emotion tags (`[laughs]`, `[sighs]`, …)
///    and prosody context.
/// 3. The first segment that produces audio creates a [ConcatenatingAudioSource]
///    and begins playback; later segments append to it while still arriving.
/// 4. [setPlaybackVolume] applies to the single [AudioPlayer], so mute (`0.0`)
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

  @override
  bool get isConfigured => true;

  @override
  Future<void> startQueuedSpeech() async {
    await _player.stop();
    _queuedSource = null;
    _queuedPlayFuture = null;
    _queuedAppendTail = Future.value();
    debugPrint('[Gemini TTS] Streaming queue reset.');
  }

  @override
  Future<void> enqueueSpeechSegment(
    String text, {
    GeminiVoice voice = GeminiVoice.defaultVoice,
    String performancePrompt = kDefaultGeminiTtsPerformancePrompt,
  }) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return Future.value();

    _queuedAppendTail = _queuedAppendTail.then(
      (_) => _appendQueuedSegment(
        trimmed,
        voice: voice,
        performancePrompt: performancePrompt,
      ),
    );
    return _queuedAppendTail;
  }

  @override
  Future<void> finishQueuedSpeech() async {
    await _queuedAppendTail;
    await _queuedPlayFuture;
    debugPrint('[Gemini TTS] Streaming queue finished playback.');
  }

  Future<void> _appendQueuedSegment(
    String text, {
    required GeminiVoice voice,
    required String performancePrompt,
  }) async {
    debugPrint(
      '[Gemini TTS] Queue segment: "${_logSnippet(text)}", '
      'speaker=${voice.apiName}',
    );

    Uint8List? wavBytes;
    try {
      wavBytes = await _datasource.synthesize(
        text,
        voice: voice,
        performancePrompt: performancePrompt,
      );
    } catch (e) {
      debugPrint('[Gemini TTS] Queued segment synthesis failed, skipping: $e');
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
