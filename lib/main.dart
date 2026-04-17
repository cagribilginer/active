import 'package:flutter/foundation.dart';
import 'package:active/app.dart';
import 'package:active/core/bootstrap/hive_bootstrap.dart';
import 'package:active/core/config/app_env.dart';
import 'package:active/core/config/maps_script_loader.dart';
import 'package:active/core/di/service_locator.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await loadAppDotEnv();
  if (kIsWeb) {
    await loadGoogleMapsJavaScriptIfConfigured();
  }

  // Local persistence — opened before the service locator so the POI cache
  // service can obtain its boxes during registration.
  if (!kIsWeb) {
    await initHive();
  }

  /// Initialize all services and dependencies
  await setupServiceLocator();

  runApp(
    const ProviderScope(
      child: ActiveApp(),
    ),
  );
}
