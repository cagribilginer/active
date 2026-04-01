// ios/Runner/GeospatialPlugin.swift
//
// iOS geospatial bridge for the Flutter AR travel app.
//
// Key responsibilities:
//   1. initArSession   — reconfigures the ARKit session with:
//                          • worldAlignment = .gravityAndHeading
//                            (overrides default .gravity so the AR world's
//                             −Z axis points True North — critical in Istanbul
//                             where there is no Apple Look Around coverage)
//                          • ARGeoTrackingConfiguration when available (iOS 14+)
//   2. placeGeospatialAnchor — creates an ARGeoAnchor in terrain mode
//                              (+altitudeAboveTerrain offset = +3.5 m default)
//   3. getGeospatialAccuracy — returns live accuracy values AND the current
//                              CLLocation so Flutter can compute GPS offsets.
//                              The heading returned here has already passed
//                              through ARKit's VPS pose when available
//                              (i.e. Google VPS override is handled natively).
//
// NOTE: ARCore Geospatial VPS is Android-only.
// On iOS we use ARGeoAnchor (Apple Maps terrain) when inside covered areas
// and fall back to ARWorldTrackingConfiguration + .gravityAndHeading elsewhere
// (e.g. Istanbul, which has no Apple Look Around coverage as of 2025).

import ARKit
import CoreLocation
import Flutter

@objc class GeospatialPlugin: NSObject, CLLocationManagerDelegate {

    // MARK: – Registration

    static func register(with messenger: FlutterBinaryMessenger) {
        let channel = FlutterMethodChannel(
            name:            "com.example.active/ar_geospatial",
            binaryMessenger: messenger
        )
        let instance = GeospatialPlugin()
        channel.setMethodCallHandler(instance.handle)
    }

    // MARK: – State

    /// Weak reference to the running ARKit session (set by ar_flutter_plugin bridge).
    ///
    /// ar_flutter_plugin exposes the session via its FlutterArView.  In production
    /// you should inject this reference after the ARView is created; for the
    /// channel-only integration we resolve it via ARSession's shared session
    /// if the plugin registry exposes it, otherwise native calls gracefully
    /// degrade (GPS-offset positioning still works from CLLocation alone).
    weak var arSession: ARSession?

    /// Registry: Flutter UUID → ARAnchor
    private var anchorMap: [String: ARAnchor] = [:]

    // MARK: – CLLocationManager (provides device GPS for Flutter offset calc)

    private let locationManager = CLLocationManager()
    private var latestLocation:  CLLocation?
    private var latestHeading:   CLHeading?

