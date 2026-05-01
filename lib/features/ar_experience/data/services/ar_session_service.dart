// lib/features/ar_experience/data/services/ar_session_service.dart
//
// AR session service — native bridge edition.
//
// Replaces the ar_flutter_plugin-based implementation with ARGeospatialController,
// which drives the native ARSCNView + GARSession directly through a FlutterPlatformView.
//
// Public interface is intentionally kept identical to the old service so that
// ArExperiencePage, ArPoiCompassOverlay, and GeospatialProvider require no
// logic changes — only the ARView widget → ARGeospatialView widget swap.
//
// Key architectural changes vs. the old implementation:
//   • No ARSessionManager / ARObjectManager / ARAnchorManager.
//   • onArViewCreated(…) → onControllerReady(ARGeospatialController).
//   • Sphere nodes are rendered natively (ARSCNViewDelegate) — no GLB loading,
//     no scale management, no sync-to-anchor polling on the Dart side.
//   • Accuracy is polled via getGeospatialAccuracy() on the MethodChannel.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'package:active/core/constants/ar_constants.dart';
import 'package:active/core/di/service_locator.dart';
import 'package:active/features/ar_experience/data/services/ar_geospatial_controller.dart';
import 'package:active/features/ar_experience/data/services/nearby_poi_service.dart';
import 'package:active/features/ar_experience/data/services/place_details_service.dart';
import 'package:active/features/ar_experience/data/services/poi_cache.dart';
import 'package:active/features/ar_experience/data/services/poi_service.dart';
import 'package:active/features/places/domain/place_category.dart';

// ── Geospatial confidence ──────────────────────────────────────────────────────
//
// Kept in this file because GeospatialProvider, ArExperiencePage, and
// ArPoiCompassOverlay all import it from here.

enum GeospatialConfidence { none, low, ready }

extension GeospatialConfidenceX on GeospatialConfidence {
  static GeospatialConfidence fromAccuracy(double hAcc) {
    if (hAcc <= kPlacementHAccThreshold) return GeospatialConfidence.ready;
    if (hAcc <= 25.0) return GeospatialConfidence.low;
    return GeospatialConfidence.none;
  }

  bool get canPlaceBeacon => this == GeospatialConfidence.ready;

  String get label => switch (this) {
    GeospatialConfidence.ready => 'Ready',
    GeospatialConfidence.low => 'Low',
    GeospatialConfidence.none => 'None',
  };
}

// ── Location update ────────────────────────────────────────────────────────────

/// VPS geographic availability status returned by GARSession.
enum VpsAvailability { available, unavailable, unknown }

extension VpsAvailabilityX on VpsAvailability {
  static VpsAvailability fromString(String value) => switch (value) {
    'Available' => VpsAvailability.available,
    'Unavailable' => VpsAvailability.unavailable,
    _ => VpsAvailability.unknown,
  };

  String get label => switch (this) {
    VpsAvailability.available => 'Available',
    VpsAvailability.unavailable => 'Unavailable',
    VpsAvailability.unknown => 'Unknown',
  };
}

class ArLocationUpdate {
  final double? latitude;
  final double? longitude;
  final double? smoothedHeading;
  final double horizontalAccuracy;
  final GeospatialConfidence confidence;
  final VpsAvailability vpsAvailability;
  final String earthState;

  const ArLocationUpdate({
    this.latitude,
    this.longitude,
    this.smoothedHeading,
    this.horizontalAccuracy = double.infinity,
    this.confidence = GeospatialConfidence.none,
    this.vpsAvailability = VpsAvailability.unknown,
    this.earthState = 'Disabled',
  });
}

// ── Anchor info ────────────────────────────────────────────────────────────────

class ArAnchorInfo {
  final String id;
  final bool isActive;
  const ArAnchorInfo({required this.id, required this.isActive});
}

// ── Service ────────────────────────────────────────────────────────────────────

class ArSessionService {
  // ── Controller (injected when UiKitView is ready) ────────────────────────────
  ARGeospatialController? _controller;

  // ── Real-world POIs placed in the current session, keyed by Place ID. ──────
  // Populated when [_placeBeacon] runs in real-world mode and consumed by the
  // tap handler so the UI can show the correct POI for each tapped sphere.
  final Map<String, ArPoi> _activePois = {};
  Map<String, ArPoi> get activePois => Map.unmodifiable(_activePois);

  // Snapshot of every POI ever discovered this session — whether or not it is
  // currently rendered as an anchor. Used by [applyCategoryFilter] to re-spawn
  // anchors when a user re-enables a category, so we don't have to hit the
  // Places API again.
  final Map<String, ArPoi> _allDiscoveredPois = {};

  // Currently-enabled [PlaceCategory] pillars. Any POI whose category is not
  // in this set is kept out of the native scene (no anchor placed) and out of
  // the [activePoisStream] surface. Defaults to all four pillars so legacy
  // callers that never touch the filter see the old behaviour.
  Set<PlaceCategory> _activeCategories = {...PlaceCategory.pillars};

  /// Tap lookup for a placed sphere.
  ///
  /// Checks the in-memory session map first, then falls back to the Hive
  /// [PoiCache] so the info sheet still populates when [_activePois] is empty
  /// (session reset, process restart, stale in-memory entry).  Hive is the
  /// canonical source of cached POI data.
  ArPoi? activePoiById(String placeId) {
    final live = _activePois[placeId];
    if (live != null) return live;

    if (!getIt.isRegistered<PoiCache>()) return null;
    final cached = getIt<PoiCache>().get(placeId);
    if (cached == null) return null;

    final km = (_deviceLat != null && _deviceLng != null)
        ? haversineDistance(_deviceLat!, _deviceLng!, cached.lat, cached.lng) /
              1000.0
        : null;
    return ArPoi.fromCache(cached, distanceKm: km);
  }

  // ── Session state ────────────────────────────────────────────────────────────
  bool _isDisposed = false;
  bool _isInitialized = false;
  bool _beaconPlaced = false;
  bool _placingBeacon = false;
  String _trackingState = 'notAvailable';

  // Set to true after the first GPS-triggered Places fetch completes (whether
  // or not POIs were found).  Unlike [_beaconPlaced], this flag is NOT reset
  // by VPS-accuracy re-anchoring — the Nearby Places list must stay populated
  // during the brief re-anchor window.  Only reset on full session teardown
  // (onControllerReady / pause).
  bool _discoveryStarted = false;

  // ── Accuracy state ───────────────────────────────────────────────────────────
  double _horizontalAccuracy = double.infinity;
  double? _deviceLat;
  double? _deviceLng;
  double? _smoothedHeading;
  double _placementHAcc = double.infinity;

  // Device position at the moment of the last placement / refresh — used by
  // _maybeRefreshProximityBeacons to decide when drift is large enough to
  // re-evaluate which POIs are within kMaxBeaconRenderMeters.
  double? _lastPlacementLat;
  double? _lastPlacementLng;
  bool _refreshingProximity = false;

  // Position snapshot at the last discoveredPoisStream emit. Tier B of the
  // proximity pipeline uses this to re-emit fresh distance labels for the
  // Nearby Places sheet every [kDiscoveredDistanceEmitMeters] of walking
  // without triggering the heavier Places fetch on every tick.
  double? _lastDiscoveredEmitLat;
  double? _lastDiscoveredEmitLng;

