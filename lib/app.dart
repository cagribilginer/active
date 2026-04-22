import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:active/core/theme/app_theme.dart';
import 'package:active/core/navigation/app_navigator.dart';
import 'package:active/core/navigation/app_router.dart';
import 'package:active/features/profile/presentation/providers/profile_providers.dart';

/// Root Application Widget
///
/// This is the entry point for the A.C.T.I.V.E application.
/// It sets up:
/// - Dependency Injection (Service Locator)
/// - State Management (Riverpod)
/// - Theme Configuration
/// - Navigation
class ActiveApp extends ConsumerStatefulWidget {
  const ActiveApp({super.key});

  @override
  ConsumerState<ActiveApp> createState() => _ActiveAppState();
}

class _ActiveAppState extends ConsumerState<ActiveApp> {
  @override
  void initState() {
    super.initState();
    ref.read(profileControllerProvider);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: appNavigatorKey,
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