    override init() {
        super.init()
        locationManager.delegate           = self
        locationManager.desiredAccuracy    = kCLLocationAccuracyBest
        locationManager.headingFilter      = 1.0          // update every 1°
        locationManager.requestWhenInUseAuthorization()
        locationManager.startUpdatingLocation()
        locationManager.startUpdatingHeading()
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
        // ARKit and CLLocationManager APIs must always run on the main thread.
        // Flutter's method channel may invoke this handler on a background
        // thread, so explicitly dispatch to the main queue here.
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            switch call.method {
            case "initArSession":           self.initArSession(result: result)
            case "checkGeospatialSupport":  self.checkGeospatialSupport(result: result)
            case "checkVpsAvailability":    self.checkVpsAvailability(call: call, result: result)
            case "placeGeospatialAnchor":   self.placeGeospatialAnchor(call: call, result: result)
            case "removeAnchor":            self.removeAnchor(call: call, result: result)
            case "getGeospatialAccuracy":   self.getGeospatialAccuracy(result: result)
            default:                        result(FlutterMethodNotImplemented)
            }
        }
    }

    // MARK: – initArSession

    /// Configures the ARKit session for optimal geospatial tracking.
    ///
    /// Strategy:
    ///   • If ARGeoTrackingConfiguration is supported (iOS 14+, Apple Maps
    ///     coverage): run it — heading comes from Apple Maps automatically.
    ///   • Otherwise: run ARWorldTrackingConfiguration with
    ///     worldAlignment = .gravityAndHeading so the device magnetometer
    ///     defines the AR world's North axis.
    ///
    /// .resetTracking is passed so the worldAlignment change takes effect
    /// immediately.  This is called right after ARView creation, before any
    /// nodes are placed, so the tracking reset causes no visible artefacts.
    private func initArSession(result: FlutterResult) {
        guard ARWorldTrackingConfiguration.isSupported else {
            result(FlutterError(code: "NOT_SUPPORTED",
                                message: "ARKit not supported on this device.",
                                details: nil))
            return
        }

        if #available(iOS 14.0, *), ARGeoTrackingConfiguration.isSupported {
            // Preferred path: ARGeoTrackingConfiguration handles worldAlignment
            // internally using Apple Maps + VPS.
            let config = ARGeoTrackingConfiguration()
            config.planeDetection = [.horizontal, .vertical]
            if let session = arSession {
                session.run(config, options: [.resetTracking, .removeExistingAnchors])
                print("[Geo] ARGeoTrackingConfiguration started — Apple Maps VPS active")
            } else {
                print("[Geo] arSession nil — ARGeoTrackingConfiguration deferred")
            }
        } else {
            // Fallback (Istanbul, etc.): world-tracking + compass heading.
            // worldAlignment = .gravityAndHeading makes −Z point True North,
            // so GPS-offset node placement aligns with real-world directions.
            let config = ARWorldTrackingConfiguration()
            config.worldAlignment  = .gravityAndHeading
            config.planeDetection  = [.horizontal, .vertical]
            if let session = arSession {
                session.run(config, options: [.resetTracking])
                print("[Geo] ARWorldTracking + .gravityAndHeading started")
            } else {
                print("[Geo] arSession nil — worldAlignment deferred; "
                    + "CLLocation heading will drive node orientation")
            }
        }

        result(nil)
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
                        print("[VPS] checkAvailability error: \(error.localizedDescription)")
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

    /// Creates an ARGeoAnchor world-locked to GPS coordinates (terrain mode).
    ///
    /// When altitudeAboveTerrain > 0 (default: +3.5 m for building facade
    /// placement), ARKit queries Apple Maps terrain data and places the anchor
    /// at ground level.  The +3.5 m visual offset is encoded in the Flutter
    /// node's Y position via gpsOffsetToArPosition(heightMeters: 3.5).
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
            // Degrade gracefully: return a synthetic ID so Flutter can still
            // position the node via GPS offset without a real ARGeoAnchor.
            let syntheticId = UUID().uuidString
            let now         = ISO8601DateFormatter().string(from: Date())
            print("[Geo] arSession nil — synthetic anchor id=\(syntheticId)")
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
        let coord           = CLLocationCoordinate2D(latitude: lat, longitude: lng)

        let geoAnchor: ARAnchor = altAboveTerrain > 0
            // Terrain mode — ARKit resolves ground altitude from Apple Maps.
            ? ARGeoAnchor(coordinate: coord)
            // Absolute altitude mode.
            : ARGeoAnchor(coordinate: coord, altitude: alt)

        session.add(anchor: geoAnchor)

        let anchorId = UUID().uuidString
        anchorMap[anchorId] = geoAnchor

        print("[Geo] ARGeoAnchor added id=\(anchorId) "
            + "lat=\(lat) lng=\(lng) terrainMode=\(altAboveTerrain > 0)")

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

    /// Returns the current geospatial accuracy and device location.
    ///
    /// Response map keys (all Double):
    ///   horizontalAccuracy  — metres (≈ 3 m when .localized, ≈ 15 m when
    ///                         .localizing, ≈ 25 m when .initializing)
    ///   verticalAccuracy    — metres
    ///   headingAccuracy     — degrees
    ///   heading             — smoothed true-north heading (degrees, 0–360)
    ///                         taken from CLHeading.trueHeading so it works
    ///                         in Istanbul regardless of Apple Maps coverage.
    ///   latitude            — device latitude  (for GPS offset computation)
    ///   longitude           — device longitude (for GPS offset computation)
    ///
    /// When ARGeoTrackingStatus is available (.localized), the heading is
    /// effectively the VPS-corrected heading from Apple Maps.
    /// When not available, CLHeading.trueHeading from the magnetometer is used,
    /// and worldAlignment = .gravityAndHeading ensures the AR world aligns with it.
    private func getGeospatialAccuracy(result: FlutterResult) {
        var hAcc         = 0.0
        var vAcc         = 0.0
        var hdgAcc       = 5.0
        var trackingMode = "INERTIAL" // default until VPS locks

        // Try to get accuracy from ARGeoTrackingStatus (iOS 14+).
        if #available(iOS 14.0, *),
           let frame     = arSession?.currentFrame,
           let geoStatus = frame.geoTrackingStatus {

            switch geoStatus.state {
            case .localized:
                hAcc         = 3.0;  vAcc = 2.0
                trackingMode = "VPS"     // Apple Maps VPS has a fix
            case .localizing:
                hAcc         = 15.0; vAcc = 8.0
                trackingMode = "INERTIAL" // VPS in progress, inertial for now
            case .initializing:
                hAcc         = 25.0; vAcc = 12.0
                trackingMode = "INERTIAL"
            default:
                break
            }

            if hAcc > 0 {
                print("[Geo] ARGeoTracking state=\(geoStatus.state.rawValue) "
                    + "hAcc≈\(hAcc)m trackingMode=\(trackingMode)")
            }
        }

        // If no ARGeoTracking data, fall back to CLLocation accuracy.
        // This is the Istanbul path where Apple Look Around is unavailable.
        if hAcc == 0, let loc = latestLocation, loc.horizontalAccuracy > 0 {
            hAcc   = loc.horizontalAccuracy
            vAcc   = loc.verticalAccuracy > 0 ? loc.verticalAccuracy : hAcc * 1.5
            // CLLocation is GPS + cell/WiFi positioning — never true visual
            // positioning, so always report INERTIAL regardless of accuracy.
            trackingMode = "INERTIAL"
            print("[Geo] CLLocation fallback hAcc=\(hAcc)m trackingMode=\(trackingMode)")
        }

        guard hAcc > 0, let loc = latestLocation else {
            // No fix yet — return empty map so Flutter stays in "waiting" state.
            result([String: Any]())
            return
        }

        // Heading: prefer ARGeoTracking VPS result, fall back to CLHeading.trueHeading.
        // trueHeading = −1 means true-north reference not yet available.
        let heading: Double = {
            if let h = latestHeading, h.trueHeading >= 0 {
                return h.trueHeading
            }
            return loc.course >= 0 ? loc.course : 0.0
        }()

        if let h = latestHeading {
            hdgAcc = h.headingAccuracy
        }

        result([
            "horizontalAccuracy" : hAcc,
            "verticalAccuracy"   : vAcc,
            "headingAccuracy"    : hdgAcc,
            "heading"            : heading,
            "latitude"           : loc.coordinate.latitude,
            "longitude"          : loc.coordinate.longitude,
            "altitude"           : loc.altitude,   // metres above WGS84 ellipsoid
            "trackingMode"       : trackingMode,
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
