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

  // MARK: - Anchors

  /// Maps Flutter-issued UUID strings to the live ARAnchor in the session.
  private var anchorMap: [String: ARAnchor] = [:]

  /// Maps Place IDs to the live GARAnchor returned by ARCore terrain
  /// resolution.  Terrain anchors don't go through ARSCNViewDelegate, so we
  /// also keep a parallel map of the SceneKit nodes whose simdTransform we
  /// update each frame from `garFrame.anchors`.
  private var terrainAnchorMap:   [String: GARAnchor] = [:]
  private var terrainAnchorNodes: [String: SCNNode]   = [:]

  // MARK: - Channel

  private var methodChannel: FlutterMethodChannel?

  // MARK: - Location

  private let locationManager = CLLocationManager()
  private var latestLocation: CLLocation?
  private var latestHeading:  CLHeading?

  // MARK: - VPS availability

  /// Cached result from the last `checkVpsAvailability` call.
  private var vpsAvailability: String = "Unknown"

  // MARK: - LiDAR SceneDepth occlusion

  /// True when the running ARConfiguration accepted `.smoothedSceneDepth`
  /// (LiDAR-equipped devices only: iPhone 12 Pro and later, iPad Pro).
  private var sceneDepthSupported: Bool = false

  /// Runtime switch. Auto-enabled on supported hardware; Flutter can override
  /// via `setSceneDepthOcclusion` for debug A/B comparison.
  private var sceneDepthOcclusionEnabled: Bool = false

  /// CVMetalTextureCache-backed depth texture, refreshed each ARFrame.
  /// Held as a strong ref so the MTLTexture stays valid for SceneKit sampling.
  private var depthTextureCache: CVMetalTextureCache?
  private var currentDepthTextureRef: CVMetalTexture?
  private var depthMaterialProperty: SCNMaterialProperty?

  /// Latest 4x4 affine (viewport-UV → depth-buffer-UV) derived from
  /// ARFrame.displayTransform. Pushed to each POI material every frame.
  private var currentDisplayTransform: SCNMatrix4 = SCNMatrix4Identity

  /// Depth tolerance (metres) for the LiDAR occlusion shader.
  ///
  /// A POI billboard is occluded only when the LiDAR-measured surface is
  /// **more than this many metres closer** than the billboard fragment.
  /// Must be wide enough to absorb GPS / VPS horizontal error in dense
  /// urban areas (Taksim-class: 4-10 m) so terrain anchors placed a few
  /// metres behind their true POI aren't hidden by the wall in front.
  ///
  /// 5 cm (the original z-fighting bias) caused a hard cut in Istiklal;
  /// 6 m turns occlusion into a soft hint rather than a visibility gate.
  private static let kOcclusionDepthBiasMeters: Float = 6.0

  /// Upper range (metres) beyond which LiDAR readings are ignored for
  /// occlusion. LiDAR tops out around 5 m on iPhone anyway, but this also
  /// prevents any stray far-field sample from hiding a 50 m billboard.
  private static let kOcclusionMaxRangeMeters: Float = 8.0

  // MARK: - VPS pre-session check

  /// Timer that monitors earth tracking state after session init.
  /// If after 10 s the device has not localized, we emit `vpsStatusChanged`.
  private var vpsCheckTimer: Timer?
  private var vpsCheckElapsed: Int = 0
  /// Seconds to wait for earth-tracking before giving up on the pre-session
  /// check.  10 s was too short in slow-network / cold-start conditions;
  /// 30 s gives ARCore enough time to receive its first VPS network response.
  private static let vpsCheckTimeoutSeconds = 30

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
    verifyBundledFonts()
  }

  deinit {
    teardownSession()
    locationManager.stopUpdatingLocation()
    locationManager.stopUpdatingHeading()
    locationManager.delegate = nil
    methodChannel?.setMethodCallHandler(nil)
    methodChannel = nil
    arSCNView.delegate = nil
    arSCNView.session.delegate = nil
  }

  // MARK: - FlutterPlatformView

  func view() -> UIView { arSCNView }

  // MARK: - Setup helpers

  private func setupARSCNView() {
    arSCNView.delegate = self
    arSCNView.session.delegate = self
    arSCNView.automaticallyUpdatesLighting = true
    arSCNView.autoenablesDefaultLighting = true
    // Depth range: 1 cm near (no z-fighting) / 1 km far (distant anchors visible).
    // ARKit resets pointOfView on session start, so we also re-apply in
    // session(_:cameraDidChangeTrackingState:).
    applyDepthRange()

    if let device = arSCNView.device ?? MTLCreateSystemDefaultDevice() {
      var cache: CVMetalTextureCache?
      let status = CVMetalTextureCacheCreate(
        kCFAllocatorDefault, nil, device, nil, &cache
      )
      if status == kCVReturnSuccess {
        depthTextureCache = cache
      } else {
        print("[ARPlatformView] ⚠️ CVMetalTextureCacheCreate failed (status=\(status)) — occlusion disabled")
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
    guard let apiKey = IOSDotEnv.arGeospatialApiKey else {
      print("[ARPlatformView] ❌ AR_GEOSPATIAL_API_KEY missing from bundled .env — GARSession not started")
      return
    }

    do {
      let session = try GARSession(apiKey: apiKey, bundleIdentifier: "com.ku.activeapp")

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

  // MARK: - initSession

  private func initSession(call: FlutterMethodCall, result: FlutterResult) {
    let args        = call.arguments as? [String: Any]
    let skipVpsCheck = args?["skipVpsCheck"] as? Bool ?? false

    // Ensure any previous run is fully stopped before re-starting.
    teardownSession()
    // `teardownSession` clears `garSession`; recreate it before ARKit runs again.
    setupGARSession()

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

    // LiDAR gate: request smoothedSceneDepth only if the chosen configuration
    // supports it (iPhone 12 Pro / iPad Pro and later). supportsFrameSemantics
    // is a class method on ARConfiguration, so probing via `type(of: config)`
    // works for both ARGeoTrackingConfiguration and ARWorldTrackingConfiguration.
    let wantedSemantics: ARConfiguration.FrameSemantics = [.smoothedSceneDepth]
    if type(of: config).supportsFrameSemantics(wantedSemantics) {
      config.frameSemantics.insert(.smoothedSceneDepth)
      sceneDepthSupported = true
      sceneDepthOcclusionEnabled = true
      print("[ARPlatformView] ✅ LiDAR smoothedSceneDepth enabled — occlusion ON")
    } else {
      sceneDepthSupported = false
      sceneDepthOcclusionEnabled = false
      print("[ARPlatformView] LiDAR smoothedSceneDepth unsupported on this device — occlusion OFF")
    }

    arSCNView.session.run(config, options: [.resetTracking, .removeExistingAnchors])
    startFrameFeedTimer()
    if !skipVpsCheck {
      startVpsPreSessionCheck()
    } else {
      print("[ARPlatformView] VPS pre-session check skipped (local test mode)")
    }
    result(nil)
  }

  // MARK: - Local test sphere

  /// Places a 2-D billboard sphere 1.5 m in front of the camera for local
  /// testing (no geospatial anchors required).  Retries every 300 ms until
  /// the ARKit camera node is available.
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

    let node    = makeBillboardNode()
    node.name   = "test_sphere"  // identifiable for removal on re-spawn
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
  /// a billboard sphere.  Returns {"anchorId": String} to Flutter.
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

    let altitude = args["altitude"] as? Double
    let coord    = CLLocationCoordinate2D(latitude: lat, longitude: lng)

    guard #available(iOS 14.0, *) else {
      result(FlutterError(code: "IOS_VERSION",
                          message: "ARGeoAnchor requires iOS 14+",
                          details: nil))
      return
    }

    let anchor: ARGeoAnchor
    if let alt = altitude {
      anchor = ARGeoAnchor(coordinate: coord, altitude: alt)
    } else {
      anchor = ARGeoAnchor(coordinate: coord)   // terrain-relative
    }

    arSCNView.session.add(anchor: anchor)

    let anchorId = UUID().uuidString
    anchorMap[anchorId] = anchor
    let altDesc = altitude.map { String($0) } ?? "terrain"
    print("[ARPlatformView] ✅ placeAnchor id=\(anchorId) lat=\(lat) lng=\(lng) alt=\(altDesc)")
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
    let displayName         = args["name"] as? String
    let tintColor           = (args["colorHex"] as? String).flatMap(UIColor.fromHex) ?? .cyan
    // Category-Driven Discovery: Flutter forwards IconData.codePoint + fontFamily
    // so the native billboard can draw the Material Icon glyph on top of the
    // tinted disc. Nil-safe — omitting both falls back to the plain tinted
    // circle used by the legacy path.
    let iconCodePoint   = args["iconCodePoint"] as? Int
    let iconFontFamily  = args["iconFontFamily"] as? String ?? "MaterialIcons"

    // Diagnostic: confirm icon parameters arrived from Flutter intact.
    if let cp = iconCodePoint {
      print("[ARPlatformView] placeTerrainAnchor '\(placeId)' "
            + "— iconCodePoint=0x\(String(cp, radix: 16)) "
            + "fontFamily='\(iconFontFamily)' "
            + "colorHex='\(args["colorHex"] as? String ?? "nil")'")
    } else {
      print("[ARPlatformView] placeTerrainAnchor '\(placeId)' "
            + "— no iconCodePoint received (plain disc will be rendered)")
    }

    guard let garSess = garSession else {
      result(FlutterError(code: "GAR_NOT_READY",
                          message: "GARSession is not initialised",
                          details: nil))
      return
    }

    // Pre-spawn the billboard node so we have something to update each frame
    // once the terrain resolution completes.  Hidden until first tracking pose.
    let node = makeCategoryBillboardNode(
      name: displayName,
      tint: tintColor,
      iconCodePoint: iconCodePoint,
      iconFontFamily: iconFontFamily
    )
    node.name     = placeId
    node.isHidden = true
    arSCNView.scene.rootNode.addChildNode(node)
    terrainAnchorNodes[placeId] = node

    let coord  = CLLocationCoordinate2D(latitude: lat, longitude: lng)
    let identityRot = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)

    do {
      _ = try garSess.createAnchorOnTerrain(
        coordinate: coord,
        altitudeAboveTerrain: altitudeAboveTerrain,
        eastUpSouthQAnchor: identityRot,
        completionHandler: { [weak self] anchor, terrainState in
          guard let self else { return }
          DispatchQueue.main.async {
            if let anchor = anchor, terrainState == .success {
              self.terrainAnchorMap[placeId] = anchor
              print("[ARPlatformView] ✅ placeTerrainAnchor placeId=\(placeId) resolved (state=\(terrainState.rawValue))")
            } else {
              // Resolution failed — drop the placeholder node.
              self.terrainAnchorNodes
                .removeValue(forKey: placeId)?
                .removeFromParentNode()
              print("[ARPlatformView] ❌ placeTerrainAnchor placeId=\(placeId) failed (state=\(terrainState.rawValue))")
            }
          }
        }
      )
      print("[ARPlatformView] placeTerrainAnchor placeId=\(placeId) lat=\(lat) lng=\(lng) altAbove=\(altitudeAboveTerrain) submitted")
      result(["anchorId": placeId])
    } catch {
      // Roll back the placeholder node if submission throws.
      terrainAnchorNodes.removeValue(forKey: placeId)?.removeFromParentNode()
      print("[ARPlatformView] ❌ placeTerrainAnchor submit failed: \(error.localizedDescription)")
      result(FlutterError(code: "TERRAIN_ANCHOR_FAILED",
                          message: error.localizedDescription,
                          details: nil))
    }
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

    // Terrain anchor path — owned by GARSession + a manually-placed SCNNode.
    if let garAnchor = terrainAnchorMap.removeValue(forKey: anchorId) {
      garSession?.remove(garAnchor)
      terrainAnchorNodes.removeValue(forKey: anchorId)?.removeFromParentNode()
      print("[ARPlatformView] Removed terrain anchor id=\(anchorId)")
      result(nil)
      return
    }
    // Terrain node may also exist alone if resolution is still pending.
    if let pendingNode = terrainAnchorNodes.removeValue(forKey: anchorId) {
      pendingNode.removeFromParentNode()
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

  /// Flutter-side toggle for the LiDAR depth-based occlusion shader.
  /// Silently ignored on devices where `sceneDepthSupported == false` —
  /// the Dart layer is expected to gate the UI, this is just a safety clamp.
  ///
  /// IMPORTANT: this method MUST remain configuration-only. It must NOT
  /// restart the ARSession, rebuild the GARSession, or touch
  /// `terrainAnchorMap` / `terrainAnchorNodes`. The Dart layer relies on
  /// anchor nodes, `_activePois`, and the open `ArPoiInfoCard` surviving a
  /// toggle so the UI recovers without a refetch. Flipping the flag and
  /// immediately re-propagating uniforms (below) is the whole contract.
  private func setSceneDepthOcclusion(call: FlutterMethodCall, result: FlutterResult) {
    let requested = (call.arguments as? [String: Any])?["enabled"] as? Bool ?? false
    sceneDepthOcclusionEnabled = requested && sceneDepthSupported
    print("[ARPlatformView] sceneDepthOcclusion → \(sceneDepthOcclusionEnabled) (requested=\(requested), supported=\(sceneDepthSupported))")

    // Critical: push u_occlusionEnabled to every POI material right now.
    // Waiting for the next `session(_:didUpdate:)` is unsafe — when the
    // toggle is OFF, that callback early-returns, so the stale
    // `u_occlusionEnabled = 1.0` uniform would stay on materials and the
    // shader would keep discarding fragments against a frozen depth map
    // → all spheres stay invisible until a full session restart.
    DispatchQueue.main.async { [weak self] in
      self?.propagateOcclusionUniforms()
    }
    result(nil)
  }

  // MARK: - GARSession frame feed

  private func startFrameFeedTimer() {
    arFrameTimer?.invalidate()
    arFrameTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
      guard
        let self,
        let garSess = self.garSession,
        let frame   = self.arSCNView.session.currentFrame
      else { return }
      do {
        let garFrame = try garSess.update(frame)
        self.frameCount += 1
        if self.frameCount == 1 || self.frameCount % 100 == 0 {
          print("[ARPlatformView] GARSession frame #\(self.frameCount) delivered")
        }
        self.refreshTerrainAnchorNodes(using: garFrame)
      } catch {
        if self.frameCount < 5 {
          print("[ARPlatformView] GARSession.update (non-fatal): \(error.localizedDescription)")
        }
      }
    }
    print("[ARPlatformView] Frame-feed timer started at 10 Hz")
  }

  /// Walks `garFrame.anchors`, finds each tracked terrain anchor we placed,
  /// and copies its transform onto the matching SceneKit node.  Hides nodes
  /// whose anchor is not yet tracking so they don't flicker at the origin.
  ///
  /// Distance-based scaling is applied every tick so the billboard subtends
  /// a roughly constant angular size on screen regardless of how far the
  /// user is from the POI:
  ///   scale = max(kMinBillboardScale, dist_metres × kBillboardScaleFactor)
  ///
  /// Target: ~5° horizontal angular width at all distances.
  ///   kBillboardScaleFactor = tan(2.5°) / (plane_half_width=0.125) ≈ 0.35
  private static let kBillboardScaleFactor: Float = 0.35
  private static let kMinBillboardScale:    Float = 0.50   // clamp near-zero at sub-metre

  private func refreshTerrainAnchorNodes(using garFrame: GARFrame) {
    guard !terrainAnchorMap.isEmpty else { return }

    // Build a quick identifier→GARAnchor lookup from the frame snapshot.
    var byIdentifier: [UUID: GARAnchor] = [:]
    for anchor in garFrame.anchors {
      byIdentifier[anchor.identifier] = anchor
    }

    // Camera position in ARKit world space — used for per-anchor scale.
    let cameraPos = arSCNView.pointOfView?.simdWorldPosition ?? simd_float3(0, 0, 0)

    for (placeId, tracked) in terrainAnchorMap {
      guard
        let live = byIdentifier[tracked.identifier],
        let node = terrainAnchorNodes[placeId]
      else { continue }

      if live.trackingState == .tracking {
        // Position the node at the resolved anchor location.
        // We set simdTransform (full TRS) then immediately override the
        // scale component so the billboard maintains constant angular size.
        node.simdTransform = live.transform

        let cols     = live.transform.columns
        let anchorPos = simd_float3(cols.3.x, cols.3.y, cols.3.z)
        let dist     = max(1.0, simd_distance(cameraPos, anchorPos))
        let scale    = max(Self.kMinBillboardScale, dist * Self.kBillboardScaleFactor)
        node.simdScale = simd_float3(scale, scale, scale)

        node.isHidden = false
      } else {
        node.isHidden = true
      }
    }
  }

  // MARK: - Session teardown

  /// Fully stops timers and ARKit state so a fresh session can be created.
  private func teardownSession() {
    arFrameTimer?.invalidate()
    arFrameTimer = nil
    vpsCheckTimer?.invalidate()
    vpsCheckTimer = nil
    vpsCheckElapsed = 0
    frameCount = 0

    if let anchors = arSCNView.session.currentFrame?.anchors {
      for anchor in anchors {
        arSCNView.session.remove(anchor: anchor)
      }
    }
    anchorMap.removeAll()

    // Drop any in-flight terrain anchors and their billboards.
    for node in terrainAnchorNodes.values {
      node.removeFromParentNode()
    }
    terrainAnchorMap.removeAll()
    terrainAnchorNodes.removeAll()

    arSCNView.session.pause()
    garSession = nil
    vpsAvailability = "Unknown"

    sceneDepthSupported = false
    sceneDepthOcclusionEnabled = false
    currentDepthTextureRef = nil
    depthMaterialProperty = nil
    currentDisplayTransform = SCNMatrix4Identity
    if let cache = depthTextureCache {
      CVMetalTextureCacheFlush(cache, 0)
    }

    print("[ARPlatformView] Session teardown complete")
  }

  // MARK: - ARSCNViewDelegate — sphere rendering

  func renderer(_ renderer: SCNSceneRenderer, nodeFor anchor: ARAnchor) -> SCNNode? {
    if #available(iOS 14.0, *) {
      guard anchor is ARGeoAnchor else { return nil }
    }
    return makeBillboardNode()
  }

  /// A flat, camera-facing 2-D circle rendered as an SCNPlane with a cyan
  /// circular texture.  Full billboard (all axes free) so it always faces the
  /// camera regardless of orientation.
  private func makeBillboardNode(tint: UIColor = .cyan) -> SCNNode {
    let plane = SCNPlane(width: 0.25, height: 0.25)
    let mat   = SCNMaterial()
    mat.diffuse.contents    = makeCircleImage(fill: tint)
    mat.isDoubleSided       = true
    mat.lightingModel       = .constant  // unlit — stays bright in any lighting
    // Transparent areas of the circle texture must not write to the depth
    // buffer; without this the squared-off plane corners occlude geometry
    // that sits behind the transparent alpha region.
    mat.writesToDepthBuffer = false
    mat.readsFromDepthBuffer = true
    applyDepthOcclusionModifier(to: mat)
    plane.materials         = [mat]

    let node      = SCNNode(geometry: plane)
    node.name     = "billboard"  // callers rename to placeId
    // Render after opaque scene geometry so alpha blending sorts correctly.
    node.renderingOrder = 10

    let bb        = SCNBillboardConstraint()
    bb.freeAxes   = [.X, .Y, .Z]  // full billboard — always faces camera
    node.constraints = [bb]

    return node
  }

  /// Composes the full Category-Driven Discovery billboard:
  ///   • tinted disc (pillar colour — see `makeCircleImage`)
  ///   • white Material-Icons glyph drawn on top via Core Text
  ///   • optional SCN text label + dark pill below the disc
  ///
  /// One `SCNBillboardConstraint` is installed on the container so every child
  /// always faces the camera. Children intentionally leave `name == nil` so
  /// the tap handler's walk-up in `handleTap` still resolves to the container's
  /// `placeId`.
  private func makeCategoryBillboardNode(
    name: String?,
    tint: UIColor,
    iconCodePoint: Int?,
    iconFontFamily: String?
  ) -> SCNNode {
    let container = SCNNode()

    // ── Tinted disc ──────────────────────────────────────────────────────────
    let circlePlane = SCNPlane(width: 0.25, height: 0.25)
    let circleMat   = SCNMaterial()
    circleMat.diffuse.contents    = makeCircleImage(fill: tint)
    circleMat.isDoubleSided       = true
    circleMat.lightingModel       = .constant
    // writesToDepthBuffer = false is critical: the transparent corners of the
    // circle texture must not write to the depth buffer. Without this, the
    // full squared-off plane occludes geometry behind it even though the
    // corners appear transparent — producing the "square" instead of "circle"
    // visual reported in production.
    circleMat.writesToDepthBuffer  = false
    circleMat.readsFromDepthBuffer = true
    applyDepthOcclusionModifier(to: circleMat)
    circlePlane.materials         = [circleMat]
    let circleNode = SCNNode(geometry: circlePlane)
    container.addChildNode(circleNode)

    // ── Material-Icons glyph on top of the disc ──────────────────────────────
    // Drawn as a small SCNPlane slightly in front (+z) of the disc so the
    // billboard composite reads as "pillar colour + white glyph".
    if let codePoint = iconCodePoint {
      let iconPlane = SCNPlane(width: 0.14, height: 0.14)
      let iconMat   = SCNMaterial()
      iconMat.diffuse.contents     = makeGlyphImage(
        codePoint: codePoint,
        fontFamily: iconFontFamily ?? "MaterialIcons",
        color: .white
      )
      iconMat.isDoubleSided        = true
      iconMat.lightingModel        = .constant
      iconMat.writesToDepthBuffer  = false
      iconMat.readsFromDepthBuffer = true
      applyDepthOcclusionModifier(to: iconMat)
      iconPlane.materials          = [iconMat]
      let iconNode = SCNNode(geometry: iconPlane)
      // 5 cm in front of the disc so SceneKit's back-to-front sort for
      // transparent nodes places the icon unambiguously after the disc.
      // renderingOrder = 1 provides an explicit tie-breaker on top of depth.
      iconNode.position       = SCNVector3(0, 0, 0.05)
      iconNode.renderingOrder = 1
      container.addChildNode(iconNode)
    }

    // ── Name label below the disc — UIImage texture with shadow for legibility ──
    // Replaces the previous SCNText + separate pill approach. Rendering into a
    // UIImage gives us Core Graphics shadow, rounded pill background, and crisp
    // anti-aliasing that SCNText cannot provide.
    if let displayNameRaw = name {
      let displayName = displayNameRaw.count > 22
          ? String(displayNameRaw.prefix(20)) + "…"
          : displayNameRaw
      let labelImage = makeLabelImage(text: displayName)
      // Maintain the image's aspect ratio; fix world-width to match the disc.
      let labelWorldWidth: CGFloat  = 0.30
      let labelWorldHeight: CGFloat = labelWorldWidth
          * (labelImage.size.height / max(1, labelImage.size.width))

      let labelPlane = SCNPlane(width: labelWorldWidth, height: labelWorldHeight)
      let labelMat   = SCNMaterial()
      labelMat.diffuse.contents     = labelImage
      labelMat.isDoubleSided        = true
      labelMat.lightingModel        = .constant
      labelMat.writesToDepthBuffer  = false
      labelMat.readsFromDepthBuffer = true
      applyDepthOcclusionModifier(to: labelMat)
      labelPlane.materials          = [labelMat]

      let labelNode = SCNNode(geometry: labelPlane)
      // Centre the label just below the disc (disc bottom edge at -0.125 m).
      // renderingOrder = 1 keeps it in the same draw pass as the icon (above disc).
      labelNode.position       = SCNVector3(0, -0.18, 0)
      labelNode.renderingOrder = 1
      container.addChildNode(labelNode)
    }

    // ── Full billboard on the container — all children follow the camera ─────
    let bb = SCNBillboardConstraint()
    bb.freeAxes = [.X, .Y, .Z]
    container.constraints = [bb]
    // Render after opaque scene geometry so alpha blending sorts correctly
    // (transparent POI planes must not be depth-occluded by earlier draws).
    container.renderingOrder = 10

    return container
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
    let renderScale:  CGFloat = 2   // 2× for crisp text on Retina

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

  /// Renders a high-contrast filled circle on a transparent background.
  /// Used for POI billboards — [fill] encodes the Category-Driven Discovery
  /// pillar (e.g. Royal Gold for landmarks, Warm Terracotta for dining).
  private func makeCircleImage(fill: UIColor = .cyan) -> UIImage {
    let size: CGFloat = 128
    let rect  = CGRect(origin: .zero, size: CGSize(width: size, height: size))
    let inset = rect.insetBy(dx: 5, dy: 5)

    UIGraphicsBeginImageContextWithOptions(CGSize(width: size, height: size), false, 0)
    defer { UIGraphicsEndImageContext() }
    guard let ctx = UIGraphicsGetCurrentContext() else { return UIImage() }

    ctx.setFillColor(fill.cgColor)
    ctx.fillEllipse(in: inset)

    // White ring — kept for contrast against any tint.
    ctx.setStrokeColor(UIColor.white.cgColor)
    ctx.setLineWidth(5)
    ctx.strokeEllipse(in: inset.insetBy(dx: 3, dy: 3))

    return UIGraphicsGetImageFromCurrentImageContext() ?? UIImage()
  }

  // MARK: - LiDAR depth occlusion shader

  /// Attaches the fragment-stage occlusion modifier to a SCNMaterial, but
  /// only when the running configuration reports LiDAR depth support.
  /// On non-LiDAR devices the material is returned unchanged — zero
  /// shader overhead, so the fallback codepath stays at parity with main.
  private func applyDepthOcclusionModifier(to material: SCNMaterial) {
    guard sceneDepthSupported else { return }
    material.shaderModifiers = [.fragment: Self.occlusionFragmentModifier]

    // Seed the uniforms so the material renders cleanly even before the
    // first ARFrame arrives (u_occlusionEnabled = 0 → passthrough).
    material.setValue(NSNumber(value: 0.0),
                      forKey: "u_occlusionEnabled")
    material.setValue(NSValue(scnMatrix4: SCNMatrix4Identity),
                      forKey: "u_displayTransform")
    material.setValue(NSNumber(value: Self.kOcclusionDepthBiasMeters),
                      forKey: "u_occlusionBias")
    material.setValue(NSNumber(value: Self.kOcclusionMaxRangeMeters),
                      forKey: "u_occlusionMaxRange")
  }

  /// Fragment shader modifier that discards the POI billboard fragment when
  /// the LiDAR depth buffer reports a closer physical surface at the same
  /// screen pixel. Runs entirely on the GPU — pixel-accurate at 60 fps.
  ///
  /// Convention notes:
  ///   • `_surface.position` is camera-space. In SceneKit + Metal, Z is
  ///     negative in front of the camera, so positive distance = -z.
  ///   • `scn_frame.projectionTransform` is the current frame's projection
  ///     matrix — available to every SceneKit shader modifier.
  ///   • ARKit displayTransform maps normalized image → normalized viewport.
  ///     We upload its inverse so we can sample the depth buffer at the
  ///     same on-screen pixel our fragment lives at.
  ///   • `u_occlusionBias` (metres) must absorb GPS/VPS drift — otherwise
  ///     a POI placed behind its true location is hidden by the wall in
  ///     front. See `kOcclusionDepthBiasMeters`.
  ///   • `u_occlusionMaxRange` gates occlusion to near-field LiDAR samples
  ///     so far-field noise never clips a distant billboard.
  private static let occlusionFragmentModifier: String = """
  #pragma arguments
  texture2d<float, access::sample> u_depthTex;
  float4x4 u_displayTransform;
  float u_occlusionEnabled;
  float u_occlusionBias;
  float u_occlusionMaxRange;

  #pragma body
  if (u_occlusionEnabled > 0.5) {
      float4 clip = scn_frame.projectionTransform * float4(_surface.position, 1.0);
      if (clip.w > 0.0) {
          float2 ndc = clip.xy / clip.w;
          float2 screenUV = ndc * 0.5 + 0.5;
          screenUV.y = 1.0 - screenUV.y;

          float4 mapped = u_displayTransform * float4(screenUV, 0.0, 1.0);
          float2 depthUV = mapped.xy;

          if (depthUV.x >= 0.0 && depthUV.x <= 1.0 &&
              depthUV.y >= 0.0 && depthUV.y <= 1.0) {
              constexpr sampler s(mag_filter::linear,
                                  min_filter::linear,
                                  address::clamp_to_edge);
              float realDepth = u_depthTex.sample(s, depthUV).r;
              float fragDepth = -_surface.position.z;
              if (realDepth > 0.0 &&
                  realDepth < u_occlusionMaxRange &&
                  fragDepth > realDepth + u_occlusionBias) {
                  discard_fragment();
              }
          }
      }
  }
  """

  // MARK: - ARSessionDelegate

  func session(_ session: ARSession, cameraDidChangeTrackingState camera: ARCamera) {
    // Re-apply depth range each time ARKit rebuilds the camera node.
    applyDepthRange()
    print("[ARPlatformView] Tracking state: \(camera.trackingState)")
  }

  // MARK: - ARSessionDelegate — LiDAR depth pump

  /// Per-frame callback. When LiDAR depth is available, converts the
  /// CVPixelBuffer into a Metal texture (via CVMetalTextureCache, zero-copy
  /// on Apple silicon), recomputes the viewport→depth-buffer UV transform,
  /// and pushes both as uniforms on every POI material.
  ///
  /// Cost is a handful of pointer rebinds per frame — the heavy lifting
  /// (depth sampling + per-fragment discard) happens in the shader modifier.
  func session(_ session: ARSession, didUpdate frame: ARFrame) {
    // Nothing to do on devices that never supported LiDAR — the shader
    // modifier is never attached in the first place.
    guard sceneDepthSupported else { return }

    // Disabled path: make sure u_occlusionEnabled=0 keeps reaching every
    // POI material even though we skip the Metal texture upload. Without
    // this, toggling off would leave materials holding the last
    // `u_occlusionEnabled = 1.0` and the shader would keep discarding.
    guard sceneDepthOcclusionEnabled else {
      propagateOcclusionUniforms()
      return
    }

    guard let cache = depthTextureCache else { return }

    guard let sceneDepth = frame.smoothedSceneDepth ?? frame.sceneDepth else {
      return
    }
    let depthMap = sceneDepth.depthMap  // kCVPixelFormatType_DepthFloat32

    let width  = CVPixelBufferGetWidth(depthMap)
    let height = CVPixelBufferGetHeight(depthMap)

    var cvTex: CVMetalTexture?
    let status = CVMetalTextureCacheCreateTextureFromImage(
      kCFAllocatorDefault,
      cache,
      depthMap,
      nil,
      .r32Float,
      width,
      height,
      0,
      &cvTex
    )

    guard status == kCVReturnSuccess,
          let cvTex,
          let mtlTex = CVMetalTextureGetTexture(cvTex)
    else { return }

    // Hold the CVMetalTexture ref so the MTLTexture doesn't get recycled
    // back into the cache before SceneKit samples it this frame.
    currentDepthTextureRef = cvTex

    // Build viewport-UV → depth-buffer-UV mapping.
    //
    // ARFrame.displayTransform(for:viewportSize:) returns a CGAffineTransform
    // that maps normalized image coords (0..1 of the captured buffer) into
    // normalized viewport coords for the given orientation. We want the
    // inverse: viewport → image.
    let viewportSize = arSCNView.bounds.size
    if viewportSize.width > 0 && viewportSize.height > 0 {
      let orientation = Self.currentUIInterfaceOrientation()
      let dt = frame.displayTransform(for: orientation, viewportSize: viewportSize)
      let inv = dt.inverted()
      currentDisplayTransform = Self.affineToSCNMatrix(inv)
    }

    // Lazy-create (or update) the shared SCNMaterialProperty that carries
    // the depth texture into every POI material's shader modifier.
    if depthMaterialProperty == nil {
      depthMaterialProperty = SCNMaterialProperty(contents: mtlTex)
    } else {
      depthMaterialProperty?.contents = mtlTex
    }

    propagateOcclusionUniforms()
  }

  /// Walks every POI node and pushes the current depth texture / transform /
  /// enable flag onto each material's shader modifier uniforms.
  ///
  /// Setting the same `SCNMaterialProperty` on many materials is cheap —
  /// SceneKit diffs the property pointer before rebinding on the GPU.
  private func propagateOcclusionUniforms() {
    let depthProp  = depthMaterialProperty
    let enabledNum = NSNumber(value: sceneDepthOcclusionEnabled ? 1.0 : 0.0)
    let xformValue = NSValue(scnMatrix4: currentDisplayTransform)
    let biasNum    = NSNumber(value: Self.kOcclusionDepthBiasMeters)
    let rangeNum   = NSNumber(value: Self.kOcclusionMaxRangeMeters)

    for node in terrainAnchorNodes.values {
      node.enumerateHierarchy { child, _ in
        guard let materials = child.geometry?.materials else { return }
        for mat in materials {
          guard mat.shaderModifiers?[.fragment] != nil else { continue }
          // Depth texture may not exist yet (toggle OFF before first
          // frame); only bind it when we have one. `u_occlusionEnabled = 0`
          // short-circuits the shader in that case.
          if let depthProp {
            mat.setValue(depthProp, forKey: "u_depthTex")
          }
          mat.setValue(xformValue, forKey: "u_displayTransform")
          mat.setValue(enabledNum, forKey: "u_occlusionEnabled")
          mat.setValue(biasNum,    forKey: "u_occlusionBias")
          mat.setValue(rangeNum,   forKey: "u_occlusionMaxRange")
        }
      }
    }
  }

  /// Embeds a 2D CGAffineTransform into a 4x4 SCNMatrix for shader upload.
  /// Columns 0/1 carry the 2x2 rotation/scale, column 3 carries the translation.
  private static func affineToSCNMatrix(_ t: CGAffineTransform) -> SCNMatrix4 {
    var m = SCNMatrix4Identity
    m.m11 = Float(t.a);  m.m12 = Float(t.b);  m.m13 = 0; m.m14 = 0
    m.m21 = Float(t.c);  m.m22 = Float(t.d);  m.m23 = 0; m.m24 = 0
    m.m31 = 0;           m.m32 = 0;           m.m33 = 1; m.m34 = 0
    m.m41 = Float(t.tx); m.m42 = Float(t.ty); m.m43 = 0; m.m44 = 1
    return m
  }

  /// ARFrame.displayTransform is orientation-sensitive. We query the
  /// currently active window's interfaceOrientation so the mapping is correct
  /// whether the user is in portrait, portrait-upside-down, or either landscape.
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
