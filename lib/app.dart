import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:active/core/di/service_locator.dart';
import 'package:active/core/theme/app_colors.dart';
import 'package:active/core/theme/app_theme.dart';
import 'package:active/core/navigation/app_router.dart';

/// Root Application Widget
/// 
/// This is the entry point for the A.C.T.I.V.E application.
/// It sets up:
/// - Dependency Injection (Service Locator)
/// - State Management (Riverpod)
/// - Theme Configuration
/// - Navigation
class ActiveApp extends ConsumerWidget {
  const ActiveApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp(
      title: 'A.C.T.I.V.E',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: ThemeMode.system,
      initialRoute: AppRouter.initialRoute,
      routes: AppRouter.routes,
      onGenerateRoute: AppRouter.onGenerateRoute,
    );
  }
}
