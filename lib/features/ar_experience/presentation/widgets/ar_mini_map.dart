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
import 'package:active/core/theme/neo_theme.dart';
import 'package:active/features/ar_experience/data/services/ar_session_service.dart';
import 'package:active/features/companion/presentation/controllers/location_provider.dart';
import 'package:active/features/navigation/presentation/controllers/active_route_provider.dart';
import 'package:google_fonts/google_fonts.dart';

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
/// - When [isCalculatingSafetyRoute] is true, polylines are hidden and a
///   loading overlay covers the map so stale paths are not shown.
/// - The destination-name + distance ETA strip is only rendered when there
///   is a fully calculated route on the map AND no fetch is in flight. The
///   "in flight" check OR-s [isCalculatingSafetyRoute] with
///   [routeRequestStatusProvider]'s loading state so non-safety fetches also
///   suppress the stale destination pill while a request is pending.
class ArMiniMap extends ConsumerStatefulWidget {
  const ArMiniMap({
    super.key,
    this.size = 240,
    this.isCalculatingSafetyRoute = false,
    this.isFullScreen = false,
    this.showTopStrip = true,
    this.recenterBottomOffset = 8,
    this.recenterRightOffset = 8,
  });

  final double size;

  /// When true, suppresses route polylines and shows a loading layer on the map.
  final bool isCalculatingSafetyRoute;

  /// When true the map fills its parent instead of using [size].
  final bool isFullScreen;

  /// When false the top ETA / calculating strip is hidden (used in full-screen
  /// mode where the strip is surfaced separately above the map).
  final bool showTopStrip;

  /// Extra bottom offset applied to the recenter button so it clears the nav
  /// bar in full-screen mode. Has no effect in the normal mini-map layout.
  final double recenterBottomOffset;
  final double recenterRightOffset;

  @override
  ConsumerState<ArMiniMap> createState() => _ArMiniMapState();
}

