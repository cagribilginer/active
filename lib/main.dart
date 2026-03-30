import 'package:active/app.dart';
import 'package:active/core/di/service_locator.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Load environment variables before any service that reads dotenv.env
  await dotenv.load(fileName: '.env');

  await setupServiceLocator();

  runApp(
    const ProviderScope(
      child: ActiveApp(),
    ),
  );
}
