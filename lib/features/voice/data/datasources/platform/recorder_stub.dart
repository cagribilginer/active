import 'dart:typed_data';

/// Native stub for [PlatformRecorder].
///
/// On Android / iOS / desktop the browser MediaRecorder does not exist.
/// The native path uses the `record` package instead (see the datasource).
/// These methods are never called on native — they exist only to satisfy the
/// conditional import interface so the file compiles on all platforms.
class PlatformRecorder {
  Future<void> start() async => throw UnsupportedError(
        'PlatformRecorder.start() is only available on Flutter Web.',
      );

  Future<Uint8List> stop() async => throw UnsupportedError(
        'PlatformRecorder.stop() is only available on Flutter Web.',
      );

  void dispose() {}
}
