import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:camera/camera.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:active/core/theme/app_colors.dart';
import 'package:active/core/theme/text_styles.dart';
import 'package:active/features/ar_experience/presentation/controllers/ar_experience_provider.dart';
import 'package:active/features/ar_experience/presentation/controllers/geospatial_provider.dart';
import 'package:active/features/ar_experience/presentation/pages/ar_settings_page.dart';
import 'package:active/features/ar_experience/presentation/widgets/ar_power_saver_wrapper.dart';
import 'package:active/features/ar_experience/data/services/indoor_outdoor_detector.dart';
import 'package:active/features/ar_experience/presentation/widgets/ar_status_overlay.dart';
import 'package:active/features/ar_experience/presentation/widgets/place_anchor_bottom_sheet.dart';

/// AR Experience Page - Shows AR view with virtual POI anchors
class ArExperiencePage extends ConsumerStatefulWidget {
  const ArExperiencePage({super.key});

  @override
  ConsumerState<ArExperiencePage> createState() => _ArExperiencePageState();
}

class _ArExperiencePageState extends ConsumerState<ArExperiencePage> {
  bool _isArActive = false;
  CameraController? _cameraController;
  bool _cameraInitialized = false;
  bool _errorShown = false;

  @override
  void initState() {
    super.initState();
    // Don't initialize camera automatically - wait for user to request it
  }

  @override
  void dispose() {
    _cameraController?.dispose();
    super.dispose();
  }

  /// Request and initialize camera
  Future<void> _requestAndInitializeCamera() async {
    try {
      print('📹 Requesting camera permission...');
      
      // Check current permission status
      final currentStatus = await Permission.camera.status;
      print('📹 Current camera permission status: $currentStatus');

      // Request permission if not already determined
      final status = await Permission.camera.request();
      print('📹 Camera permission status after request: $status');
      
      if (status.isDenied) {
        print('❌ Camera permission denied by user');
        if (mounted) {
          ScaffoldMessenger.of(context).clearSnackBars();
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Camera permission is required for AR Experience'),
              backgroundColor: Colors.red,
              duration: Duration(seconds: 3),
            ),
          );
        }
        return;
      }