class _ArMiniMapState extends ConsumerState<ArMiniMap>
    with TickerProviderStateMixin {
  static const double _zoom = 17.5;
  static const LatLng _fallbackCenter = LatLng(41.0082, 28.9784);

  // EMA factor for map-rotation smoothing (lower = smoother but laggier).
  static const double _rotationAlpha = 0.12;

  /// Within this radius (m) of the route's final point we treat the user as
  /// having arrived: drop the arrival anchor and flip the ETA overlay into its
  /// "Arrived" presentation. Matches typical GPS / VPS accuracy budgets so the
  /// flag fires reliably without false positives mid-route.
  static const double _arrivalRadiusMeters = 15.0;

  /// Duration of the smooth re-center animation triggered by the recenter
  /// button. Long enough to read as deliberate camera travel, short enough
  /// to feel responsive on a 240 px overlay.
  static const Duration _recenterDuration = Duration(milliseconds: 420);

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

  /// True once the user manually pans the mini-map away from auto-follow.
  /// Suspends [_maybeRecenter] and reveals the recenter button until the user
  /// taps it (or until the animation back to the user position completes).
  bool _userHasPanned = false;

  /// Drives the smooth interpolation from the panned camera center back to
  /// the user's live position when the recenter button is tapped.
  ///
  /// Created **once** in [initState] and reused across taps. Recreating it
  /// per tap would call [TickerProvider.createTicker] more than once, which
  /// throws under [SingleTickerProviderStateMixin] — see the rapid-fire
  /// recenter regression. Repeated taps just call [_animateToUser] again,
  /// which resets the controller value to 0 and re-runs `forward()` on the
  /// same ticker.
  late final AnimationController _recenterAnim;

  /// Curve applied on top of [_recenterAnim]. Owns its own listener and must
  /// also be disposed.
  late final CurvedAnimation _recenterCurve;

  /// Start point captured when a recenter animation begins; the per-tick
  /// listener interpolates from here toward [_recenterTarget].
  LatLng _recenterStart = _fallbackCenter;

  /// Live GPS target captured at the moment the user taps the recenter
  /// button — held constant across the animation so a mid-flight location
  /// update doesn't keep moving the target ahead of the camera.
  LatLng _recenterTarget = _fallbackCenter;

  /// True while [_animateToUser] is mid-flight; used to ignore the
  /// `hasGesture: false` programmatic position updates flutter_map fires on
  /// every interpolation tick so they don't re-arm [_userHasPanned].
  bool _isAnimatingRecenter = false;

  // Smoothed heading state (degrees, 0–360 clockwise from north).
  double? _smoothedHeadingDeg;

  // Sensor-fusion compass (used when AR VPS is inactive).
  StreamSubscription<MagnetometerEvent>? _magSub;
  StreamSubscription<AccelerometerEvent>? _accelSub;
  double _ax = 0, _ay = 0, _az = 9.8; // accelerometer (m/s²)
  double _mx = 0, _my = 0, _mz = 0; // magnetometer (µT)
  double? _sensorHeadingDeg; // tilt-compensated compass result

  // Current heading in radians, kept in sync each build so gesture handlers
  // can read it without going through the build context.
  double _currentHeadingRad = 0.0;

  // Pan gesture tracking — used by the custom drag handler that compensates
  // for the map's visual rotation before forwarding deltas to MapController.
  Offset? _panLastFocalPoint;

  // Fling animation driven from onPanEnd velocity, rotation-corrected.
  late final AnimationController _flingAnim;
  Animation<Offset>? _flingOffsetAnim;
  LatLng _flingCenter = _fallbackCenter;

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

    // Single ticker for the entire lifetime of this state. Subsequent
    // recenter taps reuse it via [_animateToUser] instead of allocating a
    // fresh AnimationController each time (which would explode under the
    // SingleTickerProviderStateMixin invariant of one ticker per state).
    _recenterAnim =
        AnimationController(vsync: this, duration: _recenterDuration)
          ..addListener(_onRecenterTick)
          ..addStatusListener(_onRecenterStatus);
    _recenterCurve = CurvedAnimation(
      parent: _recenterAnim,
      curve: Curves.easeOutCubic,
    );

    _flingAnim = AnimationController(vsync: this)
      ..addListener(_onFlingTick);

    // Subscribe to raw sensors for heading fallback.
    _accelSub =
        accelerometerEventStream(
          samplingPeriod: SensorInterval.normalInterval,
        ).listen((e) {
          _ax = e.x;
          _ay = e.y;
          _az = e.z;
          _updateSensorHeading();
        });
    _magSub =
        magnetometerEventStream(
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
    final my2 =
        _mx * sinRoll * sinPitch + _my * cosPitch - _mz * cosRoll * sinPitch;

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
    _recenterCurve.dispose();
    _recenterAnim.dispose();
    _flingAnim.dispose();
    _tileCacheStore.close();
    super.dispose();
  }

  // ── Custom pan/fling handlers ──────────────────────────────────────────────
  //
  // flutter_map receives gesture events in its own local coordinate space,
  // which is rotated by -headingRad relative to screen space (because of the
  // outer Transform.rotate). That means a "swipe right" on screen arrives at
  // flutter_map as a diagonal or even reversed delta when heading != 0°.
  //
  // Fix: disable flutter_map's built-in drag/fling (InteractiveFlag.none) and
  // intercept all pan/fling in a GestureDetector that lives *outside* the
  // Transform.rotate — in unrotated screen space. We rotate each pixel delta
  // by +headingRad before converting it to a lat/lng displacement, so the map
  // always pans in the direction the finger actually moved on screen.

  void _onPanStart(DragStartDetails details) {
    _flingAnim.stop();
    _panLastFocalPoint = details.localPosition;
    if (_isAnimatingRecenter) {
      _recenterAnim.stop();
      _isAnimatingRecenter = false;
    }
    if (!_userHasPanned) {
      setState(() => _userHasPanned = true);
    }
  }

  void _onPanUpdate(DragUpdateDetails details) {
    final last = _panLastFocalPoint;
    if (last == null) return;
    _panLastFocalPoint = details.localPosition;

    final rawDelta = (details.localPosition - last) * 0.5;
    // Rotate the screen-space delta by +headingRad (inverse of the visual
    // -headingRad Transform.rotate) to get the delta in map pixel space.
    final angle = _currentHeadingRad;
    final cos = math.cos(angle);
    final sin = math.sin(angle);
    final mapDx = cos * rawDelta.dx - sin * rawDelta.dy;
    final mapDy = sin * rawDelta.dx + cos * rawDelta.dy;

    // Subtract: dragging right moves the camera left so content follows finger.
    final camera = _mapController.camera;
    final currentPt = camera.project(camera.center);
    final newPt = currentPt - math.Point(mapDx, mapDy);
    final newCenter = camera.unproject(newPt);
    _mapController.move(newCenter, _zoom);
  }

  void _onPanEnd(DragEndDetails details) {
    _panLastFocalPoint = null;
    final velocity = details.velocity.pixelsPerSecond;
    if (velocity.distance < 800) return;

    // Rotate the screen-space fling velocity the same way as the pan delta.
    final angle = _currentHeadingRad;
    final cos = math.cos(angle);
    final sin = math.sin(angle);
    final mapVx = cos * velocity.dx - sin * velocity.dy;
    final mapVy = sin * velocity.dx + cos * velocity.dy;
    final mapVelocity = Offset(mapVx, mapVy);

    _flingCenter = _mapController.camera.center;
    final camera = _mapController.camera;
    final size = camera.nonRotatedSize;
    final distance = math.min(size.x, size.y) * 0.5;
    final direction = mapVelocity / mapVelocity.distance;

    _flingOffsetAnim = Tween<Offset>(
      begin: Offset.zero,
      end: direction * distance,
    ).animate(CurvedAnimation(
      parent: _flingAnim,
      curve: Curves.decelerate,
    ));

    _flingAnim
      ..value = 0.0
      ..fling(
        velocity: velocity.distance / 1000.0,
        springDescription: SpringDescription.withDampingRatio(
          mass: 1,
          stiffness: 1000,
          ratio: 5,
        ),
      );
  }

  void _onFlingTick() {
    final anim = _flingOffsetAnim;
    if (anim == null || !mounted) return;
    final delta = anim.value;
    final camera = _mapController.camera;
    final startPt = camera.project(_flingCenter);
    final newPt = startPt - math.Point(delta.dx, delta.dy);
    final newCenter = camera.unproject(newPt);
    _mapController.move(newCenter, _zoom);
  }

  void _onTileError(TileImage tile, Object error, StackTrace? stack) {
    if (_tileErrorReported) return;
    _tileErrorReported = true;
    debugPrint(
      '[ArMiniMap] tile load failed at z=${tile.coordinates.z} '
      'x=${tile.coordinates.x} y=${tile.coordinates.y}: $error',
    );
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

    final travelled = <LatLng>[...points.sublist(0, bestSeg + 1), projection];
    final remaining = <LatLng>[projection, ...points.sublist(bestSeg + 1)];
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

  /// Walks the remaining polyline and drops a direction arrow every
  /// [spacingMeters] along the path. Each arrow rotates by the bearing of
  /// its host segment so it points toward the destination.
  List<Marker> _buildDirectionChevrons(
    List<LatLng> points, {
    double spacingMeters = 60.0,
  }) {
    if (points.length < 2) return const [];
    const distance = Distance();
    final markers = <Marker>[];
    // Skip the first spacing so the arrow doesn't sit on top of the user.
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
            width: 20,
            height: 20,
            alignment: Alignment.center,
            child: Transform.rotate(
              angle: bearing,
              child: const CustomPaint(
                size: Size(20, 20),
                painter: _RouteArrowPainter(),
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
    while (delta > 180) {
      delta -= 360;
    }
    while (delta < -180) {
      delta += 360;
    }
    _smoothedHeadingDeg =
        (_smoothedHeadingDeg! + _rotationAlpha * delta + 360) % 360;
    return _smoothedHeadingDeg!;
  }

  void _maybeRecenter(LatLng next) {
    // While the user is exploring the panned camera (or a recenter animation
    // is in flight) we must never yank the viewport back to their position.
    if (_userHasPanned || _isAnimatingRecenter) return;
    final prev = _lastRecentredAt;
    if (prev != null) {
      final metres = const Distance().as(LengthUnit.Meter, prev, next);
      if (metres < 2.0) return;
    }
    _lastRecentredAt = next;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Re-check: a fast swipe can set _userHasPanned between the time this
      // callback was queued and when it actually fires. Without this guard the
      // map snaps back to the user position mid-gesture.
      if (_userHasPanned || _isAnimatingRecenter) return;
      _mapController.move(next, _zoom);
    });
  }

  /// Detect manual pans coming from flutter_map and flip into "exploring"
  /// mode. Programmatic [MapController.move] calls (auto-follow / recenter
  /// animation) fire this with `hasGesture: false` and are ignored.
  void _onMapPositionChanged(MapCamera camera, bool hasGesture) {
    if (!hasGesture) return;
    if (_isAnimatingRecenter) {
      // User grabbed the map mid-animation — abort the recenter and treat the
      // new position as their intent. `stop()` halts the ticker but doesn't
      // dispose the controller, so the next recenter tap can re-run it.
      _recenterAnim.stop();
      _isAnimatingRecenter = false;
    }
    if (!_userHasPanned) {
      setState(() => _userHasPanned = true);
    }
  }

  /// Per-tick interpolation: linearly blend [_recenterStart] → [_recenterTarget]
  /// using the curved 0..1 progress and push the result into the map camera.
  void _onRecenterTick() {
    if (!mounted) return;
    final t = _recenterCurve.value;
    final lat =
        _recenterStart.latitude +
        (_recenterTarget.latitude - _recenterStart.latitude) * t;
    final lng =
        _recenterStart.longitude +
        (_recenterTarget.longitude - _recenterStart.longitude) * t;
    _mapController.move(LatLng(lat, lng), _zoom);
  }

  /// Resume auto-follow once the recenter animation actually reaches the user
  /// position. `stop()` calls during a manual pan don't change status, so this
  /// only fires on a clean `completed` transition.
  void _onRecenterStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    _isAnimatingRecenter = false;
    _lastRecentredAt = _recenterTarget;
    if (mounted) setState(() => _userHasPanned = false);
  }

  /// Kicks off (or restarts) the recenter animation toward [target]. Reuses
  /// the single [_recenterAnim] ticker, so rapid repeated taps just retarget
  /// the same controller instead of allocating a new one each time.
  void _animateToUser(LatLng target) {
    // Stop any in-flight fling first — otherwise _onFlingTick keeps moving the
    // camera concurrently with the recenter interpolation and they fight.
    _flingAnim.stop();
    // If a previous animation is mid-flight, halt it cleanly. We then capture
    // the current camera centre as the new start so the camera doesn't snap.
    if (_recenterAnim.isAnimating) {
      _recenterAnim.stop();
    }
    _recenterStart = _mapController.camera.center;
    _recenterTarget = target;
    _isAnimatingRecenter = true;
    _recenterAnim.value = 0.0;
    _recenterAnim.forward();
  }

  @override
  Widget build(BuildContext context) {
    final locationAsync = ref.watch(arLocationStreamProvider);
    final route = ref.watch(activeRouteProvider);

    // Any in-flight route request — safety-scored or otherwise — counts as
    // "loading". The destination/distance overlay must be hidden whenever
    // any fetch is in progress, not just safety scoring, because chat-driven
    // and "Go" flows can flip [routeRequestStatusProvider] to loading without
    // [isCalculatingSafetyRouteProvider] following (e.g. non-safe routing).
    // Without this combined gate, the old route's destination name + ETA
    // would briefly leak alongside the on-map spinner.
    final routeRequestStatus = ref.watch(routeRequestStatusProvider);
    final isRouteLoading =
        widget.isCalculatingSafetyRoute ||
        routeRequestStatus == RouteRequestStatus.loading;

    // A route is "fully calculated" only when it has at least two polyline
    // points to draw — guards against transient routes that arrive with an
    // empty geometry and against the model's initial null state.
    final hasCalculatedRoute =
        route != null && route.polylinePoints.length >= 2;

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
    final rawHeadingDeg =
        arLocation?.smoothedHeading ??
        _sensorHeadingDeg ??
        _smoothedHeadingDeg ??
        0.0;
    final headingDeg = _applyRotationEma(rawHeadingDeg);
    final headingRad = headingDeg * math.pi / 180.0;
    _currentHeadingRad = headingRad;

    if (hasFix) _maybeRecenter(center);

    // Polyline / chevron / destination-pin geometry uses the same
    // "fully calculated and not currently re-fetching" gate as the
    // destination overlay, so the on-map artefacts and the top strip swap
    // in/out of view together.
    final routePoints = (isRouteLoading || !hasCalculatedRoute)
        ? null
        : route.polylinePoints
              .map((gmaps.LatLng p) => LatLng(p.latitude, p.longitude))
              .toList(growable: false);

    // Destination is the last point of the polyline. We only mark "arrived"
    // when we have a real GPS / VPS fix to compare against — otherwise the
    // fallback center would trigger a false positive at app launch.
    final LatLng? destination = (routePoints != null && routePoints.isNotEmpty)
        ? routePoints.last
        : null;
    final bool isArrived =
        destination != null &&
        hasFix &&
        const Distance().as(LengthUnit.Meter, center, destination) <=
            _arrivalRadiusMeters;

    List<LatLng>? travelledPoints;
    List<LatLng>? remainingPoints;
    if (routePoints != null && routePoints.length >= 2 && !isArrived) {
      if (hasFix) {
        final split = _splitAtProjection(routePoints, center);
        travelledPoints = split.travelled;
        remainingPoints = split.remaining;
      } else {
        remainingPoints = routePoints;
      }
    } else if (routePoints != null && isArrived) {
      // On arrival the whole route is "behind" the user.
      travelledPoints = routePoints;
    }

    // Compute live remaining distance from the polyline split so the ETA pill
    // counts down as the user walks, not stuck at the original API response.
    int liveDistanceMeters = route?.distanceMeters ?? 0;
    int liveDurationSeconds = route?.durationSeconds ?? 0;
    if (isArrived) {
      liveDistanceMeters = 0;
      liveDurationSeconds = 0;
    } else if (route != null &&
        remainingPoints != null &&
        remainingPoints.length >= 2) {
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
        liveDurationSeconds = (route.durationSeconds * remainingM / originalM)
            .round();
      }
    }

    // Top-strip rules — strictly mutually exclusive, derived from a single
    // pair of booleans so the destination overlay can never coexist with
    // the loading state.
    //
    //   showRouteEtaOverlay     → route exists, has geometry, NOT loading.
    //   showCalculatingBar      → a safety-scored fetch is in flight.
    //
    // The on-map loading overlay (further down) is keyed off the same
    // [widget.isCalculatingSafetyRoute] as the top calculating bar, so the
    // map-level spinner and the destination pill are mutually exclusive by
    // construction.
    final showRouteEtaOverlay = hasCalculatedRoute && !isRouteLoading;
    final showCalculatingBar = widget.isCalculatingSafetyRoute;

    Widget? topStrip;
    if (showRouteEtaOverlay) {
      topStrip = _RouteEtaOverlay(
        key: const ValueKey('mini-map.eta'),
        destinationName: route.destinationName,
        distanceMeters: liveDistanceMeters,
        durationSeconds: liveDurationSeconds,
        isArrived: isArrived,
        onCancel: () => ref.read(activeRouteProvider.notifier).clear(),
      );
    } else if (showCalculatingBar) {
      topStrip = SafetyRouteCalculatingBar(
        key: const ValueKey('mini-map.calculating'),
        onCancel: () => ref.read(activeRouteProvider.notifier).clear(),
      );
    }

    final mapWidget = LayoutBuilder(
      builder: (context, constraints) {
        // In full-screen mode constraints give us the real render dimensions;
        // fall back to widget.size for the fixed-size mini-map.
        final renderSize = widget.isFullScreen
            ? math.max(constraints.maxWidth, constraints.maxHeight)
            : widget.size;

        return GestureDetector(
          onPanStart: _onPanStart,
          onPanUpdate: _onPanUpdate,
          onPanEnd: _onPanEnd,
          child: Container(
            width: widget.isFullScreen ? double.infinity : widget.size,
            height: widget.isFullScreen ? double.infinity : widget.size,
          decoration: BoxDecoration(
            color: const Color(0xFF0A1626),
            borderRadius:
                BorderRadius.circular(widget.isFullScreen ? 0 : 20),
            border: widget.isFullScreen
                ? null
                : Border.all(color: NeoColors.black, width: 2),
            boxShadow: widget.isFullScreen
                ? null
                : const [
                    BoxShadow(
                      color: NeoColors.black,
                      offset: Offset(4, 4),
                      blurRadius: 0,
                    ),
                  ],
          ),
          child: ClipRRect(
            borderRadius:
                BorderRadius.circular(widget.isFullScreen ? 0 : 18),
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Map rotates beneath the fixed upward arrow.
                // Oversized by √2 so rotating corners never expose the background.
                //
                // IgnorePointer so flutter_map's internal ScaleGestureRecognizer
                // does not compete in the gesture arena with the outer
                // GestureDetector. All pan/fling is handled by _onPanStart/
                // _onPanUpdate/_onPanEnd above, which rotate the screen-space
                // delta by headingRad before applying it to the map camera.
                IgnorePointer(
                child: Transform.rotate(
                  angle: -headingRad,
                  child: OverflowBox(
                    maxWidth: renderSize * math.sqrt2,
                    maxHeight: renderSize * math.sqrt2,
                    child: SizedBox(
                      width: renderSize * math.sqrt2,
                      height: renderSize * math.sqrt2,
                      child: FlutterMap(
                        mapController: _mapController,
                        options: MapOptions(
                          initialCenter: center,
                          initialZoom: _zoom,
                          interactionOptions: const InteractionOptions(
                            flags: InteractiveFlag.none,
                          ),
                          onPositionChanged: _onMapPositionChanged,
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
                          if (travelledPoints != null ||
                              remainingPoints != null)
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
                          if (!isArrived &&
                              remainingPoints != null &&
                              remainingPoints.length >= 2)
                            MarkerLayer(
                              markers: _buildDirectionChevrons(remainingPoints),
                            ),
                          // Destination pin — always rendered when the route has
                          // an endpoint, bound to the polyline's last LatLng (NOT
                          // the camera centre) so the user can see where the
                          // route ends even after panning. Counter-rotated by
                          // [headingRad] so the pin glyph reads upright in
                          // screen space despite the outer Transform.rotate.
                          if (destination != null)
                            MarkerLayer(
                              markers: [
                                Marker(
                                  point: destination,
                                  width: 28,
                                  height: 28,
                                  alignment: Alignment.center,
                                  child: Transform.rotate(
                                    angle: headingRad,
                                    child: const _DestinationPinMarker(),
                                  ),
                                ),
                              ],
                            ),
                          // Arrival anchor — celebratory pin layered over the
                          // destination pin once the user is within
                          // [_arrivalRadiusMeters]. `isArrived` already implies
                          // destination is non-null.
                          if (isArrived)
                            MarkerLayer(
                              markers: [
                                Marker(
                                  point: destination,
                                  width: 44,
                                  height: 44,
                                  alignment: Alignment.center,
                                  child: Transform.rotate(
                                    angle: headingRad,
                                    child: const _ArrivalAnchorMarker(),
                                  ),
                                ),
                              ],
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
                          // User-location pointer — anchored to the live GPS
                          // [center] inside the map's coordinate space (NOT the
                          // widget centre), so panning the camera does not drag
                          // the arrow with it. Counter-rotated by [headingRad]
                          // so the apex still points "up" (i.e. in the user's
                          // heading direction) in screen space. Rendered last so
                          // it always sits on top of the route/pin layers.
                          if (hasFix)
                            MarkerLayer(
                              markers: [
                                Marker(
                                  point: center,
                                  width: 28,
                                  height: 28,
                                  alignment: Alignment.center,
                                  child: Transform.rotate(
                                    angle: headingRad,
                                    child: const CustomPaint(
                                      painter: _UserArrowPainter(),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                ), // IgnorePointer

                // Recenter button — fades in only after the user pans the map.
                // Positioned in the un-rotated frame so it sits in a fixed
                // corner regardless of the AR heading.
                Positioned(
                  right: widget.recenterRightOffset,
                  bottom: widget.recenterBottomOffset,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    transitionBuilder: (child, anim) => FadeTransition(
                      opacity: anim,
                      child: ScaleTransition(scale: anim, child: child),
                    ),
                    child: _userHasPanned
                        ? _RecenterButton(
                            onTap: hasFix ? () => _animateToUser(center) : null,
                          )
                        : const SizedBox.shrink(),
                  ),
                ),

                if (widget.isCalculatingSafetyRoute)
                  Positioned.fill(
                    child: ColoredBox(
                      color: const Color(0xFF0A1626).withValues(alpha: 0.82),
                      child: const Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [SizedBox(width: 32, height: 32)],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          ), // Container
        ); // GestureDetector
      },
    );

    if (widget.isFullScreen) return mapWidget;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.showTopStrip) ...[
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            switchInCurve: Curves.easeOut,
            switchOutCurve: Curves.easeIn,
            child: topStrip ??
                const SizedBox.shrink(key: ValueKey('mini-map.empty')),
          ),
          if (topStrip != null) const SizedBox(height: 8),
        ],
        mapWidget,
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

/// Top bar while a new safety-scored path is being fetched; matches the
/// footprint of [_RouteEtaOverlay] so the mini-map stack does not jump.
class SafetyRouteCalculatingBar extends StatelessWidget {
  const SafetyRouteCalculatingBar({super.key, required this.onCancel});

  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.only(left: 10, right: 8, top: 8, bottom: 8),
      decoration: BoxDecoration(
        color: NeoColors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: NeoColors.black, width: 2),
        boxShadow: const [
          BoxShadow(
            color: NeoColors.black,
            offset: Offset(4, 4),
            blurRadius: 0,
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: NeoColors.black.withValues(alpha: 0.85),
            ),
          ),
          const SizedBox(width: 10),
          Text(
            'Scoring safe route…',
            style: GoogleFonts.spaceGrotesk(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: NeoColors.black,
              height: 1,
            ),
          ),
          const SizedBox(width: 10),
          _NeoCloseButton(onTap: onCancel),
        ],
      ),
    );
  }
}

/// Compact strip shown above the mini-map while a route is active.
///
/// Layout (top → bottom):
///   • Row 1: destination icon chip · destination name (when known) · close
///   • Row 2: distance · duration  — or "Arrived" pill when [isArrived]
///
/// When the destination name is absent and the user has not arrived, the
/// overlay collapses back to the single distance-+-duration row so legacy
/// route sources (e.g. no-name proxy routes) keep their original footprint.
class _RouteEtaOverlay extends StatelessWidget {
  const _RouteEtaOverlay({
    super.key,
    required this.destinationName,
    required this.distanceMeters,
    required this.durationSeconds,
    required this.isArrived,
    required this.onCancel,
  });

  final String? destinationName;
  final int distanceMeters;
  final int durationSeconds;
  final bool isArrived;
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

  bool get _hasName =>
      destinationName != null && destinationName!.trim().isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final accent = isArrived ? NeoColors.pastelmint : NeoColors.limeYellow;
    final chipIcon = isArrived
        ? Icons.flag_rounded
        : Icons.directions_walk_rounded;

    return Container(
      constraints: const BoxConstraints(maxWidth: 280),
      padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
      decoration: BoxDecoration(
        color: NeoColors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: NeoColors.black, width: 2),
        boxShadow: const [
          BoxShadow(
            color: NeoColors.black,
            offset: Offset(4, 4),
            blurRadius: 0,
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: accent,
              borderRadius: BorderRadius.circular(7),
              border: Border.all(color: NeoColors.black, width: 1.5),
            ),
            child: Icon(chipIcon, size: 13, color: NeoColors.black),
          ),
          const SizedBox(width: 9),
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_hasName) ...[
                  Text(
                    destinationName!.trim(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.spaceGrotesk(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: NeoColors.black,
                      height: 1.1,
                    ),
                  ),
                  const SizedBox(height: 2),
                ],
                _MetaLine(
                  isArrived: isArrived,
                  distanceLabel: _distanceLabel,
                  durationLabel: _durationLabel,
                  emphasize: !_hasName,
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          _NeoCloseButton(onTap: onCancel),
        ],
      ),
    );
  }
}

/// Second line of [_RouteEtaOverlay]: either the live distance·duration pair
/// or a bold "Arrived" label once the user is at the destination.
class _MetaLine extends StatelessWidget {
  const _MetaLine({
    required this.isArrived,
    required this.distanceLabel,
    required this.durationLabel,
    required this.emphasize,
  });

  final bool isArrived;
  final String distanceLabel;
  final String durationLabel;

  /// When true (no destination name), distance is shown bold to match the
  /// pre-existing single-row overlay weight.
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    if (isArrived) {
      return Text(
        'Arrived',
        style: GoogleFonts.spaceGrotesk(
          fontSize: 12,
          fontWeight: FontWeight.w800,
          color: NeoColors.black,
          letterSpacing: 0.3,
          height: 1.1,
        ),
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          distanceLabel,
          style: GoogleFonts.spaceGrotesk(
            fontSize: emphasize ? 13 : 12,
            fontWeight: emphasize ? FontWeight.w800 : FontWeight.w700,
            color: NeoColors.black,
            height: 1.1,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Container(
            width: 1.5,
            height: 10,
            color: NeoColors.black.withValues(alpha: 0.3),
          ),
        ),
        Text(
          durationLabel,
          style: GoogleFonts.spaceGrotesk(
            fontSize: emphasize ? 13 : 12,
            fontWeight: FontWeight.w600,
            color: NeoColors.textSecondary,
            height: 1.1,
          ),
        ),
      ],
    );
  }
}

/// Small neo-brutalist "my location" control overlayed on the bottom-right
/// corner of the mini-map. Mounted only after the user pans the map, so it
/// reads as "tap to return to where you are" rather than persistent chrome.
/// Tap target follows the same press-down translation language as the
/// satellite and profile buttons so it feels at home in the AR UI.
class _RecenterButton extends StatefulWidget {
  const _RecenterButton({required this.onTap});

  /// Null disables the button (no live fix yet) — visual style remains the
  /// same but the gesture is a no-op.
  final VoidCallback? onTap;

  @override
  State<_RecenterButton> createState() => _RecenterButtonState();
}

class _RecenterButtonState extends State<_RecenterButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap?.call();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 80),
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: NeoColors.white,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: NeoColors.black, width: 2),
          boxShadow: _pressed
              ? const [
                  BoxShadow(
                    color: NeoColors.black,
                    offset: Offset(1.5, 1.5),
                    blurRadius: 0,
                  ),
                ]
              : const [
                  BoxShadow(
                    color: NeoColors.black,
                    offset: Offset(3, 3),
                    blurRadius: 0,
                  ),
                ],
        ),
        transform: _pressed
            ? Matrix4.translationValues(1.5, 1.5, 0)
            : Matrix4.identity(),
        child: Icon(
          Icons.my_location_rounded,
          size: 17,
          color: enabled
              ? NeoColors.black
              : NeoColors.black.withValues(alpha: 0.35),
        ),
      ),
    );
  }
}