  // Location-stream debounce state. We only push a new ArLocationUpdate to
  // _locationController when either ≥1 m of movement OR ≥500 ms have elapsed,
  // preventing 30 Hz rebuilds of ArPoiCompassOverlay / ArMiniMap while still.
  double? _lastEmitLat;
  double? _lastEmitLng;
  DateTime _lastLocationEmitTime = DateTime.fromMillisecondsSinceEpoch(0);

  // Prevents concurrent executions of applyCategoryFilter. When a toggle fires
  // while a prior apply is in flight, the new _activeCategories is already
  // committed (line 1 of applyCategoryFilter) so the in-flight pass will use
  // the latest state. Skipping the native add/remove work for the second call
  // avoids both ConcurrentModificationError and duplicate anchor placement.
  bool _applyingFilter = false;

  // ── Rerouting state ──────────────────────────────────────────────────────────
  // Active route polyline points. Set via [setActiveRoute].
  List<_GeoPoint>? _activeRoutePoints;
  // Callback invoked when the user has drifted >20 m off the active route.
  // Receives the current origin; the caller should fetch a new route and call
  // [setActiveRoute] with the result.
  void Function(double originLat, double originLng)? _onRerouteRequested;
  // Device position at the last reroute distance check. Gates checks to ~5 m.
  double? _lastRerouteCheckLat;
  double? _lastRerouteCheckLng;
  bool _rerouteInProgress = false;

  static const double _kRerouteCheckMeters = 5.0;
  static const double _kRerouteThresholdMeters = 20.0;

  GeospatialConfidence _confidence = GeospatialConfidence.none;
  GeospatialConfidence get confidence => _confidence;

  // ── VPS state ───────────────────────────────────────────────────────────────
  VpsAvailability _vpsAvailability = VpsAvailability.unknown;
  VpsAvailability get vpsAvailability => _vpsAvailability;

  String _earthState = 'Disabled';
  String get earthState => _earthState;

  bool _sceneDepthSupported = false;
  bool get sceneDepthSupported => _sceneDepthSupported;

  /// True only when VPS is geographically available **and** the device has
  /// achieved sub-10 m horizontal accuracy through visual localization.
  bool get isVpsLocalized =>
      _vpsAvailability == VpsAvailability.available &&
      _horizontalAccuracy < kVpsLocalizedHAccThreshold;

  // EMA factor for heading smoothing (α = 0.15 suppresses magnetometer noise).
  static const double _headingAlpha = 0.15;

  // ── Public state accessors ───────────────────────────────────────────────────
  bool get isInitialized => _isInitialized;
  bool get isBeaconPlaced => _beaconPlaced;

  /// True when the session is running and the power-saver wrapper hasn't paused it.
  bool get isReadyForNodePlacement =>
      _isInitialized && _trackingState == 'normal';

  // ── Streams ──────────────────────────────────────────────────────────────────

  final _confidenceController =
      StreamController<GeospatialConfidence>.broadcast();
  final _nodeTapController = StreamController<String>.broadcast();
  final _planeTapController =
      StreamController<GeospatialConfidence>.broadcast();
  final _firstAnchorController = StreamController<String>.broadcast();
  final _anchorUpdateController =
      StreamController<List<ArAnchorInfo>>.broadcast();
  final _locationController = StreamController<ArLocationUpdate>.broadcast();
  final _vpsBlockController = StreamController<VpsStatusEvent>.broadcast();
  final _activePoisController = StreamController<List<ArPoi>>.broadcast();
  final _discoveredPoisController = StreamController<List<ArPoi>>.broadcast();

  StreamSubscription<VpsStatusEvent>? _vpsStatusSub;
  StreamSubscription<String>? _nativeNodeTapSub;

  /// Emits when GPS/VPS confidence changes — used to gate beacon placement.
  Stream<GeospatialConfidence> get confidenceStream =>
      _confidenceController.stream;

  /// Emits the POI ID when a native sphere node is tapped.
  ///
  /// NOTE: tap detection on native spheres requires an EventChannel wired to
  /// ARSCNView hit-testing — not yet implemented.  Subscribe now, connect later.
  Stream<String> get nodeTaps => _nodeTapController.stream;

  /// Emits while calibrating and the user taps the world plane.
  ///
  /// NOTE: plane-tap events also require native hit-test forwarding.
  Stream<GeospatialConfidence> get planeTaps => _planeTapController.stream;

  /// Fires exactly once when the first beacon enters the scene.
  Stream<String> get firstAnchorPlaced => _firstAnchorController.stream;

  /// Emits the anchor list after each placement or removal.
  Stream<List<ArAnchorInfo>> get anchorUpdates =>
      _anchorUpdateController.stream;

  /// Emits every accuracy-poll cycle — consumed by ArPoiCompassOverlay.
  Stream<ArLocationUpdate> get locationStream => _locationController.stream;

  /// Emits when the native pre-session VPS check resolves.
  /// If [VpsStatusEvent.isAvailable] is false, the AR experience must be blocked.
  Stream<VpsStatusEvent> get vpsBlockStream => _vpsBlockController.stream;

  /// Emits the full list of POIs currently rendered as live AR anchors.
  ///
  /// Single source of truth for any UI that needs to mirror the AR scene
  /// (filter bar, Nearby Places sheet, compass overlay). Seeded via
  /// [_emitActivePois] after every placement, proximity refresh, filter
  /// toggle, or session teardown.
  Stream<List<ArPoi>> get activePoisStream => _activePoisController.stream;

  /// Emits every POI discovered around the user within the Places fetch
  /// radius (see [NearbyPoiService.defaultRadiusMeters]) — regardless of
  /// whether it is currently rendered as an AR anchor. Consumed by the
  /// Nearby Places sheet so the list can show the full walkable set while
  /// the AR camera view remains capped to the closest anchors.
  Stream<List<ArPoi>> get discoveredPoisStream =>
      _discoveredPoisController.stream;

  /// Current snapshot of discovered POIs (see [discoveredPoisStream]).
  Map<String, ArPoi> get discoveredPois => Map.unmodifiable(_allDiscoveredPois);

  ArLocationUpdate? _latestLocation;

  /// Latest location snapshot — seeds the compass overlay on first build.
  ArLocationUpdate? get latestLocation => _latestLocation;

  // ── Timer ─────────────────────────────────────────────────────────────────────
  Timer? _accuracyPollTimer;

  /// Stopwatch gating the heavier VPS re-check work so it doesn't fire on
  /// every 33 ms pose tick. Reset whenever the heavy branch runs.
  final Stopwatch _transitionGate = Stopwatch()..start();

  // ── Entry point ───────────────────────────────────────────────────────────────

