import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:intl/intl.dart';
import 'package:location/location.dart';

import 'package:active/core/di/service_locator.dart';
import 'package:active/core/theme/app_colors.dart';
import 'package:active/core/theme/text_styles.dart';
import 'package:active/features/ar_experience/domain/entities/geospatial_location_entity.dart';
import 'package:active/features/companion/domain/entities/user_context_entity.dart';
import 'package:active/features/companion/presentation/controllers/companion_provider.dart';
import 'package:active/features/main_companion/presentation/controllers/main_companion_providers.dart';
import 'package:active/features/main_companion/presentation/widgets/companion_input_bar.dart';
import 'package:active/features/main_companion/presentation/widgets/map_fab.dart';
import 'package:active/features/main_companion/presentation/widgets/status_bar_pill.dart';
import 'package:active/features/navigation/data/models/route_result.dart';
import 'package:active/features/navigation/data/services/routing_service.dart';
import 'package:active/features/user_profile/domain/repositories/user_profile_repository.dart';
import 'package:active/features/voice/presentation/controllers/voice_provider.dart';

class MainCompanionScreen extends ConsumerStatefulWidget {
  const MainCompanionScreen({super.key});

  @override
  ConsumerState<MainCompanionScreen> createState() =>
      _MainCompanionScreenState();
}

class _MainCompanionScreenState extends ConsumerState<MainCompanionScreen> {
  // ── Input / Voice ──────────────────────────────────────────────────────────
  final TextEditingController _inputController = TextEditingController();
  Timer? _autoSendTimer;

  // ── Map ────────────────────────────────────────────────────────────────────
  final Completer<GoogleMapController> _mapController = Completer();
  final Location _location = Location();
  final ScrollController _poiListCtrl = ScrollController();
  final Map<int, GlobalKey> _poiCardKeys = {};

  int _selectedPoiIndex = -1;
  bool _mapReady = false;
  String? _mapError;

  // Location — null means "unknown", not an error blocking the UI.
  LatLng? _userLocation;

  // Routing
  RouteResult? _activeRoute;
  bool _routeLoading = false;
  String? _routeError;

  static const _mapInitial = LatLng(41.0082, 28.9784);
  static const _mapZoom = 14.0;

  final List<Map<String, dynamic>> _mockPois = [
    {
      'id': '1', 'name': 'Hagia Sophia', 'distance': 0.4, 'rating': 4.8,
      'category': 'Landmark',
      'description': 'Historic mosque and museum in the heart of Sultanahmet.',
      'lat': 41.0086, 'lng': 28.9802,
    },
    {
      'id': '2', 'name': 'Blue Mosque', 'distance': 0.6, 'rating': 4.8,
      'category': 'Mosque',
      'description': 'Iconic Ottoman-era mosque known for blue Iznik tiles.',
      'lat': 41.0054, 'lng': 28.9768,
    },
    {
      'id': '3', 'name': 'Grand Bazaar', 'distance': 1.3, 'rating': 4.6,
      'category': 'Market',
      'description': 'Vibrant historic bazaar with thousands of local shops.',
      'lat': 41.0107, 'lng': 28.9680,
    },
    {
      'id': '4', 'name': 'Galata Tower', 'distance': 2.4, 'rating': 4.6,
      'category': 'Tower',
      'description': 'Medieval stone tower with panoramic Bosphorus views.',
      'lat': 41.0256, 'lng': 28.9741,
    },
    {
      'id': '5', 'name': 'Dolmabahce Palace', 'distance': 4.1, 'rating': 4.7,
      'category': 'Palace',
      'description': '19th-century waterfront palace on the Bosphorus.',
      'lat': 41.0392, 'lng': 29.0007,
    },
    {
      'id': '6', 'name': 'Ortakoy Mosque', 'distance': 5.3, 'rating': 4.7,
      'category': 'Mosque',
      'description': 'Scenic mosque by the Bosphorus Bridge in Ortakoy.',
      'lat': 41.0474, 'lng': 29.0279,
    },
  ];

