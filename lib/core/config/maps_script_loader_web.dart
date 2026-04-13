// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use

import 'dart:async';
import 'dart:html' as html;

import 'package:active/core/config/app_env.dart';

Future<void> loadGoogleMapsJavaScriptIfConfigured() async {
  final key = resolveWebMapsApiKey();
  if (key.isEmpty) return;

  if (html.document.querySelector('script[data-active-gmaps]') != null) {
    return;
  }

  final q = Uri.encodeComponent(key);
  final script = html.ScriptElement()
    ..src =
        'https://maps.googleapis.com/maps/api/js?key=$q&libraries=geometry'
    ..async = true
    ..setAttribute('data-active-gmaps', '1');

  final done = Completer<void>();
  script.onLoad.listen((_) {
    if (!done.isCompleted) done.complete();
  });
  script.onError.listen((_) {
    if (!done.isCompleted) done.completeError(StateError('Google Maps JS failed to load'));
  });

  html.document.head!.append(script);
  await done.future;
}
