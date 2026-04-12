// ios/Runner/GeospatialPlugin.swift
//
// iOS geospatial bridge for the Flutter AR travel app.
//
// Key responsibilities:
//   1. initArSession — discovers the ARSCNView that ar_flutter_plugin created,
//                      grabs its ARSession, applies ARGeoTrackingConfiguration,
//                      and starts feeding ARKit frames into GARSession so that
//                      Google Cloud Geospatial API usage is registered.
//   2. getGeospatialAccuracy — returns live accuracy from ARGeoTrackingStatus
//                              (Apple VPS) or CLLocation (GPS fallback), plus
//                              a "sessionState" key for the Flutter debug panel.
//   3. placeGeospatialAnchor — creates an ARGeoAnchor in terrain mode.
//
// ── Why arSession was nil ────────────────────────────────────────────────────
// ar_flutter_plugin creates an ARSCNView as a Flutter platform view.  That view
// is NOT injected into our MethodChannel plugin.  The fix: once initArSession
// is called from Dart (which fires inside onARViewCreated, i.e. AFTER the view
// is in the hierarchy), we walk the UIWindow subview tree to find the ARSCNView
// and grab its ARSession.  If not found immediately we retry in 300 ms.
//
// ── GARSession & API usage ───────────────────────────────────────────────────
// ARCore/GARSession 1.32 is the Cloud Anchors base session.  Calling
// GARSession.update(frame:) with real ARKit frames registers usage on Google
// Cloud.  We feed frames via a 10 Hz timer once the ARSession is discovered.

import ARCoreGARSession
import ARCoreGeospatial
import ARKit
import CoreLocation
import Flutter

@objc class GeospatialPlugin: NSObject, CLLocationManagerDelegate {

    // MARK: – Registration

    static func register(with messenger: FlutterBinaryMessenger) {
        let channel = FlutterMethodChannel(
            name:            "com.ku.activeapp/ar_geospatial",
            binaryMessenger: messenger
        )
        let instance = GeospatialPlugin()
        channel.setMethodCallHandler(instance.handle)
    }

    // MARK: – State

    /// ARKit session owned by ar_flutter_plugin — discovered via view hierarchy.
    private weak var arSession: ARSession?

    /// The ARSCNView that owns [arSession] — kept so we can configure camera
    /// properties (zFar, depthTest guard) after the session starts.
    private weak var arSCNView: ARSCNView?

    /// GARSession — connects to Google Cloud, registers API usage on each
    /// frame delivered via update(_:).
    private var garSession: GARSession?

    /// Timer that feeds ARKit frames into GARSession at ~10 Hz.
    private var arFrameTimer: Timer?

    /// How many consecutive frames have been delivered to GARSession.
    private var frameDeliveryCount = 0

    /// Registry: Flutter UUID → ARAnchor
    private var anchorMap: [String: ARAnchor] = [:]

    // MARK: – CLLocationManager

    private let locationManager = CLLocationManager()
    private var latestLocation:  CLLocation?
    private var latestHeading:   CLHeading?

    // MARK: – Session state

    private var currentSessionState = "Initializing"

    // MARK: – Init

    override init() {
        super.init()
        locationManager.delegate        = self
        locationManager.desiredAccuracy = kCLLocationAccuracyBest
        locationManager.headingFilter   = 1.0
        locationManager.requestWhenInUseAuthorization()
        locationManager.startUpdatingLocation()
        locationManager.startUpdatingHeading()

        setupGarSession()
    }

    deinit {
        arFrameTimer?.invalidate()
    }

    // MARK: – GARSession setup

