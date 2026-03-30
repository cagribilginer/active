import 'package:flutter/material.dart';
import 'package:active/core/theme/app_colors.dart';
import 'package:active/core/theme/text_styles.dart';

/// Navigation Page - Shows map view and nearby POIs
class NavigationPage extends StatefulWidget {
  const NavigationPage({super.key});

  @override
  State<NavigationPage> createState() => _NavigationPageState();
}

class _NavigationPageState extends State<NavigationPage> {
  int _selectedPoiIndex = -1;

  // Mock POI data
  final List<Map<String, dynamic>> _mockPois = [
    {
      'id': '1',
      'name': 'Central Park',
      'distance': 0.5,
      'rating': 4.8,
      'category': '🌳 Park',
      'description': 'Beautiful urban park with walking trails',
    },
    {
      'id': '2',
      'name': 'Historic Museum',
      'distance': 1.2,
      'rating': 4.5,
      'category': '🏛️ Museum',
      'description': 'Ancient artifacts and historical exhibits',
    },
    {
      'id': '3',
      'name': 'Cafe Aroma',
      'distance': 0.3,
      'rating': 4.6,
      'category': '☕ Cafe',
      'description': 'Cozy coffee shop with local pastries',
    },
    {
      'id': '4',
      'name': 'Art Gallery',
      'distance': 1.8,
      'rating': 4.3,
      'category': '🎨 Gallery',
      'description': 'Contemporary art and installations',
    },
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Navigation'),
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.info_outline),
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Mock map view - Google Maps integration coming in Phase 2'),
                  duration: Duration(seconds: 2),
                ),
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          // Mock map view
          Expanded(
            flex: 2,
            child: Container(
              color: AppColors.primaryLight,
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.location_on,
                      size: 64,
                      color: AppColors.primary,
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Map View',
                      style: TextStyles.headline4,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Google Maps integration coming in Phase 2',
                      style: TextStyles.caption.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // POI List
          Expanded(
            flex: 1,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Nearby Places',
                        style: TextStyles.headline5,
                      ),
                      Chip(
                        label: Text('${_mockPois.length} found'),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    itemCount: _mockPois.length,
                    itemBuilder: (context, index) {
                      return _buildPoiCard(index);
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Build POI card widget
  Widget _buildPoiCard(int index) {
    final poi = _mockPois[index];
    final isSelected = _selectedPoiIndex == index;

    return GestureDetector(
      onTap: () {
        setState(() {
          _selectedPoiIndex = isSelected ? -1 : index;
        });
      },
      child: Card(
        margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        elevation: isSelected ? 4 : 1,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // Header row
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          poi['name'],
                          style: TextStyles.headline6,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          poi['category'],
                          style: TextStyles.caption,
                        ),
                      ],
                    ),
                  ),
                  // Distance badge
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '${poi['distance']} km',
                      style: TextStyles.caption.copyWith(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),

              // Rating
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(
                    Icons.star,
                    color: Colors.amber,
                    size: 16,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '${poi['rating']} (234 reviews)',
                    style: TextStyles.caption,
                  ),
                ],
              ),

              // Description (visible when selected)
              if (isSelected) ...[
                const SizedBox(height: 12),
                Text(
                  poi['description'],
                  style: TextStyles.body2,
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    ElevatedButton.icon(
                      onPressed: () {},
                      icon: const Icon(Icons.directions),
                      label: const Text('Directions'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () {},
                      icon: const Icon(Icons.info_outline),
                      label: const Text('Details'),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
