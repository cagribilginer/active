import ARKit
import Flutter
import SceneKit
import UIKit

/// A Flutter platform view that hosts an ARSCNView.
///
/// Lifecycle is intentionally minimal at this stage — ARKit session
/// configuration and anchor management are handled by GeospatialPlugin via
/// `ARPlatformViewFactory.activeView`.  The view simply owns the ARSCNView
/// so Flutter can embed it via UiKitView.
class ARPlatformView: NSObject, FlutterPlatformView {

  private let arSCNView: ARSCNView

  init(frame: CGRect, viewId: Int64, args: Any?) {
    arSCNView = ARSCNView(frame: frame)
    super.init()
    setupView()
  }

  // MARK: - FlutterPlatformView

  func view() -> UIView {
    return arSCNView
  }

  // MARK: - ARKit session access

  /// The underlying ARKit session.  GeospatialPlugin uses this to feed frames
  /// to GARSession and to add/remove anchors.
  var session: ARSession {
    return arSCNView.session
  }

  /// The underlying ARSCNView.  GeospatialPlugin reads this to configure the
  /// camera depth range and to observe anchor transforms.
  var scnView: ARSCNView {
    return arSCNView
  }

  // MARK: - Session control

  /// Starts an ARWorldTrackingConfiguration with gravity-and-heading alignment
  /// and horizontal + vertical plane detection.  GeospatialPlugin may later
  /// upgrade this to ARGeoTrackingConfiguration if VPS is available.
  func startSession() {
    guard ARWorldTrackingConfiguration.isSupported else {
      print("[ARPlatformView] ARWorldTracking not supported on this device")
      return
    }
    let config = ARWorldTrackingConfiguration()
    config.worldAlignment = .gravityAndHeading
    config.planeDetection = [.horizontal, .vertical]
    arSCNView.session.run(config, options: [.resetTracking, .removeExistingAnchors])
    print("[ARPlatformView] ARWorldTrackingConfiguration started")
  }

  func pauseSession() {
    arSCNView.session.pause()
    print("[ARPlatformView] ARKit session paused")
  }

  // MARK: - Private

  private func setupView() {
    arSCNView.automaticallyUpdatesLighting = true
    arSCNView.autoenablesDefaultLighting = true

    // Camera depth range: 1 cm near (avoids z-fighting) / 1 km far (renders
    // distant Geospatial anchors).  These mirror the values previously set
    // inside GeospatialPlugin after discovering the ar_flutter_plugin view.
    arSCNView.pointOfView?.camera?.zNear = 0.01
    arSCNView.pointOfView?.camera?.zFar = 1_000.0
  }
}