  /// Called by [ARGeospatialView.onViewCreated] once the native UiKitView is
  /// embedded and the MethodChannel is live.
  ///
  /// Replaces the old [onArViewCreated(ARSessionManager, ...)] signature.
  Future<void> onControllerReady(ARGeospatialController controller) async {
    _controller = controller;
    _isInitialized = true;
    _trackingState = 'normal';
    _beaconPlaced = false;
    _placingBeacon = false;
    _discoveryStarted = false;
    _placementHAcc = double.infinity;
    _lastPlacementLat = null;
    _lastPlacementLng = null;
    _lastDiscoveredEmitLat = null;
    _lastDiscoveredEmitLng = null;
    _lastEmitLat = null;
    _lastEmitLng = null;
    _lastLocationEmitTime = DateTime.fromMillisecondsSinceEpoch(0);
    _refreshingProximity = false;
    _lastRerouteCheckLat = null;
    _lastRerouteCheckLng = null;
    _rerouteInProgress = false;
    _activePois.clear();
    _allDiscoveredPois.clear();
    _emitActivePois();
    _emitDiscoveredPois();

    // Listen for native VPS pre-session check results.
    _vpsStatusSub?.cancel();
    _vpsStatusSub = controller.vpsStatusStream.listen((event) {
      debugPrint(
        '[AR] vpsBlockStream → available=${event.isAvailable} '
        'reason=${event.reason}',
      );

      // Strict policy: native negative VPS signal takes precedence over
      // test-mode confidence overrides.
      if (!event.isAvailable) {
        _vpsAvailability = VpsAvailability.unavailable;
      }

      if (!_vpsBlockController.isClosed) {
        _vpsBlockController.add(event);
      }
    });

    // Pipe native sphere tap events into the public nodeTaps stream.
    _nativeNodeTapSub?.cancel();
    _nativeNodeTapSub = controller.nodeTapStream.listen((nodeId) {
      debugPrint('[AR] nodeTap ← native: $nodeId');
      if (!_nodeTapController.isClosed) _nodeTapController.add(nodeId);
    });

    await controller.initSession().catchError((dynamic e) {
      debugPrint('[AR] initSession (non-fatal): $e');
    });

    // Fire initial VPS availability check (async, non-blocking).
    _checkVpsAvailability();

    // Begin accuracy polling — mirrors the old periodic timer.
    _accuracyPollTimer?.cancel();
    _accuracyPollTimer = Timer.periodic(
      kAccuracyPollInterval,
      (_) => _pollGeospatialAccuracy(),
    );
    _pollGeospatialAccuracy(); // immediate first poll
  }

  // ── VPS availability check ────────────────────────────────────────────────

  /// Periodically re-checked when the cached status is still [unknown].
  Future<void> _checkVpsAvailability() async {
    if (_controller == null) return;
    try {
      final raw = await _controller!.checkVpsAvailability();
      final parsed = VpsAvailabilityX.fromString(raw);
      if (parsed != _vpsAvailability) {
        _vpsAvailability = parsed;
        debugPrint('[AR] VPS availability → ${_vpsAvailability.label}');
      }
    } catch (e) {
      debugPrint('[AR] checkVpsAvailability (non-fatal): $e');
    }
  }

  // ── Accuracy polling ──────────────────────────────────────────────────────────

  Future<void> _pollGeospatialAccuracy() async {
    if (_isDisposed || !_isInitialized || _controller == null) return;
    try {
      final raw = await _controller!.getGeospatialAccuracy();
      if (raw.isEmpty) return;

      final hAcc =
          (raw['horizontalAccuracy'] as num?)?.toDouble() ?? double.infinity;
      _horizontalAccuracy = hAcc;

      final lat = (raw['latitude'] as num?)?.toDouble();
      final lng = (raw['longitude'] as num?)?.toDouble();
      if (lat != null && lng != null) {
        _deviceLat = lat;
        _deviceLng = lng;
      }

      final rawHdg = (raw['heading'] as num?)?.toDouble();
      if (rawHdg != null) _smoothedHeading = _applyHeadingEma(rawHdg);

      // Parse VPS availability and earth state from the native response.
      final vpsStr = raw['vpsAvailability'] as String?;
      if (vpsStr != null) {
        _vpsAvailability = VpsAvailabilityX.fromString(vpsStr);
      }
      _earthState = (raw['earthState'] as String?) ?? 'Disabled';
      _sceneDepthSupported = (raw['sceneDepthSupported'] as bool?) ?? false;

      // Re-check VPS availability when still unknown (server may not have
      // responded yet on first poll). Gated so the pose tick running at ~30 Hz
      // doesn't fire a fresh platform-channel call every frame.
      if (_vpsAvailability == VpsAvailability.unknown &&
          _transitionGate.elapsed >= kAccuracyTransitionInterval) {
        _transitionGate
          ..reset()
          ..start();
        _checkVpsAvailability();
      }

      // Broadcast for ArPoiCompassOverlay / ArMiniMap — debounced so UI
      // doesn't rebuild at 30 Hz when the user is standing still.
      // Emit when: first reading, OR ≥1 m moved, OR ≥500 ms since last emit.
      final update = ArLocationUpdate(
        latitude: _deviceLat,
        longitude: _deviceLng,
        smoothedHeading: _smoothedHeading,
        horizontalAccuracy: _horizontalAccuracy,
        confidence: _confidence,
        vpsAvailability: _vpsAvailability,
        earthState: _earthState,
      );
      _latestLocation = update;
      final now = DateTime.now();
      final elapsed = now.difference(_lastLocationEmitTime).inMilliseconds;
      final movedEnough = _lastEmitLat == null ||
          haversineDistance(
                _lastEmitLat!, _lastEmitLng!,
                _deviceLat ?? _lastEmitLat!, _deviceLng ?? _lastEmitLng!) >=
              1.0;
      if (movedEnough || elapsed >= 500) {
        _lastEmitLat = _deviceLat;
        _lastEmitLng = _deviceLng;
        _lastLocationEmitTime = now;
        if (!_locationController.isClosed) _locationController.add(update);
      }

      // Update confidence and notify observers.
      final newConf = GeospatialConfidenceX.fromAccuracy(hAcc);
      if (newConf != _confidence) {
        _confidence = newConf;
        if (!_confidenceController.isClosed) {
          _confidenceController.add(_confidence);
        }
        debugPrint(
          '[AR] Confidence → ${_confidence.label}  '
          'hAcc=${hAcc.toStringAsFixed(1)} m',
        );
      }

      // GPS-first discovery: populate [_allDiscoveredPois] and the Nearby
      // Places list as soon as we have a GPS fix — before VPS accuracy locks.
      // [_discoveryStarted] is set synchronously inside [_discoverPois] to
      // prevent re-entry on subsequent poll ticks.
      if (!_discoveryStarted && _deviceLat != null && _deviceLng != null) {
        await _discoverPois();
      }

      // Terrain-anchor placement: gated on VPS geospatial accuracy so that
      // anchors are resolved with a sufficiently accurate position.  Discovery
      // (above) is intentionally decoupled so the list populates even when
      // hAcc never drops below the threshold (e.g. indoors, VPS unavailable).
      if (_confidence.canPlaceBeacon && !_beaconPlaced && !_placingBeacon) {
        await _placeBeacon();
      }

      // Re-anchor if accuracy improves significantly after placement.
      if (_beaconPlaced &&
          hAcc < _placementHAcc - kReanchorImprovementThreshold) {
        debugPrint(
          '[AR] Re-anchor: hAcc improved '
          '${_placementHAcc.toStringAsFixed(1)} → ${hAcc.toStringAsFixed(1)} m',
        );
        _beaconPlaced = false;
        _placementHAcc = double.infinity;
        // Next poll cycle will re-trigger _placeBeacon().
      }

      // Walk-around pipeline — three tiers of decreasing frequency so the AR
      // scene and the Nearby Places sheet stay bound to the user's live
      // position without hammering the Places API on every tick:
      //   A. Evict anchors now beyond the 80 m cutoff (every tick, sync).
      //   B. Re-emit discovered distances every ≥10 m of drift (sync).
      //   C. Places fetch + top-N ranked replacement every ≥20 m (async).
      if (_beaconPlaced) {
        _evictOutOfRangeAnchors();
        _maybeEmitDiscoveredDistances();
        unawaited(_maybeRefreshProximityBeacons());
      }

      // Rerouting: independent of beacon placement — runs whenever a route is
      // active, checking every ~5 m and triggering a recalculate if >20 m off.
      _maybeReroute();
    } catch (e) {
      debugPrint('[AR] accuracy poll (non-fatal): $e');
    }
  }

