import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:dio_cache_interceptor/dio_cache_interceptor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_cache/flutter_map_cache.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:get_it/get_it.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gmaps;
import 'package:latlong2/latlong.dart' hide Path;
import 'package:sensors_plus/sensors_plus.dart';

import 'package:active/core/config/app_env.dart';
import 'package:active/features/ar_experience/data/services/ar_session_service.dart';
import 'package:active/features/companion/presentation/controllers/location_provider.dart';
import 'package:active/features/navigation/presentation/controllers/active_route_provider.dart';

/// 1x1 fully transparent PNG used as the fallback image for tiles that
/// fail to load, so the navy mini-map background shows through cleanly.
final Uint8List _kTransparentPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

/// Streams [ArLocationUpdate]s from the singleton [ArSessionService] so the
/// mini-map rebuilds whenever the AR session publishes a new pose/heading.
/// Public so debug/test harnesses can override it via [ProviderScope].
final arLocationStreamProvider = StreamProvider.autoDispose<ArLocationUpdate>((
  ref,
) {
  final service = GetIt.instance<ArSessionService>();
  return service.locationStream;
});

/// Circular 2D mini-map overlay for the AR experience screen.
///
/// - Stadia Maps Alidade Smooth raster tiles rendered via flutter_map.
/// - Heading-up: the map layer rotates beneath a fixed upward arrow using the
///   AR session's EMA-smoothed heading.
/// - Shows the active navigation polyline from [activeRouteProvider].
class ArMiniMap extends ConsumerStatefulWidget {
  const ArMiniMap({super.key, this.size = 240});

  final double size;

  @override
  ConsumerState<ArMiniMap> createState() => _ArMiniMapState();
}

class _ArMiniMapState extends ConsumerState<ArMiniMap> {
  static const double _zoom = 17.5;
  static const LatLng _fallbackCenter = LatLng(41.0082, 28.9784);

  // EMA factor for map-rotation smoothing (lower = smoother but laggier).
  static const double _rotationAlpha = 0.12;

  final MapController _mapController = MapController();
  final String _stadiaApiKey = resolveStadiaMapsApiKey();
  final CacheStore _tileCacheStore = MemCacheStore(maxSize: 32 * 1024 * 1024);
  final Dio _tileDio = Dio(
    BaseOptions(
      headers: const {'User-Agent': 'active-app/1.0 (com.active.app)'},
      connectTimeout: const Duration(seconds: 8),
      receiveTimeout: const Duration(seconds: 10),
    ),
  );
  LatLng? _lastRecentredAt;
  bool _tileErrorReported = false;

  // Cached simplified polyline — recomputed only when the active route changes.
  Object? _lastRouteKey;
  List<LatLng> _simplifiedRoute = const [];

  // Smoothed heading state (degrees, 0–360 clockwise from north).
  double? _smoothedHeadingDeg;

  // Sensor-fusion compass (used when AR VPS is inactive).
  StreamSubscription<MagnetometerEvent>? _magSub;
  StreamSubscription<AccelerometerEvent>? _accelSub;
  double _ax = 0, _ay = 0, _az = 9.8; // accelerometer (m/s²)
  double _mx = 0, _my = 0, _mz = 0;   // magnetometer (µT)
  double? _sensorHeadingDeg;           // tilt-compensated compass result

  @override
  void initState() {
    super.initState();
    if (_stadiaApiKey.isEmpty) {
      debugPrint(
        '[ArMiniMap] STADIA_MAPS_API_KEY missing from .env — '
        'falling back to OpenStreetMap tiles.',
      );
    }
    unawaited(_tileCacheStore.clean());

    // Subscribe to raw sensors for heading fallback.
    _accelSub = accelerometerEventStream(
      samplingPeriod: SensorInterval.normalInterval,
    ).listen((e) {
      _ax = e.x;
      _ay = e.y;
      _az = e.z;
      _updateSensorHeading();
    });
    _magSub = magnetometerEventStream(
      samplingPeriod: SensorInterval.normalInterval,
    ).listen((e) {
      _mx = e.x;
      _my = e.y;
      _mz = e.z;
      _updateSensorHeading();
    });
  }