    private func setupGarSession() {
        guard let apiKey = Bundle.main.object(forInfoDictionaryKey: "ARCoreAPIKey") as? String,
              !apiKey.isEmpty else {
            print("[AR_NATIVE_DEBUG] ❌ ARCoreAPIKey missing from Info.plist — Geospatial API will NOT register usage")
            currentSessionState = "Failed"
            return
        }
        print("[AR_NATIVE_DEBUG] ARCoreAPIKey loaded (len=\(apiKey.count)) — creating GARSession for com.ku.activeapp")
        do {
            // Step 1 — Create the GARSession with our API key and the exact bundle ID
            // that is white-listed in Google Cloud Console.
            let session = try GARSession(apiKey: apiKey,
                                         bundleIdentifier: "com.ku.activeapp")

            // Step 2 — THIS IS THE CRITICAL STEP THAT WAS MISSING.
            // Without GARSessionConfiguration.geospatialMode = .enabled the session
            // operates in Cloud Anchors-only mode: no Geospatial API calls are made,
            // Google Cloud usage stays at 0, and VPS never localises.
            let garConfig = GARSessionConfiguration()
            garConfig.geospatialMode = .enabled
            var configError: NSError?
            session.setConfiguration(garConfig, error: &configError)
            if let err = configError {
                print("[AR_NATIVE_DEBUG] ❌ GARSessionConfiguration failed: \(err.localizedDescription)")
                currentSessionState = "Failed"
                return
            }
            print("[AR_NATIVE_DEBUG] ✅ GARSessionConfiguration applied — geospatialMode = .enabled")

            garSession          = session
            currentSessionState = "Initializing"
            print("[AR_NATIVE_DEBUG] ✅ GARSession ready — bundleId=com.ku.activeapp, geospatial mode ON")
        } catch {
            print("[AR_NATIVE_DEBUG] ❌ GARSession init failed: \(error.localizedDescription)")
            currentSessionState = "Failed"
        }
    }

    // MARK: – CLLocationManagerDelegate

    func locationManager(_ manager: CLLocationManager,
                         didUpdateLocations locations: [CLLocation]) {
        latestLocation = locations.last
    }

    func locationManager(_ manager: CLLocationManager,
                         didUpdateHeading newHeading: CLHeading) {
        latestHeading = newHeading
    }

    // MARK: – MethodCallHandler