  // ── Heading EMA ───────────────────────────────────────────────────────────────

  double _applyHeadingEma(double rawDeg) {
    if (_smoothedHeading == null) {
      _smoothedHeading = rawDeg;
      return rawDeg;
    }
    var delta = rawDeg - _smoothedHeading!;
    while (delta > 180) {
      delta -= 360;
    }
    while (delta < -180) {
      delta += 360;
    }
    _smoothedHeading = (_smoothedHeading! + _headingAlpha * delta + 360) % 360;
    return _smoothedHeading!;
  }

  // ── GPS-first discovery ───────────────────────────────────────────────────────

  /// Fetches POIs around the device on the first GPS fix and populates
  /// [_allDiscoveredPois] / [discoveredPoisStream] immediately — without
  /// waiting for a VPS accuracy lock.
  ///
  /// Sets [_discoveryStarted] synchronously before the async fetch so that
  /// concurrent poll ticks cannot trigger a second call.  Terrain-anchor
  /// placement remains separately gated on [_confidence.canPlaceBeacon]; by
  /// the time VPS locks in [NearbyPoiService] will return a Hive cache hit
  /// (populated here) at negligible cost.
  Future<void> _discoverPois() async {
    if (_discoveryStarted) return;
    if (_deviceLat == null || _deviceLng == null) return;
    if (!getIt.isRegistered<NearbyPoiService>()) return;

    _discoveryStarted =
        true; // synchronous — blocks re-entry before first await
    debugPrint(
      '[AR] GPS-first discovery — '
      '${_deviceLat!.toStringAsFixed(5)}, ${_deviceLng!.toStringAsFixed(5)}',
    );
    try {
      final pois = await getIt<NearbyPoiService>().fetchAround(
        lat: _deviceLat!,
        lng: _deviceLng!,
      );
      for (final poi in pois) {
        _allDiscoveredPois[poi.placeId] = poi;
      }
      _emitDiscoveredPois();
      debugPrint('[AR] GPS-first discovery: ${pois.length} POIs populated');

      // Background-enrich the closest POIs with weekday opening hours so the
      // Nearby Places list shows exact hours without requiring a tap first.
      // Only fetches for records that don't already have hours in Hive.
      unawaited(_enrichNearbyHours(pois));
    } catch (e) {
      debugPrint('[AR] _discoverPois (non-fatal): $e');
      // _discoveryStarted stays true — rely on the proximity refresh to retry
      // when the user moves rather than hammering Places on every poll tick.
    }
  }

  /// Enriches the closest [_kEnrichBatchSize] POIs with weekday opening hours
  /// from the Place Details API, writing each result back into Hive and the
  /// in-memory map so the Nearby Places list updates incrementally.
  ///
  /// Skips POIs that already have hours cached (from a previous session or tap).
  /// Runs fire-and-forget after GPS-first discovery.
  static const int _kEnrichBatchSize = 30;

  Future<void> _enrichNearbyHours(List<ArPoi> pois) async {
    if (!getIt.isRegistered<NearbyPoiService>()) return;
    final nearbyService = getIt<NearbyPoiService>();

    // Sort by distance and take the closest N that lack weekday hours.
    final toEnrich = [...pois]
      ..sort((a, b) => (a.distanceKm ?? 0).compareTo(b.distanceKm ?? 0));

    var enriched = 0;
    for (final poi in toEnrich) {
      if (enriched >= _kEnrichBatchSize) break;
      if (poi.openingWeekdayText.isNotEmpty) continue;

      try {
        final details = await PlaceDetailsService.fetch(
          query: poi.name,
          lat: poi.lat,
          lng: poi.lng,
          placeId: poi.placeId,
        );
        if (details == null || details.openingWeekdayText.isEmpty) continue;

        await nearbyService.enrichCacheWithHours(
          placeId: poi.placeId,
          weekdayText: details.openingWeekdayText,
          openNow: details.isOpen,
        );

        // Patch the in-memory entry so the list refreshes without another
        // Places fetch, then emit immediately so each row updates as it arrives.
        final existing = _allDiscoveredPois[poi.placeId];
        if (existing != null) {
          _allDiscoveredPois[poi.placeId] = ArPoi(
            placeId: existing.placeId,
            name: existing.name,
            lat: existing.lat,
            lng: existing.lng,
            rating: existing.rating,
            userRatingsTotal: existing.userRatingsTotal,
            openNow: details.isOpen ?? existing.openNow,
            types: existing.types,
            priceLevel: existing.priceLevel,
            distanceKm: existing.distanceKm,
            openingWeekdayText: details.openingWeekdayText,
          );
          _emitDiscoveredPois();
        }

        enriched++;
        debugPrint('[AR] enriched hours: ${poi.name}');
      } catch (e) {
        debugPrint('[AR] _enrichNearbyHours ${poi.placeId} (non-fatal): $e');
      }
    }
  }

  /// Called by the tap handler after Place Details enrichment completes, so
  /// the Nearby Places list reflects the newly-cached hours without a reload.
  void updatePoiHours({
    required String placeId,
    required List<String> weekdayText,
    bool? openNow,
  }) {
    final existing = _allDiscoveredPois[placeId];
    if (existing == null) return;
    _allDiscoveredPois[placeId] = ArPoi(
      placeId: existing.placeId,
      name: existing.name,
      lat: existing.lat,
      lng: existing.lng,
      rating: existing.rating,
      userRatingsTotal: existing.userRatingsTotal,
      openNow: openNow ?? existing.openNow,
      types: existing.types,
      priceLevel: existing.priceLevel,
      distanceKm: existing.distanceKm,
      openingWeekdayText: weekdayText,
    );
    _emitDiscoveredPois();
  }

  // ── Beacon placement ──────────────────────────────────────────────────────────

  /// Places one or more billboard anchors via Google Places + ARCore Geospatial.
  Future<void> _placeBeacon() async {
    if (_beaconPlaced || _placingBeacon || !isReadyForNodePlacement) return;
    if (_deviceLat == null || _deviceLng == null) return;
    if (_controller == null) return;

    _placingBeacon = true;
    try {
      await _placeRealWorldBeacons();
    } catch (e) {
      debugPrint('[AR] _placeBeacon error: $e');
    } finally {
      _placingBeacon = false;
    }
  }

