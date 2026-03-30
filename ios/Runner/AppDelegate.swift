import Flutter
import UIKit
import GoogleMaps

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    if let mapsKey = Bundle.main.object(forInfoDictionaryKey: "MAPS_API_KEY") as? String,
       !mapsKey.isEmpty {
      GMSServices.provideAPIKey(mapsKey)
      NSLog("[Geo] Google Maps API key configured")
    } else {
      NSLog("[Geo] Missing MAPS_API_KEY")
    }

    if let geospatialKey = Bundle.main.object(forInfoDictionaryKey: "AR_GEOSPATIAL_API_KEY") as? String,
       !geospatialKey.isEmpty {
      NSLog("[Geo] AR_GEOSPATIAL_API_KEY is present")
    } else {
      NSLog("[Geo] Missing AR_GEOSPATIAL_API_KEY")
    }

    if let geospatialRegistrar = self.registrar(forPlugin: "GeospatialPlugin") {
      GeospatialPlugin.register(with: geospatialRegistrar)
    }

    GeneratedPluginRegistrant.register(with: self)

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}
