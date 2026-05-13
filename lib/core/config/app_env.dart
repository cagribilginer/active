import 'package:flutter/foundation.dart'
    show TargetPlatform, debugPrint, defaultTargetPlatform, kIsWeb;
import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Loads `.env` from Flutter assets (see `pubspec.yaml` and `.env.example`).
Future<void> loadAppDotEnv() async {
  try {
    await dotenv.load(fileName: '.env', isOptional: true);
  } on EmptyEnvFileError {
    dotenv.testLoad(fileInput: '# placeholder\n');
  }
}

String _dot(String name) {
  if (!dotenv.isInitialized) return '';
  return dotenv.env[name]?.trim() ?? '';
}

bool _isPlaceholderValue(String value) {
  return value.startsWith('PLACEHOLDER') ||
      (value.startsWith('SUPABASE_') && value.endsWith('_PLACEHOLDER'));
}

/// Routes API key used by [DevRoutingService], matched to the same Google key
/// you use for the native map SDK on each platform.
///
/// CI build (Xcode Cloud) injects `$AR_GEOSPATIAL_API_KEY` into
/// `dummy` directly, since that single Google Cloud key has
/// Routes API + Places (New) + ARCore Geospatial enabled. Local dev still
/// falls back to platform-specific Maps keys / `--dart-define`.
///
/// - Web: `WEB_MAPS_API_KEY` (or `--dart-define=WEB_MAPS_API_KEY=...`)
/// - Android: `GOOGLE_MAPS_ANDROID_API_KEY` (legacy: `ROUTES_API_KEY`)
/// - iOS: `GOOGLE_MAPS_IOS_API_KEY` (legacy: `ROUTES_API_KEY`)
String resolveRoutesApiKey() {
  // Replaced at CI build time by `ios/ci_scripts/ci_post_clone.sh`.
  const injectedValue = 'ROUTES_KEY_PLACEHOLDER';
  const placeholderSentinel =
      'ROUTES_KEY'
      '_PLACEHOLDER';
  if (injectedValue != placeholderSentinel && injectedValue.isNotEmpty) {
    return injectedValue;
  }

  if (kIsWeb) {
    final fromDot = _dot('WEB_MAPS_API_KEY');
    if (fromDot.isNotEmpty) return fromDot;
    const fromDefine = String.fromEnvironment('WEB_MAPS_API_KEY');
    if (fromDefine.isNotEmpty) return fromDefine;
    return _legacyRoutesKey();
  }

  switch (defaultTargetPlatform) {
    case TargetPlatform.android:
      final fromDot = _dot('GOOGLE_MAPS_ANDROID_API_KEY');
      if (fromDot.isNotEmpty) return fromDot;
      const fromDefine = String.fromEnvironment('GOOGLE_MAPS_ANDROID_API_KEY');
      if (fromDefine.isNotEmpty) return fromDefine;
      return _legacyRoutesKey();
    case TargetPlatform.iOS:
      final fromDot = _dot('GOOGLE_MAPS_IOS_API_KEY');
      if (fromDot.isNotEmpty) return fromDot;
      const fromDefine = String.fromEnvironment('GOOGLE_MAPS_IOS_API_KEY');
      if (fromDefine.isNotEmpty) return fromDefine;
      return _legacyRoutesKey();
    default:
      return _legacyRoutesKey();
  }
}

/// Google Places Web Service API key used for Nearby Search / Details HTTP APIs.
///
/// Preference order:
/// 1) `PLACES_API_KEY` (recommended dedicated server/web-service key)
/// 2) `AR_GEOSPATIAL_API_KEY` (project fallback when Places is enabled there)
/// 3) `GOOGLE_MAPS_ANDROID_API_KEY` / `GOOGLE_MAPS_IOS_API_KEY` (fallback)
/// 4) `ROUTES_API_KEY` (legacy fallback)
///
/// Note: Nearby Search is an HTTP web service call, so if you use platform map
/// keys here, they must also be authorized for Places Web Service usage.
String resolvePlacesApiKey() {
  // Replaced at CI build time by `ios/ci_scripts/ci_post_clone.sh`.
  const injectedValue = 'PLACES_KEY_PLACEHOLDER';
  const placeholderSentinel =
      'PLACES_KEY'
      '_PLACEHOLDER';
  if (injectedValue != placeholderSentinel && injectedValue.isNotEmpty) {
    return injectedValue;
  }
  final fromDot = _dot('PLACES_API_KEY');
  if (fromDot.isNotEmpty) return fromDot;
  const fromDefine = String.fromEnvironment('PLACES_API_KEY');
  if (fromDefine.isNotEmpty) return fromDefine;
  // Fallback to the AR Geospatial key (also supports CI injection now).
  final arKey = resolveArGeospatialApiKey();
  if (arKey.isNotEmpty) return arKey;
  return resolveRoutesApiKey();
}

