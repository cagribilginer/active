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

    if let key = Bundle.main.object(forInfoDictionaryKey: "GoogleMapsAPIKey") as? String,
       !key.isEmpty {
      GMSServices.provideAPIKey(key)
    }
    GeneratedPluginRegistrant.register(with: self)

    // Register Geospatial platform-channel plugin
    if let controller = window?.rootViewController as? FlutterViewController {
      GeospatialPlugin.register(with: controller.binaryMessenger)
    }

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}