  /// Queries [NearbyPoiService] for live POIs around the
  /// device, then asks the native bridge to resolve a terrain anchor for each.
  ///
  /// Each POI's `placeId` doubles as the SCNNode name on the native side, so
  /// the tap handler receives the real Place ID without any extra plumbing.
  Future<void> _placeRealWorldBeacons() async {
    if (!getIt.isRegistered<NearbyPoiService>()) {
      debugPrint(
        '[AR] _placeRealWorldBeacons: NearbyPoiService missing — skipping',
      );
      return;
    }

    final List<ArPoi> pois;
    try {
      pois = await getIt<NearbyPoiService>().fetchAround(
        lat: _deviceLat!,
        lng: _deviceLng!,
      );
    } catch (e) {
      debugPrint('[AR] NearbyPoiService.fetchAround failed: $e');
      return;
    }

    if (pois.isEmpty) {
      debugPrint('[AR] _placeRealWorldBeacons: 0 POIs nearby');
      return;
    }

    // Cache every POI the service has ever seen, regardless of filter, so a
    // later [applyCategoryFilter] can re-spawn without another Places hit,
    // and the Nearby Places sheet can surface the full walkable set even
    // when the AR camera view is capped.
    for (final poi in pois) {
      _allDiscoveredPois[poi.placeId] = poi;
    }
    _emitDiscoveredPois();

    // Sort by distance so the top-N cap keeps the closest anchors, not a
    // random slice of whatever order Places returned.
    final sortedByDistance = [...pois]
      ..sort((a, b) {
        final da = haversineDistance(_deviceLat!, _deviceLng!, a.lat, a.lng);
        final db = haversineDistance(_deviceLat!, _deviceLng!, b.lat, b.lng);
        return da.compareTo(db);
      });

    var placed = 0;
    var skipped = 0;
    var filtered = 0;
    var capped = 0;
    String? firstId;
    for (final poi in sortedByDistance) {
      final distM = haversineDistance(
        _deviceLat!,
        _deviceLng!,
        poi.lat,
        poi.lng,
      );
      if (distM > kMaxBeaconRenderMeters) {
        skipped++;
        debugPrint(
          '[AR] skip ${poi.name} — ${distM.toStringAsFixed(0)} m '
          '> ${kMaxBeaconRenderMeters.toStringAsFixed(0)} m',
        );
        continue;
      }
      if (!_activeCategories.contains(poi.category)) {
        filtered++;
        continue;
      }
      if (_activePois.length >= kMaxActiveBeacons) {
        capped++;
        continue;
      }
      try {
        final result = await _controller!.placeTerrainAnchor(
          placeId: poi.placeId,
          latitude: poi.lat,
          longitude: poi.lng,
          name: poi.name,
          colorHex: poi.category.colorHex,
          iconCodePoint: poi.category.icon.codePoint,
          iconFontFamily: poi.category.icon.fontFamily,
        );
        _activePois[result.anchorId] = poi;
        firstId ??= result.anchorId;
        placed++;
      } catch (e) {
        debugPrint('[AR] placeTerrainAnchor (${poi.placeId}) failed: $e');
      }
    }

    if (placed == 0) {
      debugPrint(
        '[AR] _placeRealWorldBeacons: 0 placed '
        '(skipped=$skipped, filtered=$filtered, fetched=${pois.length})',
      );
      // Even when nothing was placed, re-emit so listeners drop stale state.
      _emitActivePois();
      return;
    }

    _beaconPlaced = true;
    _placementHAcc = _horizontalAccuracy;
    _lastPlacementLat = _deviceLat;
    _lastPlacementLng = _deviceLng;
    debugPrint(
      '[AR] ✅ Placed $placed/${pois.length} real-world terrain beacons  '
      '(skipped=$skipped, filtered=$filtered, capped=$capped, '
      '>${kMaxBeaconRenderMeters.toStringAsFixed(0)} m)  '
      'hAcc=${_horizontalAccuracy.toStringAsFixed(1)} m',
    );
    _emitAnchorUpdate();
    _emitActivePois();
    if (firstId != null && !_firstAnchorController.isClosed) {
      _firstAnchorController.add(firstId);
    }
  }

  // ── Tier A: per-tick out-of-range eviction ───────────────────────────────

  /// Runs on every accuracy-poll tick (no network, no awaits). Removes
  /// anchors whose haversine distance to the current device position exceeds
  /// [kMaxBeaconRenderMeters] so the AR scene stays bound to the user's
  /// live position rather than the initial placement anchor.
  ///
  /// Fire-and-forget native removal: the session-side map is updated
  /// synchronously, so subsequent ticks never see the evicted entries and
  /// cannot double-evict. A failure inside the native removeAnchor is
  /// logged but never surfaced — the anchor is gone from our perspective.
  void _evictOutOfRangeAnchors() {
    if (_controller == null) return;
    if (_deviceLat == null || _deviceLng == null) return;
    if (_activePois.isEmpty) return;
    // Don't race with an in-flight proximity / filter pass — both mutate
    // _activePois across awaits and expect their snapshot to stay stable.
    if (_refreshingProximity || _applyingFilter) return;

    final toRemove = <String>[];
    for (final entry in _activePois.entries) {
      final d = haversineDistance(
        _deviceLat!,
        _deviceLng!,
        entry.value.lat,
        entry.value.lng,
      );
      if (d > kMaxBeaconRenderMeters) toRemove.add(entry.key);
    }
    if (toRemove.isEmpty) return;

    for (final id in toRemove) {
      _activePois.remove(id);
      unawaited(
        _controller!.removeAnchor(id).catchError((Object e) {
          debugPrint('[AR] evict removeAnchor($id) non-fatal: $e');
        }),
      );
    }
    debugPrint(
      '[AR] 🗑 evicted ${toRemove.length} anchor(s) beyond '
      '${kMaxBeaconRenderMeters.toStringAsFixed(0)} m',
    );
    _emitAnchorUpdate();
    _emitActivePois();
  }

  // ── Tier B: live distance labels for the Nearby Places sheet ─────────────

  /// Re-emits [discoveredPoisStream] with distances recomputed from the
  /// current GPS position whenever the user has drifted at least
  /// [kDiscoveredDistanceEmitMeters] since the last emit.
  ///
  /// Cheap (no Places fetch, no anchor mutation) — a single map pass that
  /// rebuilds [ArPoi] snapshots with fresh `distanceKm` values inside
  /// [_emitDiscoveredPois]. Movement-gated so we don't flood Riverpod with
  /// ~30 Hz rebuilds when the user is standing still.
  void _maybeEmitDiscoveredDistances() {
    if (_deviceLat == null || _deviceLng == null) return;
    if (_allDiscoveredPois.isEmpty) return;

    if (_lastDiscoveredEmitLat == null || _lastDiscoveredEmitLng == null) {
      _lastDiscoveredEmitLat = _deviceLat;
      _lastDiscoveredEmitLng = _deviceLng;
      return;
    }
    final drift = haversineDistance(
      _lastDiscoveredEmitLat!,
      _lastDiscoveredEmitLng!,
      _deviceLat!,
      _deviceLng!,
    );
    if (drift < kDiscoveredDistanceEmitMeters) return;

    _lastDiscoveredEmitLat = _deviceLat;
    _lastDiscoveredEmitLng = _deviceLng;
    _emitDiscoveredPois();
  }

  // ── Tier C: proximity refresh (network + top-N ranked replacement) ───────

