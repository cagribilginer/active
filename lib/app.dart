import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:active/core/theme/app_theme.dart';
import 'package:active/core/navigation/app_navigator.dart';
import 'package:active/core/navigation/app_router.dart';
import 'package:active/features/auth/presentation/pages/auth_screen.dart';
import 'package:active/features/main_companion/presentation/pages/main_companion_screen.dart';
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
      home: const _AppGate(),
      routes: AppRouter.routes,
      onGenerateRoute: AppRouter.onGenerateRoute,
    );
  }
}

/// Reactive gate that maps [AppAuthState] to the correct top-level screen.
///
/// - loading        → full-screen loading spinner (while Supabase resolves session)
/// - authenticated  → [MainCompanionScreen] (real user)
/// - guest          → [MainCompanionScreen] (guest, profile tab will redirect)
/// - unauthenticated → [AuthScreen]
class _AppGate extends ConsumerWidget {
  const _AppGate();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(appAuthStateProvider);

    return switch (authState) {
      AppAuthState.loading => const Scaffold(
          backgroundColor: Color(0xFFFFFBEA),
          body: Center(child: CircularProgressIndicator()),
        ),
      AppAuthState.authenticated || AppAuthState.guest =>
        const MainCompanionScreen(),
      AppAuthState.unauthenticated => const AuthScreen(),
    };
  }
}
