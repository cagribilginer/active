import 'package:active/app.dart';
import 'package:active/core/di/service_locator.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await dotenv.load(fileName: ".env");

  /// Initialize all services and dependencies
  await setupServiceLocator();

  runApp(
    const ProviderScope(
      child: ActiveApp(),
    ),
  );
}
