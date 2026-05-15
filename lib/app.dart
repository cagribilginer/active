import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
  bool _showStartupSplash = true;
  Timer? _startupTimer;

  @override
  void initState() {
    super.initState();
    ref.read(profileControllerProvider);
    _startupTimer = Timer(const Duration(milliseconds: 1700), () {
      if (!mounted) return;
      setState(() => _showStartupSplash = false);
    });
  }

  @override
  void dispose() {
    _startupTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rootChild = _showStartupSplash
        ? const KeyedSubtree(
            key: ValueKey('startup_splash'),
            child: _StartupSplash(),
          )
        : const KeyedSubtree(key: ValueKey('app_gate'), child: _AppGate());

    return MaterialApp(
      navigatorKey: appNavigatorKey,
      title: 'A.C.T.I.V.E.',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: ThemeMode.system,
      home: AnimatedSwitcher(
        duration: const Duration(milliseconds: 500),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, animation) {
          final fade = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOut,
          );
          final scale = Tween<double>(
            begin: 0.985,
            end: 1,
          ).animate(CurvedAnimation(parent: animation, curve: Curves.easeOut));
          return FadeTransition(
            opacity: fade,
            child: ScaleTransition(scale: scale, child: child),
          );
        },
        child: rootChild,
      ),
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
class _AppGate extends ConsumerStatefulWidget {
  const _AppGate();

  @override
  ConsumerState<_AppGate> createState() => _AppGateState();
}

class _AppGateState extends ConsumerState<_AppGate> {
  @override
  void initState() {
    super.initState();
    // Listen for authentication transitions and fire the country check once
    // per session, silently in the background, without blocking the UI.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.listenManual(appAuthStateProvider, (previous, next) {
        if (next == AppAuthState.authenticated &&
            previous != AppAuthState.authenticated) {
          ref
              .read(profileStateProvider.notifier)
              .checkAndUpdateLocationStats();
        }
      }, fireImmediately: true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(appAuthStateProvider);
    final child = switch (authState) {
      AppAuthState.loading => const KeyedSubtree(
        key: ValueKey('auth_loading'),
        child: _StartupSplash(),
      ),
      AppAuthState.authenticated || AppAuthState.guest => const KeyedSubtree(
        key: ValueKey('auth_main'),
        child: MainCompanionScreen(),
      ),
      AppAuthState.unauthenticated => const KeyedSubtree(
        key: ValueKey('auth_login'),
        child: AuthScreen(),
      ),
    };

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 420),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
        child: child,
      ),
      child: child,
    );
  }
}

/// Dark status-bar glyphs (clock, battery, …) on the intro’s light background.
const SystemUiOverlayStyle _startupSplashSystemUiOverlayStyle =
    SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  statusBarBrightness: Brightness.light,
  statusBarIconBrightness: Brightness.dark,
  systemNavigationBarColor: Color(0xFFFFFBEA),
  systemNavigationBarIconBrightness: Brightness.dark,
);

/// Branded startup screen shown during boot and auth loading.
class _StartupSplash extends StatelessWidget {
  const _StartupSplash();

  @override
  Widget build(BuildContext context) {
    return const AnnotatedRegion<SystemUiOverlayStyle>(
      value: _startupSplashSystemUiOverlayStyle,
      child: Scaffold(
        backgroundColor: Color(0xFFFFFBEA),
        body: SafeArea(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _StartupMapPin(),
                SizedBox(height: 18),
                _TypingActiveText(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StartupMapPin extends StatelessWidget {
  const _StartupMapPin();

  @override
  Widget build(BuildContext context) {
    const double sz = 72;
    const double innerDot = 20;
    const double innerTop = 17;

    return SizedBox(
      width: sz,
      height: sz,
      child: Stack(
        alignment: Alignment.topCenter,
        children: [
          const Icon(Icons.location_on, size: sz, color: Color(0xFFD9FF48)),
          const Icon(Icons.location_on_outlined, size: sz, color: Colors.black),
          Positioned(
            top: innerTop,
            child: Container(
              width: innerDot,
              height: innerDot,
              decoration: const BoxDecoration(
                color: Colors.black,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TypingActiveText extends StatefulWidget {
  const _TypingActiveText();

  @override
  State<_TypingActiveText> createState() => _TypingActiveTextState();
}

class _TypingActiveTextState extends State<_TypingActiveText> {
  static const String _text = 'A.C.T.I.V.E.';
  static const Duration _tick = Duration(milliseconds: 140);

  late final Timer _timer;
  int _visibleChars = 0;
  bool _typingForward = true;
  bool _showCursor = true;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(_tick, (_) {
      if (!mounted) return;
      setState(() {
        _showCursor = !_showCursor;

        if (_typingForward) {
          if (_visibleChars < _text.length) {
            _visibleChars++;
          } else {
            _typingForward = false;
          }
        } else {
          if (_visibleChars > 0) {
            _visibleChars--;
          } else {
            _typingForward = true;
          }
        }
      });
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shown = _text.substring(0, _visibleChars);
    final showCursor = _showCursor && _visibleChars < _text.length;

    return Text(
      '$shown${showCursor ? '|' : ' '}',
      style: const TextStyle(
        fontSize: 32,
        fontWeight: FontWeight.w800,
        color: Colors.black,
        letterSpacing: -0.4,
        height: 1,
      ),
    );
  }
}
