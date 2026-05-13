import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:active/app.dart';
import 'package:active/core/bootstrap/hive_bootstrap.dart';
import 'package:active/core/config/app_env.dart';
import 'package:active/core/config/maps_script_loader.dart';
import 'package:active/core/di/service_locator.dart';
import 'package:active/firebase_options.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  await loadAppDotEnv();
  if (kIsWeb) {
    await loadGoogleMapsJavaScriptIfConfigured();
  }

  // Local persistence — opened before the service locator so the POI cache
  // service can obtain its boxes during registration.
  if (!kIsWeb) {
    await initHive();
  }

  final supabaseUrl = resolveSupabaseUrl();
  final supabaseAnonKey = resolveSupabaseAnonKey();
  if (!kReleaseMode) {
    final startsWithHttps = supabaseUrl.startsWith('https');
    final looksPlaceholder = supabaseUrl.startsWith('PLACEHOLDER') ||
        (supabaseUrl.startsWith('SUPABASE_') &&
            supabaseUrl.endsWith('_PLACEHOLDER'));
    debugPrint(
      '[Supabase] URL diagnostics => startsWithHttps=$startsWithHttps, '
      'placeholderDetected=$looksPlaceholder',
    );
  }
  if (supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty) {
    await Supabase.initialize(url: supabaseUrl, anonKey: supabaseAnonKey);
  } else {
    debugPrint(
      '[Supabase] Missing SUPABASE_URL or SUPABASE_ANON_KEY. '
      'Profile auth/cloud sync will be unavailable until configured.',
    );
  }

  /// Initialize all services and dependencies
  await setupServiceLocator();

  _logStartupCredentialPresence();
  runApp(const ProviderScope(child: ActiveApp()));
}

/// One-line OSLog entry (visible in release / TestFlight via Console.app).
/// Never logs secret values — only whether critical config resolved.
void _logStartupCredentialPresence() {
  final arOk = resolveArGeospatialApiKey().isNotEmpty;
  final baseOk = resolveBaseUrl().isNotEmpty;
  developer.log(
    'arGeospatialKeyConfigured=$arOk baseUrlConfigured=$baseOk',
    name: 'ActiveApp',
  );
}