  /// Called each accuracy-poll tick once the initial placement has finished.
  ///
  /// When the device has drifted more than [kProximityRefreshMeters] from the
  /// last placement anchor, re-evaluates [_activePois] against
  /// [kMaxBeaconRenderMeters]: removes beacons that are now too far, adds
  /// newly-nearby POIs from [NearbyPoiService] (cache-only path stays free).
  /// VPS-resolved anchors that remain in range are never disturbed.
  Future<void> _maybeRefreshProximityBeacons() async {
    if (!_beaconPlaced || _refreshingProximity) return;
    // Don't race with an in-flight category-filter pass — both paths mutate
    // _activePois and _allDiscoveredPois.
    if (_applyingFilter) return;
    if (_controller == null) return;
    if (_deviceLat == null || _deviceLng == null) return;
    if (_lastPlacementLat == null || _lastPlacementLng == null) return;

    final drift = haversineDistance(
      _lastPlacementLat!,
      _lastPlacementLng!,
      _deviceLat!,
      _deviceLng!,
    );
    if (drift < kProximityRefreshMeters) return;

    _refreshingProximity = true;
    try {
      var discoveredChanged = false;

      // 1. Refresh the discovered-POI cache for this location. Tier A has
      //    already evicted anchors beyond the render cutoff on recent ticks;
      //    this pass is about keeping _allDiscoveredPois fresh for the top-N
      //    diff below and for the Nearby Places sheet.
      if (getIt.isRegistered<NearbyPoiService>()) {
        try {
          final pois = await getIt<NearbyPoiService>().fetchAround(
            lat: _deviceLat!,
            lng: _deviceLng!,
          );
          for (final poi in pois) {
            _allDiscoveredPois[poi.placeId] = poi;
            discoveredChanged = true;
          }

          // Prune discovered entries that have fallen outside the Places
          // fetch radius so the sheet doesn't carry stale results from a
          // previous block after the user has walked away.
          final sheetRadiusM = NearbyPoiService.defaultRadiusMeters.toDouble();
          final stale = _allDiscoveredPois.entries
              .where((e) {
                final d = haversineDistance(
                  _deviceLat!,
                  _deviceLng!,
                  e.value.lat,
                  e.value.lng,
                );
                return d > sheetRadiusM;
              })
              .map((e) => e.key)
              .toList(growable: false);
          for (final id in stale) {
            _allDiscoveredPois.remove(id);
            discoveredChanged = true;
          }
        } catch (e) {
          debugPrint('[AR] proximity fetchAround failed (non-fatal): $e');
        }
      }

      // 2. Compute the target top-N set: every discovered POI within the
      //    render cutoff whose category is currently enabled, sorted by
      //    ascending distance and capped at kMaxActiveBeacons. This is the
      //    canonical list of what the AR scene SHOULD display given the
      //    user's current position.
      final target = _allDiscoveredPois.values
          .where((p) => _activeCategories.contains(p.category))
          .where((p) {
            final d = haversineDistance(
              _deviceLat!,
              _deviceLng!,
              p.lat,
              p.lng,
            );
            return d <= kMaxBeaconRenderMeters;
          })
          .toList(growable: false)
        ..sort((a, b) {
          final da = haversineDistance(
            _deviceLat!,
            _deviceLng!,
            a.lat,
            a.lng,
          );
          final db = haversineDistance(
            _deviceLat!,
            _deviceLng!,
            b.lat,
            b.lng,
          );
          return da.compareTo(db);
        });
      final targetIds = <String>{
        for (final p in target.take(kMaxActiveBeacons)) p.placeId,
      };

      // 3. Remove anchors that fell out of the top-N — either because they
      //    drifted beyond the cutoff, their category was disabled, or a
      //    closer POI displaced them. This is the ranked-replacement step
      //    that was missing from the old implementation.
      var removed = 0;
      final toRemove = _activePois.keys
          .where((id) => !targetIds.contains(id))
          .toList(growable: false);
      for (final id in toRemove) {
        try {
          await _controller!.removeAnchor(id);
          _activePois.remove(id);
          removed++;
        } catch (e) {
          debugPrint('[AR] proximity removeAnchor($id) non-fatal: $e');
        }
      }

      // 4. Place anchors for target entries we aren't already rendering.
      var added = 0;
      for (final poi in target.take(kMaxActiveBeacons)) {
        if (_activePois.containsKey(poi.placeId)) continue;
        try {
          final result = await _controller!.placeTerrainAnchor(
            placeId: poi.placeId,
            latitude: poi.lat,
            longitude: poi.lng,
            name: poi.name,
            colorHex: poi.category.colorHex,
            iconCodePoint: poi.category.icon.codePoint,
            iconFontFamily: poi.category.icon.fontFamily,
          );
          _activePois[result.anchorId] = poi;
          added++;
        } catch (e) {
          debugPrint(
            '[AR] proximity placeTerrainAnchor (${poi.placeId}) failed: $e',
          );
        }
      }

      _lastPlacementLat = _deviceLat;
      _lastPlacementLng = _deviceLng;

      if (removed > 0 || added > 0) {
        debugPrint(
          '[AR] 🔄 proximity refresh: +$added / -$removed  '
          'drift=${drift.toStringAsFixed(0)} m  '
          'active=${_activePois.length}',
        );
        _emitAnchorUpdate();
        _emitActivePois();
      }
      if (discoveredChanged) {
        _emitDiscoveredPois();
      }
    } finally {
      _refreshingProximity = false;
    }
  }

  // ── Anchor update emission ────────────────────────────────────────────────────

  void _emitAnchorUpdate() {
    if (_anchorUpdateController.isClosed) return;
    if (!_beaconPlaced) {
      _anchorUpdateController.add(const []);
      return;
    }
    _anchorUpdateController.add([
      for (final id in _activePois.keys) ArAnchorInfo(id: id, isActive: true),
    ]);
  }

  /// Pushes the current [_activePois] snapshot onto [activePoisStream]. Called
  /// from every code path that mutates the map (placement, proximity refresh,
  /// filter toggles, clear / pause / dispose) so listeners never drift.
  void _emitActivePois() {
    if (_activePoisController.isClosed) return;
    _activePoisController.add(List.unmodifiable(_activePois.values));
  }

  /// Pushes the current [_allDiscoveredPois] snapshot onto
  /// [discoveredPoisStream]. Called from every path that mutates the map
  /// (placement, proximity refresh, clear / pause / dispose). Each entry's
  /// `distanceKm` is recomputed from the current device position so UI rows
  /// show a live distance without the sheet having to do it itself.
  void _emitDiscoveredPois() {
    if (_discoveredPoisController.isClosed) return;
    final lat = _deviceLat;
    final lng = _deviceLng;
    final snapshot = _allDiscoveredPois.values
        .map((p) {
          if (lat == null || lng == null) return p;
          final km = haversineDistance(lat, lng, p.lat, p.lng) / 1000.0;
          return ArPoi(
            placeId: p.placeId,
            name: p.name,
            lat: p.lat,
            lng: p.lng,
            rating: p.rating,
            userRatingsTotal: p.userRatingsTotal,
            openNow: p.openNow,
            types: p.types,
            priceLevel: p.priceLevel,
            distanceKm: km,
            openingWeekdayText: p.openingWeekdayText,
          );
        })
        .toList(growable: false);
    _discoveredPoisController.add(List.unmodifiable(snapshot));
  }

  // ── Category filter (single source of truth) ──────────────────────────────

