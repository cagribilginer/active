import 'dart:typed_data';

/// Represents an audio chunk or complete audio file
class AudioEntity {
  final String? id;
  final Uint8List data;
  final String mimeType;
  final int sampleRate;
  final int channels;
  final Duration duration;
  final DateTime timestamp;

  AudioEntity({
    this.id,
    required this.data,
    required this.mimeType,
    required this.sampleRate,
    required this.channels,
    required this.duration,
    required this.timestamp,
  });
}
