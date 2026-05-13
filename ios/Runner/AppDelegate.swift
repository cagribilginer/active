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
    // .playAndRecord  — allows simultaneous mic input (Google Cloud STT) and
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

    // Keys come from `.env` bundled as a Flutter asset (see pubspec.yaml), not xcconfig.
    IOSDotEnv.loadIfNeeded()

    // Google Maps + ARCore Geospatial share the same API key as Dart
    // (Places API New, Routes). CI replaces the injected literal below; local
    // builds use bundled `.env` via IOSDotEnv.
    let injectedArKey = "AR_GEOSPATIAL_PLACEHOLDER"
    let arGeospatialApiKey: String
    if injectedArKey.contains("PLACEHOLDER") {
      arGeospatialApiKey = IOSDotEnv.arGeospatialApiKey ?? ""
    } else {
      arGeospatialApiKey = injectedArKey
    }
    if !arGeospatialApiKey.isEmpty {
      GMSServices.provideAPIKey(arGeospatialApiKey)
    }

    // ── ARCore Geospatial — pre-flight (GARSession reads the same key in AR views) ──
    if !arGeospatialApiKey.isEmpty {
      let bid = Bundle.main.bundleIdentifier ?? "?"
      print("[AppDelegate] ✅ AR_GEOSPATIAL_API_KEY present (len=\(arGeospatialApiKey.count)) — GARSession bundleId=\(bid)")
    } else {
      print("[AppDelegate] ❌ AR_GEOSPATIAL_API_KEY missing (no CI injection or bundled .env) — GARSession will fail")
    }

    GeneratedPluginRegistrant.register(with: self)

    // ── AR platform view ─────────────────────────────────────────────────
    // ARPlatformViewFactory vends ARSCNView instances embedded via UiKitView.
    // The view type id must match the Dart side:
    //   UiKitView(viewType: "ar_geospatial_view")
    //
    // The factory also owns the MethodChannel ("com.ku.activeapp/ar_geospatial").
    let arRegistrar = self.registrar(forPlugin: "ARPlatformViewPlugin")!
    arRegistrar.register(
      ARPlatformViewFactory(messenger: arRegistrar.messenger()),
      withId: "ar_geospatial_view"
    )
    print("[AppDelegate] ✅ ARPlatformViewFactory registered for ar_geospatial_view")

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}