String _legacyRoutesKey() {
  // Replaced at CI build time by `ios/ci_scripts/ci_post_clone.sh`.
  const injectedValue = 'ROUTES_KEY_PLACEHOLDER';
  const placeholderSentinel =
      'ROUTES_KEY'
      '_PLACEHOLDER';
  if (injectedValue != placeholderSentinel && injectedValue.isNotEmpty) {
    return injectedValue;
  }
  final fromDot = _dot('ROUTES_API_KEY');
  if (fromDot.isNotEmpty) return fromDot;
  const fromDefine = String.fromEnvironment('ROUTES_API_KEY');
  return fromDefine;
}

/// Supabase project URL.
///
/// Resolution order:
/// 1. `injectedValue` — replaced at CI build time by `ios/ci_scripts/ci_post_clone.sh`
///    (`sed s|https://example.supabase.co|$SUPABASE_URL|g`).
/// 2. `.env` `SUPABASE_URL` (local dev).
/// 3. `--dart-define=SUPABASE_URL=...` (manual dev override).
String resolveSupabaseUrl() {
  const injectedValue = 'SUPABASE_URL_PLACEHOLDER';
  if (!_isPlaceholderValue(injectedValue) && injectedValue.isNotEmpty) {
    return injectedValue;
  }
  const fromDefine = String.fromEnvironment('SUPABASE_URL');
  if (fromDefine.isNotEmpty && !_isPlaceholderValue(fromDefine)) {
    return fromDefine;
  }
  final fromDot = _dot('SUPABASE_URL');
  if (fromDot.isNotEmpty) return fromDot;
  return '';
}

/// Supabase anonymous key. Same resolution order as [resolveSupabaseUrl].
String resolveSupabaseAnonKey() {
  const injectedValue = 'SUPABASE_ANON_KEY_PLACEHOLDER';
  if (!_isPlaceholderValue(injectedValue) && injectedValue.isNotEmpty) {
    return injectedValue;
  }
  const fromDefine = String.fromEnvironment('SUPABASE_ANON_KEY');
  if (fromDefine.isNotEmpty && !_isPlaceholderValue(fromDefine)) {
    return fromDefine;
  }
  final fromDot = _dot('SUPABASE_ANON_KEY');
  if (fromDot.isNotEmpty) return fromDot;
  return '';
}

/// Web Maps JavaScript API: `.env` `WEB_MAPS_API_KEY`, else `--dart-define=WEB_MAPS_API_KEY=...`.
String resolveWebMapsApiKey() {
  final fromDot = _dot('WEB_MAPS_API_KEY');
  if (fromDot.isNotEmpty) return fromDot;
  const fromDefine = String.fromEnvironment('WEB_MAPS_API_KEY');
  return fromDefine;
}

/// iOS Google Maps SDK key (same `GOOGLE_MAPS_IOS_API_KEY` as native `GMSServices`, read from `.env`).
String resolveGoogleMapsIosApiKey() {
  final fromDot = _dot('GOOGLE_MAPS_IOS_API_KEY');
  if (fromDot.isNotEmpty) return fromDot;
  const fromDefine = String.fromEnvironment('GOOGLE_MAPS_IOS_API_KEY');
  return fromDefine;
}

/// ARCore Geospatial / GARSession API key.
///
/// CI replaces `dummy` with `$AR_GEOSPATIAL_API_KEY`;
/// local dev falls back to `.env` / `--dart-define=AR_GEOSPATIAL_API_KEY=...`.
String resolveArGeospatialApiKey() {
  // Replaced at CI build time by `ios/ci_scripts/ci_post_clone.sh`.
  const injectedValue = 'AR_GEOSPATIAL_PLACEHOLDER';
  const placeholderSentinel =
      'AR_GEOSPATIAL'
      '_PLACEHOLDER';
  if (injectedValue != placeholderSentinel && injectedValue.isNotEmpty) {
    return injectedValue;
  }
  final fromDot = _dot('AR_GEOSPATIAL_API_KEY');
  if (fromDot.isNotEmpty) return fromDot;
  const fromDefine = String.fromEnvironment('AR_GEOSPATIAL_API_KEY');
  return fromDefine;
}

/// Gemini API key for the **Google AI Studio** TTS pipeline
/// (`generativelanguage.googleapis.com`).
///
/// Resolution order:
/// 1. CI / release injection via `LATEST_GEMINI_TTS_API_KEY_PLACEHOLDER` in
///    [app_env.dart] (Xcode Cloud env `LATEST_GEMINI_TTS_API_KEY`, see
///    `ios/ci_scripts/ci_post_clone.sh`).
/// 2. `.env` `LATEST_GEMINI_TTS_API_KEY`
/// 3. `--dart-define=LATEST_GEMINI_TTS_API_KEY=...`
/// 4. Legacy `.env` `TTS_GEMINI_API_KEY` / `--dart-define=TTS_GEMINI_API_KEY=...`
///
/// Returns empty when unset — [GeminiTtsDatasource] treats that as "TTS disabled".
String resolveLatestGeminiTtsApiKey() {
  const injectedValue = 'LATEST_GEMINI_TTS_API_KEY_PLACEHOLDER';
  const placeholderSentinel =
      'LATEST_GEMINI_TTS_API_KEY'
      '_PLACEHOLDER';
  if (injectedValue != placeholderSentinel && injectedValue.isNotEmpty) {
    return injectedValue;
  }
  final primary = _dot('LATEST_GEMINI_TTS_API_KEY');
  if (primary.isNotEmpty) return primary;
  const primaryDefine = String.fromEnvironment('LATEST_GEMINI_TTS_API_KEY');
  if (primaryDefine.isNotEmpty) return primaryDefine;
  final legacy = _dot('TTS_GEMINI_API_KEY');
  if (legacy.isNotEmpty) return legacy;
  const legacyDefine = String.fromEnvironment('TTS_GEMINI_API_KEY');
  return legacyDefine;
}

