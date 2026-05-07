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
    // CI replaces this constant; the sentinel below stays untouched (sed
    // pattern can't match across the `" + "` separator) so we can detect when
    // injection didn't happen and fall back to bundled `.env`.
    let arGeospatialInjected = "AR_GEOSPATIAL_PLACEHOLDER"
    let arGeospatialSentinel = "AR_GEOSPATIAL" + "_PLACEHOLDER"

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

    // Keys come from `.env` bundled as a Flutter asset (see pubspec.yaml), not xcconfig.
    IOSDotEnv.loadIfNeeded()

    // ── Google Maps — must run BEFORE GeneratedPluginRegistrant ─────────────
    // google_maps_flutter crashes at first use if GMSServices is not primed.
    if let key = IOSDotEnv.googleMapsIosApiKey {
      GMSServices.provideAPIKey(key)
      print("[AppDelegate] ✅ GMSServices initialised (len=\(key.count))")
    } else {
      print("[AppDelegate] ⚠️ GOOGLE_MAPS_IOS_API_KEY missing from bundled .env — map will not load")
    }

    // ── ARCore Geospatial — pre-flight (GARSession reads the same key in AR views) ──
    let arGeospatialApiKey: String
    if arGeospatialInjected != arGeospatialSentinel && !arGeospatialInjected.isEmpty {
      arGeospatialApiKey = arGeospatialInjected
    } else {
      arGeospatialApiKey = IOSDotEnv.arGeospatialApiKey ?? ""
    }
    if !arGeospatialApiKey.isEmpty {
      print("[AppDelegate] ✅ AR_GEOSPATIAL_API_KEY present (len=\(arGeospatialApiKey.count)) — GARSession will use com.ku.activeapp restriction")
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
