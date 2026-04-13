import 'package:flutter/material.dart';
import 'package:active/core/theme/app_colors.dart';
import 'package:active/core/theme/text_styles.dart';

/// Profile Page - User profile, health metrics, and fatigue tracking
class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  int _selectedTabIndex = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('My Profile'),
            SizedBox(height: 2),
            Text(
              'Health & Preferences',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w400),
            ),
          ],
        ),
        elevation: 0,
      ),
      body: CustomScrollView(
        slivers: [
          // Profile header
          SliverToBoxAdapter(
            child: _buildProfileHeader(),
          ),

          // Tab navigation
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _buildTab('Overview', 0),
                    _buildTab('Health', 1),
                    _buildTab('Fatigue', 2),
                    _buildTab('Settings', 3),
                  ],
                ),
              ),
            ),
          ),

          // Tab content
          if (_selectedTabIndex == 0) _buildOverviewTab(),
          if (_selectedTabIndex == 1) _buildHealthTab(),
          if (_selectedTabIndex == 2) _buildFatigueTab(),
          if (_selectedTabIndex == 3) _buildSettingsTab(),
        ],
      ),
    );
  }

  /// Profile header
  Widget _buildProfileHeader() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.primary,
            AppColors.primary.withValues(alpha: 0.7),
          ],
        ),
      ),
      child: Column(
        children: [
          CircleAvatar(
            radius: 50,
            backgroundColor: Colors.white.withValues(alpha: 0.3),
            child: const Icon(
              Icons.person,
              size: 60,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Alex Chen',
            style: TextStyles.headline1.copyWith(color: Colors.white),
          ),
          const SizedBox(height: 4),
          Text(
            'Solo Traveler • San Francisco, CA',
            style: TextStyles.body2.copyWith(color: Colors.white70),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _buildStatCard('45', 'POIs Visited'),
              _buildStatCard('12', 'Days Traveled'),
              _buildStatCard('4.8', 'Rating'),
            ],
          ),
        ],
      ),
    );
  }

  /// Overview tab
  SliverList _buildOverviewTab() {
    return SliverList(
      delegate: SliverChildListDelegate([
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildSectionTitle('Travel Summary'),
              const SizedBox(height: 12),
              _buildInfoCard(
                icon: Icons.location_on,
                title: 'Current Location',
                value: 'Central Park, NYC',
              ),
              _buildInfoCard(
                icon: Icons.schedule,
                title: 'Total Travel Time',
                value: '288 hours',
              ),
              _buildInfoCard(
                icon: Icons.directions_walk,
                title: 'Distance Covered',
                value: '45.3 km',
              ),
              const SizedBox(height: 24),
              _buildSectionTitle('Recent Activity'),
              const SizedBox(height: 12),
              _buildActivityItem('Visited Central Park Museum', '2 hours ago'),
              _buildActivityItem(
                  'Completed NYC Walking Tour', '5 hours ago'),
              _buildActivityItem('Checked in at Local Cafe', '1 day ago'),
            ],
          ),
        ),
      ]),
    );
  }

  /// Health tab
  SliverList _buildHealthTab() {
    return SliverList(
      delegate: SliverChildListDelegate([
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildSectionTitle('Health Metrics'),
              const SizedBox(height: 12),
              _buildMetricCard(
                icon: Icons.favorite,
                title: 'Heart Rate',
                value: '72 bpm',
                status: 'Normal',
                color: AppColors.success,
              ),
              _buildMetricCard(
                icon: Icons.directions_walk,
                title: 'Steps Today',
                value: '8,432',
                status: '2,100 to goal',
                color: AppColors.primary,
              ),
              _buildMetricCard(
                icon: Icons.water_drop,
                title: 'Water Intake',
                value: '6 / 8 cups',
                status: 'Good hydration',
                color: Colors.blue,
              ),
              _buildMetricCard(
                icon: Icons.bedtime,
                title: 'Sleep Last Night',
                value: '7.5 hours',
                status: 'Adequate',
                color: AppColors.success,
              ),
              const SizedBox(height: 24),
              _buildSectionTitle('Weekly Trends'),
              const SizedBox(height: 12),
              _buildProgressBar('Average Steps', 0.75),
              _buildProgressBar('Sleep Quality', 0.85),
              _buildProgressBar('Activity Level', 0.65),
            ],
          ),
        ),
      ]),
    );
  }

  /// Fatigue tab (NASA-TLX based)
  SliverList _buildFatigueTab() {
    return SliverList(
      delegate: SliverChildListDelegate([
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildSectionTitle('Cognitive Load Assessment'),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.fatigueModerate.withValues(alpha: 0.1),
                  border:
                      Border.all(color: AppColors.fatigueModerate.withValues(alpha: 0.5)),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Current Fatigue Level',
                          style: TextStyles.headline5,
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: AppColors.fatigueModerate,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Text(
                            'MODERATE',
                            style: TextStyles.caption.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: const LinearProgressIndicator(
                        value: 0.65,
                        minHeight: 8,
                        backgroundColor: AppColors.border,
                        valueColor: AlwaysStoppedAnimation<Color>(
                            AppColors.fatigueModerate),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              _buildSectionTitle('NASA-TLX Dimensions'),
              const SizedBox(height: 12),
              _buildDimensionCard('Mental Demand', 0.7, 'High thinking required'),
              _buildDimensionCard('Physical Demand', 0.4, 'Light activity'),
              _buildDimensionCard('Temporal Demand', 0.6, 'Moderate pace'),
              _buildDimensionCard('Performance', 0.8, 'Good progress'),
              _buildDimensionCard('Effort', 0.65, 'Steady effort'),
              _buildDimensionCard('Frustration', 0.3, 'Low frustration'),
              const SizedBox(height: 24),
              _buildSectionTitle('Recommendations'),
              const SizedBox(height: 12),
              _buildRecommendation(
                'Take a 20-minute break to reduce mental fatigue',
                Icons.self_improvement,
              ),
              _buildRecommendation(
                'Find a quiet location for relaxation',
                Icons.location_city,
              ),
              _buildRecommendation(
                'Hydrate and have a light snack',
                Icons.local_dining,
              ),
            ],
          ),
        ),
      ]),
    );
  }

  /// Settings tab
  SliverList _buildSettingsTab() {
    return SliverList(
      delegate: SliverChildListDelegate([
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildSectionTitle('Preferences'),
              const SizedBox(height: 12),
              _buildSettingItem('Notifications Enabled', true),
              _buildSettingItem('Dark Mode', false),
              _buildSettingItem('Location Sharing', true),
              _buildSettingItem('Health Data Sync', true),
              const SizedBox(height: 24),
              _buildSectionTitle('About'),
              const SizedBox(height: 12),
              _buildInfoItem('App Version', '1.0.0'),
              _buildInfoItem('Build', '2024.01'),
              _buildInfoItem('Dart Version', '3.9.2'),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {},
                  child: const Text('Sign Out'),
                ),
              ),
            ],
          ),
        ),
      ]),
    );
  }

  // Helper widgets

  Widget _buildTab(String label, int index) {
    final isSelected = _selectedTabIndex == index;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: FilterChip(
        label: Text(label),
        selected: isSelected,
        onSelected: (selected) {
          setState(() {
            _selectedTabIndex = index;
          });
        },
      ),
    );
  }

  Widget _buildStatCard(String value, String label) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyles.headline2.copyWith(color: Colors.white),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyles.caption.copyWith(color: Colors.white70),
        ),
      ],
    );
  }

  Widget _buildSectionTitle(String title) {
    return Text(
      title,
      style: TextStyles.headline3,
    );
  }

  Widget _buildInfoCard({
    required IconData icon,
    required String title,
    required String value,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        leading: Icon(icon, color: AppColors.primary),
        title: Text(title, style: TextStyles.body2),
        subtitle: Text(value, style: TextStyles.body1),
      ),
    );
  }

  Widget _buildActivityItem(String title, String time) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: const BoxDecoration(
              color: AppColors.primary,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyles.body2),
                Text(time, style: TextStyles.caption),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMetricCard({
    required IconData icon,
    required String title,
    required String value,
    required String status,
    required Color color,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, color: color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: TextStyles.body2),
                    Text(value, style: TextStyles.headline5),
                  ],
                ),
              ),
              Text(status, style: TextStyles.caption),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProgressBar(String label, double value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(label, style: TextStyles.body2),
              Text('${(value * 100).toStringAsFixed(0)}%',
                  style: TextStyles.body2),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: value,
              minHeight: 6,
              backgroundColor: AppColors.border,
              valueColor: const AlwaysStoppedAnimation<Color>(AppColors.primary),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDimensionCard(String title, double value, String description) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(title, style: TextStyles.body2),
                  Text('${(value * 100).toStringAsFixed(0)}%',
                      style: TextStyles.headline5),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: value,
                  minHeight: 4,
                  backgroundColor: AppColors.border,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    value > 0.7 ? AppColors.error : AppColors.primary,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(description, style: TextStyles.caption),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRecommendation(String text, IconData icon) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.success.withValues(alpha: 0.1),
          border: Border.all(color: AppColors.success.withValues(alpha: 0.3)),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Icon(icon, color: AppColors.success, size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                text,
                style: TextStyles.body2,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSettingItem(String title, bool value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(title, style: TextStyles.body2),
          Switch(
            value: value,
            onChanged: (_) {},
          ),
        ],
      ),
    );
  }

  Widget _buildInfoItem(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyles.body2),
          Text(value, style: TextStyles.headline5),
        ],
      ),
    );
  }
}
