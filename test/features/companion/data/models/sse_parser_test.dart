import 'dart:async';

import 'package:active/features/companion/data/models/sse_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parseSseFrame decodes one event', () {
    final event = parseSseFrame('event: segment\n'
        'data: {"index":1,"reply_text":"Hello"}');

    expect(event, isNotNull);
    expect(event!.event, 'segment');
    expect(event.data['index'], 1);
    expect(event.data['reply_text'], 'Hello');
  });

  test('parseSseEvents handles partial network chunks', () async {
    final controller = StreamController<String>();
    final eventsFuture = parseSseEvents(controller.stream).toList();

    controller.add('event: start\n');
    controller.add('data: {"request_id":"r1"}\n\n');
    controller.add('event: segment\n'
        'data: {"index":0,"reply_text":"Hi","tts_text":"Hi."}\n');
    controller.add('\n');
    await controller.close();

    final events = await eventsFuture;
    expect(events.map((e) => e.event), ['start', 'segment']);
    expect(events[1].data['tts_text'], 'Hi.');
  });

  test('parseSseFrame handles multiline data', () {
    final event = parseSseFrame('event: segment\n'
        'data: {"reply_text":"Hello",\n'
        'data: "tts_text":"Hello."}');

    expect(event, isNotNull);
    expect(event!.data['reply_text'], 'Hello');
    expect(event.data['tts_text'], 'Hello.');
  });
}
