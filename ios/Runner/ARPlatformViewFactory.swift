import Flutter
import UIKit

/// Registers `ARPlatformView` instances for the `"com.ku.activeapp/ar_view"`
/// view type used by the Flutter UiKitView widget.
///
/// Also exposes `activeView` so other native classes (e.g. GeospatialPlugin)
/// can access the live ARSCNView without walking the UIWindow hierarchy.
class ARPlatformViewFactory: NSObject, FlutterPlatformViewFactory {

  private weak var messenger: FlutterBinaryMessenger?

  /// The most recently created platform view.  Set on each `create` call.
  /// GeospatialPlugin reads this to obtain the ARSession and ARSCNView.
  private(set) static weak var activeView: ARPlatformView?

  init(messenger: FlutterBinaryMessenger) {
    self.messenger = messenger
    super.init()
  }

  // MARK: - FlutterPlatformViewFactory

  func create(
    withFrame frame: CGRect,
    viewIdentifier viewId: Int64,
    arguments args: Any?
  ) -> FlutterPlatformView {
    let view = ARPlatformView(frame: frame, viewId: viewId, args: args)
    ARPlatformViewFactory.activeView = view
    print("[ARPlatformViewFactory] Created ARPlatformView id=\(viewId)")
    return view
  }

  /// Required when `create` receives non-nil arguments from Flutter.
  /// Using StandardMessageCodec allows the Flutter side to pass a plain Map.
  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    return FlutterStandardMessageCodec.sharedInstance()
  }
}
