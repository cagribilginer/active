import Flutter
import UIKit

/// Registers `ARPlatformView` instances for the `"ar_geospatial_view"` type
/// declared by the Flutter UiKitView widget.
///
/// The factory is registered in AppDelegate so it is available as soon as the
/// engine starts.  `activeView` gives other Swift code (e.g. debug tooling)
/// direct access to the live view without walking the UIWindow hierarchy.
class ARPlatformViewFactory: NSObject, FlutterPlatformViewFactory {

  private weak var messenger: FlutterBinaryMessenger?

  /// The most recently created ARPlatformView.
  /// Weak so it is nil-ed automatically when the view is destroyed.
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
    guard let messenger else {
      fatalError("[ARPlatformViewFactory] messenger was deallocated before view creation")
    }
    let view = ARPlatformView(frame: frame, viewId: viewId, args: args, messenger: messenger)
    ARPlatformViewFactory.activeView = view
    print("[ARPlatformViewFactory] Created ARPlatformView id=\(viewId)")
    return view
  }

  /// Allows Flutter to pass a creation-params Map to the native side.
  /// Using StandardMessageCodec lets you pass arbitrary key/value pairs from Dart.
  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    return FlutterStandardMessageCodec.sharedInstance()
  }
}
