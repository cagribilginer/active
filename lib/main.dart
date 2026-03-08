import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:active/app.dart';
import 'package:active/core/di/service_locator.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  /// Initialize all services and dependencies
  await setupServiceLocator();

  runApp(
    const ProviderScope(
      child: ActiveApp(),
    ),
  );
}
