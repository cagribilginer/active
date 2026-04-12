Pod::Spec.new do |s|
  s.name    = 'ARCoreGeospatial'
  s.version = '1.45.0'   # update to match your extracted SDK version
  s.summary = 'Google ARCore Geospatial API — vendored XCFrameworks (Cloud Anchors excluded)'
  s.homepage = 'https://developers.google.com/ar/develop/ios/geospatial/overview'
  s.license  = { :type => 'Apache 2.0', :text => 'Copyright 2024 Google LLC' }
  s.author   = 'Google LLC'
  s.platform = :ios, '15.0'

  # Local pod — source is the directory containing this podspec.
  s.source = { :path => '.' }

  # ── Vendored XCFrameworks ────────────────────────────────────────────────
  # Place the three frameworks extracted from the ARCore SDK zip under:
  #   ios/LocalPods/ARCoreGeospatial/Frameworks/
  s.vendored_frameworks = [
    'Frameworks/ARCoreBase.xcframework',
    'Frameworks/ARCoreGARSession.xcframework',
    'Frameworks/ARCoreGeospatial.xcframework',
  ]

  # ── System frameworks required by ARCore internals ───────────────────────
  s.frameworks = %w[
    ARKit
    AVFoundation
    CoreLocation
    CoreMotion
    Foundation
    Metal
    MetalPerformanceShaders
    ModelIO
    SceneKit
    UIKit
  ]

  # ── Firebase / 'Redefinition of module' note ─────────────────────────────
  # Cloud Anchors are deliberately excluded from these XCFrameworks, so
  # Firebase is NOT required as a pod dependency here.
  # ARCoreBase and ARCoreGARSession bundle their Firebase-adjacent symbols
  # (nanopb, GTMSessionFetcher, etc.) statically inside the XCFrameworks,
  # which is why there is no pod 'FirebaseCore' line below.
  #
  # If you ever re-enable Cloud Anchors you will need:
  #
  #   firebase_ver = defined?($FirebaseSDKVersion) ? $FirebaseSDKVersion.to_s : '~> 11.0'
  #   s.dependency 'FirebaseCore',         firebase_ver
  #   s.dependency 'FirebaseRemoteConfig', firebase_ver
  #
  # and in your Podfile (before flutter_ios_podfile_setup):
  #   $FirebaseSDKVersion = '11.x.x'   # pin to the version your Flutter plugins use

  # ── Build settings ───────────────────────────────────────────────────────
  s.pod_target_xcconfig = {
    # Required so Objective-C categories inside the XCFrameworks are linked.
    'OTHER_LDFLAGS'              => '-ObjC',
    'IPHONEOS_DEPLOYMENT_TARGET' => '15.0',
  }
end