  /// Computes a tilt-compensated compass heading from the latest accelerometer
  /// and magnetometer readings, then calls setState so the map rotates.
  void _updateSensorHeading() {
    // Normalise gravity vector to get pitch and roll.
    final gNorm = math.sqrt(_ax * _ax + _ay * _ay + _az * _az);
    if (gNorm < 0.1) return; // sensor not ready
    final pitch = math.asin(-_ay / gNorm);
    final roll = math.asin(_ax / gNorm);

    final cosPitch = math.cos(pitch);
    final sinPitch = math.sin(pitch);
    final cosRoll = math.cos(roll);
    final sinRoll = math.sin(roll);

    // Tilt-compensated magnetic north components.
    final mx2 = _mx * cosRoll + _mz * sinRoll;
    final my2 = _mx * sinRoll * sinPitch + _my * cosPitch - _mz * cosRoll * sinPitch;

    // atan2 gives bearing east-of-north; negate to get clockwise-from-north.
    var deg = -math.atan2(my2, mx2) * 180.0 / math.pi;
    if (deg < 0) deg += 360.0;

    if (mounted) {
      setState(() {
        _sensorHeadingDeg = deg;
      });
    }
  }

  @override
  void dispose() {
    _accelSub?.cancel();
    _magSub?.cancel();
    _tileCacheStore.close();
    super.dispose();
  }

  void _onTileError(TileImage tile, Object error, StackTrace? stack) {
    if (_tileErrorReported) return;
    _tileErrorReported = true;
    debugPrint(
      '[ArMiniMap] tile load failed at z=${tile.coordinates.z} '
      'x=${tile.coordinates.x} y=${tile.coordinates.y}: $error',
    );
  }

  /// Ramer-Douglas-Peucker polyline simplification.
  /// [epsilon] is in degrees (≈0.00002° ≈ 2 m at city scale).
  static List<LatLng> _rdpSimplify(List<LatLng> points, double epsilon) {
    if (points.length < 3) return points;
    var maxDist = 0.0;
    var maxIdx = 0;
    final start = points.first;
    final end = points.last;
    final dx = end.longitude - start.longitude;
    final dy = end.latitude - start.latitude;
    final len2 = dx * dx + dy * dy;
    for (var i = 1; i < points.length - 1; i++) {
      final double dist;
      if (len2 == 0.0) {
        final ex = points[i].longitude - start.longitude;
        final ey = points[i].latitude - start.latitude;
        dist = math.sqrt(ex * ex + ey * ey);
      } else {
        final t = ((points[i].longitude - start.longitude) * dx +
                (points[i].latitude - start.latitude) * dy) /
            len2;
        final tc = t.clamp(0.0, 1.0);
        final px = start.longitude + tc * dx - points[i].longitude;
        final py = start.latitude + tc * dy - points[i].latitude;
        dist = math.sqrt(px * px + py * py);
      }
      if (dist > maxDist) {
        maxDist = dist;
        maxIdx = i;
      }
    }
    if (maxDist > epsilon) {
      final left = _rdpSimplify(points.sublist(0, maxIdx + 1), epsilon);
      final right = _rdpSimplify(points.sublist(maxIdx), epsilon);
      return [...left.sublist(0, left.length - 1), ...right];
    }
    return [start, end];
  }

  /// Splits [points] at the closest point on the polyline to [target], using
  /// a local equirectangular projection (accurate for city-scale polylines).
  /// Both returned lists share the projection point so the travelled (grey)
  /// and remaining (blue) spans meet exactly at the user.
  _RouteSplit _splitAtProjection(List<LatLng> points, LatLng target) {
    final lat0Rad = target.latitude * math.pi / 180.0;
    final cosLat0 = math.cos(lat0Rad);
    double x(LatLng p) => (p.longitude - target.longitude) * cosLat0;
    double y(LatLng p) => p.latitude - target.latitude;

    var bestSeg = 0;
    var bestT = 0.0;
    var bestDistSq = double.infinity;

    for (var i = 0; i < points.length - 1; i++) {
      final ax = x(points[i]);
      final ay = y(points[i]);
      final bx = x(points[i + 1]);
      final by = y(points[i + 1]);
      final dx = bx - ax;
      final dy = by - ay;
      final lenSq = dx * dx + dy * dy;
      var t = lenSq == 0.0 ? 0.0 : -(ax * dx + ay * dy) / lenSq;
      if (t < 0.0) t = 0.0;
      if (t > 1.0) t = 1.0;
      final px = ax + dx * t;
      final py = ay + dy * t;
      final dSq = px * px + py * py;
      if (dSq < bestDistSq) {
        bestDistSq = dSq;
        bestSeg = i;
        bestT = t;
      }
    }

    final a = points[bestSeg];
    final b = points[bestSeg + 1];
    final projection = LatLng(
      a.latitude + (b.latitude - a.latitude) * bestT,
      a.longitude + (b.longitude - a.longitude) * bestT,
    );

    final travelled = <LatLng>[
      ...points.sublist(0, bestSeg + 1),
      projection,
    ];
    final remaining = <LatLng>[
      projection,
      ...points.sublist(bestSeg + 1),
    ];
    return _RouteSplit(travelled: travelled, remaining: remaining);
  }

