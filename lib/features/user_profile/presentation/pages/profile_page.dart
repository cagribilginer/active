import 'package:flutter/material.dart';

import 'package:active/features/profile/presentation/pages/profile_screen.dart';

/// Legacy route wrapper for the profile feature.
class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context) {
    return const ProfileScreen();
  }
}
