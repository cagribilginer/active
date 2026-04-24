import 'package:flutter/material.dart';
import 'package:active/core/constants/routes.dart';
import 'package:active/features/auth/presentation/pages/auth_screen.dart';
import 'package:active/features/navigation/presentation/pages/navigation_page.dart';
import 'package:active/features/ar_experience/presentation/pages/ar_experience_page.dart';
import 'package:active/features/main_companion/presentation/pages/main_companion_chat_page.dart';
import 'package:active/features/voice/presentation/pages/voice_interaction_page.dart';
import 'package:active/features/user_profile/presentation/pages/profile_page.dart';
import 'package:active/features/home/presentation/pages/home_page.dart';
import 'package:active/features/main_companion/presentation/pages/main_companion_screen.dart';

/// Navigation router for the A.C.T.I.V.E. application
class AppRouter {
  static const String initialRoute = Routes.mainCompanion;

  /// Define all named routes
  static final Map<String, WidgetBuilder> routes = {
    Routes.auth: (context) => const AuthScreen(),
    Routes.home: (context) => const HomePage(),
    Routes.navigation: (context) => const NavigationPage(),
    Routes.arExperience: (context) => const ArExperiencePage(),
    Routes.companion: (context) => const MainCompanionChatPage(),
    Routes.voiceInteraction: (context) => const VoiceInteractionPage(),
    Routes.userProfile: (context) => const ProfilePage(),
    Routes.mainCompanion: (context) => const MainCompanionScreen(),
  };

  /// Handle onGenerateRoute for dynamic route generation
  static Route<dynamic>? onGenerateRoute(RouteSettings settings) {
    switch (settings.name) {
      case Routes.auth:
        return _buildPageRoute(const AuthScreen());
      case Routes.home:
        return _buildPageRoute(const HomePage());
      case Routes.navigation:
        return _buildPageRoute(const NavigationPage());
      case Routes.arExperience:
        return _buildPageRoute(const ArExperiencePage());
      case Routes.companion:
        return _buildPageRoute(const MainCompanionChatPage());
      case Routes.voiceInteraction:
        return _buildPageRoute(const VoiceInteractionPage());
      case Routes.userProfile:
        return _buildPageRoute(const ProfilePage());
      case Routes.mainCompanion:
        return _buildPageRoute(const MainCompanionScreen());
      default:
        return _buildErrorRoute();
    }
  }

  /// Build a Material page route with fade transition
  static MaterialPageRoute<dynamic> _buildPageRoute(Widget page) {
    return MaterialPageRoute(
      builder: (_) => page,
    );
  }

  /// Build error route for undefined routes
  static MaterialPageRoute<dynamic> _buildErrorRoute() {
    return MaterialPageRoute(
      builder: (_) => Scaffold(
        appBar: AppBar(title: const Text('Error')),
        body: const Center(
          child: Text('Route not found'),
        ),
      ),
    );
  }
}
