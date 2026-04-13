import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:active/core/theme/app_colors.dart';
import 'package:active/core/theme/text_styles.dart';
import 'package:active/features/ar_experience/presentation/controllers/ar_settings_provider.dart';

/// Full-screen settings page for AR user preferences.
///
/// Push-navigated from the ⚙ button on the AR page.
class ArSettingsPage extends ConsumerWidget {
  const ArSettingsPage({super.key});

  static Future<void> push(BuildContext context) {
    return Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const ArSettingsPage()),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(arSettingsProvider);
    final notifier = ref.read(arSettingsProvider.notifier);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('AR Preferences'),
        backgroundColor: Colors.white,
        foregroundColor: AppColors.textPrimary,
        elevation: 0.5,
        surfaceTintColor: Colors.white,
        iconTheme: const IconThemeData(color: Color(0xFF212121)),
        actions: [
          TextButton(
            onPressed: notifier.reset,
            child: Text(
              'Reset',
              style: TextStyles.buttonSmall.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
      body: ListView(
        children: [
          // ── Discovery ────────────────────────────────────────────────
          const _SectionHeader(title: 'DISCOVERY'),

          // Search radius
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Search Radius',
                      style: TextStyles.body1.copyWith(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppColors.primaryLight,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        settings.searchRadiusLabel,
                        style: TextStyles.buttonSmall.copyWith(
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _RadiusChip(
                      label: '100 m',
                      selected: settings.searchRadiusMeters == 100,
                      onTap: () => notifier.setSearchRadius(100),
                    ),
                    const SizedBox(width: 10),
                    _RadiusChip(
                      label: '500 m',
                      selected: settings.searchRadiusMeters == 500,
                      onTap: () => notifier.setSearchRadius(500),
                    ),
                    const SizedBox(width: 10),
                    _RadiusChip(
                      label: '1 km',
                      selected: settings.searchRadiusMeters == 1000,
                      onTap: () => notifier.setSearchRadius(1000),
                    ),
                    const SizedBox(width: 10),
                    _RadiusChip(
                      label: '5 km',
                      selected: settings.searchRadiusMeters == 5000,
                      onTap: () => notifier.setSearchRadius(5000),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 8),

          // Categories
          Container(
            color: Colors.white,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Categories',
                        style: TextStyles.body1.copyWith(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      Text(
                        '${settings.activeCategoryCount} active',
                        style: TextStyles.caption.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                _ToggleTile(
                  icon: Icons.account_balance,
                  iconColor: const Color(0xFF5C6BC0),
                  label: 'Landmarks',
                  value: settings.showLandmarks,
                  onChanged: notifier.toggleLandmarks,
                ),
                _ToggleTile(
                  icon: Icons.restaurant,
                  iconColor: const Color(0xFFEF5350),
                  label: 'Restaurants',
                  value: settings.showRestaurants,
                  onChanged: notifier.toggleRestaurants,
                ),
                _ToggleTile(
                  icon: Icons.shopping_bag,
                  iconColor: const Color(0xFF26A69A),
                  label: 'Shopping',
                  value: settings.showShopping,
                  onChanged: notifier.toggleShopping,
                ),
                _ToggleTile(
                  icon: Icons.miscellaneous_services,
                  iconColor: AppColors.accent,
                  label: 'Services',
                  value: settings.showServices,
                  onChanged: notifier.toggleServices,
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),

          // ── POI Cards ────────────────────────────────────────────────
          const _SectionHeader(title: 'POI CARDS'),

          Container(
            color: Colors.white,
            child: Column(
              children: [
                _ToggleTile(
                  icon: Icons.schedule,
                  iconColor: AppColors.success,
                  label: 'Opening Status',
                  subtitle: 'Open / Closed & hours',
                  value: settings.showStatus,
                  onChanged: notifier.toggleStatus,
                ),
                _ToggleTile(
                  icon: Icons.star,
                  iconColor: AppColors.warning,
                  label: 'Ratings',
                  subtitle: 'Star rating & review count',
                  value: settings.showRatings,
                  onChanged: notifier.toggleRatings,
                ),
                _ToggleTile(
                  icon: Icons.people,
                  iconColor: AppColors.info,
                  label: 'Crowd Estimate',
                  subtitle: 'Low / Medium / High',
                  value: settings.showCrowdData,
                  onChanged: notifier.toggleCrowdData,
                ),
                _ToggleTile(
                  icon: Icons.directions,
                  iconColor: AppColors.secondary,
                  label: 'Recommended Path',
                  subtitle: 'Best entrance suggestion',
                  value: settings.showRecommendedPath,
                  onChanged: notifier.toggleRecommendedPath,
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),

          const SizedBox(height: 32),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  const _SectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 8),
      child: Text(
        title,
        style: TextStyles.overline.copyWith(
          color: AppColors.textSecondary,
        ),
      ),
    );
  }
}

class _ToggleTile extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _ToggleTile({
    required this.icon,
    required this.iconColor,
    required this.label,
    this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
      secondary: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: iconColor.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, color: iconColor, size: 18),
      ),
      title: Text(
        label,
        style: TextStyles.body2.copyWith(
          color: AppColors.textPrimary,
          fontWeight: FontWeight.w500,
        ),
      ),
      subtitle: subtitle != null
          ? Text(
              subtitle!,
              style: TextStyles.caption.copyWith(
                color: AppColors.textSecondary,
              ),
            )
          : null,
      value: value,
      onChanged: onChanged,
      activeThumbColor: AppColors.primary,
    );
  }
}

class _RadiusChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _RadiusChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : AppColors.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyles.buttonSmall.copyWith(
            color: selected ? Colors.white : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}