  /// Applies the given set of enabled [PlaceCategory] pillars to the live AR
  /// scene:
  ///   • removes every anchor whose POI category is no longer enabled,
  ///   • re-spawns anchors for POIs in [_allDiscoveredPois] whose category
  ///     just came back on and that are still within render range,
  ///   • emits a fresh snapshot on [activePoisStream].
  ///
  /// Safe to call before the session is ready — the filter state is stored
  /// and reapplied during the next [_placeRealWorldBeacons] / proximity pass.
  Future<void> applyCategoryFilter(Set<PlaceCategory> enabled) async {
    // Always commit the new filter set immediately so that any concurrent
    // placement pass (running while this call is in flight) sees the latest
    // desired state.
    _activeCategories = {...enabled};

    if (_controller == null) {
      _emitActivePois();
      return;
    }

    // Guard: if a previous apply is still awaiting native calls, the state
    // above is already updated — bail out rather than running two concurrent
    // passes that would both mutate _activePois and risk
    // ConcurrentModificationError.
    if (_applyingFilter) {
      _emitActivePois();
      return;
    }
    _applyingFilter = true;

    try {
      // 1. Drop anchors whose category is now disabled.
      //    Snapshot the keys first so we don't iterate a live map while
      //    awaiting removeAnchor (the accuracy-poll timer can fire between
      //    awaits and mutate _activePois).
      final toRemove = _activePois.entries
          .where((e) => !_activeCategories.contains(e.value.category))
          .map((e) => e.key)
          .toList(growable: false);

      for (final id in toRemove) {
        try {
          await _controller!.removeAnchor(id);
        } catch (e) {
          debugPrint(
            '[AR] applyCategoryFilter removeAnchor($id) non-fatal: $e',
          );
        }
        _activePois.remove(id);
      }

      // 2. Re-spawn anchors for enabled categories we've already discovered.
      //    Snapshot _allDiscoveredPois.values so a concurrent proximity refresh
      //    cannot modify the map while we are iterating it (Dart's Map.values
      //    is a lazy view — safe to snapshot, not safe to await inside).
      //    Sort by distance so the top-N cap keeps the closest anchors when
      //    toggling a category back on in a dense area.
      if (_deviceLat != null && _deviceLng != null) {
        final discovered = _allDiscoveredPois.values.toList(growable: false)
          ..sort((a, b) {
            final da = haversineDistance(
              _deviceLat!,
              _deviceLng!,
              a.lat,
              a.lng,
            );
            final db = haversineDistance(
              _deviceLat!,
              _deviceLng!,
              b.lat,
              b.lng,
            );
            return da.compareTo(db);
          });
        for (final poi in discovered) {
          if (_activePois.containsKey(poi.placeId)) continue;
          if (!_activeCategories.contains(poi.category)) continue;
          if (_activePois.length >= kMaxActiveBeacons) break;
          final d = haversineDistance(
            _deviceLat!,
            _deviceLng!,
            poi.lat,
            poi.lng,
          );
          if (d > kMaxBeaconRenderMeters) continue;
          try {
            final result = await _controller!.placeTerrainAnchor(
              placeId: poi.placeId,
              latitude: poi.lat,
              longitude: poi.lng,
              name: poi.name,
              colorHex: poi.category.colorHex,
              iconCodePoint: poi.category.icon.codePoint,
              iconFontFamily: poi.category.icon.fontFamily,
            );
            _activePois[result.anchorId] = poi;
          } catch (e) {
            debugPrint(
              '[AR] applyCategoryFilter placeTerrainAnchor '
              '(${poi.placeId}) failed: $e',
            );
          }
        }
      }
    } finally {
      _applyingFilter = false;
    }

    debugPrint(
      '[AR] 🎛 applyCategoryFilter  enabled=${_activeCategories.length}  '
      'active=${_activePois.length}  discovered=${_allDiscoveredPois.length}',
    );
    _emitAnchorUpdate();
    _emitActivePois();
  }

  /// Synthetically dispatches a node-tap event for the given [placeId], as if
  /// the user had touched the 3D sphere. Lets UI surfaces outside the AR view
  /// (e.g. Nearby Places list rows) share the exact same tap pipeline that
  /// MainCompanionScreen / ArExperiencePage already wire up to [nodeTaps].
  void simulateNodeTap(String placeId) {
    if (_nodeTapController.isClosed) return;
    debugPrint('[AR] simulateNodeTap → $placeId');
    _nodeTapController.add(placeId);
  }

  // ── External hooks ────────────────────────────────────────────────────────────

  /// Called by [ArPowerSaverWrapper] to pause / resume tracking.
  ///
  /// When [state] == 'paused', [isReadyForNodePlacement] returns false so the
  /// accuracy poll won't attempt to place the beacon while the camera is idle.
  void updateTrackingState(String state, {String? failureReason}) {
    _trackingState = state;
    debugPrint('[AR] trackingState → $state');
  }

  // ── Thermal throttling ────────────────────────────────────────────────────────

  bool _isThermalThrottled = false;

  /// Called by [ArPowerSaverWrapper.onThermalThrottle] when frame-drop
  /// detection signals the device is under thermal pressure.
  ///
  /// When throttled:
  ///   • the accuracy poll interval doubles to ~60 ms (halves channel traffic),
  ///   • occlusion is disabled on the native side to reduce GPU load,
  ///   • [kArThrottledFps] is communicated so callers can cap ARKit frame rate.
  void setThermalThrottle(bool throttled) {
    if (_isThermalThrottled == throttled) return;
    _isThermalThrottled = throttled;
    debugPrint('[AR] setThermalThrottle → $throttled');

    if (_controller == null) return;
    if (throttled) {
      // Restart the poll timer at 2× interval (~15 Hz instead of ~30 Hz).
      _accuracyPollTimer?.cancel();
      _accuracyPollTimer = Timer.periodic(
        kAccuracyPollInterval * 2,
        (_) => _pollGeospatialAccuracy(),
      );
      // Disable depth occlusion to relieve GPU pressure.
      _controller!.setSceneDepthOcclusion(false).ignore();
    } else {
      // Restore normal poll rate.
      _accuracyPollTimer?.cancel();
      _accuracyPollTimer = Timer.periodic(
        kAccuracyPollInterval,
        (_) => _pollGeospatialAccuracy(),
      );
      // Re-enable depth occlusion if the device supports it.
      if (_sceneDepthSupported) {
        _controller!.setSceneDepthOcclusion(true).ignore();
      }
    }
  }

  // ── Debug helpers ─────────────────────────────────────────────────────────────

  /// Removes the placed beacon from the native scene and resets placement state,
  /// allowing the accuracy-poll cycle to re-trigger beacon placement automatically.
  ///
  /// The ARKit session itself keeps running — only the beacon node is removed.
  ///
  /// [Master Rule §4 — Graceful Failures] wrapped in try-catch; non-fatal.
  Future<void> clearAnchors() async {
    if (!_isInitialized || _controller == null) {
      debugPrint('[AR] clearAnchors: session not ready — skipped');
      return;
    }

    final ids = _activePois.keys.toList(growable: false);

    for (final id in ids) {
      try {
        await _controller!.removeAnchor(id);
      } catch (e) {
        // RemoveAnchor may throw if the anchor was never placed natively.
        debugPrint('[AR] clearAnchors: removeAnchor($id) non-fatal: $e');
      }
    }
    _activePois.clear();
    _beaconPlaced = false;
    _placingBeacon = false;
    _placementHAcc = double.infinity;
    _lastPlacementLat = null;
    _lastPlacementLng = null;
    _lastDiscoveredEmitLat = null;
    _lastDiscoveredEmitLng = null;
    _emitAnchorUpdate();
    _emitActivePois();
    debugPrint(
      '[AR] clearAnchors: ${ids.length} beacon(s) cleared — awaiting re-placement',
    );
  }

  /// Resets all beacon / placement state **without** restarting the native
  /// ARKit session, then immediately re-polls accuracy to re-trigger placement.
  ///
  /// Use this from the debug HUD to test the full placement flow without
  /// tearing down the camera session.
  Future<void> debugResetPlacementState() async {
    _beaconPlaced = false;
    _placingBeacon = false;
    _placementHAcc = double.infinity;
    _emitAnchorUpdate();
    debugPrint('[AR] debugResetPlacementState: re-polling accuracy...');
    await _pollGeospatialAccuracy();
  }