  // ── Lifecycle ──────────────────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
    _initLocation();
  }

  @override
  void dispose() {
    _inputController.dispose();
    _autoSendTimer?.cancel();
    _poiListCtrl.dispose();
    super.dispose();
  }

  // ── LLM send ───────────────────────────────────────────────────────────────

  Future<void> _handleSend(String text) async {
    if (text.trim().isEmpty) return;
    _inputController.clear();

    final mockContext = UserContextEntity(
      userId: 'user123',
      currentLocation: GeospatialLocationEntity(
        latitude: _userLocation?.latitude ?? 0.0,
        longitude: _userLocation?.longitude ?? 0.0,
        altitude: 10.0,
        accuracy: 5.0,
        timestamp: DateTime.now(),
      ),
      fatigueLevel: FatigueLevel.lowFatigue,
      stepCount: 5000,
      heartRate: 70,
      travelDuration: const Duration(hours: 2),
      currentActivity: 'exploring',
      timestamp: DateTime.now(),
      preferredTone: 'concise',
      additionalMetadata: {
        'location_is_mock': _userLocation == null,
      },
    );

    try {
      final buffer = StringBuffer();
      await for (final chunk in ref
          .read(companionRepositoryProvider)
          .getCompanionResponseStream(
            userMessage: text,
            context: mockContext,
          )) {
        if (!mounted) return;
        buffer.write(chunk);
        debugPrint('[AI] chunk: $chunk');
      }
      debugPrint('[AI] full response: $buffer');
    } catch (e) {
      debugPrint('[AI] error: $e');
    }
  }

  // ── Map: location ──────────────────────────────────────────────────────────

  /// Location init is best-effort: if anything fails the map still works,
  /// the user marker is just hidden and routing is disabled.
  Future<void> _initLocation() async {
    try {
      if (kIsWeb) {
        await _initLocationWeb();
      } else {
        await _initLocationNative();
      }
    } catch (_) {
      // Silent: user marker omitted, map/POI cards remain functional.
    }
  }

  Future<void> _initLocationNative() async {
    bool svc = await _location.serviceEnabled();
    if (!svc) svc = await _location.requestService();
    if (!svc) return;

    PermissionStatus perm = await _location.hasPermission();
    if (perm == PermissionStatus.denied) {
      perm = await _location.requestPermission();
    }
    if (perm == PermissionStatus.denied ||
        perm == PermissionStatus.deniedForever) {
      return;
    }

    final loc = await _location
        .getLocation()
        .timeout(const Duration(seconds: 15));
    if (!mounted) return;
    if (loc.latitude != null && loc.longitude != null) {
      setState(() {
        _userLocation = LatLng(loc.latitude!, loc.longitude!);
      });
    }
  }

  Future<void> _initLocationWeb() async {
    try {
      await _location.changeSettings(accuracy: LocationAccuracy.high);
    } catch (_) {}

    final loc = await _location
        .getLocation()
        .timeout(const Duration(seconds: 15));
    if (!mounted) return;
    if (loc.latitude != null && loc.longitude != null) {
      setState(() {
        _userLocation = LatLng(loc.latitude!, loc.longitude!);
      });
      await _recenterMap();
    }
  }

  Future<void> _recenterMap() async {
    if (_userLocation == null || !_mapController.isCompleted) return;
    final c = await _mapController.future;
    await c.animateCamera(
        CameraUpdate.newLatLngZoom(_userLocation!, _mapZoom));
  }

  // ── Map: markers / circles / polylines ────────────────────────────────────

  Set<Marker> get _markers {
    final markers = _mockPois.asMap().entries.map((e) {
      final i = e.key;
      final poi = e.value;
      return Marker(
        markerId: MarkerId(poi['id'] as String),
        position: LatLng(poi['lat'] as double, poi['lng'] as double),
        icon: _selectedPoiIndex == i
            ? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure)
            : BitmapDescriptor.defaultMarker,
        infoWindow: InfoWindow(
          title: poi['name'] as String,
          snippet: '${poi['distance']} km away',
        ),
        onTap: () => _selectPoi(i),
      );
    }).toSet();

    if (_userLocation != null) {
      markers.add(Marker(
        markerId: const MarkerId('user_location'),
        position: _userLocation!,
        icon: kIsWeb
            ? BitmapDescriptor.defaultMarker
            : BitmapDescriptor.defaultMarkerWithHue(
                BitmapDescriptor.hueViolet),
        infoWindow: const InfoWindow(title: 'You are here'),
      ));
    }
    return markers;
  }

  Set<Circle> get _userLocationCircles {
    if (!kIsWeb || _userLocation == null) return {};
    return {
      Circle(
        circleId: const CircleId('user_location_radius'),
        center: _userLocation!,
        radius: 55,
        fillColor: AppColors.primary.withValues(alpha: 0.22),
        strokeColor: AppColors.primary,
        strokeWidth: 2,
      ),
    };
  }

  Set<Polyline> get _polylines {
    if (_activeRoute == null) return {};
    return {
      Polyline(
        polylineId: const PolylineId('active_route'),
        points: _activeRoute!.polylinePoints,
        color: AppColors.primary,
        width: 5,
      ),
    };
  }

  // ── Map: POI selection ─────────────────────────────────────────────────────

  Future<void> _selectPoi(int index) async {
    setState(() {
      _selectedPoiIndex = _selectedPoiIndex == index ? -1 : index;
      // Clear any active route when selection changes.
      _activeRoute = null;
      _routeError = null;
    });
    if (_selectedPoiIndex == -1) return;

    final poi = _mockPois[_selectedPoiIndex];
    final target = LatLng(poi['lat'] as double, poi['lng'] as double);
    if (_mapController.isCompleted) {
      final c = await _mapController.future;
      await c.animateCamera(CameraUpdate.newLatLngZoom(target, 15.5));
    }
  }

  // ── Map: routing ───────────────────────────────────────────────────────────

  Future<void> _requestRoute() async {
    if (_selectedPoiIndex == -1) return;

    if (_userLocation == null) {
      setState(() => _routeError = 'Location unavailable — GPS fix needed.');
      return;
    }

    setState(() {
      _routeLoading = true;
      _routeError = null;
      _activeRoute = null;
    });

    try {
      final routingService = getIt<RoutingService>();
      final poi = _mockPois[_selectedPoiIndex];

      final result = await routingService.getRoute(
        originLat: _userLocation!.latitude,
        originLng: _userLocation!.longitude,
        destLat: poi['lat'] as double,
        destLng: poi['lng'] as double,
      );

      if (!mounted) return;
      setState(() {
        _activeRoute = result;
        _routeLoading = false;
      });
      await _fitRouteBounds();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _routeError = 'Could not load route: $e';
        _routeLoading = false;
      });
    }
  }

  Future<void> _fitRouteBounds() async {
    if (_activeRoute == null || _userLocation == null) return;
    if (_selectedPoiIndex == -1) return;
    if (!_mapController.isCompleted) return;

    final poi = _mockPois[_selectedPoiIndex];
    final dest = LatLng(poi['lat'] as double, poi['lng'] as double);

    double south = _userLocation!.latitude;
    double north = _userLocation!.latitude;
    double west = _userLocation!.longitude;
    double east = _userLocation!.longitude;

    for (final p in [dest, ..._activeRoute!.polylinePoints]) {
      if (p.latitude < south) south = p.latitude;
      if (p.latitude > north) north = p.latitude;
      if (p.longitude < west) west = p.longitude;
      if (p.longitude > east) east = p.longitude;
    }

    final bounds = LatLngBounds(
      southwest: LatLng(south, west),
      northeast: LatLng(north, east),
    );

    final c = await _mapController.future;
    await c.animateCamera(CameraUpdate.newLatLngBounds(bounds, 60));
  }

  void _clearRoute() {
    setState(() {
      _activeRoute = null;
      _routeError = null;
    });
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final mapVisible = ref.watch(mapVisibleProvider);

    // Voice transcription → populate input field → auto-send.
    ref.listen<VoiceState>(voiceControllerNotifierProvider, (_, next) {
      if (next is VoiceStateTranscribed) {
        _inputController.text = next.transcript.text;
        _inputController.selection = TextSelection.fromPosition(
          TextPosition(offset: _inputController.text.length),
        );
        ref.read(voiceControllerNotifierProvider.notifier).reset();

        _autoSendTimer?.cancel();
        _autoSendTimer = Timer(const Duration(milliseconds: 500), () {
          if (mounted) _handleSend(_inputController.text.trim());
        });
      }
    });

    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // ── Plane 0 — AR placeholder ──────────────────────────────────────
          _buildArPlaceholder(),

          // ── Plane 3 — Map Overlay ─────────────────────────────────────────
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            reverseDuration: const Duration(milliseconds: 200),
            child: mapVisible
                ? KeyedSubtree(
                    key: const ValueKey('map'),
                    child: _buildMapOverlay(),
                  )
                : const SizedBox.shrink(key: ValueKey('empty')),
          ),

          // ── Plane 2 — UI Chrome ───────────────────────────────────────────
          // Status pill — top
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: EdgeInsets.only(top: 8),
                child: StatusBarPill(),
              ),
            ),
          ),

          // Map FAB — bottom-right, above the input bar
          const Positioned(
            bottom: 96,
            right: 16,
            child: MapFab(),
          ),

          // Input bar — bottom
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              top: false,
              child: CompanionInputBar(
                controller: _inputController,
                onSend: _handleSend,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── AR placeholder ─────────────────────────────────────────────────────────

  Widget _buildArPlaceholder() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF0A0A1A), Color(0xFF1A1A2E), Color(0xFF0D0D1A)],
        ),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.view_in_ar_outlined,
              size: 72,
              color: Colors.white.withValues(alpha: 0.12),
            ),
            const SizedBox(height: 16),
            Text(
              'AR View',
              style: TextStyles.body2.copyWith(
                color: Colors.white.withValues(alpha: 0.18),
                letterSpacing: 2,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Map overlay ────────────────────────────────────────────────────────────

  Widget _buildMapOverlay() {
    if (_mapError != null) {
      return Container(
        color: AppColors.primaryLight,
        child: Center(
          child: Text(_mapError!, style: TextStyles.body2,
              textAlign: TextAlign.center),
        ),
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        // ── Google Map ───────────────────────────────────────────────────────
        GoogleMap(
          initialCameraPosition: const CameraPosition(
            target: _mapInitial,
            zoom: _mapZoom,
          ),
          markers: _markers,
          circles: _userLocationCircles,
          polylines: _polylines,
          myLocationEnabled: true,
          myLocationButtonEnabled: false,
          zoomControlsEnabled: false,
          mapToolbarEnabled: false,
          onMapCreated: (controller) async {
            if (!_mapController.isCompleted) {
              _mapController.complete(controller);
            }
            if (kIsWeb && _userLocation != null) await _recenterMap();
            if (mounted) setState(() => _mapReady = true);
          },
        ),

        if (!_mapReady)
          Container(
            color: AppColors.primaryLight,
            child: const Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            ),
          ),

        // ── Clear route button (top-left when route is active) ───────────────
        if (_activeRoute != null)
          Positioned(
            top: 12,
            left: 12,
            child: SafeArea(
              bottom: false,
              child: FloatingActionButton.small(
                heroTag: 'clear_route',
                backgroundColor: Colors.white,
                onPressed: _clearRoute,
                tooltip: 'Clear route',
                child: const Icon(Icons.close, color: Colors.black87),
              ),
            ),
          ),

        // ── Bottom panel: route summary + POI strip ─────────────────────────
        // Positioned 80 px above the bottom to clear the CompanionInputBar.
        Positioned(
          bottom: 80,
          left: 0,
          right: 0,
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Route summary strip
                if (_activeRoute != null) _buildRouteSummary(),

                // Route error banner
                if (_routeError != null && _activeRoute == null)
                  _buildRouteErrorBanner(),

                // Directions action strip (shown when a POI is selected,
                // no route active yet)
                if (_selectedPoiIndex != -1 && _activeRoute == null)
                  _buildDirectionsStrip(),

                // Horizontal POI cards
                Container(
                  height: 130,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: [
                        Colors.black.withValues(alpha: 0.65),
                        Colors.transparent,
                      ],
                    ),
                  ),
                  child: ListView.builder(
                    controller: _poiListCtrl,
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 8),
                    itemCount: _mockPois.length,
                    itemBuilder: (_, i) => _buildPoiCard(i),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ── Route summary strip ───────────────────────────────────────────────────

  Widget _buildRouteSummary() {
    final route = _activeRoute!;
    final distText = route.distanceKm.toStringAsFixed(1);
    final durMinutes = (route.durationSeconds / 60).ceil();
    final etaText = DateFormat.Hm().format(route.eta);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.96),
        border: const Border(bottom: BorderSide(color: AppColors.divider)),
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
                  '$distText km  •  $durMinutes min',
                  style: TextStyles.headline6
                      .copyWith(color: AppColors.primary),
                ),
                Text(
                  'ETA $etaText',
                  style: TextStyles.caption
                      .copyWith(color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 20),
            onPressed: _clearRoute,
            tooltip: 'Clear route',
          ),
        ],
      ),
    );
  }

  // ── Route error banner ─────────────────────────────────────────────────────

  Widget _buildRouteErrorBanner() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: AppColors.error.withValues(alpha: 0.10),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: AppColors.error, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _routeError!,
              style: TextStyles.caption.copyWith(color: AppColors.error),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 16),
            onPressed: () => setState(() => _routeError = null),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
        ],
      ),
    );
  }

  // ── Directions action strip ────────────────────────────────────────────────

  Widget _buildDirectionsStrip() {
    final poi = _mockPois[_selectedPoiIndex];
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.96),
        border: const Border(bottom: BorderSide(color: AppColors.divider)),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.place, color: AppColors.primary, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(poi['name'] as String, style: TextStyles.headline6),
                Text(
                  '${poi['distance']} km  •  ★ ${poi['rating']}',
                  style: TextStyles.caption
                      .copyWith(color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          _userLocation == null
              ? Tooltip(
                  message: 'Enable GPS to get directions',
                  child: ElevatedButton.icon(
                    onPressed: null,
                    icon: const Icon(Icons.directions, size: 18),
                    label: const Text('Directions'),
                  ),
                )
              : ElevatedButton.icon(
                  onPressed: _routeLoading ? null : _requestRoute,
                  icon: _routeLoading
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : const Icon(Icons.directions, size: 18),
                  label: const Text('Directions'),
                ),
        ],
      ),
    );
  }

  // ── POI card (horizontal strip) ────────────────────────────────────────────

  Widget _buildPoiCard(int index) {
    final poi = _mockPois[index];
    final isSelected = _selectedPoiIndex == index;

    return GestureDetector(
      onTap: () => _selectPoi(index),
      child: Card(
        key: _poiCardKeys.putIfAbsent(index, () => GlobalKey()),
        margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        elevation: isSelected ? 4 : 1,
        color: isSelected
            ? AppColors.primary.withValues(alpha: 0.92)
            : Colors.white.withValues(alpha: 0.95),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: SizedBox(
            width: 148,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  poi['name'] as String,
                  style: TextStyles.headline6.copyWith(
                    color: isSelected ? Colors.white : null,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  poi['category'] as String,
                  style: TextStyles.caption.copyWith(
                    color: isSelected ? Colors.white70 : null,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(Icons.star, color: Colors.amber, size: 13),
                    const SizedBox(width: 3),
                    Text(
                      '${poi['rating']}',
                      style: TextStyles.caption.copyWith(
                        color: isSelected ? Colors.white70 : null,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '${poi['distance']} km',
                      style: TextStyles.caption.copyWith(
                        color: isSelected
                            ? Colors.white
                            : AppColors.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
