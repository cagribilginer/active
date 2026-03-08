import 'package:flutter/material.dart';
import 'package:active/core/theme/app_colors.dart';
import 'package:active/core/theme/text_styles.dart';

/// AR Experience Page - Shows AR view with virtual POI anchors
class ArExperiencePage extends StatefulWidget {
  const ArExperiencePage({super.key});

  @override
  State<ArExperiencePage> createState() => _ArExperiencePageState();
}

class _ArExperiencePageState extends State<ArExperiencePage> {
  bool _isArActive = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('AR Experience'),
        elevation: 0,
      ),
      body: Stack(
        children: [
          // AR viewport (mock)
          Container(
            color: Colors.black87,
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.view_in_ar,
                    size: 80,
                    color: AppColors.secondary,
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'AR View',
                    style: TextStyles.headline4.copyWith(
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'ARCore integration coming in Phase 2',
                    style: TextStyles.body2.copyWith(
                      color: Colors.white70,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),

          // Overlay controls
          Positioned(
            top: 16,
            right: 16,
            child: FloatingActionButton(
              mini: true,
              backgroundColor: Colors.white,
              onPressed: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Settings panel'),
                    duration: Duration(milliseconds: 500),
                  ),
                );
              },
              child: const Icon(Icons.settings, color: Colors.black),
            ),
          ),

          // Bottom control panel
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [
                    Colors.black87,
                    Colors.black54,
                    Colors.transparent,
                  ],
                ),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // AR Status
                      Row(
                        children: [
                          Container(
                            width: 12,
                            height: 12,
                            decoration: BoxDecoration(
                              color: _isArActive
                                  ? AppColors.success
                                  : AppColors.error,
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            _isArActive ? 'AR Active' : 'AR Inactive',
                            style: TextStyles.body2.copyWith(
                              color: Colors.white,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            '4 POIs detected',
                            style: TextStyles.caption.copyWith(
                              color: Colors.white70,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // Action buttons
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: () {
                                setState(() {
                                  _isArActive = !_isArActive;
                                });
                              },
                              icon: Icon(
                                _isArActive
                                    ? Icons.videocam
                                    : Icons.videocam_off,
                              ),
                              label: Text(
                                _isArActive ? 'Stop AR' : 'Start AR',
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () {},
                              icon: const Icon(Icons.screenshot),
                              label: const Text('Capture'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // Info card
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: Colors.white.withOpacity(0.3),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.info_outline,
                              color: Colors.white70,
                              size: 20,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'Point your camera at POIs to see them in AR',
                                style: TextStyles.caption.copyWith(
                                  color: Colors.white70,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