  Future<void> setSceneDepthOcclusion(bool enabled) async {
    if (_controller == null) return;
    await _controller!.setSceneDepthOcclusion(enabled);
  }

  /// Forwards the feature-point debug toggle to the injected controller,
  /// keeping the service-owned singleton as the single source of channel
  /// traffic.
  Future<void> setShowFeaturePoints(bool enabled) async {
    if (_controller == null) return;
    await _controller!.setShowFeaturePoints(enabled);
  }

  // ── Pause ─────────────────────────────────────────────────────────────────────

  /// Stops polling and releases the controller reference.
  ///
  /// Streams are left open so re-attaching a new controller via
  /// [onControllerReady] resumes without rebuilding subscribers.
  Future<void> pause() async {
    _accuracyPollTimer?.cancel();
    _accuracyPollTimer = null;
    _vpsStatusSub?.cancel();
    _vpsStatusSub = null;
    _nativeNodeTapSub?.cancel();
    _nativeNodeTapSub = null;
    _controller?.dispose();
    _controller = null;

    _isInitialized = false;
    _trackingState = 'notAvailable';
    _confidence = GeospatialConfidence.none;
    _vpsAvailability = VpsAvailability.unknown;
    _earthState = 'Disabled';
    _sceneDepthSupported = false;
    _beaconPlaced = false;
    _placingBeacon = false;
    _discoveryStarted = false;
    _placementHAcc = double.infinity;
    _lastPlacementLat = null;
    _lastPlacementLng = null;
    _lastDiscoveredEmitLat = null;
    _lastDiscoveredEmitLng = null;
    _refreshingProximity = false;
    _lastRerouteCheckLat = null;
    _lastRerouteCheckLng = null;
    _rerouteInProgress = false;
    _activePois.clear();
    // Intentionally keep [_allDiscoveredPois] populated across camera toggles
    // so the Nearby Places sheet can still surface the last-known 500 m set
    // when the user closes the camera. The map is cleared on full teardown
    // (dispose) and on the next [onControllerReady] bring-up.
    _emitActivePois();

    debugPrint('[AR] Session paused');
  }

  // ── Active route / rerouting ──────────────────────────────────────────────────

  /// Register the current navigation route so the service can monitor whether
  /// the user drifts off the path.
  ///
  /// [polylineLatLngs] is a flat list of alternating lat/lng values: every even
  /// index is latitude, every odd index is longitude — matching what
  /// [google_maps_flutter]'s `LatLng` list looks like when serialised simply.
  /// Pass an empty list to stop reroute monitoring without clearing the callback.
  ///
  /// [onRerouteRequested] is called (once per reroute event, not on every poll
  /// tick) with the user's current position when drift exceeds
  /// [_kRerouteThresholdMeters].  The caller should fetch a new route and call
  /// [setActiveRoute] again with the updated polyline.
  void setActiveRoute({
    required List<double> polylineLatLngs,
    required void Function(double originLat, double originLng) onRerouteRequested,
  }) {
    final points = <_GeoPoint>[];
    for (var i = 0; i + 1 < polylineLatLngs.length; i += 2) {
      points.add(_GeoPoint(polylineLatLngs[i], polylineLatLngs[i + 1]));
    }
    _activeRoutePoints = points.isEmpty ? null : points;
    _onRerouteRequested = onRerouteRequested;
    _lastRerouteCheckLat = null;
    _lastRerouteCheckLng = null;
    _rerouteInProgress = false;
    debugPrint('[AR] setActiveRoute: ${points.length} polyline points');
  }

  /// Stop reroute monitoring (e.g. when the user cancels navigation).
  void clearActiveRoute() {
    _activeRoutePoints = null;
    _onRerouteRequested = null;
    _lastRerouteCheckLat = null;
    _lastRerouteCheckLng = null;
    _rerouteInProgress = false;
  }

  /// Checks the user's distance to the active polyline every
  /// [_kRerouteCheckMeters] of movement and fires [_onRerouteRequested] if
  /// they are more than [_kRerouteThresholdMeters] away.
  ///
  /// Uses a fast equirectangular projection for point-to-segment distance
  /// (accurate to within ~0.1 % for city-scale segments).  Called from
  /// [_pollGeospatialAccuracy] on every tick; the distance gate keeps the CPU
  /// cost negligible when the user is stationary.
  void _maybeReroute() {
    if (_rerouteInProgress) return;
    final points = _activeRoutePoints;
    if (points == null || points.length < 2) return;
    if (_deviceLat == null || _deviceLng == null) return;
    final lat = _deviceLat!;
    final lng = _deviceLng!;

    // Gate: only run the check every ~5 m of movement.
    if (_lastRerouteCheckLat != null && _lastRerouteCheckLng != null) {
      final moved = haversineDistance(
        _lastRerouteCheckLat!, _lastRerouteCheckLng!, lat, lng,
      );
      if (moved < _kRerouteCheckMeters) return;
    }
    _lastRerouteCheckLat = lat;
    _lastRerouteCheckLng = lng;

    // Equirectangular projection centred on the user (accurate for city scale).
    final cosLat = math.cos(lat * math.pi / 180.0);
    double px(double pLng) => (pLng - lng) * cosLat;
    double py(double pLat) => pLat - lat;

    var bestDistSq = double.infinity;
    for (var i = 0; i < points.length - 1; i++) {
      final ax = px(points[i].lng);
      final ay = py(points[i].lat);
      final bx = px(points[i + 1].lng);
      final by = py(points[i + 1].lat);
      final dx = bx - ax;
      final dy = by - ay;
      final lenSq = dx * dx + dy * dy;
      var t = lenSq == 0.0 ? 0.0 : -(ax * dx + ay * dy) / lenSq;
      if (t < 0.0) t = 0.0;
      if (t > 1.0) t = 1.0;
      final cx = ax + dx * t;
      final cy = ay + dy * t;
      final dSq = cx * cx + cy * cy;
      if (dSq < bestDistSq) bestDistSq = dSq;
    }

    // Convert degree-space distance to metres: 1° latitude ≈ 111 320 m.
    final distMeters = math.sqrt(bestDistSq) * 111320.0;
    if (distMeters > _kRerouteThresholdMeters) {
      _rerouteInProgress = true;
      debugPrint(
        '[AR] Reroute triggered — ${distMeters.toStringAsFixed(0)} m off route',
      );
      _onRerouteRequested?.call(lat, lng);
    }
  }

  // ── Dispose ───────────────────────────────────────────────────────────────────

  Future<void> dispose() async {
    if (_isDisposed) return;
    _isDisposed = true;
    _accuracyPollTimer?.cancel();
    _vpsStatusSub?.cancel();
    _nativeNodeTapSub?.cancel();
    _controller?.dispose();
    _isInitialized = false;

    await _confidenceController.close();
    await _nodeTapController.close();
    await _planeTapController.close();
    await _firstAnchorController.close();
    await _anchorUpdateController.close();
    await _locationController.close();
    await _vpsBlockController.close();
    await _activePoisController.close();
    await _discoveredPoisController.close();
  }
}

// Minimal lat/lng pair used for reroute polyline storage — avoids importing
// a heavy map package into this service layer.
class _GeoPoint {
  const _GeoPoint(this.lat, this.lng);
  final double lat;
  final double lng;
}