/// Google Cloud Speech-to-Text API key.
/// Read from `.env` `GOOGLE_CLOUD_STT_API_KEY` or
/// `--dart-define=GOOGLE_CLOUD_STT_API_KEY=...`.
String resolveGoogleCloudSttApiKey() {
  // Replaced at CI build time by `ios/ci_scripts/ci_post_clone.sh`.
  const injectedValue = 'STT_KEY_PLACEHOLDER';
  const placeholderSentinel =
      'STT_KEY'
      '_PLACEHOLDER';
  if (injectedValue != placeholderSentinel && injectedValue.isNotEmpty) {
    return injectedValue;
  }
  final fromDot = _dot('GOOGLE_CLOUD_STT_API_KEY');
  if (fromDot.isNotEmpty) return fromDot;
  const fromDefine = String.fromEnvironment('GOOGLE_CLOUD_STT_API_KEY');
  if (fromDefine.isNotEmpty) return fromDefine;

  // Key not found — print available dotenv key *names* (never values) so a
  // name mismatch is immediately visible in the debug console.
  if (dotenv.isInitialized) {
    final available = dotenv.env.keys.toList()..sort();
    debugPrint(
      '[AppEnv] ⚠️ GOOGLE_CLOUD_STT_API_KEY not found in .env or --dart-define.\n'
      '[AppEnv]    Available .env keys: ${available.join(', ')}',
    );
  } else {
    debugPrint(
      '[AppEnv] ⚠️ GOOGLE_CLOUD_STT_API_KEY not found — dotenv not yet initialised.',
    );
  }
  return '';
}

/// FastAPI (or any backend) base URL.
///
/// Reads `BASE_URL` from `.env` first, then `--dart-define=BASE_URL=...`.
/// Automatically prepends `http://` when no scheme is present so that bare
/// emulator addresses like `172.17.0.1:8000` work without manual editing.
/// Returns an empty string when the key is absent — callers must guard
/// against an empty URL before making network requests.
String resolveBaseUrl() {
  // Replaced at CI build time by `ios/ci_scripts/ci_post_clone.sh`.
  const injectedValue = 'BASE_URL_PLACEHOLDER';
  const placeholderSentinel =
      'BASE_URL'
      '_PLACEHOLDER';
  if (injectedValue != placeholderSentinel && injectedValue.isNotEmpty) {
    return _normalizeBaseUrl(injectedValue);
  }
  final fromDot = _dot('BASE_URL');
  if (fromDot.isNotEmpty) return _normalizeBaseUrl(fromDot);
  const fromDefine = String.fromEnvironment('BASE_URL');
  if (fromDefine.isNotEmpty) return _normalizeBaseUrl(fromDefine);
  return '';
}

/// Ensures [raw] has an `http://` or `https://` scheme and no trailing slash.
String _normalizeBaseUrl(String raw) {
  var url = raw.trim();
  if (url.isEmpty) return url;
  if (!url.startsWith('http://') && !url.startsWith('https://')) {
    url = 'http://$url';
  }
  return url.replaceAll(RegExp(r'/+$'), '');
}

/// Backend `X-API-Key` shared secret for `/v1/process`.
///
/// Read from `.env` `BACKEND_API_KEY` or
/// `--dart-define=BACKEND_API_KEY=...`. Returns empty string when unset —
/// the backend treats an empty configured key as "dev mode, allow all",
/// so omitting this is safe during local development.
String resolveBackendApiKey() {
  final fromDot = _dot('BACKEND_API_KEY');
  if (fromDot.isNotEmpty) return fromDot;
  const fromDefine = String.fromEnvironment('BACKEND_API_KEY');
  return fromDefine;
}

/// Stadia Maps API key used by the AR mini-map raster tile layer.
/// Read from `.env` `STADIA_MAPS_API_KEY` or
/// `--dart-define=STADIA_MAPS_API_KEY=...`.
String resolveStadiaMapsApiKey() {
  const injectedValue = 'STADIA_KEY_PLACEHOLDER';
  const placeholderSentinel =
      'STADIA_KEY'
      '_PLACEHOLDER';
  if (injectedValue != placeholderSentinel && injectedValue.isNotEmpty) {
    return injectedValue;
  }
  final fromDot = _dot('STADIA_MAPS_API_KEY');
  if (fromDot.isNotEmpty) return fromDot;
  const fromDefine = String.fromEnvironment('STADIA_MAPS_API_KEY');
  if (fromDefine.isNotEmpty) return fromDefine;
  return '';
}
