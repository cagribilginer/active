import Foundation

/// Reads repo-root `.env` values bundled as a Flutter asset (`pubspec.yaml` → `flutter_assets/.env`).
/// Used for the shared Google Maps + Places + Routes + ARCore key without
/// Xcode xcconfig / Info.plist injection.
enum IOSDotEnv {
  private static var values: [String: String] = [:]
  private static var didLoad = false

  /// Call early in `application(_:didFinishLaunchingWithOptions:)` before Maps / GARSession setup.
  static func loadIfNeeded() {
    guard !didLoad else { return }
    didLoad = true
    guard let url = findDotEnvURL() else {
      print("[IOSDotEnv] No .env in app bundle — add `.env` under `flutter:` assets (see pubspec.yaml).")
      return
    }
    values = parseDotEnv(at: url)
    print("[IOSDotEnv] Loaded \(values.count) entries from \(url.lastPathComponent)")
  }

  static var googleMapsIosApiKey: String? {
    loadIfNeeded()
    return arGeospatialApiKey
  }

  static var arGeospatialApiKey: String? {
    loadIfNeeded()
    return nonEmptyString(for: "AR_GEOSPATIAL_API_KEY")
  }

  private static func nonEmptyString(for key: String) -> String? {
    guard let raw = values[key]?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
      return nil
    }
    return raw
  }

  private static func findDotEnvURL() -> URL? {
    let fm = FileManager.default
    let bundle = Bundle.main
    let candidates: [URL] = [
      bundle.bundleURL.appendingPathComponent("Frameworks/App.framework/flutter_assets/.env"),
      bundle.bundleURL.appendingPathComponent("flutter_assets/.env"),
    ]
    for u in candidates where fm.fileExists(atPath: u.path) { return u }
    if let u = bundle.url(forResource: ".env", withExtension: nil) { return u }
    if let u = bundle.url(forResource: ".env", withExtension: nil, subdirectory: "flutter_assets") {
      return u
    }
    return nil
  }

  private static func parseDotEnv(at url: URL) -> [String: String] {
    guard let data = try? Data(contentsOf: url), let text = String(data: data, encoding: .utf8) else {
      print("[IOSDotEnv] Could not read UTF-8 at \(url.path)")
      return [:]
    }
    var out: [String: String] = [:]
    for line in text.components(separatedBy: .newlines) {
      let t = line.trimmingCharacters(in: .whitespaces)
      if t.isEmpty || t.hasPrefix("#") { continue }
      guard let eq = t.firstIndex(of: "=") else { continue }
      let key = String(t[..<eq]).trimmingCharacters(in: .whitespaces)
      if key.isEmpty { continue }
      var value = String(t[t.index(after: eq)...]).trimmingCharacters(in: .whitespaces)
      if value.count >= 2 {
        let f = value.first!
        let l = value.last!
        if (f == "\"" && l == "\"") || (f == "'" && l == "'") {
          value = String(value.dropFirst().dropLast())
        }
      }
      value = value.replacingOccurrences(of: "\r", with: "")
      out[key] = value
    }
    return out
  }
}