  /// Initial great-circle bearing from [a] to [b] in radians (0 = north,
  /// clockwise positive — matches Flutter's Transform.rotate convention so an
  /// upward-pointing chevron icon rotates correctly).
  double _bearingRadians(LatLng a, LatLng b) {
    final lat1 = a.latitude * math.pi / 180.0;
    final lat2 = b.latitude * math.pi / 180.0;
    final dLon = (b.longitude - a.longitude) * math.pi / 180.0;
    final y = math.sin(dLon) * math.cos(lat2);
    final x =
        math.cos(lat1) * math.sin(lat2) -
        math.sin(lat1) * math.cos(lat2) * math.cos(dLon);
    return math.atan2(y, x);
  }

  /// Walks the remaining polyline and drops a direction chevron every
  /// [spacingMeters] along the path. Each chevron rotates by the bearing of
  /// its host segment so it points toward the destination.
  List<Marker> _buildDirectionChevrons(
    List<LatLng> points, {
    double spacingMeters = 12.0,
  }) {
    if (points.length < 2) return const [];
    const distance = Distance();
    final markers = <Marker>[];
    // Skip the first spacing so the chevron doesn't sit on top of the user.
    var carry = spacingMeters;
    for (var i = 0; i < points.length - 1; i++) {
      final a = points[i];
      final b = points[i + 1];
      final segLen = distance.as(LengthUnit.Meter, a, b);
      if (segLen <= 0) continue;
      final bearing = _bearingRadians(a, b);
      while (carry <= segLen) {
        final t = carry / segLen;
        final lat = a.latitude + (b.latitude - a.latitude) * t;
        final lng = a.longitude + (b.longitude - a.longitude) * t;
        markers.add(
          Marker(
            point: LatLng(lat, lng),
            width: 14,
            height: 14,
            alignment: Alignment.center,
            child: Transform.rotate(
              angle: bearing,
              child: const Icon(
                Icons.keyboard_arrow_up,
                size: 14,
                color: Color(0xFF00E5FF),
              ),
            ),
          ),
        );
        carry += spacingMeters;
      }
      carry -= segLen;
    }
    return markers;
  }

  /// Applies EMA smoothing to [rawDeg], wrapping correctly across 0°/360°.
  double _applyRotationEma(double rawDeg) {
    if (_smoothedHeadingDeg == null) {
      _smoothedHeadingDeg = rawDeg;
      return rawDeg;
    }
    var delta = rawDeg - _smoothedHeadingDeg!;
    while (delta > 180) { delta -= 360; }
    while (delta < -180) { delta += 360; }
    _smoothedHeadingDeg = (_smoothedHeadingDeg! + _rotationAlpha * delta + 360) % 360;
    return _smoothedHeadingDeg!;
  }

