
import 'package:flutter/foundation.dart';
import 'package:active/app.dart';
import 'package:active/core/config/app_env.dart';
import 'package:active/core/config/maps_script_loader.dart';
import 'package:active/core/di/service_locator.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await loadAppDotEnv();
  if (kIsWeb) {
    await loadGoogleMapsJavaScriptIfConfigured();
  }

  /// Initialize all services and dependencies
  await setupServiceLocator();

  runApp(
    const ProviderScope(
      child: ActiveApp(),
    ),
  );
}