/// Persistent destination marker rendered at the polyline's last LatLng for
/// the entire route — distinct from [_ArrivalAnchorMarker] which only
/// celebrates the moment of arrival. Coral disc with a 2 px black border and
/// a hard offset shadow so it reads as a "you're going here" pin and stays
/// legible against the dark Stadia Alidade Smooth tiles.
class _DestinationPinMarker extends StatelessWidget {
  const _DestinationPinMarker();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 26,
      height: 26,
      decoration: BoxDecoration(
        color: NeoColors.coral,
        shape: BoxShape.circle,
        border: Border.all(color: NeoColors.black, width: 2),
        boxShadow: const [
          BoxShadow(
            color: NeoColors.black,
            offset: Offset(1.5, 1.5),
            blurRadius: 0,
          ),
        ],
      ),
      child: const Icon(Icons.place_rounded, size: 14, color: NeoColors.black),
    );
  }
}

/// Neo-brutalist pin dropped on the mini-map at the destination once the
/// user is within [_ArMiniMapState._arrivalRadiusMeters]. Mint disc with a
/// 2 px black border and a hard offset shadow so it reads as a placed anchor
/// rather than a transient indicator.
class _ArrivalAnchorMarker extends StatelessWidget {
  const _ArrivalAnchorMarker();

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: NeoColors.pastelmint,
            shape: BoxShape.circle,
            border: Border.all(color: NeoColors.black, width: 2),
            boxShadow: const [
              BoxShadow(
                color: NeoColors.black,
                offset: Offset(2, 2),
                blurRadius: 0,
              ),
            ],
          ),
          child: const Icon(
            Icons.flag_rounded,
            size: 18,
            color: NeoColors.black,
          ),
        ),
      ],
    );
  }
}

