import AVFoundation
import Flutter
import GoogleMaps
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Configure the shared AVAudioSession once, before any plugin (ARKit or
    // Speech) claims exclusive access.
    //
    // .playAndRecord  — allows simultaneous mic input (Speech/Deepgram) and
    //                   audio output (TTS / AR spatial audio).
    // .allowBluetooth — lets Bluetooth headsets work as both input and output.
    // .mixWithOthers  — prevents ARKit from silencing other audio sources and
    //                   avoids the "interrupted" error that Speech recognition
    //                   raises when ARKit reconfigures the session.
    do {
      try AVAudioSession.sharedInstance().setCategory(
        .playAndRecord,
        mode: .default,
        options: [.allowBluetooth, .mixWithOthers]
      )
      try AVAudioSession.sharedInstance().setActive(true)
    } catch {
      print("[AppDelegate] AVAudioSession configuration failed: \(error)")
    }

    // [Master Rule §4 — Graceful Failures]
    // Google Maps MUST be initialised BEFORE GeneratedPluginRegistrant,
    // otherwise the google_maps_flutter plugin crashes on first use.
    if let key = Bundle.main.object(forInfoDictionaryKey: "GoogleMapsAPIKey") as? String,
       !key.isEmpty {
      GMSServices.provideAPIKey(key)
      print("[AppDelegate] GMSServices initialised with API key")
    } else {
      print("[AppDelegate] ⚠️ GoogleMapsAPIKey missing from Info.plist — map will not load")
    }

    GeneratedPluginRegistrant.register(with: self)

    // Register Geospatial platform-channel plugin.
    // Use the registrar API so registration works regardless of whether
    // the root FlutterViewController is ready at this point.
    let registrar = self.registrar(forPlugin: "GeospatialPlugin")!
    GeospatialPlugin.register(with: registrar.messenger())

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}
