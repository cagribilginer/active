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

import 'package:flutter/foundation.dart';

import 'package:active/core/constants/ar_constants.dart';
import 'package:active/core/di/service_locator.dart';
import 'package:active/features/ar_experience/data/services/ar_geospatial_controller.dart';
import 'package:active/features/ar_experience/data/services/nearby_poi_service.dart';
import 'package:active/features/ar_experience/data/services/poi_cache.dart';
import 'package:active/features/ar_experience/data/services/poi_service.dart';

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
  // ── Target POI (home-test fallback) ─────────────────────────────────────────
  static const double _kMutluLat = 41.08467562554491;
  static const double _kMutluLng = 29.00239606279868;
  static const String _kMutluId = 'poi_mutlu_mini_market';

  // ── Controller (injected when UiKitView is ready) ────────────────────────────
  ARGeospatialController? _controller;

  // ── Real-world POIs placed in the current session, keyed by Place ID. ──────
  // Populated when [_placeBeacon] runs in real-world mode and consumed by the
  // tap handler so the UI can show the correct POI for each tapped sphere.
  final Map<String, ArPoi> _activePois = {};
  Map<String, ArPoi> get activePois => Map.unmodifiable(_activePois);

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
  bool _isInitialized = false;
  bool _beaconPlaced = false;
  bool _placingBeacon = false;
  String _trackingState = 'notAvailable';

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

  GeospatialConfidence _confidence = GeospatialConfidence.none;
  GeospatialConfidence get confidence => _confidence;

  // ── VPS state ───────────────────────────────────────────────────────────────
  VpsAvailability _vpsAvailability = VpsAvailability.unknown;
  VpsAvailability get vpsAvailability => _vpsAvailability;

  String _earthState = 'Disabled';
  String get earthState => _earthState;

  // ── LiDAR SceneDepth capability ──────────────────────────────────────────
  //
  // Populated from the native accuracy-poll response. True only when the
  // running ARConfiguration accepted `.smoothedSceneDepth` (iPhone 12 Pro
  // class hardware and later). UI should gate the occlusion toggle on this
  // so the switch doesn't appear on non-LiDAR devices.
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
    _placementHAcc = double.infinity;
    _lastPlacementLat = null;
    _lastPlacementLng = null;
    _refreshingProximity = false;
    _activePois.clear();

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

    // Start ARKit session. In home-test / local mode skip the 10-s VPS
    // pre-session timer so it never fires the "unavailable" block event.
    await controller.initSession(skipVpsCheck: kHomeTestMode).catchError((
      dynamic e,
    ) {
      debugPrint('[AR] initSession (non-fatal): $e');
    });

    // In local-test mode, spawn a billboard sphere in front of the camera.
    if (kHomeTestMode) {
      await controller.spawnLocalSphere().catchError((dynamic e) {
        debugPrint('[AR] spawnLocalSphere (non-fatal): $e');
      });
    }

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
    if (!_isInitialized || _controller == null) return;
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

      // ── Home Test Mode: override with mock position ────────────────────────
      if (kHomeTestMode) {
        _deviceLat = kMockDeviceLat;
        _deviceLng = kMockDeviceLng;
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

      // Broadcast for ArPoiCompassOverlay.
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
      if (!_locationController.isClosed) _locationController.add(update);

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

      // Strict VPS block policy: unavailable always overrides accuracy/test mode.
      if (_vpsAvailability == VpsAvailability.unavailable &&
          _confidence != GeospatialConfidence.none) {
        _confidence = GeospatialConfidence.none;
        if (!_confidenceController.isClosed) {
          _confidenceController.add(_confidence);
        }
        debugPrint(
          '[AR] VPS unavailable: confidence forced to none '
          '(strict priority over HomeTestMode)',
        );
      }

      // ── Home Test Mode: bypass accuracy gate ──────────────────────────────
      if (kHomeTestMode &&
          _vpsAvailability != VpsAvailability.unavailable &&
          _confidence != GeospatialConfidence.ready) {
        _confidence = GeospatialConfidence.ready;
        if (!_confidenceController.isClosed) {
          _confidenceController.add(_confidence);
        }
        debugPrint(
          '[AR] HomeTestMode: confidence forced to ready '
          '(real hAcc=${hAcc.toStringAsFixed(1)} m)',
        );
      }

      // Gate: place geospatial beacon exactly once when accuracy is sufficient.
      // Disabled in home-test mode — the local sphere is spawned via
      // spawnLocalSphere() in onControllerReady instead.
      if (!kHomeTestMode &&
          _confidence.canPlaceBeacon &&
          !_beaconPlaced &&
          !_placingBeacon) {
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

      // Walk-around: refresh which POIs are in-range as the user moves.
      if (_beaconPlaced) {
        unawaited(_maybeRefreshProximityBeacons());
      }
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

  // ── Beacon placement ──────────────────────────────────────────────────────────

  /// Places one or more billboard anchors and lets the native scene render
  /// them.  Branches on [kHomeTestMode]:
  ///
  ///   • home-test → single ARGeoAnchor at the Mutlu Market mock coordinate
  ///     (kept for offline development).
  ///   • production → up to [NearbyPoiService.maxPois] real terrain anchors
  ///     resolved through Google Places + ARCore Geospatial.
  Future<void> _placeBeacon() async {
    if (_beaconPlaced || _placingBeacon || !isReadyForNodePlacement) return;
    if (_deviceLat == null || _deviceLng == null) return;
    if (_controller == null) return;

    _placingBeacon = true;
    try {
      if (kHomeTestMode) {
        await _placeMockBeacon();
      } else {
        await _placeRealWorldBeacons();
      }
    } catch (e) {
      debugPrint('[AR] _placeBeacon error: $e');
    } finally {
      _placingBeacon = false;
    }
  }

  /// Mock path: drops a single ARGeoAnchor at the Mutlu Market coordinate so
  /// the home-test scenario keeps working without any Places traffic.
  Future<void> _placeMockBeacon() async {
    final distance = haversineDistance(
      _deviceLat!,
      _deviceLng!,
      _kMutluLat,
      _kMutluLng,
    );

    final result = await _controller!.placeAnchor(
      latitude: _kMutluLat,
      longitude: _kMutluLng,
      altitude: null, // terrain-relative
    );

    _beaconPlaced = true;
    _placementHAcc = _horizontalAccuracy;
    debugPrint(
      '[AR] ✅ Mock beacon placed  '
      'dist=${distance.toStringAsFixed(1)} m  '
      'hAcc=${_horizontalAccuracy.toStringAsFixed(1)} m  '
      'anchor=${result.anchorId}',
    );

    _emitAnchorUpdate();
    if (!_firstAnchorController.isClosed) {
      _firstAnchorController.add(_kMutluId);
    }
  }

  /// Real-world path: queries [NearbyPoiService] for live POIs around the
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

    var placed = 0;
    var skipped = 0;
    String? firstId;
    for (final poi in pois) {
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
      try {
        final result = await _controller!.placeTerrainAnchor(
          placeId: poi.placeId,
          latitude: poi.lat,
          longitude: poi.lng,
          name: poi.name,
          colorHex: poi.category.colorHex,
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
        '(skipped=$skipped, fetched=${pois.length})',
      );
      return;
    }

    _beaconPlaced = true;
    _placementHAcc = _horizontalAccuracy;
    _lastPlacementLat = _deviceLat;
    _lastPlacementLng = _deviceLng;
    debugPrint(
      '[AR] ✅ Placed $placed/${pois.length} real-world terrain beacons  '
      '(skipped=$skipped, >${kMaxBeaconRenderMeters.toStringAsFixed(0)} m)  '
      'hAcc=${_horizontalAccuracy.toStringAsFixed(1)} m',
    );
    _emitAnchorUpdate();
    if (firstId != null && !_firstAnchorController.isClosed) {
      _firstAnchorController.add(firstId);
    }
  }

  // ── Proximity refresh ─────────────────────────────────────────────────────

  /// Called each accuracy-poll tick once the initial placement has finished.
  ///
  /// When the device has drifted more than [kProximityRefreshMeters] from the
  /// last placement anchor, re-evaluates [_activePois] against
  /// [kMaxBeaconRenderMeters]: removes beacons that are now too far, adds
  /// newly-nearby POIs from [NearbyPoiService] (cache-only path stays free).
  /// VPS-resolved anchors that remain in range are never disturbed.
  Future<void> _maybeRefreshProximityBeacons() async {
    if (kHomeTestMode) return;
    if (!_beaconPlaced || _refreshingProximity) return;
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
      // 1. Drop anchors that drifted beyond the render cutoff.
      var removed = 0;
      final toRemove = <String>[];
      _activePois.forEach((id, poi) {
        final d = haversineDistance(_deviceLat!, _deviceLng!, poi.lat, poi.lng);
        if (d > kMaxBeaconRenderMeters) toRemove.add(id);
      });
      for (final id in toRemove) {
        try {
          await _controller!.removeAnchor(id);
          _activePois.remove(id);
          removed++;
        } catch (e) {
          debugPrint('[AR] proximity removeAnchor($id) non-fatal: $e');
        }
      }

      // 2. Add newly-nearby POIs we aren't already tracking.
      var added = 0;
      if (getIt.isRegistered<NearbyPoiService>()) {
        try {
          final pois = await getIt<NearbyPoiService>().fetchAround(
            lat: _deviceLat!,
            lng: _deviceLng!,
          );
          for (final poi in pois) {
            if (_activePois.containsKey(poi.placeId)) continue;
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
              );
              _activePois[result.anchorId] = poi;
              added++;
            } catch (e) {
              debugPrint(
                '[AR] proximity placeTerrainAnchor (${poi.placeId}) failed: $e',
              );
            }
          }
        } catch (e) {
          debugPrint('[AR] proximity fetchAround failed (non-fatal): $e');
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
    if (_activePois.isNotEmpty) {
      _anchorUpdateController.add([
        for (final id in _activePois.keys) ArAnchorInfo(id: id, isActive: true),
      ]);
      return;
    }
    _anchorUpdateController.add(const [
      ArAnchorInfo(id: _kMutluId, isActive: true),
    ]);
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

    // Real-world session may have placed many; mock session places one.
    final ids = _activePois.isNotEmpty
        ? _activePois.keys.toList(growable: false)
        : <String>[_kMutluId];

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
    _emitAnchorUpdate();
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

  // ── LiDAR occlusion toggle ──────────────────────────────────────────────────

  /// Forwards the runtime occlusion toggle to native. Exposed through the
  /// service so UI code can keep using the injected `_arSessionService`
  /// singleton instead of instantiating a fresh `ARGeospatialController`.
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
    _placementHAcc = double.infinity;
    _lastPlacementLat = null;
    _lastPlacementLng = null;
    _refreshingProximity = false;
    _activePois.clear();

    debugPrint('[AR] Session paused');
  }

  // ── Dispose ───────────────────────────────────────────────────────────────────

  Future<void> dispose() async {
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
  }
}
