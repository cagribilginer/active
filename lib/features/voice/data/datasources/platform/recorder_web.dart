// This file is only compiled on Flutter Web.
// ignore: avoid_web_libraries_in_flutter
import 'dart:async';
// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html;
// ignore: avoid_web_libraries_in_flutter
import 'dart:typed_data';

/// Browser-native audio recorder backed by [html.MediaRecorder].
///
/// Lifecycle:
///   1. [start] — requests mic via `getUserMedia`, starts MediaRecorder with
///      250 ms timeslices so chunks are written frequently.
///   2. [stop]  — stops MediaRecorder, awaits the final `dataavailable` event,
///      combines all accumulated [html.Blob]s into one, converts to [Uint8List].
///
/// The returned bytes are a self-describing `audio/webm;codecs=opus` container
/// that Deepgram's REST API can decode without any extra params.
class PlatformRecorder {
  final List<html.Blob> _blobs = [];
  html.MediaRecorder? _recorder;
  html.MediaStream? _stream;
  StreamSubscription<html.Event>? _dataSub;

  static const _mimeType = 'audio/webm;codecs=opus';

  /// Requests microphone access and starts accumulating audio chunks.
  Future<void> start() async {
    _blobs.clear();

    _stream = await html.window.navigator.mediaDevices!.getUserMedia(
      {'audio': true, 'video': false},
    );

    if (!html.MediaRecorder.isTypeSupported(_mimeType)) {
      _releaseStream();
      throw Exception(
        'Browser does not support $_mimeType. Use Chrome 47+ or Edge 79+.',
      );
    }

    _recorder = html.MediaRecorder(_stream!, {'mimeType': _mimeType});

    _dataSub = _recorder!.on['dataavailable'].listen((event) {
      final blob = (event as html.BlobEvent).data;
      if (blob != null && blob.size > 0) _blobs.add(blob);
    });

    // No timeslice — browser emits a single well-formed WebM blob on stop(),
    // which is required for batch transcription (chunked blobs produce corrupt headers).
    _recorder!.start();
  }

  /// Stops recording, combines all Blobs, and returns the raw audio bytes.
  ///
  /// Throws if no audio was captured (button released too quickly).
  Future<Uint8List> stop() async {
    if (_recorder == null || _recorder!.state != 'recording') {
      throw Exception(
        'No recording in progress. Press and hold the button to record.',
      );
    }

    // Wait for the 'stop' event, which is guaranteed to fire after the final
    // 'dataavailable' event — so all blobs are collected before we proceed.
    final stopCompleter = Completer<void>();
    _recorder!.on['stop'].listen((_) {
      if (!stopCompleter.isCompleted) stopCompleter.complete();
    });

    _recorder!.stop(); // triggers final dataavailable → stop event
    await stopCompleter.future;

    await _dataSub?.cancel();
    _dataSub = null;
    _releaseStream();

    if (_blobs.isEmpty) {
      throw Exception(
        'No audio was captured. Hold the button for at least one second.',
      );
    }

    final combined = html.Blob(_blobs, _mimeType);
    _blobs.clear();
    return _blobToBytes(combined);
  }

  /// Releases all resources without throwing.
  void dispose() {
    _dataSub?.cancel();
    _dataSub = null;
    if (_recorder?.state == 'recording') _recorder!.stop();
    _recorder = null;
    _releaseStream();
    _blobs.clear();
  }

  // ---------------------------------------------------------------------------

  void _releaseStream() {
    _stream?.getTracks().forEach((t) => t.stop());
    _stream = null;
  }

  Future<Uint8List> _blobToBytes(html.Blob blob) {
    final completer = Completer<Uint8List>();
    final reader = html.FileReader();

    reader.onLoadEnd.listen((_) {
      final result = reader.result;
      if (result is Uint8List) {
        completer.complete(result);
      } else if (result is ByteBuffer) {
        completer.complete(result.asUint8List());
      } else {
        completer.completeError(
          Exception('FileReader returned unexpected type: ${result.runtimeType}'),
        );
      }
    });

    reader.onError.listen(
      (e) => completer.completeError(Exception('FileReader error: $e')),
    );

    reader.readAsArrayBuffer(blob);
    return completer.future;
  }
}
