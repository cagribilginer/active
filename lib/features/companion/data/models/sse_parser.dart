import 'dart:async';
import 'dart:convert';

class ParsedSseEvent {
  const ParsedSseEvent({required this.event, required this.data});

  final String event;
  final Map<String, dynamic> data;
}

Stream<ParsedSseEvent> parseSseEvents(Stream<String> chunks) async* {
  var buffer = '';
  await for (final chunk in chunks) {
    buffer += chunk;
    while (true) {
      final normalized = buffer.replaceAll('\r\n', '\n');
      final frameEnd = normalized.indexOf('\n\n');
      if (frameEnd < 0) break;
      final frame = normalized.substring(0, frameEnd);
      buffer = normalized.substring(frameEnd + 2);
      final parsed = parseSseFrame(frame);
      if (parsed != null) yield parsed;
    }
  }

  final tail = buffer.trim();
  if (tail.isNotEmpty) {
    final parsed = parseSseFrame(tail);
    if (parsed != null) yield parsed;
  }
}

ParsedSseEvent? parseSseFrame(String frame) {
  var event = 'message';
  final dataLines = <String>[];

  for (final line in const LineSplitter().convert(frame)) {
    if (line.startsWith(':') || line.trim().isEmpty) continue;
    if (line.startsWith('event:')) {
      event = line.substring('event:'.length).trim();
    } else if (line.startsWith('data:')) {
      dataLines.add(line.substring('data:'.length).trimLeft());
    }
  }

  if (dataLines.isEmpty) return null;
  final decoded = jsonDecode(dataLines.join('\n'));
  if (decoded is! Map<String, dynamic>) return null;
  return ParsedSseEvent(event: event, data: decoded);
}
