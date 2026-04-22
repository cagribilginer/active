import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gmaps;

import 'package:active/features/ar_experience/data/services/ar_session_service.dart';
import 'package:active/features/ar_experience/presentation/widgets/ar_mini_map.dart';
import 'package:active/features/navigation/data/models/route_result.dart';
import 'package:active/features/navigation/presentation/controllers/active_route_provider.dart';

/// Standalone harness for visually verifying [ArMiniMap] without a VPS session.
///
/// Feeds the widget a synthetic [ArLocationUpdate] stream (rotating heading,
/// walking location) and publishes a fake route, so Stadia tile loading,
/// heading rotation, polyline rendering and recentering can all be checked
/// on-device.
class ArMiniMapDebugPage extends StatelessWidget {
  const ArMiniMapDebugPage({super.key});

  static void push(BuildContext context) => Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => const ArMiniMapDebugPage()),
  );

  @override
  Widget build(BuildContext context) {
    return ProviderScope(
      overrides: [
        arLocationStreamProvider.overrideWith(
          (ref) => _FakeArLocationSource().stream(ref),
        ),
      ],
      child: const _ArMiniMapDebugScaffold(),
    );
  }
}

class _ArMiniMapDebugScaffold extends ConsumerStatefulWidget {
  const _ArMiniMapDebugScaffold();

  @override
  ConsumerState<_ArMiniMapDebugScaffold> createState() =>
      _ArMiniMapDebugScaffoldState();
}

class _ArMiniMapDebugScaffoldState
    extends ConsumerState<_ArMiniMapDebugScaffold> {
  bool _routeOn = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text('Mini-Map Debug'),
        backgroundColor: Colors.black87,
      ),
      body: Column(
        children: [
          const SizedBox(height: 32),
          const Center(child: ArMiniMap(size: 180)),
          const SizedBox(height: 24),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SwitchListTile(
                  title: const Text(
                    'Simulated route',
                    style: TextStyle(color: Colors.white),
                  ),
                  subtitle: const Text(
                    'Publishes a fake RouteResult to activeRouteProvider',
                    style: TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                  value: _routeOn,
                  onChanged: _toggleRoute,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Walker traces the rectangle perimeter (one lap per minute). '
                  'Heading follows segment bearing. Recentering threshold is 2 m.',
                  style: TextStyle(color: Colors.white60, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _toggleRoute(bool on) {
    setState(() => _routeOn = on);
    final notifier = ref.read(activeRouteProvider.notifier);
    if (on) {
      notifier.set(_fakeRoute());
    } else {
      notifier.clear();
    }
  }

  @override
  void dispose() {
    // Leave the route cleared so it doesn't leak into the real AR screen.
    ref.read(activeRouteProvider.notifier).clear();
    super.dispose();
  }
}

/// Emits a simulated [ArLocationUpdate] at ~10 Hz while the provider is alive.
/// The simulated walker traces the same rectangle perimeter that [_fakeRoute]
/// publishes, so the route and the user dot stay visually in sync.
class _FakeArLocationSource {
  static const double _loopSeconds = 60.0; // one full rectangle lap

  Stream<ArLocationUpdate> stream(Ref ref) {
    final controller = StreamController<ArLocationUpdate>();
    final stopwatch = Stopwatch()..start();
    final corners = _fakeRouteCorners;
    final segmentCount = corners.length - 1;

    final timer = Timer.periodic(const Duration(milliseconds: 16), (_) {
      final tSec = stopwatch.elapsedMilliseconds / 1000.0;
      final loopT = (tSec % _loopSeconds) / _loopSeconds; // 0..1
      final scaled = loopT * segmentCount; // 0..segmentCount
      final segIndex = scaled.floor().clamp(0, segmentCount - 1);
      final frac = scaled - segIndex;

      final a = corners[segIndex];
      final b = corners[segIndex + 1];
      final lat = a.latitude + (b.latitude - a.latitude) * frac;
      final lng = a.longitude + (b.longitude - a.longitude) * frac;
      final headingDeg = _bearingDegrees(a, b);

      controller.add(
        ArLocationUpdate(
          latitude: lat,
          longitude: lng,
          smoothedHeading: headingDeg,
          horizontalAccuracy: 5.0,
          confidence: GeospatialConfidence.ready,
          vpsAvailability: VpsAvailability.available,
          earthState: 'Enabled',
        ),
      );
    });

    ref.onDispose(() {
      timer.cancel();
      controller.close();
    });

    return controller.stream;
  }
}

/// Initial/final bearing from [a] to [b] on a sphere, in degrees (0=N, 90=E).
double _bearingDegrees(gmaps.LatLng a, gmaps.LatLng b) {
  final lat1 = a.latitude * math.pi / 180.0;
  final lat2 = b.latitude * math.pi / 180.0;
  final dLon = (b.longitude - a.longitude) * math.pi / 180.0;
  final y = math.sin(dLon) * math.cos(lat2);
  final x =
      math.cos(lat1) * math.sin(lat2) -
      math.sin(lat1) * math.cos(lat2) * math.cos(dLon);
  final deg = math.atan2(y, x) * 180.0 / math.pi;
  return (deg + 360.0) % 360.0;
}

const double _fakeRouteHalfSide = 0.0004;
const gmaps.LatLng _fakeRouteCenter = gmaps.LatLng(41.0082, 28.9784);
final List<gmaps.LatLng> _fakeRouteCorners = <gmaps.LatLng>[
  gmaps.LatLng(
    _fakeRouteCenter.latitude + _fakeRouteHalfSide,
    _fakeRouteCenter.longitude - _fakeRouteHalfSide,
  ),
  gmaps.LatLng(
    _fakeRouteCenter.latitude + _fakeRouteHalfSide,
    _fakeRouteCenter.longitude + _fakeRouteHalfSide,
  ),
  gmaps.LatLng(
    _fakeRouteCenter.latitude - _fakeRouteHalfSide,
    _fakeRouteCenter.longitude + _fakeRouteHalfSide,
  ),
  gmaps.LatLng(
    _fakeRouteCenter.latitude - _fakeRouteHalfSide,
    _fakeRouteCenter.longitude - _fakeRouteHalfSide,
  ),
  gmaps.LatLng(
    _fakeRouteCenter.latitude + _fakeRouteHalfSide,
    _fakeRouteCenter.longitude - _fakeRouteHalfSide,
  ),
];

RouteResult _fakeRoute() {
  return RouteResult(
    encodedPolyline: '',
    distanceMeters: 360,
    durationSeconds: 300,
    polylinePoints: _fakeRouteCorners,
  );
}
