import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:intl/intl.dart';
import 'package:location/location.dart';

import 'package:active/core/theme/app_colors.dart';
import 'package:active/core/theme/text_styles.dart';
import 'package:active/features/navigation/data/models/poi_data_model.dart';
import 'package:active/features/navigation/presentation/mixins/map_routing_mixin.dart';

/// Navigation Page - Google Map with POI markers and in-app routing.
class NavigationPage extends StatefulWidget {
  const NavigationPage({super.key});

  @override
  State<NavigationPage> createState() => _NavigationPageState();
}

class _NavigationPageState extends State<NavigationPage>
    with MapRoutingMixin<NavigationPage> {
  final Completer<GoogleMapController> _mapController = Completer();
  final Location _location = Location();
  final ScrollController _poiListController = ScrollController();
  final Map<int, GlobalKey> _poiCardKeys = {};

  // --- Map state ---
  bool _mapReady = false;
  String? _mapError;

  // --- User location state ---
  LatLng? _userLocation;
  bool _locationLoading = true;

  final List<PoiModel> _mockPois = kIstanbulPois;

  // Default camera: Sultanahmet, Istanbul
  static const _initialPosition = LatLng(41.0082, 28.9784);
  static const _defaultZoom = 14.0;

  // ── Mixin abstract getter implementations ──────────────────────────────────

  @override
  LatLng? get userLocation => _userLocation;

  @override
  Completer<GoogleMapController> get mapController => _mapController;

  @override
  List<PoiModel> get pois => _mockPois;

  // ── Override selectPoi to also scroll the POI list card into view ──────────

  @override
  Future<void> selectPoi(int index) async {
    await super.selectPoi(index);
    if (selectedPoiIndex != -1) _scrollToPoiCard(selectedPoiIndex);
  }

  // -----------------------------------------------------------------------
  // Lifecycle
  // -----------------------------------------------------------------------

  @override
  void initState() {
    super.initState();
    _initLocation();
  }

  @override
  void dispose() {
    _poiListController.dispose();
    super.dispose();
  }

  Future<void> _initLocation() async {
    if (kIsWeb) {
      await _initLocationWeb();
      return;
    }

    try {
      bool serviceEnabled = await _location.serviceEnabled();
      if (!serviceEnabled) {
        serviceEnabled = await _location.requestService();
        if (!serviceEnabled) {
          _setLocationError('Location services are disabled.');
          return;
        }
      }

      PermissionStatus permission = await _location.hasPermission();
      if (permission == PermissionStatus.denied) {
        permission = await _location.requestPermission();
        if (permission == PermissionStatus.denied) {
          _setLocationError('Location permission denied.');
          return;
        }
      }
      if (permission == PermissionStatus.deniedForever) {
        _setLocationError(
          'Location permission permanently denied. '
          'Enable it in device settings.',
        );
        return;
      }

      final loc = await _location.getLocation();
      if (!mounted) return;
      setState(() {
        _userLocation = LatLng(loc.latitude!, loc.longitude!);
        _locationLoading = false;
      });
    } catch (e) {
      _setLocationError('Could not determine location: $e');
    }
  }

  /// Chrome: skip the mobile permission/service sequence; call Geolocation API
  /// directly. `google_maps_flutter_web` does not draw the blue dot, so we add
  /// a circle + marker and recenter the camera when a fix arrives.
  Future<void> _initLocationWeb() async {
    try {
      await _location.changeSettings(accuracy: LocationAccuracy.high);
    } catch (_) {
      // Web implementation may ignore some settings; continue.
    }

    try {
      final loc = await _location.getLocation();
      final lat = loc.latitude;
      final lng = loc.longitude;
      if (!mounted) return;
      if (lat == null || lng == null) {
        _setLocationError('Browser did not return coordinates.');
        return;
      }
      setState(() {
        _userLocation = LatLng(lat, lng);
        _locationLoading = false;
      });
      await _recenterMapOnUserIfWeb();
    } catch (e) {
      if (!mounted) return;
      _setLocationError(
        'Could not get location in the browser. Allow location for this site '
        'in Chrome (lock icon in the address bar). $e',
      );
    }
  }

  Future<void> _recenterMapOnUserIfWeb() async {
    if (!kIsWeb || _userLocation == null || !mounted) return;
    if (!_mapController.isCompleted) return;
    try {
      final c = await _mapController.future;
      await c.animateCamera(
        CameraUpdate.newLatLngZoom(_userLocation!, _defaultZoom),
      );
    } catch (_) {
      // Map may not be ready yet; onMapCreated will try again.
    }
  }

  void _setLocationError(String msg) {
    if (!mounted) return;
    debugPrint('[NavigationPage] location error: $msg');
    setState(() {
      _locationLoading = false;
    });
  }

  // -----------------------------------------------------------------------
  // POI card scroll helper (unique to this screen's vertical list)
  // -----------------------------------------------------------------------

  void _scrollToPoiCard(int index) {
    if (index < 0 || !mounted) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;

      final targetContext = _poiCardKeys[index]?.currentContext;
      if (targetContext != null) {
        Scrollable.ensureVisible(
          targetContext,
          alignment: 0.08,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOut,
        );
        return;
      }

      if (!_poiListController.hasClients) return;

      const estimatedItemHeight = 170.0;
      final targetOffset = (index * estimatedItemHeight).clamp(
        0.0,
        _poiListController.position.maxScrollExtent,
      );

      _poiListController.animateTo(
        targetOffset,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOut,
      );
    });
  }

  // -----------------------------------------------------------------------
  // Camera reset (unique to this screen)
  // -----------------------------------------------------------------------

  Future<void> _resetCamera() async {
    if (!_mapController.isCompleted) return;

    final target = _userLocation ?? _initialPosition;
    final controller = await _mapController.future;
    await controller.animateCamera(
      CameraUpdate.newLatLngZoom(target, _defaultZoom),
    );
    setState(() {
      selectedPoiIndex = -1;
      activeRoute = null;
      routeError = null;
    });
  }

  // -----------------------------------------------------------------------
  // Build
  // -----------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Navigation'),
        elevation: 0,
        actions: [
          if (activeRoute != null)
            IconButton(
              icon: const Icon(Icons.close),
              tooltip: 'Clear route',
              onPressed: clearRoute,
            ),
          IconButton(
            icon: const Icon(Icons.my_location),
            onPressed: _resetCamera,
          ),
        ],
      ),
      body: Column(
        children: [
          // Map view
          Expanded(
            flex: 2,
            child: _buildMap(),
          ),

          // Route summary (visible when a route is active)
          if (activeRoute != null) _buildRouteSummary(),

          // Route error banner
          if (routeError != null && activeRoute == null)
            _buildErrorBanner(routeError!),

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
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_locationLoading)
                            const Padding(
                              padding: EdgeInsets.only(right: 8),
                              child: SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppColors.primary,
                                ),
                              ),
                            ),
                          Chip(
                            label: Text('${pois.length} found'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    controller: _poiListController,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    itemCount: pois.length,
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

  // -----------------------------------------------------------------------
  // Map widget
  // -----------------------------------------------------------------------

  Widget _buildMap() {
    if (_mapError != null) {
      return _buildMapFallback(_mapError!);
    }

    return Stack(
      children: [
        GoogleMap(
          initialCameraPosition: const CameraPosition(
            target: _initialPosition,
            zoom: _defaultZoom,
          ),
          markers: buildMarkers((i) => () => selectPoi(i), _userLocation),
          polylines: buildPolylines(),
          circles: buildUserCircles(_userLocation),
          // Web plugin may not draw the blue dot yet; circle + marker cover UX.
          myLocationEnabled: true,
          myLocationButtonEnabled: false,
          zoomControlsEnabled: false,
          mapToolbarEnabled: false,
          onMapCreated: (controller) async {
            if (!_mapController.isCompleted) {
              _mapController.complete(controller);
            }
            if (kIsWeb && _userLocation != null) {
              await _recenterMapOnUserIfWeb();
            }
            setState(() => _mapReady = true);
          },
        ),
        if (!_mapReady)
          Container(
            color: AppColors.primaryLight,
            child: const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(color: AppColors.primary),
                  SizedBox(height: 16),
                  Text('Loading map...', style: TextStyles.body2),
                ],
              ),
            ),
          ),
        // Loading overlay while fetching route
        if (routeLoading)
          Container(
            color: Colors.black26,
            child: const Center(
              child: Card(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircularProgressIndicator(color: AppColors.primary),
                      SizedBox(height: 12),
                      Text('Calculating route...', style: TextStyles.body2),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildMapFallback(String message) {
    return Container(
      color: AppColors.primaryLight,
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.map_outlined, size: 64, color: AppColors.primary),
            const SizedBox(height: 16),
            const Text('Map Unavailable', style: TextStyles.headline4),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Text(
                message,
                style: TextStyles.caption.copyWith(
                  color: AppColors.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // -----------------------------------------------------------------------
  // Route summary strip
  // -----------------------------------------------------------------------

  Widget _buildRouteSummary() {
    final route = activeRoute!;
    final distText = route.distanceKm.toStringAsFixed(1);
    final durMinutes = (route.durationSeconds / 60).ceil();
    final etaText = DateFormat.Hm().format(route.eta);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: const BoxDecoration(
        color: AppColors.primaryLight,
        border: Border(
          bottom: BorderSide(color: AppColors.divider),
        ),
      ),
      child: Row(
        children: [
          const Icon(Icons.directions_walk, color: AppColors.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '$distText km  \u2022  $durMinutes min',
                  style: TextStyles.headline6.copyWith(
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'ETA $etaText',
                  style: TextStyles.caption.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 20),
            onPressed: clearRoute,
            tooltip: 'Clear route',
          ),
        ],
      ),
    );
  }

  // -----------------------------------------------------------------------
  // Error banner
  // -----------------------------------------------------------------------

  Widget _buildErrorBanner(String message) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: AppColors.error.withValues(alpha: 0.1),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: AppColors.error, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyles.caption.copyWith(color: AppColors.error),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 16),
            onPressed: () => setState(() => routeError = null),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
        ],
      ),
    );
  }

  // -----------------------------------------------------------------------
  // POI cards
  // -----------------------------------------------------------------------

  Widget _buildPoiCard(int index) {
    final poi = pois[index];
    final isSelected = selectedPoiIndex == index;

    return GestureDetector(
      onTap: () => selectPoi(index),
      child: Card(
        key: _poiCardKeys.putIfAbsent(index, () => GlobalKey()),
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
                          poi.name,
                          style: TextStyles.headline6,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          poi.category,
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
                      color: AppColors.primary.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '${poi.distance} km',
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
                  const Icon(Icons.star, color: Colors.amber, size: 16),
                  const SizedBox(width: 4),
                  Text(
                    '${poi.rating} (234 reviews)',
                    style: TextStyles.caption,
                  ),
                ],
              ),

              // Expanded detail when selected
              if (isSelected) ...[
                const SizedBox(height: 12),
                Text(
                  poi.description,
                  style: TextStyles.body2,
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    ElevatedButton.icon(
                      onPressed: routeLoading ? null : requestRoute,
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