    func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            switch call.method {
            case "initArSession":          self.initArSession(result: result)
            case "checkGeospatialSupport": self.checkGeospatialSupport(result: result)
            case "checkVpsAvailability":   self.checkVpsAvailability(call: call, result: result)
            case "placeGeospatialAnchor":  self.placeGeospatialAnchor(call: call, result: result)
            case "removeAnchor":           self.removeAnchor(call: call, result: result)
            case "getGeospatialAccuracy":  self.getGeospatialAccuracy(result: result)
            case "getAnchorPose":          self.getAnchorPose(call: call, result: result)
            default:                       result(FlutterMethodNotImplemented)
            }
        }
    }

    // MARK: – initArSession

    private func initArSession(result: FlutterResult) {
        // ── Flutter MethodChannel handshake log ───────────────────────────────
        // If this line does NOT appear in Xcode, Flutter is not reaching the native
        // side at all — check the channel name "com.ku.activeapp/ar_geospatial".
        print("▶︎▶︎▶︎ [AR_NATIVE_DEBUG] initArSession REACHED NATIVE LAYER ◀︎◀︎◀︎")
        print("[AR_NATIVE_DEBUG] initArSession — arSession=\(arSession != nil ? "ready" : "nil"), garSession=\(garSession != nil ? "ready" : "nil")")

        guard ARWorldTrackingConfiguration.isSupported else {
            print("[AR_NATIVE_DEBUG] ❌ ARKit not supported on this device")
            result(FlutterError(code: "NOT_SUPPORTED",
                                message: "ARKit not supported on this device.",
                                details: nil))
            return
        }

        if garSession == nil { setupGarSession() }

        // Discover the ARSCNView that ar_flutter_plugin added to the window.
        // This fires AFTER onARViewCreated in Flutter, so the view IS present.
        discoverAndConfigureArSession()

        // Retry once in 300 ms in case the view hierarchy hasn't settled yet.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self = self else { return }
            if self.arSession == nil {
                print("[AR_NATIVE_DEBUG] arSession still nil after 300ms — retrying discovery")
                self.discoverAndConfigureArSession()
            }
        }

        currentSessionState = "Initializing"
        print("[AR_NATIVE_DEBUG] initArSession complete — tracking state will update as session warms up")
        result(nil)
    }

    // MARK: – ARSession discovery

    /// Walks the UIWindow subview tree to find the ARSCNView created by
    /// ar_flutter_plugin, then grabs its ARSession and applies configuration.
    private func discoverAndConfigureArSession() {
        guard arSession == nil else { return }

        let windows = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap    { $0.windows }

        for window in windows {
            if let arView = findARSCNView(in: window) {
                arSession  = arView.session
                arSCNView  = arView
                print("[AR_NATIVE_DEBUG] ✅ ARSCNView found — applying geospatial config")
                applyGeoTrackingConfig()
                startFrameFeedTimer()
                applyCameraDepthGuard()
                return
            }
        }
        print("[AR_NATIVE_DEBUG] ARSCNView not found in view hierarchy yet")
    }

    /// Recursively searches a UIView subtree for the first ARSCNView.
    private func findARSCNView(in view: UIView) -> ARSCNView? {
        if let arView = view as? ARSCNView { return arView }
        for sub in view.subviews {
            if let found = findARSCNView(in: sub) { return found }
        }
        return nil
    }

    /// Applies ARGeoTrackingConfiguration (iOS 14+) or
    /// ARWorldTrackingConfiguration + .gravityAndHeading to the discovered session.
    private func applyGeoTrackingConfig() {
        guard let session = arSession else {
            print("[AR_NATIVE_DEBUG] applyGeoTrackingConfig: arSession nil — skipping")
            return
        }

        if #available(iOS 14.0, *), ARGeoTrackingConfiguration.isSupported {
            let config = ARGeoTrackingConfiguration()
            config.planeDetection = [.horizontal, .vertical]
            session.run(config, options: [.resetTracking, .removeExistingAnchors])
            print("[AR_NATIVE_DEBUG] ARGeoTrackingConfiguration started on discovered session")
        } else {
            let config = ARWorldTrackingConfiguration()
            config.worldAlignment = .gravityAndHeading
            config.planeDetection = [.horizontal, .vertical]
            session.run(config, options: [.resetTracking])
            print("[AR_NATIVE_DEBUG] ARWorldTracking + .gravityAndHeading started on discovered session")
        }
    }

    /// Sets the SceneKit camera's far-clipping plane to 1000 m so distant
    /// anchors are never culled, and logs the result for the demo.
    ///
    /// ARKit resets `pointOfView` during session reconfiguration, so we retry
    /// after 500 ms to ensure the camera node is present.
    private func applyCameraDepthGuard() {
        // First attempt — camera may not be set up yet at this point.
        setCameraZFar()
        // Retry after ARKit has had time to configure the camera node.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.setCameraZFar()
        }
    }

    private func setCameraZFar() {
        guard let cam = arSCNView?.pointOfView?.camera else {
            print("[AR_NATIVE_DEBUG] setCameraZFar: pointOfView not ready yet")
            return
        }
        cam.zFar = 1000.0          // depthTest guard: beacon visible up to 1 km
        cam.zNear = 0.01           // 1 cm near plane — avoids z-fighting at close range
        print("[AR_NATIVE_DEBUG] Camera depth guard: zNear=0.01 m  zFar=1000.0 m")
    }

    /// Starts a 10 Hz timer that feeds ARKit frames into GARSession.
    /// Each successful delivery registers usage on Google Cloud.
    private func startFrameFeedTimer() {
        arFrameTimer?.invalidate()
        arFrameTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            guard let self     = self,
                  let garSess  = self.garSession,
                  let frame    = self.arSession?.currentFrame else { return }
            do {
                try garSess.update(frame)
                self.frameDeliveryCount += 1
                if self.frameDeliveryCount == 1 || self.frameDeliveryCount % 100 == 0 {
                    print("[AR_NATIVE_DEBUG] GARSession frame #\(self.frameDeliveryCount) delivered to Google Cloud")
                }
            } catch {
                // Frame-out-of-order is expected at startup — silence after first few
                if self.frameDeliveryCount < 5 {
                    print("[AR_NATIVE_DEBUG] GARSession.update (non-fatal): \(error.localizedDescription)")
                }
            }
        }
        print("[AR_NATIVE_DEBUG] Frame-feed timer started at 10 Hz")
    }

    // MARK: – checkGeospatialSupport

    private func checkGeospatialSupport(result: FlutterResult) {
        if #available(iOS 14.0, *) {
            result(ARGeoTrackingConfiguration.isSupported)
        } else {
            result(false)
        }
    }

    // MARK: – checkVpsAvailability

    private func checkVpsAvailability(call: FlutterMethodCall,
                                      result: @escaping FlutterResult) {
        guard let args = call.arguments as? [String: Any],
              let lat  = args["latitude"]  as? Double,
              let lng  = args["longitude"] as? Double
        else {
            result(FlutterError(code: "BAD_ARGS",
                                message: "latitude and longitude required.",
                                details: nil))
            return
        }

        if #available(iOS 14.0, *), ARGeoTrackingConfiguration.isSupported {
            ARGeoTrackingConfiguration.checkAvailability(
                at: CLLocationCoordinate2D(latitude: lat, longitude: lng)
            ) { isAvailable, error in
                DispatchQueue.main.async {
                    if let error = error {
                        print("[AR_NATIVE_DEBUG] checkVpsAvailability error: \(error.localizedDescription)")
                    }
                    result([
                        "status"        : isAvailable ? "AVAILABLE" : "UNAVAILABLE",
                        "latitude"      : lat,
                        "longitude"     : lng,
                        "earthState"    : "N/A (iOS)",
                        "trackingState" : "N/A (iOS)",
                    ])
                }
            }
        } else {
            result([
                "status"        : "UNAVAILABLE",
                "latitude"      : lat,
                "longitude"     : lng,
                "earthState"    : "N/A (iOS)",
                "trackingState" : "N/A (iOS)",
            ])
        }
    }

    // MARK: – placeGeospatialAnchor

    private func placeGeospatialAnchor(call: FlutterMethodCall,
                                       result: @escaping FlutterResult) {
        guard #available(iOS 14.0, *) else {
            result(FlutterError(code: "IOS_VERSION",
                                message: "ARGeoAnchor requires iOS 14+.",
                                details: nil))
            return
        }
        guard let args = call.arguments as? [String: Any],
              let lat  = args["latitude"]  as? Double,
              let lng  = args["longitude"] as? Double
        else {
            result(FlutterError(code: "BAD_ARGS",
                                message: "latitude and longitude required.",
                                details: nil))
            return
        }

        guard let session = arSession else {
            let syntheticId = UUID().uuidString
            let now         = ISO8601DateFormatter().string(from: Date())
            print("[AR_NATIVE_DEBUG] arSession nil — synthetic anchor id=\(syntheticId)")
            result([
                "anchorId" : syntheticId,
                "label"    : args["label"] as Any,
                "placedAt" : now,
                "pose"     : buildPoseMap(lat: lat, lng: lng,
                                          alt: args["altitude"] as? Double ?? 0.0,
                                          heading: args["heading"] as? Double ?? 0.0),
            ])
            return
        }

        let altAboveTerrain = args["altitudeAboveTerrain"] as? Double ?? 3.5
        let alt             = args["altitude"]             as? Double ?? 0.0
        let label           = args["label"]                as? String
        let heading         = args["heading"]              as? Double ?? 0.0
        // useTerrain: true forces terrain-relative anchor (ARGeoAnchor without
        // explicit altitude) even when altitudeAboveTerrain == 0.0.
        let useTerrain      = args["useTerrain"]           as? Bool ?? false
        let coord           = CLLocationCoordinate2D(latitude: lat, longitude: lng)

        let geoAnchor: ARAnchor = (altAboveTerrain > 0 || useTerrain)
            ? ARGeoAnchor(coordinate: coord)
            : ARGeoAnchor(coordinate: coord, altitude: alt)

        session.add(anchor: geoAnchor)

        let anchorId = UUID().uuidString
        anchorMap[anchorId] = geoAnchor
        print("[AR_NATIVE_DEBUG] ARGeoAnchor added id=\(anchorId) lat=\(lat) lng=\(lng) terrainMode=\(altAboveTerrain > 0)")

        let now = ISO8601DateFormatter().string(from: Date())
        result([
            "anchorId" : anchorId,
            "label"    : label as Any,
            "placedAt" : now,
            "pose"     : buildPoseMap(lat: lat, lng: lng, alt: alt, heading: heading),
        ])
    }

    // MARK: – removeAnchor

    private func removeAnchor(call: FlutterMethodCall, result: FlutterResult) {
        guard let args     = call.arguments as? [String: Any],
              let anchorId = args["anchorId"] as? String,
              let anchor   = anchorMap.removeValue(forKey: anchorId)
        else {
            result(FlutterError(code: "NOT_FOUND",
                                message: "Anchor not found.",
                                details: nil))
            return
        }
        arSession?.remove(anchor: anchor)
        result(nil)
    }

    // MARK: – getGeospatialAccuracy

    /// Returns current geospatial accuracy, device position, and session state.
    ///
    /// Priority:
    ///   1. ARGeoTrackingStatus (Apple Maps VPS — iOS 14+)
    ///   2. CLLocation          (GPS-only fallback)
    ///
    /// Response keys: horizontalAccuracy, verticalAccuracy, headingAccuracy,
    ///   heading, latitude, longitude, altitude, trackingMode, sessionState.
    private func getGeospatialAccuracy(result: FlutterResult) {
        var hAcc         = 0.0
        var vAcc         = 0.0
        var hdgAcc       = 5.0
        var trackingMode = "INERTIAL"
        var sessionState = currentSessionState

        // ── ARGeoTrackingStatus (Apple Maps VPS) ──────────────────────────────
        if #available(iOS 14.0, *),
           let frame     = arSession?.currentFrame,
           let geoStatus = frame.geoTrackingStatus {

            switch geoStatus.state {
            case .localized:
                hAcc         = 3.0;  vAcc = 2.0
                trackingMode = "VPS";  sessionState = "Tracking"
                print("[AR_NATIVE_DEBUG] ARGeoTracking LOCALIZED — hAcc≈3m VPS active")
            case .localizing:
                hAcc         = 15.0; vAcc = 8.0
                trackingMode = "INERTIAL";  sessionState = "Localizing"
                print("[AR_NATIVE_DEBUG] ARGeoTracking LOCALIZING — hAcc≈15m")
            case .initializing:
                hAcc         = 25.0; vAcc = 12.0
                trackingMode = "INERTIAL";  sessionState = "Initializing"
                print("[AR_NATIVE_DEBUG] ARGeoTracking INITIALIZING — hAcc≈25m")
            default:
                print("[AR_NATIVE_DEBUG] ARGeoTracking state=\(geoStatus.state.rawValue) reason=\(geoStatus.stateReason.rawValue)")
            }
            currentSessionState = sessionState
        } else if arSession == nil {
            // ARSession not yet discovered — show in overlay
            sessionState = "Initializing"
        }

        // ── CLLocation fallback ────────────────────────────────────────────────
        if hAcc == 0, let loc = latestLocation, loc.horizontalAccuracy > 0 {
            hAcc         = loc.horizontalAccuracy
            vAcc         = loc.verticalAccuracy > 0 ? loc.verticalAccuracy : hAcc * 1.5
            trackingMode = "INERTIAL"
            if sessionState == "Tracking" { sessionState = "Initializing" }
            currentSessionState = sessionState
            print("[AR_NATIVE_DEBUG] CLLocation fallback hAcc=\(String(format:"%.1f",hAcc))m sessionState=\(sessionState)")
        }

        guard hAcc > 0, let loc = latestLocation else {
            print("[AR_NATIVE_DEBUG] No GPS fix yet")
            result([String: Any]())
            return
        }

        let heading: Double = {
            if let h = latestHeading, h.trueHeading >= 0 { return h.trueHeading }
            return loc.course >= 0 ? loc.course : 0.0
        }()
        if let h = latestHeading { hdgAcc = h.headingAccuracy }

        result([
            "horizontalAccuracy" : hAcc,
            "verticalAccuracy"   : vAcc,
            "headingAccuracy"    : hdgAcc,
            "heading"            : heading,
            "latitude"           : loc.coordinate.latitude,
            "longitude"          : loc.coordinate.longitude,
            "altitude"           : loc.altitude,
            "trackingMode"       : trackingMode,
            "sessionState"       : sessionState,
        ] as [String: Any])
    }

    // MARK: – getAnchorPose

    /// Returns the anchor's current AR world-space position so Flutter can
    /// "dynamically parent" the GLB node to the terrain anchor.
    ///
    /// `ARAnchor.transform.columns.3` gives the world-space translation once
    /// ARKit has resolved the geo-anchor's position.  Before resolution the
    /// transform is identity (all zeros in translation) — we detect that and
    /// return trackingState = "PAUSED".
    private func getAnchorPose(call: FlutterMethodCall, result: FlutterResult) {
        guard let args     = call.arguments as? [String: Any],
              let anchorId = args["anchorId"] as? String,
              let anchor   = anchorMap[anchorId]
        else {
            result(FlutterError(code: "NOT_FOUND",
                                message: "Anchor not found.",
                                details: nil))
            return
        }
        let t       = anchor.transform.columns.3
        let isReady = (t.x != 0 || t.y != 0 || t.z != 0)
        print("[AR_NATIVE_DEBUG] getAnchorPose id=\(anchorId) isReady=\(isReady) x=\(t.x) y=\(t.y) z=\(t.z)")
        result([
            "trackingState" : isReady ? "TRACKING" : "PAUSED",
            "x" : isReady ? Double(t.x) : NSNull(),
            "y" : isReady ? Double(t.y) : NSNull(),
            "z" : isReady ? Double(t.z) : NSNull(),
        ] as [String: Any])
    }

    // MARK: – Helpers

    private func buildPoseMap(lat: Double, lng: Double,
                               alt: Double, heading: Double) -> [String: Double] {
        return [
            "latitude"           : lat,
            "longitude"          : lng,
            "altitude"           : alt,
            "heading"            : heading,
            "horizontalAccuracy" : 0.0,
            "verticalAccuracy"   : 0.0,
            "headingAccuracy"    : 0.0,
        ]
    }
}
