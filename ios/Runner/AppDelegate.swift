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

    // ── Google Maps — must run BEFORE GeneratedPluginRegistrant ─────────────
    // google_maps_flutter crashes at first use if GMSServices is not primed.
    if let key = Bundle.main.object(forInfoDictionaryKey: "GoogleMapsAPIKey") as? String,
       !key.isEmpty {
      GMSServices.provideAPIKey(key)
      print("[AppDelegate] ✅ GMSServices initialised (len=\(key.count))")
    } else {
      print("[AppDelegate] ⚠️ GoogleMapsAPIKey missing from Info.plist — map will not load")
    }

    // ── ARCore Geospatial API key — pre-flight check ──────────────────────
    // The key is injected via the AR_GEOSPATIAL_API_KEY xcconfig variable into
    // Info.plist as "ARCoreAPIKey".  If the key is absent or empty the GARSession
    // will fail silently and Google Cloud usage will stay at 0.
    // This check fires at launch so problems are visible before any AR screen opens.
    //
    // IMPORTANT: The key must be restricted to bundle ID com.ku.activeapp in
    // Google Cloud Console → Credentials.  Any other restriction (HTTP referrer,
    // IP address) will make GARSession reject every frame silently.
    if let arKey = Bundle.main.object(forInfoDictionaryKey: "ARCoreAPIKey") as? String,
       !arKey.isEmpty {
      print("[AppDelegate] ✅ ARCoreAPIKey present (len=\(arKey.count)) — GARSession will use com.ku.activeapp restriction")
    } else {
      print("[AppDelegate] ❌ ARCoreAPIKey missing or empty — GARSession WILL FAIL, Geospatial API usage will stay at 0")
      print("[AppDelegate]    Check: Configs/Debug.xcconfig and Release.xcconfig contain AR_GEOSPATIAL_API_KEY")
    }

    GeneratedPluginRegistrant.register(with: self)

    // ── AR platform view ─────────────────────────────────────────────────
    // ARPlatformViewFactory vends ARSCNView instances embedded via UiKitView.
    // The view type id must match the Dart side:
    //   UiKitView(viewType: "ar_geospatial_view")
    //
    // The factory also owns the MethodChannel ("com.ku.activeapp/ar_geospatial")
    // so there is no separate GeospatialPlugin registration needed.
    // GeospatialPlugin.swift can be deleted once you've verified the new bridge.
    let arRegistrar = self.registrar(forPlugin: "ARPlatformViewPlugin")!
    arRegistrar.register(
      ARPlatformViewFactory(messenger: arRegistrar.messenger()),
      withId: "ar_geospatial_view"
    )
    print("[AppDelegate] ✅ ARPlatformViewFactory registered for ar_geospatial_view")

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}
