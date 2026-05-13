// StreamAudioSource and StreamAudioResponse are marked @experimental by
// just_audio but have been stable across all 0.9.x releases. The annotation
// reflects API-evolution risk, not instability — we suppress the warning here
// rather than fall back to a temp-file approach that breaks on web.
// ignore_for_file: experimental_member_use

import 'dart:async';

import 'package:active/features/voice/data/audio/gemini_tts_text_chunker.dart';
import 'package:active/features/voice/data/datasources/gemini_tts_datasource.dart';
import 'package:active/features/voice/data/gemini_tts_exception.dart';
import 'package:active/features/voice/domain/models/gemini_voice.dart';
import 'package:active/features/voice/domain/repositories/tts_repository.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

/// Concrete [TtsRepository] that synthesises speech via [GeminiTtsDatasource]
/// and plays WAV segments through [just_audio].
///
/// Chunked pipeline (low time-to-first-audio):
/// 1. [splitGeminiTtsText] splits on `. , ? !`.
/// 2. Every chunk is sent to Gemini with the same [performancePrompt] and
///    [voice] (speaker) so tone stays consistent.
/// 3. All chunk [Future]s are started together (parallel HTTP); results are
///    consumed **in order**. As soon as chunk 0 returns, playback starts;
///    later chunks append to a [ConcatenatingAudioSource] while still fetching.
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
  Future<void> speak(
    String text, {
    GeminiVoice voice = GeminiVoice.defaultVoice,
    String performancePrompt = kDefaultGeminiTtsPerformancePrompt,
  }) async {
    final chunks = splitGeminiTtsText(text);
    if (chunks.isEmpty) return;

    debugPrint(
      '[Gemini TTS] Pipeline start: ${chunks.length} chunk(s), '
      'speaker=${voice.apiName}',
    );

    await _player.stop();

    final futures = <Future<Uint8List?>>[];
    for (var i = 0; i < chunks.length; i++) {
      debugPrint(
        '[Gemini TTS] Processing chunk ${i + 1}/${chunks.length}: '
        '"${_logSnippet(chunks[i])}"',
      );
      futures.add(
        _datasource.synthesize(
          chunks[i],
          voice: voice,
          performancePrompt: performancePrompt,
        ),
      );
    }

    ConcatenatingAudioSource? queue;
    Future<void>? playFuture;

    try {
      for (var i = 0; i < futures.length; i++) {
        Uint8List? wavBytes;
        try {
          wavBytes = await futures[i];
        } on GeminiTtsException {
          rethrow;
        } catch (e) {
          debugPrint(
            '[Gemini TTS] Chunk ${i + 1}/${chunks.length} synthesis failed, '
            'skipping: $e',
          );
          continue;
        }

        if (wavBytes == null || wavBytes.isEmpty) {
          debugPrint(
            '[Gemini TTS] Chunk ${i + 1}/${chunks.length} empty audio, skipping.',
          );
          continue;
        }

        final src = _BytesAudioSource(wavBytes);

        if (queue == null) {
          queue = ConcatenatingAudioSource(children: [src]);
          await _player.setAudioSource(queue);
          debugPrint(
            '[Gemini TTS] Playing chunk ${i + 1}/${chunks.length}: '
            '"${_logSnippet(chunks[i])}"',
          );
          playFuture = _player.play();
        } else {
          await queue.add(src);
          debugPrint(
            '[Gemini TTS] Playing chunk ${i + 1}/${chunks.length}: '
            '"${_logSnippet(chunks[i])}"',
          );
          if (_player.processingState == ProcessingState.completed) {
            unawaited(_player.seek(Duration.zero, index: queue.length - 1));
            playFuture = _player.play();
            debugPrint(
              '[Gemini TTS] Player had completed early; resumed at chunk '
              '${i + 1}/${chunks.length}.',
            );
          }
        }
      }

      if (queue == null) {
        debugPrint('[Gemini TTS] No playable audio after chunking — done.');
        return;
      }

      await playFuture;
      debugPrint('[Gemini TTS] All ${chunks.length} chunk(s) finished playback.');
    } on GeminiTtsException {
      rethrow;
    } catch (e) {
      debugPrint('[Gemini TTS] Playback pipeline error: $e');
    }
  }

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
    final chunks = splitGeminiTtsText(text);
    if (chunks.isEmpty) return;

    debugPrint(
      '[Gemini TTS] Queue segment: ${chunks.length} chunk(s), '
      'speaker=${voice.apiName}',
    );

    final futures = <Future<Uint8List?>>[];
    for (var i = 0; i < chunks.length; i++) {
      futures.add(
        _datasource.synthesize(
          chunks[i],
          voice: voice,
          performancePrompt: performancePrompt,
        ),
      );
    }

    for (var i = 0; i < futures.length; i++) {
      Uint8List? wavBytes;
      try {
        wavBytes = await futures[i];
      } catch (e) {
        debugPrint(
          '[Gemini TTS] Queued chunk ${i + 1}/${chunks.length} failed, '
          'skipping: $e',
        );
        continue;
      }

      if (wavBytes == null || wavBytes.isEmpty) continue;

      final src = _BytesAudioSource(wavBytes);
      if (_queuedSource == null) {
        _queuedSource = ConcatenatingAudioSource(children: [src]);
        await _player.setAudioSource(_queuedSource!);
        _queuedPlayFuture = _player.play();
      } else {
        await _queuedSource!.add(src);
        if (_player.processingState == ProcessingState.completed) {
          unawaited(_player.seek(Duration.zero, index: _queuedSource!.length - 1));
          _queuedPlayFuture = _player.play();
        }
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