      if (status.isPermanentlyDenied) {
        print('❌ Camera permission permanently denied');
        if (mounted) {
          ScaffoldMessenger.of(context).clearSnackBars();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text(
                'Camera permission permanently denied. Enable in app settings.',
              ),
              backgroundColor: Colors.red,
              action: SnackBarAction(
                label: 'Open Settings',
                onPressed: () => openAppSettings(),
              ),
              duration: const Duration(seconds: 5),
            ),
          );
        }
        return;
      }

      print('✅ Camera permission granted');

      final cameras = await availableCameras();
      print('📷 Found ${cameras.length} camera(s)');
      
      if (cameras.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).clearSnackBars();
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('No camera found on this device'),
              backgroundColor: Colors.red,
            ),
          );
        }
        return;
      }

      print('📷 Initializing camera controller...');

      if (_cameraController != null) {
        await _cameraController!.dispose();
      }

      _cameraController = CameraController(
        cameras.first,
        ResolutionPreset.high,
        enableAudio: false,
      );

      await _cameraController!.initialize();

      if (mounted) {
        setState(() => _cameraInitialized = true);
        print('✅ Camera initialized successfully');
      }
    } catch (e) {
      print('❌ Error initializing camera: $e');
      if (mounted && !_errorShown) {
        _errorShown = true;
        ScaffoldMessenger.of(context).clearSnackBars();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Camera error: ${e.toString()}'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(arExperienceNotifierProvider);
    final arNotifier = ref.read(arExperienceNotifierProvider.notifier);
    
    return Scaffold(
      appBar: AppBar(
        title: const Text('AR Experience'),
        elevation: 0,
      ),
      body: Stack(
        children: [
          // AR content — managed by power saver.
          // The wrapper keeps the camera widget alive (Offstage) while
          // power-saving, then pauses/resumes the camera sensor via callbacks.
          ArPowerSaverWrapper(
            enabled: _isArActive && _cameraInitialized,
            onPowerSaveStart: () => _cameraController?.pausePreview(),
            onPowerSaveEnd: () => _cameraController?.resumePreview(),
            child: Stack(
              fit: StackFit.expand,
              children: [
                // AR viewport - Camera feed or placeholder
                if (_isArActive && _cameraInitialized && _cameraController != null)
                  SizedBox.expand(
                    child: CameraPreview(_cameraController!),
                  )
                else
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
                            _cameraInitialized
                                ? 'Tap "Start AR" to activate camera'
                                : 'Initializing camera...',
                            style: TextStyles.body2.copyWith(
                              color: Colors.white70,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  ),

                if (_isArActive && _cameraInitialized)
                  Positioned(
                    top: 16,
                    left: 12,
                    right: 72,
                    child: Column(
                      children: [
                        _buildPoiCard(),
                        const SizedBox(height: 10),
                        _buildCrowdCard(),
                      ],
                    ),
                  ),
              ],
            ),
          ),

          // Geospatial status overlay — top of screen
          const ArStatusOverlay(),

          // Overlay controls — always visible, even during power-save
          Positioned(
            top: 16,
            right: 16,
            child: FloatingActionButton(
              mini: true,
              backgroundColor: Colors.white,
              onPressed: () => ArSettingsPage.push(context),
              child: const Icon(Icons.tune, color: Colors.black),
            ),
          ),

          // VPS check + Place POI — vertically centred on the right edge
          Positioned(
            right: 16,
            top: 0,
            bottom: 0,
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FloatingActionButton(
                    heroTag: 'place_poi',
                    onPressed: _isArActive ? _showPlaceAnchorSheet : null,
                    tooltip: 'Place POI',
                    backgroundColor: _isArActive ? null : Colors.grey,
                    child: const Icon(Icons.add_location_alt),
                  ),
                  const SizedBox(height: 16),
                  FloatingActionButton(
                    heroTag: 'vps_check',
                    onPressed: _isArActive ? _checkVps : null,
                    tooltip: 'Check VPS',
                    backgroundColor: _isArActive ? null : Colors.grey,
                    child: const Icon(Icons.satellite_alt),
                  ),
                ],
              ),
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
                              onPressed: () async {
                                if (_isArActive) {
                                  // Stop AR
                                  setState(() => _isArActive = false);
                                  await _cameraController?.stopImageStream();
                                  arNotifier.reset();
                                } else {
                                  // Start AR - Request permission and initialize camera
                                  if (!_cameraInitialized) {
                                    print('🔄 Initializing camera on button click...');
                                    await _requestAndInitializeCamera();
                                    if (!_cameraInitialized) {
                                      return; // Failed to initialize
                                    }
                                  }
                                  await arNotifier.initializeArSession();
                                  setState(() => _isArActive = true);
                                  // Kick off geospatial support check
                                  ref.read(geospatialProvider.notifier).onSessionReady();
                                  print('✅ AR session started');
                                }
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
                        ],
                      ),
                      const SizedBox(height: 12),

                      // Info card
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.3),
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

  Future<void> _checkVps() async {
    // 1. Show "Checking VPS…" in the overlay immediately
    ref.read(geospatialProvider.notifier).checkVpsAvailability(
      latitude: 0, longitude: 0, checkingOnly: true,
    );

    try {
      // 2. Request location permission explicitly
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (!mounted) return;
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        ref.read(geospatialProvider.notifier).setError(
          'Location permission is required for VPS check.',
        );
        return;
      }

      // 3. Get position once — reuse it for both detection and VPS call
      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.best,
      ).timeout(const Duration(seconds: 8));

      if (!mounted) return;

      // 4. Indoor/outdoor check using the accuracy we already have
      final detection = IndoorOutdoorDetector.fromAccuracy(position.accuracy);

      if (detection.isIndoor) {
        final proceed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('You appear to be indoors'),
            content: Text(
              'GPS accuracy: ${position.accuracy.toStringAsFixed(0)} m\n\n'
              'VPS works best outdoors with Street View coverage. '
              'Results may be inaccurate indoors.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Check anyway'),
              ),
            ],
          ),
        );
        if (proceed != true || !mounted) return;
      }

      // 5. Fire the actual VPS check
      ref.read(geospatialProvider.notifier).checkVpsAvailability(
        latitude:  position.latitude,
        longitude: position.longitude,
      );
    } catch (e) {
      if (!mounted) return;
      ref.read(geospatialProvider.notifier).setError(
        'Location error: $e',
      );
    }
  }

  void _showPlaceAnchorSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => const PlaceAnchorBottomSheet(),
    );
  }

  Widget _buildPoiCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.blueGrey.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.7)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'LOUVRE MUSEUM',
            style: TextStyles.headline4.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 8),
          RichText(
            text: TextSpan(
              style: TextStyles.body2.copyWith(color: Colors.white),
              children: [
                TextSpan(
                  text: 'Status: ',
                  style: TextStyles.body2.copyWith(fontWeight: FontWeight.w700),
                ),
                const TextSpan(text: 'Open until 21:45 (Special evening hours)'),
              ],
            ),
          ),
          const SizedBox(height: 4),
          RichText(
            text: TextSpan(
              style: TextStyles.body2.copyWith(color: Colors.white),
              children: [
                TextSpan(
                  text: 'Rating: ',
                  style: TextStyles.body2.copyWith(fontWeight: FontWeight.w700),
                ),
                const TextSpan(text: '⭐⭐⭐⭐⭐ 4.8 (823K reviews)'),
              ],
            ),
          ),
          const SizedBox(height: 4),
          RichText(
            text: TextSpan(
              style: TextStyles.body2.copyWith(color: Colors.white),
              children: [
                TextSpan(
                  text: 'Type: ',
                  style: TextStyles.body2.copyWith(fontWeight: FontWeight.w700),
                ),
                const TextSpan(text: 'National Art Museum'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCrowdCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.blueGrey.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.7)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          RichText(
            text: TextSpan(
              style: TextStyles.body2.copyWith(color: Colors.white),
              children: [
                TextSpan(
                  text: 'Estimated crowd: ',
                  style: TextStyles.body2.copyWith(fontWeight: FontWeight.w700),
                ),
                TextSpan(
                  text: 'Medium',
                  style: TextStyles.body2.copyWith(
                    color: AppColors.warning,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                TextSpan(
                  text: ' | Recommended path: ',
                  style: TextStyles.body2.copyWith(fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Entrance Pyramid (Fast lane available)',
            style: TextStyles.body2.copyWith(color: Colors.white),
          ),
        ],
      ),
    );
  }
}
