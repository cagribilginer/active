// ios/Runner/GeospatialPlugin.swift
//
// NOTE: ARCore Geospatial VPS is Android-only.
// On iOS we use Apple's ARKit ARGeoAnchor, which provides the same
// world-locking behaviour using Apple Maps elevation data.
// Requirements: iOS 14+, iPhone with A12 Bionic or later.

import ARKit
import Flutter
import CoreLocation

@objc class GeospatialPlugin: NSObject {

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
    weak var arSession: ARSession?

    /// Registry: Flutter UUID → ARAnchor
    private var anchorMap: [String: ARAnchor] = [:]

    // MARK: – MethodCallHandler

    func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        switch call.method {
        case "initArSession":           initArSession(result: result)
        case "checkGeospatialSupport":  checkGeospatialSupport(result: result)
        case "checkVpsAvailability":    checkVpsAvailability(call: call, result: result)
        case "placeGeospatialAnchor":   placeGeospatialAnchor(call: call, result: result)
        case "removeAnchor":            removeAnchor(call: call, result: result)
        default:                        result(FlutterMethodNotImplemented)
        }
    }

    // MARK: – Methods

    private func initArSession(result: FlutterResult) {
        guard ARWorldTrackingConfiguration.isSupported else {
            result(FlutterError(code: "NOT_SUPPORTED",
                                message: "ARKit not supported on this device.",
                                details: nil))
            return
        }
        result(nil)
    }

    private func checkGeospatialSupport(result: FlutterResult) {
        if #available(iOS 14.0, *) {
            result(ARGeoTrackingConfiguration.isSupported)
        } else {
            result(false)
        }
    }

    /// Checks Apple's geo-tracking availability at the given coordinates.
    /// ARCore VPS is Android-only; iOS uses ARGeoTrackingConfiguration.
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
            ) { isAvailable, _ in
                DispatchQueue.main.async {
                    let status = isAvailable ? "AVAILABLE" : "UNAVAILABLE"
                    result(["status": status, "latitude": lat, "longitude": lng])
                }
            }
        } else {
            result(["status": "UNAVAILABLE", "latitude": lat, "longitude": lng])
        }
    }

    /// Creates an ARGeoAnchor world-locked to GPS coordinates.
    /// The anchor stays fixed to the physical world as the camera moves.
    private func placeGeospatialAnchor(call: FlutterMethodCall,
                                       result: @escaping FlutterResult) {
        guard #available(iOS 14.0, *) else {
            result(FlutterError(code: "IOS_VERSION",
                                message: "ARGeoAnchor requires iOS 14+.",
                                details: nil))
            return
        }
        guard let args    = call.arguments as? [String: Any],
              let lat     = args["latitude"]  as? Double,
              let lng     = args["longitude"] as? Double,
              let alt     = args["altitude"]  as? Double
        else {
            result(FlutterError(code: "BAD_ARGS",
                                message: "latitude, longitude, altitude required.",
                                details: nil))
            return
        }

        guard let session = arSession else {
            result(FlutterError(code: "NO_SESSION",
                                message: "AR session not available.",
                                details: nil))
            return
        }

        let label    = args["label"]   as? String
        let heading  = args["heading"] as? Double ?? 0.0
        let coord    = CLLocationCoordinate2D(latitude: lat, longitude: lng)
        let geoAnchor = ARGeoAnchor(coordinate: coord, altitude: alt)
        session.add(anchor: geoAnchor)

        let anchorId = UUID().uuidString
        anchorMap[anchorId] = geoAnchor

        let now = ISO8601DateFormatter().string(from: Date())
        result([
            "anchorId" : anchorId,
            "label"    : label as Any,
            "placedAt" : now,
            "pose"     : [
                "latitude"           : lat,
                "longitude"          : lng,
                "altitude"           : alt,
                "heading"            : heading,
                "horizontalAccuracy" : 0.0,
                "verticalAccuracy"   : 0.0,
                "headingAccuracy"    : 0.0,
            ],
        ])
    }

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
}