  void _maybeRecenter(LatLng next) {
    final prev = _lastRecentredAt;
    if (prev != null) {
      final metres = const Distance().as(LengthUnit.Meter, prev, next);
      if (metres < 2.0) return;
    }
    _lastRecentredAt = next;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _mapController.move(next, _zoom);
    });
  }

  @override
  Widget build(BuildContext context) {
    final locationAsync = ref.watch(arLocationStreamProvider);
    final route = ref.watch(activeRouteProvider);

    // Prefer the AR session stream (gives us a smoothed heading), but when AR
    // is inactive the stream never emits — fall back to the general geolocator
    // provider so the map still pins to the user's real location.
    final arLocation = locationAsync.valueOrNull;
    final hasArFix =
        arLocation?.latitude != null && arLocation?.longitude != null;
    final fallbackLocation = hasArFix
        ? null
        : ref.watch(locationNotifierProvider).valueOrNull;
    final hasFallbackFix = fallbackLocation != null;
    final hasFix = hasArFix || hasFallbackFix;
    final center = hasArFix
        ? LatLng(arLocation!.latitude!, arLocation.longitude!)
        : hasFallbackFix
            ? LatLng(fallbackLocation.latitude, fallbackLocation.longitude)
            : _fallbackCenter;
    // Sensor fusion priority:
    //   1. AR VPS smoothed heading (most accurate, only when AR is active)
    //   2. Tilt-compensated magnetometer compass (works while stationary)
    //   3. Last EMA value (holds the needle during brief sensor gaps)
    final rawHeadingDeg = arLocation?.smoothedHeading
        ?? _sensorHeadingDeg
        ?? _smoothedHeadingDeg
        ?? 0.0;
    final headingDeg = _applyRotationEma(rawHeadingDeg);
    final headingRad = headingDeg * math.pi / 180.0;

    if (hasFix) _maybeRecenter(center);

    // Simplify the polyline once per route change; reuse on every location tick.
    // ~2 m epsilon keeps the path visually accurate on the mini-map zoom level.
    final routeKey = route?.encodedPolyline;
    if (routeKey != _lastRouteKey) {
      _lastRouteKey = routeKey;
      if (route != null) {
        final raw = route.polylinePoints
            .map((gmaps.LatLng p) => LatLng(p.latitude, p.longitude))
            .toList(growable: false);
        _simplifiedRoute = _rdpSimplify(raw, 0.00002);
      } else {
        _simplifiedRoute = const [];
      }
    }
    final routePoints = _simplifiedRoute.isEmpty ? null : _simplifiedRoute;

    List<LatLng>? travelledPoints;
    List<LatLng>? remainingPoints;
    if (routePoints != null && routePoints.length >= 2) {
      if (hasFix) {
        final split = _splitAtProjection(routePoints, center);
        travelledPoints = split.travelled;
        remainingPoints = split.remaining;
      } else {
        remainingPoints = routePoints;
      }
    }

    // Compute live remaining distance from the polyline split so the ETA pill
    // counts down as the user walks, not stuck at the original API response.
    int liveDistanceMeters = route?.distanceMeters ?? 0;
    int liveDurationSeconds = route?.durationSeconds ?? 0;
    if (route != null && remainingPoints != null && remainingPoints.length >= 2) {
      const distance = Distance();
      var remainingM = 0.0;
      for (var i = 0; i < remainingPoints.length - 1; i++) {
        remainingM += distance.as(
          LengthUnit.Meter,
          remainingPoints[i],
          remainingPoints[i + 1],
        );
      }
      liveDistanceMeters = remainingM.round();
      // Scale duration proportionally to remaining fraction of route.
      final originalM = route.distanceMeters;
      if (originalM > 0) {
        liveDurationSeconds =
            (route.durationSeconds * remainingM / originalM).round();
      }
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (route != null) ...[
          _RouteEtaOverlay(
            distanceMeters: liveDistanceMeters,
            durationSeconds: liveDurationSeconds,
            onCancel: () => ref.read(activeRouteProvider.notifier).clear(),
          ),
          const SizedBox(height: 8),
        ],
        SizedBox(
          width: widget.size,
          height: widget.size,
          child: ClipOval(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xFF0A1626),
                border: Border.all(color: Colors.white70, width: 2),
                shape: BoxShape.circle,
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x66000000),
                    blurRadius: 12,
                    offset: Offset(0, 4),
                  ),
            ],
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Map rotates beneath the fixed upward arrow.
              Transform.rotate(
                angle: -headingRad,
                child: IgnorePointer(
                  child: FlutterMap(
                    mapController: _mapController,
                    options: MapOptions(
                      initialCenter: center,
                      initialZoom: _zoom,
                      interactionOptions: const InteractionOptions(
                        flags: InteractiveFlag.none,
                      ),
                      backgroundColor: const Color(0xFF0A1626),
                    ),
                    children: [
                      TileLayer(
                        urlTemplate: _stadiaApiKey.isEmpty
                            ? 'https://tile.openstreetmap.org/{z}/{x}/{y}.png'
                            : 'https://tiles.stadiamaps.com/tiles/alidade_smooth_dark/{z}/{x}/{y}{r}.png?api_key={api_key}',
                        additionalOptions: {'api_key': _stadiaApiKey},
                        retinaMode: RetinaMode.isHighDensity(context),
                        maxNativeZoom: 20,
                        userAgentPackageName: 'com.active.app',
                        tileProvider: CachedTileProvider(
                          store: _tileCacheStore,
                          maxStale: const Duration(days: 14),
                          dio: _tileDio,
                        ),
                        minZoom: 1,
                        maxZoom: 19,
                        errorImage: MemoryImage(_kTransparentPng),
                        tileBuilder: _buildTile,
                        evictErrorTileStrategy:
                            EvictErrorTileStrategy.notVisibleRespectMargin,
                        errorTileCallback: _onTileError,
                      ),
                      if (travelledPoints != null || remainingPoints != null)
                        PolylineLayer(
                          polylines: [
                            if (travelledPoints != null &&
                                travelledPoints.length >= 2)
                              Polyline(
                                points: travelledPoints,
                                strokeWidth: 4.0,
                                color: Colors.grey.withValues(alpha: 0.5),
                              ),
                            if (remainingPoints != null &&
                                remainingPoints.length >= 2)
                              Polyline(
                                points: remainingPoints,
                                strokeWidth: 4.0,
                                color: const Color(0xFF4FC3F7),
                              ),
                          ],
                        ),
                      if (remainingPoints != null &&
                          remainingPoints.length >= 2)
                        MarkerLayer(
                          markers: _buildDirectionChevrons(remainingPoints),
                        ),
                      if (hasFix)
                        CircleLayer(
                          circles: [
                            CircleMarker(
                              point: center,
                              radius: 5,
                              color: Colors.white,
                              borderColor: const Color(0xFF1E88E5),
                              borderStrokeWidth: 1.5,
                              useRadiusInMeter: false,
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),

              // Radar grid (concentric rings + crosshair), does not rotate.
              IgnorePointer(child: CustomPaint(painter: _RadarGridPainter())),

              // Fixed upward-pointing user arrow at the centre.
              const Center(
                child: SizedBox(
                  width: 28,
                  height: 28,
                  child: CustomPaint(painter: _UserArrowPainter()),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
      ],
    );
  }
}

/// Shows a dark placeholder until the tile image has finished decoding, then
/// fades the tile in untinted — the Alidade Smooth Dark style is already dark
/// enough that any additional multiply tint uneven-crushes contrast.
Widget _buildTile(BuildContext context, Widget tileWidget, TileImage tile) {
  final isLoading = tile.loadFinishedAt == null;
  return Stack(
    fit: StackFit.expand,
    children: [
      const ColoredBox(color: Color(0xFF0A1626)),
      AnimatedOpacity(
        duration: const Duration(milliseconds: 180),
        opacity: isLoading ? 0.0 : 1.0,
        child: tileWidget,
      ),
    ],
  );
}

class _RouteSplit {
  const _RouteSplit({required this.travelled, required this.remaining});
  final List<LatLng> travelled;
  final List<LatLng> remaining;
}

/// Compact pill shown above the mini-map while a route is active. Displays
/// distance + walking duration and hosts the X that clears the route
/// (which in turn hides the mini-map via the route-gated mount point).
class _RouteEtaOverlay extends StatelessWidget {
  const _RouteEtaOverlay({
    required this.distanceMeters,
    required this.durationSeconds,
    required this.onCancel,
  });

  final int distanceMeters;
  final int durationSeconds;
  final VoidCallback onCancel;

  String get _distanceLabel {
    if (distanceMeters < 1000) return '$distanceMeters m';
    return '${(distanceMeters / 1000).toStringAsFixed(1)} km';
  }

  String get _durationLabel {
    final minutes = (durationSeconds / 60).round();
    if (minutes < 1) return '<1 min';
    return '$minutes min';
  }

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xEE0A1626),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white24, width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x66000000),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.only(left: 12, right: 4, top: 4, bottom: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.directions_walk_rounded,
              size: 16,
              color: Color(0xFF4FC3F7),
            ),
            const SizedBox(width: 6),
            Text(
              '$_distanceLabel · $_durationLabel',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: 4),
            InkWell(
              onTap: onCancel,
              borderRadius: BorderRadius.circular(20),
              child: const Padding(
                padding: EdgeInsets.all(4),
                child: Icon(
                  Icons.close_rounded,
                  size: 16,
                  color: Colors.white70,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RadarGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final maxRadius = size.shortestSide / 2;

    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = Colors.white.withValues(alpha: 0.18);

    for (final f in const [0.33, 0.66, 1.0]) {
      canvas.drawCircle(center, maxRadius * f, ringPaint);
    }

    final crossPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = Colors.white.withValues(alpha: 0.12);
    canvas.drawLine(
      Offset(center.dx, 0),
      Offset(center.dx, size.height),
      crossPaint,
    );
    canvas.drawLine(
      Offset(0, center.dy),
      Offset(size.width, center.dy),
      crossPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _RadarGridPainter oldDelegate) => false;
}

class _UserArrowPainter extends CustomPainter {
  const _UserArrowPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final path = Path()
      ..moveTo(w / 2, 0)
      ..lineTo(w, h)
      ..lineTo(w / 2, h * 0.7)
      ..lineTo(0, h)
      ..close();

    final fill = Paint()
      ..style = PaintingStyle.fill
      ..color = const Color.fromARGB(255, 255, 255, 255);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = const Color(0xFF006064);

    canvas.drawShadow(path, Colors.black.withValues(alpha: 0.5), 3, false);
    canvas.drawPath(path, fill);
    canvas.drawPath(path, stroke);
  }

  @override
  bool shouldRepaint(covariant _UserArrowPainter oldDelegate) => false;
}
