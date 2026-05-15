import ARCoreGARSession
import ARCoreGeospatial
import ARKit
import CoreLocation
import CoreText
import CoreVideo
import Flutter
import Metal
import SceneKit
import UIKit

/// Flutter platform view that hosts an ARSCNView and owns the full
/// ARKit + GARSession (Geospatial) lifecycle.
///
/// Responsibilities:
///   • Owns ARSCNView — no view-hierarchy walking required.
///   • Initialises GARSession with geospatialMode = .enabled at construction.
///   • Feeds ARKit frames to GARSession at 10 Hz once the session starts.
///   • Exposes a MethodChannel ("com.ku.activeapp/ar_geospatial") so Flutter
///     can call initSession, placeAnchor, and removeAnchor.
///   • Renders each placed anchor as a billboard sphere via ARSCNViewDelegate.
class ARPlatformView: NSObject,
                      FlutterPlatformView,
                      ARSessionDelegate,
                      ARSCNViewDelegate,
                      CLLocationManagerDelegate {

  // MARK: - UI

  private let arSCNView: ARSCNView

  // MARK: - GARSession

  private var garSession: GARSession?
  private var arFrameTimer: Timer?
  private var frameCount = 0
  /// 60 Hz tick used to stride the LiDAR depth-texture rebuild down to ~10 Hz.
  private var depthFrameCounter = 0
  /// Counts depth-strides since the last `CVMetalTextureCacheFlush` call.
  private var depthCacheFlushTick = 0
  /// Stride counter for the render-loop-driven GARSession.update.
  private var garUpdateFrameCounter = 0

  // MARK: - Anchors

  /// Maps Flutter-issued UUID strings to the live ARAnchor in the session.
  private var anchorMap: [String: ARAnchor] = [:]

  /// Maps Place IDs to the live GARAnchor returned by ARCore terrain
  /// resolution.  Terrain anchors don't go through ARSCNViewDelegate, so we
  /// also keep a parallel map of the SceneKit nodes whose simdTransform we
  /// update each frame from `garFrame.anchors`.
  private var terrainAnchorMap:   [String: GARAnchor] = [:]
  private var terrainAnchorNodes: [String: SCNNode]   = [:]

  /// Cached child handles per POI so per-frame updates skip SceneKit lookups.
  /// `lastLodTier` lets us mutate child visibility only when the LOD bucket
  /// changes, avoiding SceneKit dirty-flag churn on every tick.
  private struct PoiNodes {
    let container: SCNNode
    weak var sphere: SCNNode?
    weak var label:  SCNNode?
    weak var icon:   SCNNode?
    var lastLodTier: Int = -1   // -1=unset, 0=full, 1=simplified, 2=hidden
  }
  private var terrainPoiNodes: [String: PoiNodes] = [:]

  /// Occlusion-shader materials kept per placeId so removal is O(1).
  /// `occlusionMaterialsCache` is the flattened list the per-frame uniform
  /// pump iterates — no `enumerateHierarchy` calls on the hot path.
  private var placeOcclusionMaterials: [String: [SCNMaterial]] = [:]
  private var occlusionMaterialsCache: [SCNMaterial] = []

  // MARK: - Channel

  private var methodChannel: FlutterMethodChannel?

  // MARK: - Location

  private let locationManager = CLLocationManager()
  private var latestLocation: CLLocation?
  private var latestHeading:  CLHeading?

  // MARK: - VPS availability

  /// Cached result from the last `checkVpsAvailability` call.
  private var vpsAvailability: String = "Unknown"

  // MARK: - 3D POI rendering

  /// Real-world radius of the crystal-ball sphere (metres).
  private static let kPoiSphereRadiusMeters: CGFloat = 0.5

  /// Vertical offset above the sphere centre where the billboard name label sits.
  private static let kLabelYOffsetMeters: Float = 0.9

  /// Distance (metres) beyond which the POI sphere scales up linearly to
  /// prevent far-field beacons from shrinking to sub-pixel dots.
  private static let kPoiPerspectiveClampMeters: Float = 40.0

  /// Hard culling radius — POIs beyond this are fully hidden.
  private static let kPoiVisibleRadiusMeters: Float = 120.0

  /// Mid-distance LOD threshold — beyond this the label/icon children are
  /// hidden but the sphere stays visible.
  private static let kPoiLodSimplifyMeters: Float = 60.0

  /// Frames between LiDAR depth-texture rebuilds. 6 ≈ 10 Hz at 60 fps.
  private static let kOcclusionUpdateStride: Int = 6

  /// Strides between explicit `CVMetalTextureCacheFlush` calls (~once a second).
  private static let kOcclusionFlushEveryNStrides: Int = 30

  /// Frames between `GARSession.update` calls when driven from the render loop.
  private static let kGarUpdateStride: Int = 6

  /// Sphere shell alpha — semi-transparent "crystal ball" effect.
  private static let kPoiSphereAlpha: CGFloat = 1.0

  // MARK: - LiDAR SceneDepth occlusion

  /// True when `.smoothedSceneDepth` was accepted by the running ARConfiguration.
  private var sceneDepthSupported: Bool = false

  /// Runtime enable/disable flag. Auto-enabled on LiDAR hardware.
  private var sceneDepthOcclusionEnabled: Bool = false

  private var depthTextureCache:    CVMetalTextureCache?
  private var currentDepthTextureRef: CVMetalTexture?
  private var depthMaterialProperty: SCNMaterialProperty?
  private var currentDisplayTransform: SCNMatrix4 = SCNMatrix4Identity

  // MARK: - Temporal depth filter state

  /// Metal device used to allocate the temporal EMA texture.
  private var metalDevice: MTLDevice?

  /// GPU-side filtered depth texture that replaces the raw LiDAR map for both
  /// shader occlusion sampling and CPU-side wall-snap depth probes.
  private var temporalDepthTexture: MTLTexture?

  /// CPU mirror of the EMA — read directly when sampling depth at an anchor's
  /// screen position to decide whether to snap (Section 3 of the plan).
  private var temporalDepthEMA: [Float] = []

  /// Per-pixel "this looks like a moving blob" counter. When a pixel's delta
  /// stays above `kTemporalDepthBlobDeltaMeters` for more than
  /// `kTemporalDepthBlobMaxFrames` we accept the change as a real depth
  /// transition and resume EMA updates.
  private var temporalDepthBlobFrames: [UInt8] = []

  /// True once `temporalDepthEMA` has at least one frame of data.
  private var temporalDepthInitialised: Bool = false

  // MARK: - Plane tracking + wall-snap state

  /// Vertical ARPlaneAnchors we've seen, keyed by anchor identifier.
  private var verticalPlanes: [UUID: ARPlaneAnchor] = [:]

  /// Persistent per-POI snap state — kept across frames so a snapped anchor
  /// stays put instead of yo-yo-ing back to its raw geospatial position.
  private struct AnchorSnapState {
    var snappedDelta: simd_float3 = .zero
    var targetDelta: simd_float3 = .zero
    var isSnapped: Bool = false
    var lastEvaluatedFrame: Int = 0
    var lerpStartTime: CFTimeInterval = 0
  }
  private var anchorSnapStates: [String: AnchorSnapState] = [:]

  /// Tracks when each vertical plane was first observed (for persistence filter).
  private var planeFirstSeenTime: [UUID: CFTimeInterval] = [:]

  /// Bias (metres) applied before comparing billboard depth vs LiDAR depth.
  /// Wide enough to absorb GPS/VPS horizontal placement error in dense urban
  /// areas so a beacon placed slightly behind its true wall isn't immediately
  /// clipped. 0.5 m accuracy → 1.0 m is a comfortable margin.
  private static let kOcclusionDepthBiasMeters: Float = 1.0

  /// LiDAR tops out ~5 m; cap at 8 m so far-field noise never clips a distant beacon.
  private static let kOcclusionMaxRangeMeters: Float = 8.0

  // MARK: - Smart-occlusion tunables (soft ghost, temporal filter, wall snap)

  /// Alpha multiplier applied to fragments occluded by real-world geometry.
  /// 0.0 == hard cull (legacy behaviour). ~0.25 keeps a translucent ghost so
  /// the user can still see the POI through trees/poles/people.
  private static let kOcclusionGhostAlpha: Float = 0.25

  /// Frame stride for the expensive per-anchor LiDAR/snap evaluation pass.
  /// 12 frames ≈ 5 Hz at 60 fps — matches the user-facing "every 10-15 frames"
  /// requirement and keeps battery cost negligible.
  private static let kOcclusionStateUpdateStride: Int = 12

  /// EMA blend factor for the temporal depth filter. Lower = stickier (better
  /// at ignoring transient blobs, slower to react to real depth changes).
  private static let kTemporalDepthEMAAlpha: Float = 0.15

  /// Per-pixel delta above which a new depth sample is treated as a potential
  /// moving blob and (temporarily) ignored by the EMA.
  private static let kTemporalDepthBlobDeltaMeters: Float = 0.6

  /// Number of consecutive "blob" frames after which we accept the new depth
  /// as a real persistent change (so static furniture rearranged in-scene
  /// is eventually adopted, not permanently masked).
  private static let kTemporalDepthBlobMaxFrames: UInt8 = 10

  /// Downsampled resolution of the temporal EMA depth texture. The raw LiDAR
  /// depth is ~256x192; 64x48 is plenty for occlusion + saves CPU/GPU work.
  private static let kTemporalDepthWidth:  Int = 64
  private static let kTemporalDepthHeight: Int = 48

  /// LiDAR-vs-anchor distance gap that triggers a wall snap (anchor sits this
  /// far behind a real surface, in metres).
  private static let kWallSnapThresholdMeters: Float = 0.5

  /// Distance to push the snapped anchor in front of the detected wall so it
  /// doesn't z-fight with the surface.
  private static let kWallSnapOffsetMeters: Float = 0.15

  /// Max distance from an anchor to a vertical plane that's still considered
  /// a valid snap target.
  private static let kWallSnapSearchRadiusMeters: Float = 4.0

  /// Max snap distance — anchor never moves more than this from its original
  /// geospatial position regardless of detected surfaces.
  private static let kWallSnapMaxDeltaMeters: Float = 2.5

  /// Camera safety zone — ignore LiDAR/plane surfaces closer than this to the
  /// camera (filters out passing cars, pedestrians, held objects).
  private static let kCameraSafetyZoneMeters: Float = 3.5

  /// Minimum seconds a vertical plane must persist before it qualifies as a
  /// snap target.
  private static let kPlaneMinPersistenceSeconds: CFTimeInterval = 2.0

  /// Duration (seconds) over which a snap delta lerps to its target position.
  private static let kSnapLerpDuration: CFTimeInterval = 0.5

  // MARK: - VPS pre-session check

  /// Timer that monitors earth tracking state after session init.
  /// If after 10 s the device has not localized, we emit `vpsStatusChanged`.
  private var vpsCheckTimer: Timer?
  private var vpsCheckElapsed: Int = 0
  /// Seconds to wait for earth-tracking before giving up on the pre-session
  /// check.  10 s was too short in slow-network / cold-start conditions;
  /// 30 s gives ARCore enough time to receive its first VPS network response.
  private static let vpsCheckTimeoutSeconds = 30

  // MARK: - Watchdog & recovery

  /// 1 Hz watchdog evaluating Geospatial init / localization progress.
  private var watchdogTimer: Timer?
  private var watchdogInitElapsed: Int = 0
  private var watchdogLocalizedElapsed: Int = 0
  private var lastHorizontalAccuracy: Double = 0
  private var hAccStableTicks: Int = 0
  private var softResetInProgress: Bool = false
  private var backgroundedAt: Date?
  private var observersRegistered: Bool = false
  private var lastInitArgs: [String: Any]?

  private static let kWatchdogInitTimeoutSeconds          = 10
  private static let kWatchdogLocalizedNoAnchorSeconds    = 5
  private static let kHAccStableDeltaMeters: Double       = 1.0
  private static let kHAccStableTicksRequired: Int        = 3
  private static let kForegroundStaleSeconds: TimeInterval = 30.0

  // MARK: - Placement retry queue

  /// Record of a Flutter-issued placement that may be replayed across a soft
  /// reset. Persists until the anchor is successfully submitted to ARKit /
  /// ARCore or explicitly removed via `removeAnchor`.
  private struct PlacementRecord {
    let placeId: String
    let kind: Kind
    let lat: Double
    let lng: Double
    let altitude: Double?
    let altitudeAboveTerrain: Double
    let displayName: String?
    let tintHex: String?
    let iconCodePoint: Int?
    let iconFontFamily: String?
    var attempts: Int
    var lastAttempt: Date?

    enum Kind { case terrain, geoAnchor }
  }
  private var pendingPlacements: [PlacementRecord] = []
  private var placementRecords:  [String: PlacementRecord] = [:]
  private var retryTimer: Timer?
  private var lastSkipReason: String = ""

  private static let kRetryIntervalSeconds: TimeInterval   = 2.0
  private static let kMinHorizontalAccuracyMeters: Double  = 5.0

  // MARK: - Init

  init(frame: CGRect, viewId: Int64, args: Any?, messenger: FlutterBinaryMessenger) {
    arSCNView = ARSCNView(frame: frame)
    super.init()

    // Register Material Icons before anything that calls makeGlyphImage.
    // UIAppFonts can silently fail when Xcode copies the .otf to the bundle
    // root (flat) while Info.plist declares "Fonts/MaterialIcons-Regular.otf"
    // (with a subdirectory prefix). CTFontManagerRegisterFontsForURL bypasses
    // that mismatch by locating and registering the file directly.
    ARPlatformView.registerMaterialIconsFont()
    setupARSCNView()
    setupLocationManager()
    setupGARSession()
    setupMethodChannel(messenger: messenger)
    registerLifecycleObservers()
    verifyBundledFonts()
  }

  deinit {
    unregisterLifecycleObservers()
    clearPersistedPlacements()
    teardownSession()
    locationManager.stopUpdatingLocation()
    locationManager.stopUpdatingHeading()
    locationManager.delegate = nil
    methodChannel?.setMethodCallHandler(nil)
    methodChannel = nil
    arSCNView.delegate = nil
    arSCNView.session.delegate = nil
  }

  // MARK: - Lifecycle observers

  private func registerLifecycleObservers() {
    guard !observersRegistered else { return }
    observersRegistered = true
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(appDidEnterBackground),
      name: UIApplication.didEnterBackgroundNotification,
      object: nil
    )
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(appWillEnterForeground),
      name: UIApplication.willEnterForegroundNotification,
      object: nil
    )
  }

  private func unregisterLifecycleObservers() {
    guard observersRegistered else { return }
    observersRegistered = false
    NotificationCenter.default.removeObserver(
      self, name: UIApplication.didEnterBackgroundNotification, object: nil
    )
    NotificationCenter.default.removeObserver(
      self, name: UIApplication.willEnterForegroundNotification, object: nil
    )
  }

  @objc private func appDidEnterBackground() {
    backgroundedAt = Date()
    watchdogTimer?.invalidate()
    watchdogTimer = nil
    print("[ARPlatformView][Watchdog] App backgrounded — watchdog paused")
  }

  @objc private func appWillEnterForeground() {
    print("[ARPlatformView][Watchdog] App foregrounded — running health check")
    performHealthCheck()
  }

  /// On foreground, decide whether the existing session is healthy enough to
  /// resume or whether a soft reset is required.
  private func performHealthCheck() {
    let backgroundedFor = backgroundedAt.map { Date().timeIntervalSince($0) } ?? 0
    backgroundedAt = nil

    var stale = false
    var reason = ""

    if garSession == nil {
      stale = true; reason = "garSession_nil"
    } else if backgroundedFor > Self.kForegroundStaleSeconds {
      stale = true; reason = "backgrounded_too_long(\(Int(backgroundedFor))s)"
    } else if let camera = arSCNView.session.currentFrame?.camera {
      switch camera.trackingState {
      case .notAvailable:
        stale = true; reason = "tracking_not_available"
      case .limited(let why):
        if case .relocalizing = why {
          stale = true; reason = "relocalizing"
        }
      default:
        break
      }
    } else {
      stale = true; reason = "no_current_frame"
    }

    if stale {
      print("[ARPlatformView][Watchdog] Health check failed (\(reason)) — soft reset")
      performSoftReset(reason: "foreground_stale:\(reason)")
    } else {
      print("[ARPlatformView][Watchdog] Health check passed — resuming watchdog")
      startWatchdog()
    }
  }

  // MARK: - Watchdog

  private func startWatchdog() {
    watchdogTimer?.invalidate()
    watchdogInitElapsed = 0
    watchdogLocalizedElapsed = 0
    hAccStableTicks = 0
    lastHorizontalAccuracy = 0

    watchdogTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] timer in
      guard let self else { timer.invalidate(); return }
      self.tickWatchdog()
    }
    print("[ARPlatformView][Watchdog] Started (initTimeout=\(Self.kWatchdogInitTimeoutSeconds)s, "
          + "localizedNoAnchorTimeout=\(Self.kWatchdogLocalizedNoAnchorSeconds)s)")
  }

  private func tickWatchdog() {
    guard !softResetInProgress else { return }

    var hAcc: Double = 0
    var earthEnabled = false
    var earthTracking = false

    if let garSess = garSession,
       let frame   = arSCNView.session.currentFrame {
      do {
        let garFrame = try garSess.update(frame)
        if let earth = garFrame.earth {
          earthEnabled  = (earth.earthState == .enabled)
          earthTracking = (earth.trackingState == .tracking)
          if let geo = earth.cameraGeospatialTransform {
            hAcc = geo.horizontalAccuracy
          }
        }
      } catch {
        // Non-fatal — fall through with default (not-tracking) values.
      }
    }

    // 1) Initialization timeout — earth never reached .enabled.
    if !earthEnabled {
      watchdogInitElapsed += 1
      if watchdogInitElapsed >= Self.kWatchdogInitTimeoutSeconds {
        print("[ARPlatformView][Watchdog] Init timeout — earth not enabled after "
              + "\(watchdogInitElapsed)s, forcing soft reset")
        performSoftReset(reason: "init_timeout")
      }
      return
    }
    watchdogInitElapsed = 0

    // 2) Localized but no anchors materializing — track hAcc stability.
    if hAcc > 0 {
      let delta = abs(hAcc - lastHorizontalAccuracy)
      if lastHorizontalAccuracy > 0, delta < Self.kHAccStableDeltaMeters {
        hAccStableTicks += 1
      } else {
        hAccStableTicks = 0
      }
      lastHorizontalAccuracy = hAcc

      let stable = hAccStableTicks >= Self.kHAccStableTicksRequired
      let hasPendingWork = !pendingPlacements.isEmpty
      let noAnchorsRendered = terrainAnchorMap.isEmpty && anchorMap.isEmpty
      if earthTracking, stable, hasPendingWork, noAnchorsRendered {
        watchdogLocalizedElapsed += 1
        if watchdogLocalizedElapsed >= Self.kWatchdogLocalizedNoAnchorSeconds {
          print("[ARPlatformView][Watchdog] Localized \(watchdogLocalizedElapsed)s with hAcc=\(hAcc)m "
                + "but no anchors rendered — forcing soft reset")
          performSoftReset(reason: "no_anchors_localized")
        }
      } else {
        watchdogLocalizedElapsed = 0
      }
    }
  }

  // MARK: - Soft reset

  /// Tears down + rebuilds the AR/GAR sessions while preserving the placement
  /// queue so all known anchors are replayed once accuracy recovers.
  private func performSoftReset(reason: String) {
    guard !softResetInProgress else { return }
    softResetInProgress = true
    lastSkipReason = "Reset: \(reason)"
    print("[ARPlatformView][Watchdog] performSoftReset reason=\(reason)")

    methodChannel?.invokeMethod("sessionReset", arguments: ["reason": reason])

    // Snapshot persisted placements + dump any in-flight runtime queue, then
    // re-enqueue every known record so the new session replays them.
    let toReplay = Array(placementRecords.values)
    pendingPlacements.removeAll()

    teardownSession()
    setupGARSession()
    runARConfig(skipVpsCheck: (lastInitArgs?["skipVpsCheck"] as? Bool) ?? false)

    pendingPlacements = toReplay
    if !pendingPlacements.isEmpty {
      startRetryTimer()
    }

    // Absorb back-to-back triggers (e.g. watchdog firing while we tear down).
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
      self?.softResetInProgress = false
    }
  }

  // MARK: - FlutterPlatformView

  func view() -> UIView { arSCNView }

  // MARK: - Setup helpers

  private func setupARSCNView() {
    arSCNView.delegate = self
    arSCNView.session.delegate = self
    arSCNView.automaticallyUpdatesLighting = true
    arSCNView.autoenablesDefaultLighting = true
    applyDepthRange()

    if let device = arSCNView.device ?? MTLCreateSystemDefaultDevice() {
      metalDevice = device
      var cache: CVMetalTextureCache?
      if CVMetalTextureCacheCreate(kCFAllocatorDefault, nil, device, nil, &cache) == kCVReturnSuccess {
        depthTextureCache = cache
      }
    }

    let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
    arSCNView.addGestureRecognizer(tap)
  }

  // MARK: - Tap handling

  @objc private func handleTap(_ gesture: UITapGestureRecognizer) {
    let location = gesture.location(in: arSCNView)
    let hits = arSCNView.hitTest(location, options: [
      SCNHitTestOption.firstFoundOnly: true,
      SCNHitTestOption.boundingBoxOnly: false,
    ])
    guard let hit = hits.first else { return }

    // Walk up to the first named ancestor so child geometry nodes resolve to
    // the named container node.
    var node: SCNNode? = hit.node
    while let n = node, (n.name == nil || n.name!.isEmpty) {
      node = n.parent
    }
    let nodeName = node?.name ?? "unknown"
    print("[ARPlatformView] 👆 Tapped node: \(nodeName)")
    methodChannel?.invokeMethod("nodeTapped", arguments: ["nodeId": nodeName])
  }

  private func setupLocationManager() {
    locationManager.delegate = self
    locationManager.desiredAccuracy = kCLLocationAccuracyBest
    locationManager.headingFilter = 1.0

    print("[ARPlatformView][VPS] Requesting location authorization")
    locationManager.requestWhenInUseAuthorization()

    if isLocationAuthorized(currentLocationAuthorizationStatus()) {
      locationManager.startUpdatingLocation()
      locationManager.startUpdatingHeading()
      print("[ARPlatformView][VPS] Location updates started (already authorized)")
    } else {
      print("[ARPlatformView][VPS] Waiting for location authorization before VPS checks")
    }
  }

  private func setupGARSession() {
    // CI injects the real key into `injectedValue` via ios/ci_scripts/ci_post_clone.sh.
    // The sentinel is split so the repo-wide sed pass does not rewrite it.
    let injectedValue = "AR_GEOSPATIAL_PLACEHOLDER"
    let placeholderSentinel = "AR_GEOSPATIAL" + "_PLACEHOLDER"

    let apiKey: String
    if injectedValue != placeholderSentinel && !injectedValue.isEmpty {
      apiKey = injectedValue
    } else if let dotEnvKey = IOSDotEnv.arGeospatialApiKey {
      apiKey = dotEnvKey
    } else {
      print("[ARPlatformView] ❌ AR_GEOSPATIAL_API_KEY missing (no CI injection or bundled .env) — GARSession not started")
      return
    }

    do {
      // Must match Xcode PRODUCT_BUNDLE_IDENTIFIER and the iOS app restriction
      // on the Google API key (e.g. com.ku.active). Use the host bundle, not a
      // hard-coded string, so CI / renames cannot drift from ARCore.
      let garBundleId = Bundle.main.bundleIdentifier ?? "com.ku.active"
      let session = try GARSession(apiKey: apiKey, bundleIdentifier: garBundleId)

      let config = GARSessionConfiguration()
      config.geospatialMode = .enabled          // critical — without this no VPS calls are made
      var configError: NSError?
      session.setConfiguration(config, error: &configError)

      if let err = configError {
        print("[ARPlatformView] ❌ GARSessionConfiguration failed: \(err.localizedDescription)")
        return
      }

      garSession = session
      print("[ARPlatformView] ✅ GARSession ready — geospatialMode = .enabled")
    } catch {
      print("[ARPlatformView] ❌ GARSession init failed: \(error.localizedDescription)")
    }
  }

  private func setupMethodChannel(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "com.ku.activeapp/ar_geospatial",
      binaryMessenger: messenger
    )
    channel.setMethodCallHandler { [weak self] call, result in
      DispatchQueue.main.async { self?.handle(call, result: result) }
    }
    methodChannel = channel
  }

  // MARK: - Font registration + availability check

  /// Registers MaterialIcons-Regular.otf via Core Text at process scope so that
  /// UIFont can resolve it by PostScript name for `makeGlyphImage`.
  ///
  /// UIAppFonts in Info.plist is unreliable when Xcode flattens the OTF to the
  /// bundle root (file reference, not folder reference): the plist entry
  /// "Fonts/MaterialIcons-Regular.otf" doesn't match the actual path
  /// "MaterialIcons-Regular.otf", so iOS silently skips registration.
  /// CTFontManagerRegisterFontsForURL finds the file directly and registers it.
  private static func registerMaterialIconsFont() {
    let resource = "MaterialIcons-Regular"
    let ext      = "otf"

    // Search the bundle root first (Xcode file-reference copy), then Fonts/.
    let url = Bundle.main.url(forResource: resource, withExtension: ext)
           ?? Bundle.main.url(forResource: resource, withExtension: ext, subdirectory: "Fonts")

    guard let fontURL = url else {
      print("[ARPlatformView] ❌ '\(resource).\(ext)' not found in bundle "
            + "(checked root and Fonts/) — icons will use fallback dot")
      return
    }

    var cfError: Unmanaged<CFError>?
    let registered = CTFontManagerRegisterFontsForURL(
      fontURL as CFURL, .process, &cfError
    )

    var errorDomain: String?
    var errorCode: CFIndex?
    var errorDescription: String?
    if let unmanagedError = cfError {
      let cfErr = unmanagedError.takeRetainedValue()
      errorDomain = CFErrorGetDomain(cfErr) as String
      errorCode = CFErrorGetCode(cfErr)
      errorDescription = CFErrorCopyDescription(cfErr) as String
    }

    if registered {
      let registeredPath = fontURL.path
      print("[ARPlatformView] ✅ CTFontManager registered '\(resource)' from \(registeredPath)")
    } else if errorDomain == (kCTFontManagerErrorDomain as String),
              errorCode == Int(CTFontManagerError.alreadyRegistered.rawValue) {
      print("[ARPlatformView] ℹ️ '\(resource)' already registered — skipping")
    } else {
      let description = errorDescription ?? "unknown error"
      print("[ARPlatformView] ⚠️ CTFontManager failed for '\(resource)': "
            + "\(description)")
    }
  }

  /// Verifies that the Material Icons font responds to UIFont lookups after
  /// `registerMaterialIconsFont()` has run.
  private func verifyBundledFonts() {
    let postScriptName = "MaterialIcons-Regular"
    if UIFont(name: postScriptName, size: 16) != nil {
      print("[ARPlatformView] ✅ UIFont('\(postScriptName)') resolves — icons will render correctly")
    } else if UIFont(name: "MaterialIcons", size: 16) != nil {
      print("[ARPlatformView] ✅ UIFont('MaterialIcons') resolves — icons will render correctly")
    } else {
      let materialFamilies = UIFont.familyNames.filter {
        $0.localizedCaseInsensitiveContains("material")
      }
      print("[ARPlatformView] ⚠️ UIFont cannot resolve MaterialIcons after CTFontManager registration. "
            + "Material families in registry: \(materialFamilies)")
    }
  }

  // MARK: - MethodChannel dispatch

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "initSession":             initSession(call: call, result: result)
    case "pauseSession":            pauseSession(result: result)
    case "pauseCamera":             pauseCamera(result: result)
    case "resumeCamera":            resumeCamera(result: result)
    case "placeAnchor":             placeAnchor(call: call, result: result)
    case "placeTerrainAnchor":      placeTerrainAnchor(call: call, result: result)
    case "removeAnchor":            removeAnchor(call: call, result: result)
    case "getGeospatialAccuracy":   getGeospatialAccuracy(result: result)
    case "checkVpsAvailability":    checkVpsAvailability(result: result)
    case "setShowFeaturePoints":    setShowFeaturePoints(call: call, result: result)
    case "setSceneDepthOcclusion":  setSceneDepthOcclusion(call: call, result: result)
    case "spawnLocalSphere":        spawnLocalSphere(result: result)
    default:                        result(FlutterMethodNotImplemented)
    }
  }

  // MARK: - pauseSession

  /// Stops ARKit/GAR session activity and camera capture while keeping the
  /// platform view alive for a fast next `initSession`. Unlike a watchdog
  /// soft reset, this is a user-driven stop, so we also drop the persisted
  /// placement queue.
  private func pauseSession(result: FlutterResult) {
    clearPersistedPlacements()
    teardownSession()
    result(nil)
  }

  // MARK: - pauseCamera (lightweight)

  /// Temporarily pauses the ARKit session without tearing it down.
  /// Used for power-saver mode when phone is tilted down.
  /// Stops camera capture and tracking, but keeps session state.
  private func pauseCamera(result: FlutterResult) {
    arSCNView.session.pause()
    result(nil)
  }

  // MARK: - resumeCamera (lightweight)

  /// Resumes a paused ARKit session.
  /// Restarts camera capture and tracking without full re-initialization.
  private func resumeCamera(result: FlutterResult) {
    // Re-run the existing ARKit configuration to resume
    if let config = arSCNView.session.configuration {
      arSCNView.session.run(config)
    }
    result(nil)
  }

  // MARK: - initSession

  private func initSession(call: FlutterMethodCall, result: FlutterResult) {
    let args         = call.arguments as? [String: Any]
    let skipVpsCheck = args?["skipVpsCheck"] as? Bool ?? false
    lastInitArgs = args ?? [:]

    teardownSession()
    setupGARSession()
    runARConfig(skipVpsCheck: skipVpsCheck)
    if !pendingPlacements.isEmpty { startRetryTimer() }
    result(nil)
  }

  /// Configures + runs the underlying ARKit configuration and kicks off the
  /// VPS pre-session check, frame feed, and watchdog. Extracted so soft
  /// resets can reuse the exact same setup without going through the Flutter
  /// MethodCall path.
  private func runARConfig(skipVpsCheck: Bool) {
    let config: ARConfiguration

    if #available(iOS 14.0, *), ARGeoTrackingConfiguration.isSupported {
      // VPS-backed geo-tracking — requires iPhone 12+ and cellular/internet.
      let geo = ARGeoTrackingConfiguration()
      geo.planeDetection = [.horizontal, .vertical]
      config = geo
      print("[ARPlatformView] Starting ARGeoTrackingConfiguration (VPS)")
    } else {
      // Gravity + compass fallback — all devices.
      let world = ARWorldTrackingConfiguration()
      world.worldAlignment = .gravityAndHeading
      world.planeDetection = [.horizontal, .vertical]
      config = world
      print("[ARPlatformView] Starting ARWorldTrackingConfiguration (gravity+heading fallback)")
    }

    let wantedSemantics: ARConfiguration.FrameSemantics = [.smoothedSceneDepth]
    if type(of: config).supportsFrameSemantics(wantedSemantics) {
      config.frameSemantics.insert(.smoothedSceneDepth)
      sceneDepthSupported = true
      sceneDepthOcclusionEnabled = true
    } else {
      sceneDepthSupported = false
      sceneDepthOcclusionEnabled = false
    }

    arSCNView.session.run(config, options: [.resetTracking, .removeExistingAnchors])
    startFrameFeedTimer()
    if !skipVpsCheck {
      startVpsPreSessionCheck()
    } else {
      print("[ARPlatformView] VPS pre-session check skipped (local test mode)")
    }
    startWatchdog()
  }

  // MARK: - Local test sphere

  /// Places a 3D POI sphere 1.5 m in front of the camera for local testing
  /// (no geospatial anchors required).  Retries every 300 ms until the ARKit
  /// camera node is available.
  private func spawnInitialSphere() {
    guard let pov = arSCNView.pointOfView else {
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
        self?.spawnInitialSphere()
      }
      return
    }

    // Remove any previously spawned local sphere before adding a new one.
    arSCNView.scene.rootNode
      .childNode(withName: "test_sphere", recursively: true)?
      .removeFromParentNode()

    let built = makePoiSphereNode(
      name: nil, tint: .cyan, iconCodePoint: nil, iconFontFamily: nil
    )
    let node = built.container
    node.name = "test_sphere"  // identifiable for removal on re-spawn
    let worldPos = pov.convertPosition(SCNVector3(0, 0, -1.5), to: nil)
    node.position = worldPos
    arSCNView.scene.rootNode.addChildNode(node)
    print("[ARPlatformView] ✅ Local test sphere spawned at \(worldPos)")
  }

  private func spawnLocalSphere(result: FlutterResult) {
    spawnInitialSphere()
    result(nil)
  }

  // MARK: - VPS pre-session availability monitor

  /// Starts a 1 Hz timer that:
  ///   1. Queries `garSession.checkVPSAvailability(at:)` at the current coordinate.
  ///   2. Inspects `garFrame.earth.trackingState` for localization progress.
  ///
  /// If after `vpsCheckTimeoutSeconds` the device is still not tracking
  /// (earth trackingState != .tracking or VPS returned unavailable), the method
  /// sends a `vpsStatusChanged` event to Flutter so the UI can block access.
  private func startVpsPreSessionCheck() {
    vpsCheckTimer?.invalidate()
    vpsCheckElapsed = 0

    vpsCheckTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] timer in
      guard let self else { timer.invalidate(); return }

      self.vpsCheckElapsed += 1

      let authStatus = self.currentLocationAuthorizationStatus()
      if !self.isLocationAuthorized(authStatus) {
        print("[ARPlatformView][VPS] Waiting for location authorization (status=\(self.describe(authStatus)))")
        return
      }

      // ── 1. Proactive VPS geographic availability query ──────────────
      if let garSess = self.garSession, let loc = self.latestLocation {
        print("[ARPlatformView][VPS] checkVPSAvailability called lat=\(loc.coordinate.latitude) lng=\(loc.coordinate.longitude)")
        garSess.checkVPSAvailability(coordinate: loc.coordinate) { [weak self] availability in
          guard let self else { return }
          DispatchQueue.main.async {
            print("[ARPlatformView][VPS] checkVPSAvailability returned: \(self.describe(availability))")
            switch availability {
            case .available:
              self.vpsAvailability = "Available"
            case .unavailable:
              self.vpsAvailability = "Unavailable"
              // Immediately notify Flutter — VPS is definitively unavailable.
              self.emitVpsStatus(isAvailable: false, reason: "VPS not available at this location")
              self.vpsCheckTimer?.invalidate()
              self.vpsCheckTimer = nil
            default:
              self.vpsAvailability = "Unknown"
            }
          }
        }
      } else if self.garSession == nil {
        print("[ARPlatformView][VPS] Skipping check — GARSession not ready")
      } else {
        print("[ARPlatformView][VPS] Skipping check — latestLocation is nil")
      }

      // ── 2. Earth tracking state inspection ──────────────────────────
      var earthTracking = false
      if let garSess = self.garSession,
         let frame = self.arSCNView.session.currentFrame {
        do {
          let garFrame = try garSess.update(frame)
            if garFrame.earth?.trackingState == .tracking {
            earthTracking = true
          }
        } catch {
          // Non-fatal — keep waiting.
        }
      }

      // If earth is tracking and VPS is available, we're good — stop checking.
      if earthTracking && self.vpsAvailability == "Available" {
        self.emitVpsStatus(isAvailable: true, reason: "VPS localized")
        timer.invalidate()
        self.vpsCheckTimer = nil
        return
      }

      // ── 3. Timeout — earth never started tracking ───────────────────
      if self.vpsCheckElapsed >= ARPlatformView.vpsCheckTimeoutSeconds {
        timer.invalidate()
        self.vpsCheckTimer = nil

        if self.vpsAvailability == "Unavailable" {
          // ARCore confirmed VPS is absent at this location — inform Flutter
          // so the UI can show the "unavailable" warning banner.  Terrain
          // anchors may still resolve using GPS; we don't block placement.
          self.emitVpsStatus(isAvailable: false, reason: "VPS not available at this location")
        } else if self.vpsAvailability == "Unknown" {
          // No network response yet — treat as soft degraded, not a hard
          // block.  Emit available=true so Flutter does NOT pop the page;
          // the GPS-accuracy gate in Dart will control placement timing.
          self.emitVpsStatus(isAvailable: true, reason: "VPS status unknown — proceeding with GPS accuracy")
          print("[ARPlatformView][VPS] Timeout with Unknown status — allowing GPS-based terrain anchors")
        } else {
          // vpsAvailability == "Available" but earth not yet tracking.
          // Emit available=false as a soft signal; Dart no longer pops on it.
          self.emitVpsStatus(isAvailable: false, reason: "Localization failed after \(ARPlatformView.vpsCheckTimeoutSeconds)s")
        }
      }
    }

    print("[ARPlatformView] VPS pre-session check started (timeout: \(ARPlatformView.vpsCheckTimeoutSeconds)s)")
  }

  /// Sends a `vpsStatusChanged` event to Flutter via the MethodChannel.
  private func emitVpsStatus(isAvailable: Bool, reason: String) {
    print("[ARPlatformView][VPS] MethodChannel.invokeMethod(vpsStatusChanged) isAvailable=\(isAvailable) reason=\(reason)")
    methodChannel?.invokeMethod("vpsStatusChanged", arguments: [
      "isAvailable": isAvailable,
      "reason": reason,
    ])
    print("[ARPlatformView] vpsStatusChanged → available=\(isAvailable) reason=\(reason)")
  }

  // MARK: - placeAnchor

  /// Places an ARGeoAnchor at the given WGS-84 coordinate and renders it as
  /// a billboard sphere. Returns {"anchorId": String} to Flutter immediately;
  /// the actual ARKit anchor is submitted via the retry queue once accuracy
  /// is high enough.
  private func placeAnchor(call: FlutterMethodCall, result: FlutterResult) {
    guard
      let args = call.arguments as? [String: Any],
      let lat  = args["latitude"]  as? Double,
      let lng  = args["longitude"] as? Double
    else {
      result(FlutterError(code: "BAD_ARGS",
                          message: "latitude and longitude are required",
                          details: nil))
      return
    }

    guard #available(iOS 14.0, *) else {
      result(FlutterError(code: "IOS_VERSION",
                          message: "ARGeoAnchor requires iOS 14+",
                          details: nil))
      return
    }

    let altitude = args["altitude"] as? Double
    let anchorId = UUID().uuidString
    let record = PlacementRecord(
      placeId: anchorId,
      kind: .geoAnchor,
      lat: lat,
      lng: lng,
      altitude: altitude,
      altitudeAboveTerrain: 0,
      displayName: nil,
      tintHex: nil,
      iconCodePoint: nil,
      iconFontFamily: nil,
      attempts: 0,
      lastAttempt: nil
    )
    placementRecords[anchorId] = record
    pendingPlacements.append(record)
    print("[ARPlatformView] placeAnchor queued id=\(anchorId) lat=\(lat) lng=\(lng) alt=\(altitude.map { String($0) } ?? "terrain")")
    startRetryTimer()
    drainPendingPlacements()
    result(["anchorId": anchorId])
  }

  // MARK: - placeTerrainAnchor

  /// Places a billboard sphere at the given WGS-84 coordinate using ARCore's
  /// terrain-relative anchor API (`GARSession.createAnchorOnTerrain`).
  ///
  /// Unlike [placeAnchor] (ARKit's `ARGeoAnchor`, limited to Apple's metro
  /// location-anchor coverage), this works globally wherever the Google
  /// Geospatial API is available.
  ///
  /// The billboard is created immediately (hidden) and named `placeId`, so the
  /// existing tap handler forwards the real Place ID back to Flutter without
  /// any extra plumbing.  Each frame, the frame-feed timer copies the resolved
  /// `GARAnchor.transform` onto the node and reveals it once tracking is live.
  private func placeTerrainAnchor(call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard
      let args    = call.arguments as? [String: Any],
      let placeId = args["placeId"]  as? String,
      let lat     = args["latitude"]  as? Double,
      let lng     = args["longitude"] as? Double
    else {
      result(FlutterError(code: "BAD_ARGS",
                          message: "placeId, latitude and longitude are required",
                          details: nil))
      return
    }

    let altitudeAboveTerrain = args["altitudeAboveTerrain"] as? Double ?? 2.5
    let displayName    = args["name"] as? String
    let tintHex        = args["colorHex"] as? String
    let iconCodePoint  = args["iconCodePoint"] as? Int
    let iconFontFamily = args["iconFontFamily"] as? String ?? "MaterialIcons"

    if let cp = iconCodePoint {
      print("[ARPlatformView] placeTerrainAnchor '\(placeId)' "
            + "— iconCodePoint=0x\(String(cp, radix: 16)) "
            + "fontFamily='\(iconFontFamily)' colorHex='\(tintHex ?? "nil")'")
    } else {
      print("[ARPlatformView] placeTerrainAnchor '\(placeId)' "
            + "— no iconCodePoint received (plain disc will be rendered)")
    }

    let record = PlacementRecord(
      placeId: placeId,
      kind: .terrain,
      lat: lat,
      lng: lng,
      altitude: nil,
      altitudeAboveTerrain: altitudeAboveTerrain,
      displayName: displayName,
      tintHex: tintHex,
      iconCodePoint: iconCodePoint,
      iconFontFamily: iconFontFamily,
      attempts: 0,
      lastAttempt: nil
    )
    placementRecords[placeId] = record
    pendingPlacements.append(record)
    startRetryTimer()
    drainPendingPlacements()
    result(["anchorId": placeId])
  }

  // MARK: - Retry queue

  /// (Re)starts the 2 s drain timer. Self-invalidates when the queue empties.
  private func startRetryTimer() {
    guard retryTimer == nil, !pendingPlacements.isEmpty else { return }
    retryTimer = Timer.scheduledTimer(
      withTimeInterval: Self.kRetryIntervalSeconds, repeats: true
    ) { [weak self] timer in
      guard let self else { timer.invalidate(); return }
      if self.pendingPlacements.isEmpty {
        timer.invalidate()
        self.retryTimer = nil
        return
      }
      self.drainPendingPlacements()
    }
    print("[ARPlatformView][Watchdog] Retry timer started (interval=\(Self.kRetryIntervalSeconds)s)")
  }

  /// Reads the current GARSession accuracy/earth state and submits queued
  /// placements that pass the confidence gate. Updates `lastSkipReason` for
  /// any record that's left waiting.
  private func drainPendingPlacements() {
    guard !pendingPlacements.isEmpty else { return }

    // Sample the current geospatial state once per drain pass.
    var hAcc: Double = 0
    var earthEnabled = false
    var earthTracking = false
    if let garSess = garSession,
       let frame   = arSCNView.session.currentFrame {
      do {
        let garFrame = try garSess.update(frame)
        if let earth = garFrame.earth {
          earthEnabled  = (earth.earthState == .enabled)
          earthTracking = (earth.trackingState == .tracking)
          if let geo = earth.cameraGeospatialTransform {
            hAcc = geo.horizontalAccuracy
          }
        }
      } catch { /* non-fatal */ }
    }

    if garSession == nil {
      lastSkipReason = "Skip: Session Not Ready"
      print("[ARPlatformView][Watchdog] drain skipped — \(lastSkipReason)")
      return
    }
    if !earthEnabled {
      lastSkipReason = "Skip: earth not enabled"
      print("[ARPlatformView][Watchdog] drain skipped — \(lastSkipReason)")
      return
    }
    if vpsAvailability == "Unavailable" {
      lastSkipReason = "Skip: VPS unavailable"
      print("[ARPlatformView][Watchdog] drain skipped — \(lastSkipReason)")
      return
    }
    if !earthTracking || hAcc <= 0 || hAcc > Self.kMinHorizontalAccuracyMeters {
      lastSkipReason = String(format: "Skip: Low Accuracy (hAcc=%.2fm)", hAcc)
      print("[ARPlatformView][Watchdog] drain skipped — \(lastSkipReason)")
      return
    }

    let snapshot = pendingPlacements
    pendingPlacements.removeAll()
    for var record in snapshot {
      record.attempts += 1
      record.lastAttempt = Date()
      placementRecords[record.placeId] = record

      let submitted: Bool
      switch record.kind {
      case .terrain:   submitted = submitTerrainPlacement(record)
      case .geoAnchor: submitted = submitGeoAnchorPlacement(record)
      }
      if !submitted {
        pendingPlacements.append(record)
      } else {
        lastSkipReason = "Submitted: \(record.placeId)"
      }
    }
    if pendingPlacements.isEmpty {
      retryTimer?.invalidate()
      retryTimer = nil
    }
  }

  /// Builds the placeholder POI node and submits the terrain anchor to ARCore.
  /// Returns true if submission succeeded (record can be dropped from queue).
  private func submitTerrainPlacement(_ record: PlacementRecord) -> Bool {
    guard let garSess = garSession else { return false }

    let placeId = record.placeId
    // Avoid duplicate node/anchor if a previous attempt already created them.
    if terrainAnchorNodes[placeId] == nil {
      let tintColor = record.tintHex.flatMap(UIColor.fromHex) ?? .cyan
      let built = makePoiSphereNode(
        name: record.displayName,
        tint: tintColor,
        iconCodePoint: record.iconCodePoint,
        iconFontFamily: record.iconFontFamily
      )
      let node = built.container
      node.name     = placeId
      node.isHidden = true
      arSCNView.scene.rootNode.addChildNode(node)
      terrainAnchorNodes[placeId] = node
      terrainPoiNodes[placeId] = PoiNodes(
        container: node,
        sphere:    built.sphere,
        label:     built.label,
        icon:      built.icon
      )
      registerOcclusionMaterials(for: placeId, container: node)
    }

    let coord = CLLocationCoordinate2D(latitude: record.lat, longitude: record.lng)
    let identityRot = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)

    do {
      _ = try garSess.createAnchorOnTerrain(
        coordinate: coord,
        altitudeAboveTerrain: record.altitudeAboveTerrain,
        eastUpSouthQAnchor: identityRot,
        completionHandler: { [weak self] anchor, terrainState in
          guard let self else { return }
          DispatchQueue.main.async {
            if let anchor = anchor, terrainState == .success {
              self.terrainAnchorMap[placeId] = anchor
              print("[ARPlatformView] ✅ placeTerrainAnchor placeId=\(placeId) resolved (state=\(terrainState.rawValue))")
            } else {
              // Resolution failed — drop the placeholder node + caches and
              // re-queue so the next confidence-gated pass retries it.
              self.terrainAnchorNodes
                .removeValue(forKey: placeId)?
                .removeFromParentNode()
              self.terrainPoiNodes.removeValue(forKey: placeId)
              self.anchorSnapStates.removeValue(forKey: placeId)
              self.unregisterOcclusionMaterials(for: placeId)
              if let rec = self.placementRecords[placeId] {
                self.pendingPlacements.append(rec)
                self.startRetryTimer()
              }
              self.lastSkipReason = "Skip: terrain resolve failed(\(terrainState.rawValue))"
              print("[ARPlatformView] ❌ placeTerrainAnchor placeId=\(placeId) failed (state=\(terrainState.rawValue)) — re-queued")
            }
          }
        }
      )
      print("[ARPlatformView] placeTerrainAnchor placeId=\(placeId) lat=\(record.lat) lng=\(record.lng) altAbove=\(record.altitudeAboveTerrain) submitted (attempt #\(record.attempts))")
      return true
    } catch {
      terrainAnchorNodes.removeValue(forKey: placeId)?.removeFromParentNode()
      terrainPoiNodes.removeValue(forKey: placeId)
      anchorSnapStates.removeValue(forKey: placeId)
      unregisterOcclusionMaterials(for: placeId)
      lastSkipReason = "Skip: terrain submit threw (\(error.localizedDescription))"
      print("[ARPlatformView] ❌ placeTerrainAnchor submit failed: \(error.localizedDescription) — will retry")
      return false
    }
  }

  /// Submits an ARGeoAnchor for an iOS 14+ VPS-backed placement record.
  private func submitGeoAnchorPlacement(_ record: PlacementRecord) -> Bool {
    guard #available(iOS 14.0, *) else { return false }
    let coord = CLLocationCoordinate2D(latitude: record.lat, longitude: record.lng)
    let anchor: ARGeoAnchor
    if let alt = record.altitude {
      anchor = ARGeoAnchor(coordinate: coord, altitude: alt)
    } else {
      anchor = ARGeoAnchor(coordinate: coord)
    }
    arSCNView.session.add(anchor: anchor)
    anchorMap[record.placeId] = anchor
    let altDesc = record.altitude.map { String($0) } ?? "terrain"
    print("[ARPlatformView] ✅ placeAnchor submitted id=\(record.placeId) lat=\(record.lat) lng=\(record.lng) alt=\(altDesc) (attempt #\(record.attempts))")
    return true
  }

  private func clearPersistedPlacements() {
    placementRecords.removeAll()
    pendingPlacements.removeAll()
    retryTimer?.invalidate()
    retryTimer = nil
  }

  // MARK: - removeAnchor

  private func removeAnchor(call: FlutterMethodCall, result: FlutterResult) {
    guard
      let args     = call.arguments as? [String: Any],
      let anchorId = args["anchorId"] as? String
    else {
      result(FlutterError(code: "BAD_ARGS", message: "anchorId is required", details: nil))
      return
    }

    // Drop any pending placement record so the retry queue won't resurrect it.
    placementRecords.removeValue(forKey: anchorId)
    pendingPlacements.removeAll { $0.placeId == anchorId }

    // Terrain anchor path — owned by GARSession + a manually-placed SCNNode.
    if let garAnchor = terrainAnchorMap.removeValue(forKey: anchorId) {
      garSession?.remove(garAnchor)
      terrainAnchorNodes.removeValue(forKey: anchorId)?.removeFromParentNode()
      terrainPoiNodes.removeValue(forKey: anchorId)
      anchorSnapStates.removeValue(forKey: anchorId)
      unregisterOcclusionMaterials(for: anchorId)
      print("[ARPlatformView] Removed terrain anchor id=\(anchorId)")
      result(nil)
      return
    }
    // Terrain node may also exist alone if resolution is still pending.
    if let pendingNode = terrainAnchorNodes.removeValue(forKey: anchorId) {
      pendingNode.removeFromParentNode()
      terrainPoiNodes.removeValue(forKey: anchorId)
      anchorSnapStates.removeValue(forKey: anchorId)
      unregisterOcclusionMaterials(for: anchorId)
      print("[ARPlatformView] Removed pending terrain node id=\(anchorId)")
      result(nil)
      return
    }

    // ARKit ARGeoAnchor path.
    if let anchor = anchorMap.removeValue(forKey: anchorId) {
      arSCNView.session.remove(anchor: anchor)
      print("[ARPlatformView] Removed anchor id=\(anchorId)")
      result(nil)
      return
    }

    result(FlutterError(code: "NOT_FOUND", message: "Anchor not found", details: nil))
  }

  // MARK: - checkVpsAvailability

  /// Queries GARSession for VPS coverage at the device's current GPS location.
  /// Caches the result in `vpsAvailability` so `getGeospatialAccuracy` can
  /// include it without a round-trip.
  private func checkVpsAvailability(result: @escaping FlutterResult) {
    guard let garSess = garSession else {
      vpsAvailability = "Unknown"
      print("[ARPlatformView][VPS] checkVpsAvailability (Flutter call) skipped — GARSession nil")
      result(["vpsAvailability": vpsAvailability])
      return
    }

    let authStatus = currentLocationAuthorizationStatus()
    guard isLocationAuthorized(authStatus) else {
      vpsAvailability = "Unknown"
      print("[ARPlatformView][VPS] checkVpsAvailability (Flutter call) waiting for auth (status=\(describe(authStatus)))")
      result(["vpsAvailability": vpsAvailability])
      return
    }

    guard let loc = latestLocation else {
      vpsAvailability = "Unknown"
      print("[ARPlatformView][VPS] checkVpsAvailability (Flutter call) skipped — latestLocation nil")
      result(["vpsAvailability": vpsAvailability])
      return
    }

    print("[ARPlatformView][VPS] checkVpsAvailability (Flutter call) at lat=\(loc.coordinate.latitude) lng=\(loc.coordinate.longitude)")
    garSess.checkVPSAvailability(coordinate: loc.coordinate) { [weak self] availability in
      guard let self else { return }
      DispatchQueue.main.async {
        print("[ARPlatformView][VPS] checkVpsAvailability (Flutter call) returned: \(self.describe(availability))")
        switch availability {
        case .available:
          self.vpsAvailability = "Available"
        case .unavailable:
          self.vpsAvailability = "Unavailable"
        default:
          self.vpsAvailability = "Unknown"
        }
        print("[ARPlatformView] VPS availability at "
              + "(\(loc.coordinate.latitude), \(loc.coordinate.longitude)): "
              + self.vpsAvailability)
        result(["vpsAvailability": self.vpsAvailability])
      }
    }
  }

  // MARK: - setShowFeaturePoints

  /// Toggles ARKit feature-point debug visualisation.
  private func setShowFeaturePoints(call: FlutterMethodCall, result: FlutterResult) {
    let enabled = (call.arguments as? [String: Any])?["enabled"] as? Bool ?? false
    if enabled {
      arSCNView.debugOptions.insert(.showFeaturePoints)
    } else {
      arSCNView.debugOptions.remove(.showFeaturePoints)
    }
    print("[ARPlatformView] showFeaturePoints → \(enabled)")
    result(nil)
  }

  // MARK: - setSceneDepthOcclusion

  private func setSceneDepthOcclusion(call: FlutterMethodCall, result: FlutterResult) {
    let requested = (call.arguments as? [String: Any])?["enabled"] as? Bool ?? false
    sceneDepthOcclusionEnabled = requested && sceneDepthSupported
    DispatchQueue.main.async { [weak self] in self?.propagateOcclusionUniforms() }
    result(nil)
  }

  // MARK: - GARSession frame feed

  /// Legacy entry-point kept so the rest of the file can still call
  /// `startFrameFeedTimer()` after `initSession`.  GAR updates are now driven
  /// from `renderer(_:updateAtTime:)` at a 6-frame stride (~10 Hz), which
  /// avoids run-loop scheduling jitter when the camera pipeline is busy —
  /// the symptom of "fewer anchors than before" under load.
  private func startFrameFeedTimer() {
    arFrameTimer?.invalidate()
    arFrameTimer = nil
    garUpdateFrameCounter = 0
    print("[ARPlatformView] GAR update driven from SceneKit render loop (stride=\(Self.kGarUpdateStride))")
  }

  /// SceneKit render callback — drives `GARSession.update` on the same thread
  /// as SceneKit's render so terrain-anchor transforms stay in lock-step with
  /// the camera pose and never miss a tick due to run-loop pressure.
  func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
    garUpdateFrameCounter &+= 1
    guard garUpdateFrameCounter % Self.kGarUpdateStride == 0 else { return }
    guard
      let garSess = garSession,
      let frame   = arSCNView.session.currentFrame
    else { return }
    do {
      let garFrame = try garSess.update(frame)
      frameCount += 1
      if frameCount == 1 || frameCount % 100 == 0 {
        print("[ARPlatformView] GARSession frame #\(frameCount) delivered")
      }
      refreshTerrainAnchorNodes(using: garFrame)
    } catch {
      if frameCount < 5 {
        print("[ARPlatformView] GARSession.update (non-fatal): \(error.localizedDescription)")
      }
    }
  }

  /// Walks `garFrame.anchors`, finds each tracked terrain anchor we placed,
  /// and copies its transform onto the matching SceneKit node.  Hides nodes
  /// whose anchor is not yet tracking so they don't flicker at the origin.
  ///
  /// Scale rule (distance-clamped perspective):
  ///   • dist ≤ kPoiPerspectiveClampMeters — leave scale at 1.0 so the sphere
  ///     keeps its intrinsic real-world radius and SceneKit's perspective
  ///     projection does the rest (close = big, far = small).
  ///   • dist >  kPoiPerspectiveClampMeters — scale up linearly with distance
  ///     so a 70 m POI keeps roughly the apparent size it had at the clamp
  ///     boundary, preventing it from shrinking to a sub-pixel dot.
  private func refreshTerrainAnchorNodes(using garFrame: GARFrame) {
    guard !terrainAnchorMap.isEmpty else { return }

    // Build a quick identifier→GARAnchor lookup from the frame snapshot.
    var byIdentifier: [UUID: GARAnchor] = [:]
    for anchor in garFrame.anchors {
      byIdentifier[anchor.identifier] = anchor
    }

    // Camera position in ARKit world space — used for per-anchor scale + culling.
    let cameraPos = arSCNView.pointOfView?.simdWorldPosition ?? simd_float3(0, 0, 0)

    // Disable implicit SceneKit actions so the strided update doesn't blend
    // into a visible drift between samples (a common source of jitter).
    SCNTransaction.begin()
    SCNTransaction.disableActions = true
    defer { SCNTransaction.commit() }

    for (placeId, tracked) in terrainAnchorMap {
      guard
        let live = byIdentifier[tracked.identifier],
        var poi  = terrainPoiNodes[placeId]
      else { continue }

      let node = poi.container

      // Not yet tracking — keep hidden and skip the rest of the work.
      guard live.trackingState == .tracking else {
        if poi.lastLodTier != 2 {
          node.isHidden = true
          poi.lastLodTier = 2
          terrainPoiNodes[placeId] = poi
        }
        continue
      }

      let cols       = live.transform.columns
      let rawAnchorPos = simd_float3(cols.3.x, cols.3.y, cols.3.z)

      // Wall-snap: re-evaluate every kOcclusionStateUpdateStride frames so the
      // expensive LiDAR depth probe + plane search don't run per frame. The
      // last-known snap delta persists in between evaluations so a snapped
      // anchor stays glued to the wall instead of yo-yo-ing.
      var snap = anchorSnapStates[placeId] ?? AnchorSnapState()
      let dueForSnapEval =
        (frameCount &- snap.lastEvaluatedFrame) >= Self.kOcclusionStateUpdateStride
      if dueForSnapEval {
        snap.lastEvaluatedFrame = frameCount
        snap = evaluateWallSnap(placeId: placeId,
                                rawAnchorPos: rawAnchorPos,
                                cameraPos: cameraPos,
                                previous: snap)
        anchorSnapStates[placeId] = snap
      }

      // Smooth lerp: interpolate snappedDelta toward targetDelta over kSnapLerpDuration.
      if snap.isSnapped {
        let elapsed = CACurrentMediaTime() - snap.lerpStartTime
        let t = Float(min(elapsed / Self.kSnapLerpDuration, 1.0))
        snap.snappedDelta = simd_mix(snap.snappedDelta, snap.targetDelta, simd_float3(repeating: t))
        anchorSnapStates[placeId] = snap
      } else if simd_length(snap.snappedDelta) > 0.001 {
        // Lerp back to zero when releasing snap.
        let elapsed = CACurrentMediaTime() - snap.lerpStartTime
        let t = Float(min(elapsed / Self.kSnapLerpDuration, 1.0))
        snap.snappedDelta = simd_mix(snap.snappedDelta, .zero, simd_float3(repeating: t))
        anchorSnapStates[placeId] = snap
      }

      let anchorPos = rawAnchorPos + snap.snappedDelta
      // Scale uses the original geospatial distance, not snapped distance, to
      // prevent anchors from appearing oversized when snapped to close surfaces.
      let dist      = simd_distance(cameraPos, rawAnchorPos)

      // Hard cull beyond the visible radius — skip transform copy entirely
      // so distant anchors pay zero per-frame cost.
      if dist > Self.kPoiVisibleRadiusMeters {
        if poi.lastLodTier != 2 {
          node.isHidden = true
          poi.lastLodTier = 2
          terrainPoiNodes[placeId] = poi
        }
        continue
      }

      // Within range — copy the live transform onto the container, then apply
      // the wall-snap translation in world space.
      node.simdTransform = live.transform
      if snap.isSnapped || simd_length(snap.snappedDelta) > 0.001 {
        node.simdWorldPosition = anchorPos
      }

      // Distance-clamped scale applies to the sphere child only so the label
      // and icon planes keep their real-world size and stay readable. (The
      // previous behaviour scaled the whole container, which stretched the
      // billboarded text.)
      let clampDist  = max(1.0, dist)
      let clampScale = max(1.0, clampDist / Self.kPoiPerspectiveClampMeters)
      poi.sphere?.simdScale = simd_float3(repeating: clampScale)

      // LOD bucket: 0 = full (sphere + label + icon), 1 = simplified (sphere only).
      let tier = dist > Self.kPoiLodSimplifyMeters ? 1 : 0
      if poi.lastLodTier != tier || node.isHidden {
        node.isHidden       = false
        poi.label?.isHidden = (tier == 1)
        poi.icon?.isHidden  = (tier == 1)
        poi.lastLodTier     = tier
        terrainPoiNodes[placeId] = poi
      }
    }
  }

  /// Decides whether `placeId`'s anchor should be magnetised onto the nearest
  /// detected vertical wall. Runs only on the throttled stride (see caller).
  ///
  /// Logic:
  ///   1. Project the raw geospatial anchor position to screen space.
  ///   2. Sample the temporal-filtered LiDAR depth at that screen point.
  ///   3. If LiDAR sees a wall closer to the camera than the anchor by more
  ///      than `kWallSnapThresholdMeters`, the anchor is "inside" the building.
  ///   4. Find the nearest vertical ARPlaneAnchor whose normal faces the
  ///      camera and project the anchor onto its surface, offset outwards by
  ///      `kWallSnapOffsetMeters`. If no plane qualifies within
  ///      `kWallSnapSearchRadiusMeters`, fall back to a depth-only snap
  ///      along the camera→anchor ray.
  ///   5. Returns the previous snap state untouched if no correction is needed
  ///      so the anchor doesn't yo-yo.
  private func evaluateWallSnap(
    placeId: String,
    rawAnchorPos: simd_float3,
    cameraPos: simd_float3,
    previous: AnchorSnapState
  ) -> AnchorSnapState {
    guard sceneDepthSupported, sceneDepthOcclusionEnabled,
          temporalDepthInitialised else {
      return previous
    }
    let viewportSize = arSCNView.bounds.size
    guard viewportSize.width > 0, viewportSize.height > 0 else { return previous }

    let projected = arSCNView.projectPoint(SCNVector3(rawAnchorPos))
    // Behind camera or off-screen — keep last decision.
    guard projected.z >= 0, projected.z <= 1 else { return previous }
    let screenUV = simd_float2(
      Float(projected.x) / Float(viewportSize.width),
      Float(projected.y) / Float(viewportSize.height)
    )
    guard screenUV.x >= 0, screenUV.x <= 1,
          screenUV.y >= 0, screenUV.y <= 1 else { return previous }

    // Map screen UV → depth UV using the same affine as the shader.
    let m = currentDisplayTransform
    let depthUV = simd_float2(
      Float(m.m11) * screenUV.x + Float(m.m21) * screenUV.y + Float(m.m41),
      Float(m.m12) * screenUV.x + Float(m.m22) * screenUV.y + Float(m.m42)
    )

    guard let lidarDepth = sampleTemporalDepth(uvX: depthUV.x, uvY: depthUV.y),
          lidarDepth > 0,
          lidarDepth < Self.kOcclusionMaxRangeMeters else {
      return previous
    }

    // Camera safety zone: ignore surfaces too close to the user.
    if lidarDepth < Self.kCameraSafetyZoneMeters {
      var released = previous
      released.targetDelta  = .zero
      released.isSnapped    = false
      released.lerpStartTime = CACurrentMediaTime()
      return released
    }

    let anchorDist = simd_distance(cameraPos, rawAnchorPos)
    let gap = anchorDist - lidarDepth
    if gap < Self.kWallSnapThresholdMeters {
      var released = previous
      released.targetDelta  = .zero
      released.isSnapped    = false
      released.lerpStartTime = CACurrentMediaTime()
      return released
    }

    let dir = rawAnchorPos - cameraPos
    let dirLen = simd_length(dir)
    guard dirLen > 0.001 else { return previous }
    let dirNorm = dir / dirLen

    var candidateDelta: simd_float3 = .zero
    var found = false

    // 1) Try to snap onto a persistent, classified .wall plane.
    if let snapped = projectOntoNearestVerticalPlane(
      anchorPos: rawAnchorPos,
      cameraPos: cameraPos
    ) {
      candidateDelta = snapped - rawAnchorPos
      found = true
    }

    // 2) Fallback — pull along camera→anchor ray to LiDAR surface.
    if !found {
      let targetDist = lidarDepth - Self.kWallSnapOffsetMeters
      if targetDist <= 0 { return previous }
      let snappedPos = cameraPos + dirNorm * targetDist
      candidateDelta = snappedPos - rawAnchorPos
      found = true
    }

    // Max snap distance: clamp the delta so the anchor never jumps too far.
    let deltaLen = simd_length(candidateDelta)
    if deltaLen > Self.kWallSnapMaxDeltaMeters {
      candidateDelta = simd_normalize(candidateDelta) * Self.kWallSnapMaxDeltaMeters
    }

    // Also reject if the snapped position would land inside the camera safety zone.
    let snappedWorldPos = rawAnchorPos + candidateDelta
    if simd_distance(cameraPos, snappedWorldPos) < Self.kCameraSafetyZoneMeters {
      var released = previous
      released.targetDelta   = .zero
      released.isSnapped     = false
      released.lerpStartTime = CACurrentMediaTime()
      return released
    }

    var next = previous
    next.targetDelta   = candidateDelta
    next.isSnapped     = true
    next.lerpStartTime = CACurrentMediaTime()
    return next
  }

  /// Finds the closest vertical plane to `anchorPos` (within
  /// `kWallSnapSearchRadiusMeters`) whose normal faces the camera, then
  /// returns the projection of the anchor onto that plane offset outwards by
  /// `kWallSnapOffsetMeters`.
  private func projectOntoNearestVerticalPlane(
    anchorPos: simd_float3,
    cameraPos: simd_float3
  ) -> simd_float3? {
    guard !verticalPlanes.isEmpty else { return nil }

    var bestDist: Float = Self.kWallSnapSearchRadiusMeters
    var bestProjected: simd_float3? = nil

    let now = CACurrentMediaTime()

    for plane in verticalPlanes.values {
      // Confidence filter: only snap to planes classified as .wall that have
      // persisted for at least kPlaneMinPersistenceSeconds.
      if plane.classification != .wall { continue }
      if let firstSeen = planeFirstSeenTime[plane.identifier],
         (now - firstSeen) < Self.kPlaneMinPersistenceSeconds {
        continue
      }

      let planeXform   = plane.transform
      let planeOrigin  = simd_float3(planeXform.columns.3.x,
                                     planeXform.columns.3.y,
                                     planeXform.columns.3.z)
      let centerLocal  = simd_float4(plane.center.x, plane.center.y, plane.center.z, 0)
      let centerWorld  = planeOrigin + simd_make_float3(planeXform * centerLocal)
      let normalCol    = planeXform.columns.1
      var normal       = simd_float3(normalCol.x, normalCol.y, normalCol.z)
      let nLen         = simd_length(normal)
      guard nLen > 0.001 else { continue }
      normal /= nLen

      let toCamera = cameraPos - centerWorld
      let camSide  = simd_dot(toCamera, normal)
      let signedNormal = camSide >= 0 ? normal : -normal

      let anchorOffset = simd_dot(anchorPos - centerWorld, signedNormal)
      let projected = anchorPos - signedNormal * anchorOffset
      let lateral   = simd_distance(projected, centerWorld)
      if lateral > bestDist { continue }

      if lateral < bestDist {
        bestDist = lateral
        bestProjected = projected + signedNormal * Self.kWallSnapOffsetMeters
      }
    }

    return bestProjected
  }

  // MARK: - Session teardown

  /// Fully stops timers and ARKit state so a fresh session can be created.
  /// Preserves `placementRecords` + `pendingPlacements` so a watchdog-driven
  /// soft reset can replay them after the new session comes up. Use
  /// `clearPersistedPlacements()` for user-driven stops.
  private func teardownSession() {
    arFrameTimer?.invalidate()
    arFrameTimer = nil
    vpsCheckTimer?.invalidate()
    vpsCheckTimer = nil
    watchdogTimer?.invalidate()
    watchdogTimer = nil
    vpsCheckElapsed = 0
    frameCount = 0
    watchdogInitElapsed = 0
    watchdogLocalizedElapsed = 0
    hAccStableTicks = 0
    lastHorizontalAccuracy = 0

    // Explicitly remove every ARGeoAnchor we tracked — currentFrame.anchors
    // can be nil during a session interruption, which would otherwise leak
    // stale anchors into the next session.
    for (_, anchor) in anchorMap {
      arSCNView.session.remove(anchor: anchor)
    }
    anchorMap.removeAll()

    for node in terrainAnchorNodes.values {
      node.removeFromParentNode()
    }
    terrainAnchorMap.removeAll()
    terrainAnchorNodes.removeAll()
    terrainPoiNodes.removeAll()
    placeOcclusionMaterials.removeAll()
    occlusionMaterialsCache.removeAll()
    depthFrameCounter = 0
    depthCacheFlushTick = 0
    garUpdateFrameCounter = 0

    arSCNView.session.pause()
    garSession = nil
    vpsAvailability = "Unknown"

    sceneDepthSupported = false
    sceneDepthOcclusionEnabled = false
    currentDepthTextureRef = nil
    depthMaterialProperty = nil
    currentDisplayTransform = SCNMatrix4Identity

    // Fully recreate the Metal texture cache. A bare `flush` doesn't release
    // the IOSurface backing of previously-vended textures, which has been
    // observed to corrupt subsequent depth uploads after a soft reset.
    if let cache = depthTextureCache { CVMetalTextureCacheFlush(cache, 0) }
    depthTextureCache = nil
    if let device = metalDevice {
      var cache: CVMetalTextureCache?
      if CVMetalTextureCacheCreate(kCFAllocatorDefault, nil, device, nil, &cache) == kCVReturnSuccess {
        depthTextureCache = cache
      }
    }

    // Reset smart-occlusion / wall-snap state so a re-`initSession` starts clean.
    temporalDepthTexture       = nil
    temporalDepthEMA           = []
    temporalDepthBlobFrames    = []
    temporalDepthInitialised   = false
    verticalPlanes.removeAll()
    planeFirstSeenTime.removeAll()
    anchorSnapStates.removeAll()

    // Drop runtime-only retry timer; the queue and records themselves are
    // preserved for soft-reset replay.
    retryTimer?.invalidate()
    retryTimer = nil

    print("[ARPlatformView] Session teardown complete (pending=\(pendingPlacements.count), persisted=\(placementRecords.count))")
  }

  // MARK: - ARSCNViewDelegate — sphere rendering

  func renderer(_ renderer: SCNSceneRenderer, nodeFor anchor: ARAnchor) -> SCNNode? {
    if #available(iOS 14.0, *) {
      guard anchor is ARGeoAnchor else { return nil }
    }
    return makePoiSphereNode(name: nil, tint: .cyan, iconCodePoint: nil, iconFontFamily: nil).container
  }

  /// Captures newly-detected vertical planes into `verticalPlanes` so the
  /// wall-snap pass can find a nearest-surface target for mis-placed anchors.
  /// Horizontal planes are ignored — sidewalk fallback is out of scope.
  func renderer(_ renderer: SCNSceneRenderer, didAdd node: SCNNode, for anchor: ARAnchor) {
    guard let plane = anchor as? ARPlaneAnchor, plane.alignment == .vertical else { return }
    verticalPlanes[plane.identifier] = plane
    if planeFirstSeenTime[plane.identifier] == nil {
      planeFirstSeenTime[plane.identifier] = CACurrentMediaTime()
    }
  }

  func renderer(_ renderer: SCNSceneRenderer, didUpdate node: SCNNode, for anchor: ARAnchor) {
    guard let plane = anchor as? ARPlaneAnchor, plane.alignment == .vertical else { return }
    verticalPlanes[plane.identifier] = plane
  }

  func renderer(_ renderer: SCNSceneRenderer, didRemove node: SCNNode, for anchor: ARAnchor) {
    guard let plane = anchor as? ARPlaneAnchor else { return }
    verticalPlanes.removeValue(forKey: plane.identifier)
    planeFirstSeenTime.removeValue(forKey: plane.identifier)
  }

  /// Applies standard (non-X-Ray) depth-testing defaults to a POI material.
  /// `readsFromDepthBuffer = true` means real-world geometry (buildings, walls)
  /// will occlude the beacon — the LiDAR shader adds pixel-accurate building
  /// occlusion on top of this base behaviour.
  private func applyPoiMaterialDefaults(to material: SCNMaterial) {
    material.lightingModel       = .constant
    material.isDoubleSided        = true
    material.readsFromDepthBuffer = true
    material.writesToDepthBuffer  = false  // transparent — don't pollute depth buffer
    material.blendMode            = .alpha
  }

  /// Crystal-ball POI node:
  ///   • Semi-transparent SCNSphere shell (alpha 0.6, tinted with category colour).
  ///   • Category icon plane centered inside the sphere, billboarded so it
  ///     always faces the camera through the glass shell.
  ///   • Name label billboard floating above the sphere.
  ///
  /// Buildings and walls occlude the sphere naturally via `readsFromDepthBuffer = true`
  /// plus the LiDAR fragment shader on LiDAR-capable devices.
  /// Bundle returned by `makePoiSphereNode` so callers can directly stash the
  /// child handles into `PoiNodes` without a second SceneKit walk.
  private struct BuiltPoi {
    let container: SCNNode
    let sphere:    SCNNode
    let label:     SCNNode?
    let icon:      SCNNode?
  }

  private func makePoiSphereNode(
    name: String?,
    tint: UIColor,
    iconCodePoint: Int?,
    iconFontFamily: String?
  ) -> BuiltPoi {
    let container = SCNNode()

    // ── Semi-transparent crystal-ball shell ──────────────────────────────────
    let sphere = SCNSphere(radius: Self.kPoiSphereRadiusMeters)
    sphere.segmentCount = 36
    let sphereMat = SCNMaterial()
    sphereMat.diffuse.contents = tint.withAlphaComponent(Self.kPoiSphereAlpha)
    sphereMat.specular.contents = UIColor.white
    sphereMat.shininess = 50
    sphereMat.lightingModel = .phong  // subtle specular highlight on the glass
    sphereMat.isDoubleSided = true
    sphereMat.readsFromDepthBuffer = true
    sphereMat.writesToDepthBuffer  = false
    sphereMat.blendMode = .alpha
    applyDepthOcclusionModifier(to: sphereMat)
    sphere.materials = [sphereMat]

    let sphereNode = SCNNode(geometry: sphere)
    container.addChildNode(sphereNode)

    // ── Category icon — centered inside the sphere, billboarded ──────────────
    var iconNodeRef: SCNNode? = nil
    if let codePoint = iconCodePoint {
      // Slightly smaller than the sphere diameter so it sits inside the shell.
      let iconSize: CGFloat = Self.kPoiSphereRadiusMeters * 1.1
      let iconPlane = SCNPlane(width: iconSize, height: iconSize)
      let iconMat   = SCNMaterial()
      iconMat.diffuse.contents = makeGlyphImage(
        codePoint: codePoint,
        fontFamily: iconFontFamily ?? "MaterialIcons",
        color: .white
      )
      applyPoiMaterialDefaults(to: iconMat)
      applyDepthOcclusionModifier(to: iconMat)
      iconPlane.materials = [iconMat]

      let iconNode = SCNNode(geometry: iconPlane)
      // Billboard so the glyph always faces the camera through the sphere shell.
      let iconBB = SCNBillboardConstraint()
      iconBB.freeAxes = [.X, .Y, .Z]
      iconNode.constraints = [iconBB]
      iconNode.renderingOrder = 1  // draw after the sphere shell
      container.addChildNode(iconNode)
      iconNodeRef = iconNode
    }

    // ── Name label — billboard floating above the sphere ─────────────────────
    var labelNodeRef: SCNNode? = nil
    if let displayNameRaw = name {
      let displayName = displayNameRaw.count > 22
          ? String(displayNameRaw.prefix(20)) + "…"
          : displayNameRaw
      let labelImage = makeLabelImage(text: displayName)
      let labelWorldWidth: CGFloat  = 0.8
      let labelWorldHeight: CGFloat = labelWorldWidth
          * (labelImage.size.height / max(1, labelImage.size.width))

      let labelPlane = SCNPlane(width: labelWorldWidth, height: labelWorldHeight)
      let labelMat   = SCNMaterial()
      labelMat.diffuse.contents = labelImage
      // Mipmap + linear filtering kills the shimmer/aliased look at distance
      // and keeps the rasterised text crisp on Retina/Pro displays.
      labelMat.diffuse.magnificationFilter = .linear
      labelMat.diffuse.minificationFilter  = .linear
      labelMat.diffuse.mipFilter           = .linear
      labelMat.diffuse.wrapS               = .clamp
      labelMat.diffuse.wrapT               = .clamp
      applyPoiMaterialDefaults(to: labelMat)
      applyDepthOcclusionModifier(to: labelMat)
      labelPlane.materials = [labelMat]

      let labelNode = SCNNode(geometry: labelPlane)
      labelNode.position = SCNVector3(0, Self.kLabelYOffsetMeters, 0)
      // Y-only billboard: the label stays upright when the device rolls,
      // eliminating the tumbling-text jitter the full freeAxes setting caused.
      let labelBB = SCNBillboardConstraint()
      labelBB.freeAxes = [.Y]
      labelNode.constraints = [labelBB]
      labelNode.renderingOrder = 1
      container.addChildNode(labelNode)
      labelNodeRef = labelNode
    }

    return BuiltPoi(container: container,
                    sphere:    sphereNode,
                    label:     labelNodeRef,
                    icon:      iconNodeRef)
  }

  /// Renders a POI name into a UIImage with a dark semi-transparent pill
  /// background and a drop shadow so it reads clearly against any AR scene.
  ///
  /// The resulting image is used as the diffuse texture on an SCNPlane node
  /// placed just below the tinted disc, replacing the previous SCNText approach
  /// which offered no shadow support and unreliable width measurement.
  private func makeLabelImage(text: String) -> UIImage {
    let fontSize:     CGFloat = 22
    let hPad:         CGFloat = 16
    let vPad:         CGFloat = 10
    let maxTextWidth: CGFloat = 300
    let cornerRadius: CGFloat = 8
    // Match the device's native scale so the texture isn't resampled on
    // Retina/Pro displays (where UIScreen.scale == 3) — fixes the blurry look.
    let renderScale:  CGFloat = UIScreen.main.scale

    let font = UIFont.systemFont(ofSize: fontSize, weight: .semibold)

    let shadow = NSShadow()
    shadow.shadowColor      = UIColor.black.withAlphaComponent(0.85)
    shadow.shadowOffset     = CGSize(width: 0, height: 1)
    shadow.shadowBlurRadius = 4

    let attrs: [NSAttributedString.Key: Any] = [
      .font:            font,
      .foregroundColor: UIColor.white,
      .shadow:          shadow,
    ]

    // Measure the text to size the canvas tightly around it.
    let measured = (text as NSString).boundingRect(
      with: CGSize(width: maxTextWidth, height: 200),
      options: [.usesLineFragmentOrigin, .usesFontLeading],
      attributes: attrs,
      context: nil
    )
    let textW  = ceil(measured.width)
    let textH  = ceil(measured.height)
    let totalW = min(textW + hPad * 2, maxTextWidth + hPad * 2)
    let totalH = textH + vPad * 2

    UIGraphicsBeginImageContextWithOptions(
      CGSize(width: totalW, height: totalH),
      false,       // transparent background
      renderScale
    )
    defer { UIGraphicsEndImageContext() }

    guard let ctx = UIGraphicsGetCurrentContext() else { return UIImage() }

    // Rounded pill background
    let pillPath = UIBezierPath(
      roundedRect: CGRect(origin: .zero, size: CGSize(width: totalW, height: totalH)),
      cornerRadius: cornerRadius
    )
    ctx.setFillColor(UIColor.black.withAlphaComponent(0.72).cgColor)
    ctx.addPath(pillPath.cgPath)
    ctx.fillPath()

    // Draw text, horizontally centred inside the pill
    let textX = (totalW - textW) / 2
    (text as NSString).draw(
      in: CGRect(x: textX, y: vPad, width: textW, height: textH),
      withAttributes: attrs
    )

    return UIGraphicsGetImageFromCurrentImageContext() ?? UIImage()
  }

  /// Resolves the Material Icons font by trying progressively wider lookups:
  ///   1. `"<family>-Regular"` — the PostScript name registered by the OTF.
  ///   2. `family` — the bare family name Flutter sends (`"MaterialIcons"`).
  ///   3. Full family-name scan — walks every registered UIFont family and
  ///      returns the first font whose family contains "material" (case-
  ///      insensitive). This survives minor PostScript-name discrepancies
  ///      between the bundled OTF and the system registry.
  private func resolvedMaterialFont(family: String, size: CGFloat) -> UIFont? {
    if let f = UIFont(name: "\(family)-Regular", size: size) { return f }
    if let f = UIFont(name: family,              size: size) { return f }
    for familyName in UIFont.familyNames where
        familyName.localizedCaseInsensitiveContains("material") {
      for fontName in UIFont.fontNames(forFamilyName: familyName) {
        if let f = UIFont(name: fontName, size: size) {
          print("[ARPlatformView] ✅ Resolved '\(family)' → '\(fontName)' via family scan")
          return f
        }
      }
    }
    return nil
  }

  /// Renders a single Material Icons glyph, centred on a transparent 128×128
  /// bitmap. Used as the diffuse texture for the icon layer of the category
  /// billboard.
  ///
  /// Font-lookup uses [resolvedMaterialFont] which tries three strategies before
  /// falling back to a visible white dot so the icon layer is never invisible.
  private func makeGlyphImage(codePoint: Int, fontFamily: String, color: UIColor) -> UIImage {
    let size: CGFloat = 128
    UIGraphicsBeginImageContextWithOptions(CGSize(width: size, height: size), false, 2)
    defer { UIGraphicsEndImageContext() }

    guard let ctx = UIGraphicsGetCurrentContext() else { return UIImage() }

    let fontSize: CGFloat = 88
    let resolvedFont = resolvedMaterialFont(family: fontFamily, size: fontSize)

    if let font = resolvedFont, let scalar = UnicodeScalar(codePoint) {
      let glyph = String(scalar)
      let attrs: [NSAttributedString.Key: Any] = [
        .font:            font,
        .foregroundColor: color,
      ]
      let bounds = (glyph as NSString).size(withAttributes: attrs)
      let origin = CGPoint(
        x: (size - bounds.width)  / 2.0,
        y: (size - bounds.height) / 2.0
      )
      (glyph as NSString).draw(at: origin, withAttributes: attrs)
    } else {
      // Font not available or invalid codepoint — draw a solid dot so the
      // icon plane is still visually present rather than an invisible blank.
      print("[ARPlatformView] ⚠️ Font '\(fontFamily)' not found — "
            + "rendering fallback dot for codepoint 0x\(String(codePoint, radix: 16))")
      let inset: CGFloat = 28
      ctx.setFillColor(color.cgColor)
      ctx.fillEllipse(in: CGRect(
        x: inset, y: inset,
        width: size - inset * 2, height: size - inset * 2
      ))
    }

    return UIGraphicsGetImageFromCurrentImageContext() ?? UIImage()
  }

  // MARK: - LiDAR depth-occlusion shader + pipeline

  /// One-shot walk through `container` at placement time to collect every
  /// material with the occlusion shader modifier.  The per-frame uniform pump
  /// then iterates a flat array instead of paying for `enumerateHierarchy`.
  private func registerOcclusionMaterials(for placeId: String, container: SCNNode) {
    guard sceneDepthSupported else { return }
    var collected: [SCNMaterial] = []
    container.enumerateHierarchy { child, _ in
      guard let mats = child.geometry?.materials else { return }
      for mat in mats where mat.shaderModifiers?[.fragment] != nil {
        collected.append(mat)
      }
    }
    placeOcclusionMaterials[placeId] = collected
    occlusionMaterialsCache.append(contentsOf: collected)
  }

  private func unregisterOcclusionMaterials(for placeId: String) {
    guard let removed = placeOcclusionMaterials.removeValue(forKey: placeId),
          !removed.isEmpty else { return }
    let removedSet = Set(removed.map { ObjectIdentifier($0) })
    occlusionMaterialsCache.removeAll { removedSet.contains(ObjectIdentifier($0)) }
  }

  /// Attaches the fragment-stage shader modifier to `material` on LiDAR-capable
  /// devices. On non-LiDAR hardware this is a no-op so there is zero shader
  /// overhead on the fallback code path.
  private func applyDepthOcclusionModifier(to material: SCNMaterial) {
    guard sceneDepthSupported else { return }
    material.shaderModifiers = [.fragment: Self.occlusionFragmentModifier]
    material.setValue(NSNumber(value: 0.0),              forKey: "u_occlusionEnabled")
    material.setValue(NSValue(scnMatrix4: SCNMatrix4Identity), forKey: "u_displayTransform")
    material.setValue(NSNumber(value: Self.kOcclusionDepthBiasMeters), forKey: "u_occlusionBias")
    material.setValue(NSNumber(value: Self.kOcclusionMaxRangeMeters),  forKey: "u_occlusionMaxRange")
    material.setValue(NSNumber(value: Self.kOcclusionGhostAlpha),      forKey: "u_occlusionGhostAlpha")
    material.setValue(NSNumber(value: 0.0),              forKey: "u_occlusionHardCull")
  }

  /// Fragment shader that softens POI fragments where LiDAR reports a closer
  /// real-world surface. Instead of hard-discarding (which made trees/people
  /// completely hide the beacon and caused harsh flicker), the fragment's
  /// alpha is multiplied by `u_occlusionGhostAlpha` so the user still sees a
  /// translucent "ghost" of the POI through the obstacle. Set
  /// `u_occlusionHardCull > 0.5` to fall back to legacy discard behaviour.
  private static let occlusionFragmentModifier: String = """
  #pragma arguments
  texture2d<float, access::sample> u_depthTex;
  float4x4 u_displayTransform;
  float u_occlusionEnabled;
  float u_occlusionBias;
  float u_occlusionMaxRange;
  float u_occlusionGhostAlpha;
  float u_occlusionHardCull;

  #pragma body
  if (u_occlusionEnabled > 0.5) {
      float4 clip = scn_frame.projectionTransform * float4(_surface.position, 1.0);
      if (clip.w > 0.0) {
          float2 ndc      = clip.xy / clip.w;
          float2 screenUV = ndc * 0.5 + 0.5;
          screenUV.y      = 1.0 - screenUV.y;
          float4 mapped   = u_displayTransform * float4(screenUV, 0.0, 1.0);
          float2 depthUV  = mapped.xy;
          if (depthUV.x >= 0.0 && depthUV.x <= 1.0 &&
              depthUV.y >= 0.0 && depthUV.y <= 1.0) {
              constexpr sampler s(mag_filter::linear, min_filter::linear,
                                  address::clamp_to_edge);
              float realDepth = u_depthTex.sample(s, depthUV).r;
              float fragDepth = -_surface.position.z;
              if (realDepth > 0.0 && realDepth < u_occlusionMaxRange) {
                  float delta = fragDepth - (realDepth + u_occlusionBias);
                  if (delta > 0.0) {
                      if (u_occlusionHardCull > 0.5) {
                          discard_fragment();
                      } else {
                          _output.color.a   *= u_occlusionGhostAlpha;
                          _output.color.rgb  = mix(_output.color.rgb, float3(1.0), 0.15);
                      }
                  }
              }
          }
      }
  }
  """

  // MARK: - ARSessionDelegate

  func session(_ session: ARSession, cameraDidChangeTrackingState camera: ARCamera) {
    applyDepthRange()
    print("[ARPlatformView] Tracking state: \(camera.trackingState)")
  }

  /// Per-frame LiDAR depth pump. Converts the smoothed depth CVPixelBuffer into
  /// a Metal texture and pushes it (plus the viewport→depth UV transform) onto
  /// every POI material's occlusion shader uniforms.
  func session(_ session: ARSession, didUpdate frame: ARFrame) {
    guard sceneDepthSupported else { return }
    guard sceneDepthOcclusionEnabled else {
      propagateOcclusionUniforms()  // ensure u_occlusionEnabled=0 is flushed
      return
    }

    // Stride the expensive depth-texture rebuild down to ~10 Hz. The LiDAR
    // depth map drifts slowly relative to camera motion, so per-frame churn
    // here is the dominant cause of the camera-on memory pressure.
    depthFrameCounter &+= 1
    guard depthFrameCounter % Self.kOcclusionUpdateStride == 0 else { return }

    guard let sceneDepth = frame.smoothedSceneDepth ?? frame.sceneDepth else { return }

    // Run the temporal blob-rejection EMA on the raw LiDAR depth before binding
    // it to the occlusion shader. This is what stops moving people/cars from
    // making the AR beacon flicker — the EMA holds the stable wall depth while
    // transient near-camera blobs (delta > kTemporalDepthBlobDeltaMeters) are
    // rejected until they persist for kTemporalDepthBlobMaxFrames frames.
    guard let filteredTex = updateTemporalDepth(from: sceneDepth.depthMap) else {
      return
    }

    let viewportSize = arSCNView.bounds.size
    if viewportSize.width > 0 && viewportSize.height > 0 {
      let dt = frame.displayTransform(for: Self.currentUIInterfaceOrientation(),
                                      viewportSize: viewportSize)
      currentDisplayTransform = Self.affineToSCNMatrix(dt.inverted())
    }

    if depthMaterialProperty == nil {
      depthMaterialProperty = SCNMaterialProperty(contents: filteredTex)
    } else {
      depthMaterialProperty?.contents = filteredTex
    }
    propagateOcclusionUniforms()

    // Periodic Metal texture-cache flush prevents unbounded IOSurface growth.
    if let cache = depthTextureCache {
      depthCacheFlushTick &+= 1
      if depthCacheFlushTick >= Self.kOcclusionFlushEveryNStrides {
        depthCacheFlushTick = 0
        CVMetalTextureCacheFlush(cache, 0)
      }
    }
  }

  /// Downsamples the raw LiDAR depth buffer into a fixed-size CPU EMA, applies
  /// moving-blob rejection per pixel, and uploads the result to a Metal texture
  /// that's bound to the occlusion shader in place of the raw depth map.
  ///
  /// Returns nil if the Metal device or pixel buffer can't be locked.
  private func updateTemporalDepth(from depthMap: CVPixelBuffer) -> MTLTexture? {
    guard let device = metalDevice else { return nil }

    let outW = Self.kTemporalDepthWidth
    let outH = Self.kTemporalDepthHeight
    let pixelCount = outW * outH

    if temporalDepthTexture == nil {
      let desc = MTLTextureDescriptor.texture2DDescriptor(
        pixelFormat: .r32Float,
        width: outW, height: outH,
        mipmapped: false
      )
      desc.usage = [.shaderRead]
      desc.storageMode = .shared
      temporalDepthTexture = device.makeTexture(descriptor: desc)
    }
    guard let texture = temporalDepthTexture else { return nil }

    if temporalDepthEMA.count != pixelCount {
      temporalDepthEMA       = Array(repeating: 0, count: pixelCount)
      temporalDepthBlobFrames = Array(repeating: 0, count: pixelCount)
      temporalDepthInitialised = false
    }

    CVPixelBufferLockBaseAddress(depthMap, .readOnly)
    defer { CVPixelBufferUnlockBaseAddress(depthMap, .readOnly) }

    guard let base = CVPixelBufferGetBaseAddress(depthMap) else { return nil }
    let inW       = CVPixelBufferGetWidth(depthMap)
    let inH       = CVPixelBufferGetHeight(depthMap)
    let rowStride = CVPixelBufferGetBytesPerRow(depthMap) / MemoryLayout<Float>.size

    let alpha     = Self.kTemporalDepthEMAAlpha
    let blobDelta = Self.kTemporalDepthBlobDeltaMeters
    let blobMax   = Self.kTemporalDepthBlobMaxFrames
    let firstFrame = !temporalDepthInitialised

    temporalDepthEMA.withUnsafeMutableBufferPointer { emaBuf in
      temporalDepthBlobFrames.withUnsafeMutableBufferPointer { blobBuf in
        let src = base.assumingMemoryBound(to: Float.self)
        for j in 0..<outH {
          // Sample the centre of each downsampled cell for stability.
          let sy = min(inH - 1, (j * inH + inH / 2) / outH)
          let rowBase = sy * rowStride
          let outRow  = j * outW
          for i in 0..<outW {
            let sx = min(inW - 1, (i * inW + inW / 2) / outW)
            let sample = src[rowBase + sx]
            let idx = outRow + i

            if firstFrame || emaBuf[idx] <= 0 {
              emaBuf[idx]  = sample
              blobBuf[idx] = 0
              continue
            }
            if sample <= 0 {
              // Invalid LiDAR reading — leave EMA alone.
              continue
            }

            let diff = abs(sample - emaBuf[idx])
            if diff > blobDelta {
              if blobBuf[idx] >= blobMax {
                // Persistent change — accept as the new stable depth.
                emaBuf[idx]  = sample
                blobBuf[idx] = 0
              } else {
                blobBuf[idx] &+= 1
              }
            } else {
              blobBuf[idx] = 0
              emaBuf[idx]  = emaBuf[idx] + (sample - emaBuf[idx]) * alpha
            }
          }
        }
      }
    }
    temporalDepthInitialised = true

    temporalDepthEMA.withUnsafeBytes { rawBuf in
      guard let baseAddr = rawBuf.baseAddress else { return }
      let region = MTLRegionMake2D(0, 0, outW, outH)
      texture.replace(region: region,
                      mipmapLevel: 0,
                      withBytes: baseAddr,
                      bytesPerRow: outW * MemoryLayout<Float>.size)
    }

    return texture
  }

  /// CPU-side sample of the temporal EMA depth buffer at a UV coordinate.
  /// Returns nil if the EMA isn't ready, the UV is out of range, or the
  /// sampled pixel is invalid (zero).
  private func sampleTemporalDepth(uvX: Float, uvY: Float) -> Float? {
    guard temporalDepthInitialised,
          uvX >= 0, uvX <= 1, uvY >= 0, uvY <= 1 else { return nil }
    let w = Self.kTemporalDepthWidth
    let h = Self.kTemporalDepthHeight
    let x = min(w - 1, max(0, Int(uvX * Float(w))))
    let y = min(h - 1, max(0, Int(uvY * Float(h))))
    let v = temporalDepthEMA[y * w + x]
    return v > 0 ? v : nil
  }

  private func propagateOcclusionUniforms() {
    // Flat cache built at anchor placement — no SceneKit hierarchy walks here.
    guard !occlusionMaterialsCache.isEmpty else { return }

    let depthProp  = depthMaterialProperty
    let enabledNum = NSNumber(value: sceneDepthOcclusionEnabled ? 1.0 : 0.0)
    let xformVal   = NSValue(scnMatrix4: currentDisplayTransform)
    let biasNum    = NSNumber(value: Self.kOcclusionDepthBiasMeters)
    let rangeNum   = NSNumber(value: Self.kOcclusionMaxRangeMeters)
    let ghostNum   = NSNumber(value: Self.kOcclusionGhostAlpha)
    let hardCullNum = NSNumber(value: 0.0)

    for mat in occlusionMaterialsCache {
      if let depthProp { mat.setValue(depthProp, forKey: "u_depthTex") }
      mat.setValue(xformVal,   forKey: "u_displayTransform")
      mat.setValue(enabledNum, forKey: "u_occlusionEnabled")
      mat.setValue(biasNum,    forKey: "u_occlusionBias")
      mat.setValue(rangeNum,   forKey: "u_occlusionMaxRange")
      mat.setValue(ghostNum,   forKey: "u_occlusionGhostAlpha")
      mat.setValue(hardCullNum, forKey: "u_occlusionHardCull")
    }
  }

  private static func affineToSCNMatrix(_ t: CGAffineTransform) -> SCNMatrix4 {
    var m = SCNMatrix4Identity
    m.m11 = Float(t.a);  m.m12 = Float(t.b);  m.m13 = 0; m.m14 = 0
    m.m21 = Float(t.c);  m.m22 = Float(t.d);  m.m23 = 0; m.m24 = 0
    m.m31 = 0;           m.m32 = 0;           m.m33 = 1; m.m34 = 0
    m.m41 = Float(t.tx); m.m42 = Float(t.ty); m.m43 = 0; m.m44 = 1
    return m
  }

  private static func currentUIInterfaceOrientation() -> UIInterfaceOrientation {
    if let scene = UIApplication.shared.connectedScenes
        .compactMap({ $0 as? UIWindowScene })
        .first(where: { $0.activationState == .foregroundActive })
        ?? UIApplication.shared.connectedScenes
          .compactMap({ $0 as? UIWindowScene }).first {
      return scene.interfaceOrientation
    }
    return .portrait
  }

  func session(_ session: ARSession, didFailWithError error: Error) {
    print("[ARPlatformView] ❌ ARSession failed: \(error.localizedDescription)")
  }

  func sessionWasInterrupted(_ session: ARSession) {
    print("[ARPlatformView] ARSession interrupted")
    arFrameTimer?.invalidate()
  }

  func sessionInterruptionEnded(_ session: ARSession) {
    print("[ARPlatformView] ARSession interruption ended — restarting")
    // Rebuild a synthetic MethodCall so initSession() can read arguments.
    let fakeCall = FlutterMethodCall(methodName: "initSession", arguments: nil)
    initSession(call: fakeCall, result: { _ in })
  }

  // MARK: - getGeospatialAccuracy

  /// Mirrors the GeospatialPlugin.getGeospatialAccuracy response shape so the
  /// Dart service can parse it without any changes.
  ///
  /// Priority:
  ///   1. ARCore GARSession `cameraGeospatialTransform` — the authoritative
  ///      accuracy for terrain-anchor placement (non-nil only while tracking).
  ///   2. ARGeoTrackingStatus (Apple VPS) — consulted only when ARCore hasn't
  ///      provided an accuracy estimate yet.
  ///   3. CLLocation (GPS) — final fallback when neither AR layer is active.
  private func getGeospatialAccuracy(result: FlutterResult) {
    var hAcc         = 0.0
    var vAcc         = 0.0
    var hdgAcc       = 5.0
    var trackingMode = "INERTIAL"
    var sessionState = "Initializing"
    var earthState   = "Disabled"

    // ── GARSession earth state + ARCore accuracy ──────────────────────────
    // `GAREarth.cameraGeospatialTransform` is non-nil only while
    // `earth.trackingState == .tracking`, so a nil-check doubles as a
    // tracking-state check (per the ARCore iOS header docs).
    // This is the signal that terrain anchors will resolve successfully, so
    // use it as the primary gate for the Dart-side placement threshold.
    if let garSess = garSession,
       let frame   = arSCNView.session.currentFrame {
      do {
        let garFrame = try garSess.update(frame)
        switch garFrame.earth?.earthState {
        case .enabled:
          earthState = "Enabled"
        case .errorInternal:
          earthState = "ErrorInternal"
        case .errorNotAuthorized:
          earthState = "ErrorNotAuthorized"
        case .errorResourceExhausted:
          earthState = "ErrorResourceExhausted"
        default:
          earthState = "Disabled"
        }
        if let geo = garFrame.earth?.cameraGeospatialTransform {
          hAcc         = geo.horizontalAccuracy
          vAcc         = geo.verticalAccuracy
          hdgAcc       = geo.orientationYawAccuracy
          trackingMode = "ARCore"
          sessionState = "Tracking"
        }
      } catch {
        // Non-fatal — earthState stays "Disabled".
      }
    }

    // ── ARGeoTrackingStatus (Apple Maps VPS) ──────────────────────────────
    // Only used when ARCore earth hasn't provided an accuracy value above.
    if hAcc == 0 {
      if #available(iOS 14.0, *),
         let frame     = arSCNView.session.currentFrame,
         let geoStatus = frame.geoTrackingStatus {
        switch geoStatus.state {
        case .localized:
          hAcc = 3.0;  vAcc = 2.0
          trackingMode = "VPS";  sessionState = "Tracking"
        case .localizing:
          hAcc = 15.0; vAcc = 8.0
          sessionState = "Localizing"
        case .initializing:
          hAcc = 25.0; vAcc = 12.0
        default:
          break
        }
      }
    }

    // ── GPS fallback ──────────────────────────────────────────────────────
    guard let loc = latestLocation else {
      result([String: Any]())
      return
    }

    if hAcc == 0, loc.horizontalAccuracy > 0 {
      hAcc = loc.horizontalAccuracy
      vAcc = loc.verticalAccuracy > 0 ? loc.verticalAccuracy : hAcc * 1.5
    }

    guard hAcc > 0 else {
      result([String: Any]())
      return
    }

    let heading: Double = {
      if let h = latestHeading, h.trueHeading >= 0 { return h.trueHeading }
      return loc.course >= 0 ? loc.course : 0.0
    }()
    if let h = latestHeading { hdgAcc = h.headingAccuracy }

    result([
      "horizontalAccuracy"  : hAcc,
      "verticalAccuracy"    : vAcc,
      "headingAccuracy"     : hdgAcc,
      "heading"             : heading,
      "latitude"            : loc.coordinate.latitude,
      "longitude"           : loc.coordinate.longitude,
      "altitude"            : loc.altitude,
      "trackingMode"        : trackingMode,
      "sessionState"        : sessionState,
      "vpsAvailability"     : vpsAvailability,
      "earthState"          : earthState,
      "sceneDepthSupported" : sceneDepthSupported,
      "lastSkipReason"      : lastSkipReason,
      "pendingPlacements"   : pendingPlacements.count,
    ] as [String: Any])
  }

  // MARK: - CLLocationManagerDelegate

  func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
    let status = manager.authorizationStatus
    print("[ARPlatformView][Location] Authorization changed: \(describe(status))")
    if isLocationAuthorized(status) {
      manager.startUpdatingLocation()
      manager.startUpdatingHeading()
      print("[ARPlatformView][Location] Authorized — started location + heading updates")
    }
  }

  func locationManager(_ manager: CLLocationManager,
                       didChangeAuthorization status: CLAuthorizationStatus) {
    print("[ARPlatformView][Location] Legacy authorization callback: \(describe(status))")
    if isLocationAuthorized(status) {
      manager.startUpdatingLocation()
      manager.startUpdatingHeading()
      print("[ARPlatformView][Location] Authorized (legacy callback) — started updates")
    }
  }

  func locationManager(_ manager: CLLocationManager,
                        didUpdateLocations locations: [CLLocation]) {
    latestLocation = locations.last
  }

  func locationManager(_ manager: CLLocationManager,
                        didUpdateHeading newHeading: CLHeading) {
    latestHeading = newHeading
  }

  // MARK: - Helpers

  private func applyDepthRange() {
    arSCNView.pointOfView?.camera?.zNear = 0.01
    arSCNView.pointOfView?.camera?.zFar  = 1_000.0
  }

  private func currentLocationAuthorizationStatus() -> CLAuthorizationStatus {
    if #available(iOS 14.0, *) {
      return locationManager.authorizationStatus
    }
    return CLLocationManager.authorizationStatus()
  }

  private func isLocationAuthorized(_ status: CLAuthorizationStatus) -> Bool {
    switch status {
    case .authorizedAlways, .authorizedWhenInUse:
      return true
    default:
      return false
    }
  }

  private func describe(_ status: CLAuthorizationStatus) -> String {
    switch status {
    case .authorizedAlways:
      return "authorizedAlways"
    case .authorizedWhenInUse:
      return "authorizedWhenInUse"
    case .denied:
      return "denied"
    case .restricted:
      return "restricted"
    case .notDetermined:
      return "notDetermined"
    @unknown default:
      return "unknown"
    }
  }

  private func describe(_ availability: GARVPSAvailability) -> String {
    switch availability {
    case .available:
      return "available"
    case .unavailable:
      return "unavailable"
    case .errorInternal:
      return "errorInternal"
    case .errorNetworkConnection:
      return "errorNetworkConnection"
    case .unknown:
      return "unknown"
    @unknown default:
      return "unknown(\(availability.rawValue))"
    }
  }
}

// MARK: - UIColor hex parsing

extension UIColor {
  /// Parses a `#RRGGBB` (or `RRGGBB`) hex string into a `UIColor`.
  /// Returns `nil` on malformed input so the caller can fall back to a default.
  static func fromHex(_ hex: String) -> UIColor? {
    var s = hex.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
    if s.hasPrefix("#") { s.removeFirst() }
    guard s.count == 6, let rgb = UInt32(s, radix: 16) else { return nil }
    let r = CGFloat((rgb >> 16) & 0xFF) / 255.0
    let g = CGFloat((rgb >> 8) & 0xFF) / 255.0
    let b = CGFloat(rgb & 0xFF) / 255.0
    return UIColor(red: r, green: g, blue: b, alpha: 1.0)
  }
}