class _NeoCloseButton extends StatefulWidget {
  const _NeoCloseButton({required this.onTap});
  final VoidCallback onTap;

  @override
  State<_NeoCloseButton> createState() => _NeoCloseButtonState();
}

class _NeoCloseButtonState extends State<_NeoCloseButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 80),
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          color: NeoColors.white,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: NeoColors.black, width: 1.5),
          boxShadow: _pressed
              ? const [
                  BoxShadow(
                    color: NeoColors.black,
                    offset: Offset(1, 1),
                    blurRadius: 0,
                  ),
                ]
              : const [
                  BoxShadow(
                    color: NeoColors.black,
                    offset: Offset(2.5, 2.5),
                    blurRadius: 0,
                  ),
                ],
        ),
        transform: _pressed
            ? Matrix4.translationValues(1.5, 1.5, 0)
            : Matrix4.identity(),
        child: const Icon(
          Icons.close_rounded,
          size: 13,
          color: NeoColors.black,
        ),
      ),
    );
  }
}

class _RouteArrowPainter extends CustomPainter {
  const _RouteArrowPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Open chevron: two lines from the tip down to the lower corners, no fill.
    final path = Path()
      ..moveTo(w * 0.15, h * 0.65)  // bottom-left
      ..lineTo(w * 0.50, h * 0.15)  // tip
      ..lineTo(w * 0.85, h * 0.65); // bottom-right

    final shadow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = Colors.black.withValues(alpha: 0.35);

    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0xFF4FC3F7);

    canvas.drawPath(path, shadow);
    canvas.drawPath(path, stroke);
  }

  @override
  bool shouldRepaint(covariant _RouteArrowPainter oldDelegate) => false;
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
