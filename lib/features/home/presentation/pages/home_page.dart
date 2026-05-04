import 'package:flutter/material.dart';
import 'package:active/core/theme/app_colors.dart';
import 'package:active/core/theme/text_styles.dart';
import 'package:active/core/constants/routes.dart';
import 'package:active/features/profile/presentation/widgets/profile_icon_button.dart';

/// Home page - Main dashboard and entry point for A.C.T.I.V.E app
class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text('A.C.T.I.V.E'),
        elevation: 0,
        actions: const [
          Padding(
            padding: EdgeInsets.only(right: 12),
            child: ProfileIconButton(),
          ),
        ],
      ),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Welcome section
              _buildWelcomeSection(context),
              const SizedBox(height: 32),

              // Quick actions grid
              const Text(
                'Quick Access',
                style: TextStyles.headline5,
              ),
              const SizedBox(height: 16),
              _buildFeatureGrid(context),
              const SizedBox(height: 32),

              // Recent activity / Stats section
              const Text(
                'Today\'s Stats',
                style: TextStyles.headline5,
              ),
              const SizedBox(height: 16),
              _buildStatsSection(),
            ],
          ),
        ),
      ),
    );
  }

  /// Build welcome section with user greeting
  Widget _buildWelcomeSection(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Welcome, Traveler! 👋',
              style: TextStyles.headline4,
            ),
            const SizedBox(height: 8),
            Text(
              'Ready to explore with your intelligent virtual companion?',
              style: TextStyles.body2.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () =>
                  Navigator.pushNamed(context, Routes.mainCompanion),
              icon: const Icon(Icons.location_on),
              label: const Text('Start Exploration'),
            ),
          ],
        ),
      ),
    );
  }

  /// Build feature access grid
  Widget _buildFeatureGrid(BuildContext context) {
    final features = [
      _FeatureCard(
        title: 'Navigation',
        icon: Icons.map,
        color: AppColors.primary,
        subtitle: 'Explore nearby POIs',
        onTap: () => Navigator.pushNamed(context, Routes.mainCompanion),
      ),
      _FeatureCard(
        title: 'AR View',
        icon: Icons.view_in_ar,
        color: AppColors.secondary,
        subtitle: 'See POIs in AR',
        onTap: () => Navigator.pushNamed(context, Routes.arExperience),
      ),
      _FeatureCard(
        title: 'Companion',
        icon: Icons.chat,
        color: AppColors.accent,
        subtitle: 'AI chat assistant',
        onTap: () => Navigator.pushNamed(context, Routes.companion),
      ),
      _FeatureCard(
        title: 'Voice',
        icon: Icons.mic,
        color: AppColors.success,
        subtitle: 'Voice commands',
        onTap: () => Navigator.pushNamed(context, Routes.voiceInteraction),
      ),
      _FeatureCard(
        title: 'Profile',
        icon: Icons.person,
        color: Colors.orange,
        subtitle: 'View your stats',
        onTap: () => Navigator.pushNamed(context, Routes.userProfile),
      ),
    ];

    return GridView.count(
      crossAxisCount: 2,
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      children: features,
    );
  }

  /// Build stats section
  Widget _buildStatsSection() {
    return Column(
      children: [
        _buildStatCard(
          title: 'Distance Traveled',
          value: '2.3 km',
          icon: Icons.directions_walk,
          color: AppColors.primary,
        ),
        const SizedBox(height: 12),
        _buildStatCard(
          title: 'Heart Rate',
          value: '72 bpm',
          icon: Icons.favorite,
          color: AppColors.error,
        ),
        const SizedBox(height: 12),
        _buildStatCard(
          title: 'Fatigue Level',
          value: 'Low',
          icon: Icons.energy_savings_leaf,
          color: AppColors.success,
        ),
      ],
    );
  }

  /// Build individual stat card
  Widget _buildStatCard({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
  }) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, color: color),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: TextStyles.body2),
                  const SizedBox(height: 4),
                  Text(
                    value,
                    style: TextStyles.headline6,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Feature card widget for grid
class _FeatureCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _FeatureCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  icon,
                  size: 32,
                  color: color,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                title,
                style: TextStyles.headline6,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: TextStyles.caption.copyWith(
                  color: AppColors.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
