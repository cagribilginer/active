import 'package:active/core/config/app_env.dart';
import 'package:active/core/session/session_service.dart';
import 'package:active/features/companion/data/repositories/ai_agent_repository_impl.dart';
import 'package:active/features/companion/domain/repositories/ai_agent_repository.dart';
import 'package:active/features/profile/data/services/profile_cache_client.dart';
import 'package:active/features/health/data/datasources/health_kit_datasource.dart';
import 'package:active/features/health/data/repositories/health_repository_impl.dart';
import 'package:active/features/health/domain/repositories/health_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:active/features/voice/data/datasources/google_cloud_stt_datasource.dart';
import 'package:active/features/voice/data/datasources/gemini_tts_datasource.dart';
import 'package:active/features/voice/data/repositories/gemini_tts_repository_impl.dart';
import 'package:active/features/voice/domain/repositories/tts_repository.dart';
import 'package:active/features/ar_experience/data/datasources/ar_native_datasource.dart';
import 'package:active/features/ar_experience/data/services/ar_session_service.dart';
import 'package:active/features/ar_experience/data/services/nearby_poi_service.dart';
import 'package:active/features/ar_experience/data/services/poi_cache.dart';
import 'package:active/features/voice/data/repositories/voice_repository_impl.dart';
import 'package:active/features/voice/domain/repositories/voice_repository.dart';
import 'package:http/http.dart' as http;
import 'package:active/features/ar_experience/data/datasources/mock_ar_datasource.dart';
import 'package:active/features/ar_experience/data/repositories/ar_repository_impl.dart';
import 'package:active/features/ar_experience/domain/repositories/ar_repository.dart';
import 'package:active/features/places/data/services/places_service.dart';
import 'package:get_it/get_it.dart';
import 'package:active/features/navigation/data/services/monitor_agent_service.dart';
import 'package:active/features/navigation/data/services/routing_service.dart';
import 'package:active/features/navigation/data/services/safe_routing_service.dart';
import 'package:active/features/ar_experience/domain/usecases/check_geospatial_support_usecase.dart';
import 'package:active/features/ar_experience/domain/usecases/check_vps_availability_usecase.dart';
import 'package:active/features/ar_experience/domain/usecases/place_geospatial_anchor_usecase.dart';

/// Service Locator using GetIt for dependency injection
/// 
/// This follows the Service Locator pattern to manage all application dependencies
/// and provide them to the presentation layer without tight coupling.
///
/// Usage:
/// ```dart
/// // Register during app initialization
/// await setupServiceLocator();
///
/// // Get instances in your controllers/widgets
/// final arRepo = getIt<ArRepository>();
/// ```
final getIt = GetIt.instance;

/// Setup service locator with all defined repositories and services
Future<void> setupServiceLocator() async {
  debugPrint('🔧 [DI] Setting up service locator...');

  // Core Services
  _setupCoreServices();
  await _setupSessionService();
  _setupDio();

  // Feature Repositories
  _setupArRepository();
  debugPrint('✅ [DI] ArRepository registered');

  await _setupPoiCacheAndNearby();
  debugPrint('✅ [DI] PoiCache + NearbyPoiService registered');

  _setupRoutingService();
  debugPrint('✅ [DI] RoutingService registered');

  _setupSafeRoutingService();
  debugPrint('✅ [DI] SafeRoutingService registered');

  _setupMonitorAgentService();
  debugPrint('✅ [DI] MonitorAgentService registered');


  _setupHttpClient();
  _setupCloudTts();
  _setupVoiceRepository();
  _setupAIAgentRepository();
  _setupProfileCacheClient();
  _setupHealthRepository();
  _setupUserProfileRepository();
  _setupAdaptiveUiRepository();

  // Use Cases (optional - can be added later)
  _setupUseCases();
  
  debugPrint('✅ [DI] Service locator setup complete');
}

/// Register core/shared services
void _setupCoreServices() {
  // Logger
  // getIt.registerSingleton<AppLogger>(AppLogger());
}

/// Register [SessionService] (stable `user_id` / `session_id` via
/// SharedPreferences). Must run before any repository that depends on it.
Future<void> _setupSessionService() async {
  final prefs = await SharedPreferences.getInstance();
  getIt.registerSingleton<SessionService>(SessionService(prefs));
  debugPrint('✅ [DI] SessionService registered');
}

/// Register a shared [Dio] instance pre-configured with [BASE_URL].
///
/// All backend-bound repositories should inject this singleton rather than
/// creating their own [Dio] objects, so interceptors, timeouts, and base URL
/// changes only need to be made in one place.
///
/// ⚠️  When [BASE_URL] is absent from `.env` (e.g. during development without
/// a running server) we default to `http://localhost:8000` so Dio can at
/// least instantiate.  Requests will fail with a connection error, which
/// surfaces as an [AIAgentException] with a clear message.
void _setupDio() {
  getIt.registerLazySingleton<Dio>(() {
    final baseUrl = resolveBaseUrl();
    final effectiveBaseUrl = baseUrl.isNotEmpty
        ? baseUrl
        : 'https://api.active-study.duckdns.org';

    final dio = Dio(
      BaseOptions(
        baseUrl: effectiveBaseUrl,
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 30),
        headers: {'Content-Type': 'application/json'},
      ),
    );

    // Inject X-API-Key header if a backend key is configured. Backend
    // treats empty key as "dev mode, allow all", so omitting this when
    // BACKEND_API_KEY is unset is safe.
    final apiKey = resolveBackendApiKey();
    if (apiKey.isNotEmpty) {
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            options.headers['X-API-Key'] = apiKey;
            handler.next(options);
          },
        ),
      );
      debugPrint('✅ [DI] Dio X-API-Key interceptor attached');
    }

    // Development logging interceptor — stripped in release builds.
    if (kDebugMode) {
      dio.interceptors.add(
        LogInterceptor(
          requestBody: false,  // full body already printed by AIAgentRepositoryImpl
          responseBody: true,
          logPrint: (o) => debugPrint('[Dio] $o'),
        ),
      );
    }

    debugPrint('✅ [DI] Dio registered (baseUrl: $effectiveBaseUrl)');
    return dio;
  });
}

/// Register [AIAgentRepository] as a lazy singleton backed by
/// [AIAgentRepositoryImpl].
///
/// Depends on the shared [Dio] instance registered in [_setupDio] — call
/// this AFTER [_setupDio].
void _setupAIAgentRepository() {
  getIt.registerLazySingleton<AIAgentRepository>(
    () => AIAgentRepositoryImpl(
      dio: getIt<Dio>(),
      session: getIt<SessionService>(),
    ),
  );
  debugPrint('✅ [DI] AIAgentRepository registered');
}

/// Register [ProfileCacheClient]. Tells the backend to drop its Redis cache
/// of the user's profile after a successful Supabase write so the next
/// /v1/process call uses fresh preferences instead of the (up to) 10-min
/// stale row. Depends on the shared [Dio]; call AFTER [_setupDio].
void _setupProfileCacheClient() {
  getIt.registerLazySingleton<ProfileCacheClient>(
    () => ProfileCacheClient(dio: getIt<Dio>()),
  );
  debugPrint('✅ [DI] ProfileCacheClient registered');
}

/// Register AR feature repositories
void _setupArRepository() {
  // AR session service (manages ARView managers and sphere placement)
  getIt.registerSingleton<ArSessionService>(ArSessionService());

  // Native geospatial datasource (platform channels)
  getIt.registerSingleton<IArNativeDatasource>(ArNativeDatasource());

  // Mock datasource for non-AR operations
  getIt.registerSingleton<MockArDatasource>(MockArDatasource());

  // Repository implementation
  getIt.registerSingleton<ArRepository>(
    ArRepositoryImpl(
      arDatasource:     getIt<MockArDatasource>(),
      nativeDatasource: getIt<IArNativeDatasource>(),
    ),
  );

  // Use cases
  getIt.registerSingleton<CheckGeospatialSupportUsecase>(
    CheckGeospatialSupportUsecase(getIt<ArRepository>()),
  );
  getIt.registerSingleton<CheckVpsAvailabilityUsecase>(
    CheckVpsAvailabilityUsecase(getIt<ArRepository>()),
  );
  getIt.registerSingleton<PlaceGeospatialAnchorUsecase>(
    PlaceGeospatialAnchorUsecase(getIt<ArRepository>()),
  );

  debugPrint('✅ [DI] ArRepository + Geospatial use cases registered');
}

/// Register the POI cache + live Places lookup used by the AR layer.
///
/// Web builds skip this — Hive is not initialised on web (AR is iOS-only).
Future<void> _setupPoiCacheAndNearby() async {
  if (kIsWeb) {
    debugPrint('[DI] POI cache skipped on web');
    return;
  }

  final cache = PoiCache();
  await cache.init();
  getIt.registerSingleton<PoiCache>(cache);

  final places = PlacesService(apiKey: resolvePlacesApiKey());
  getIt.registerSingleton<PlacesService>(places);

  getIt.registerSingleton<NearbyPoiService>(
    NearbyPoiService(places: places, cache: cache),
  );
}

/// Register [MonitorAgentService] — depends on the shared [Dio] instance.
void _setupMonitorAgentService() {
  getIt.registerLazySingleton<MonitorAgentService>(
    () => MonitorAgentService(getIt<Dio>()),
  );
}

/// Register Navigation routing service.
///
/// ⚠️  PRODUCTION: switch to [ProxyRoutingService] with your backend URL.
/// The [DevRoutingService] below calls Google Routes API directly from the
/// client — acceptable only during local development.
void _setupRoutingService() {
  // --- DEV MODE (direct Google Routes API call) ---
  // Replace the key below with your Routes-enabled Google API key, or
  // inject it via environment variable / flutter_dotenv at runtime.
  //
  // const devApiKey = String.fromEnvironment('ROUTES_API_KEY');
  // getIt.registerSingleton<RoutingService>(
  //   DevRoutingService(apiKey: devApiKey),
  // );

  // --- PRODUCTION MODE (backend proxy) ---
  // Uncomment and set your backend URL:
  // getIt.registerSingleton<RoutingService>(
  //   ProxyRoutingService(baseUrl: 'https://api.active-travel.com'),
  // );

  // Default: dev direct-call — key from `.env` (per-platform) / `--dart-define=...`
  getIt.registerSingleton<RoutingService>(
    DevRoutingService(apiKey: resolveRoutesApiKey()),
  );
}

/// Register [SafeRoutingService] — calls backend /v1/navigate for safety-scored routes.
/// Depends on the shared [Dio] instance; call AFTER [_setupDio].
void _setupSafeRoutingService() {
  getIt.registerLazySingleton<SafeRoutingService>(
    () => SafeRoutingService(dio: getIt<Dio>()),
  );
}

/// Register the shared [http.Client] used by non-Dio integrations
/// (Gemini TTS, Google Cloud STT).
void _setupHttpClient() {
  getIt.registerSingleton<http.Client>(http.Client());
}

/// Register Gemini 3.1 Flash TTS (Google AI Studio REST) + [GeminiTtsRepositoryImpl].
void _setupCloudTts() {
  getIt.registerLazySingleton<TtsRepository>(
    () => GeminiTtsRepositoryImpl(
      datasource: GeminiTtsDatasource(client: getIt<http.Client>()),
    ),
  );
  debugPrint('✅ [DI] GeminiTtsRepository (gemini-3.1-flash-tts-preview) registered');
}

/// Register Voice / STT feature repositories.
///
/// [GoogleCloudSttDatasource] reuses the shared [http.Client] registered in
/// [_setupHttpClient] — call this AFTER that function.
void _setupVoiceRepository() {
  getIt.registerLazySingleton<GoogleCloudSttDatasource>(
    () => GoogleCloudSttDatasource(client: getIt<http.Client>()),
  );

  getIt.registerLazySingleton<VoiceRepository>(
    () => VoiceRepositoryImpl(stt: getIt<GoogleCloudSttDatasource>()),
  );
  debugPrint('✅ [DI] VoiceRepository (Google Cloud STT) registered');
}

/// Register Health feature — HealthKit datasource + repository.
///
/// iOS-only: the [HealthKitDatasource] wraps the `health` plugin which
/// delegates to Apple HealthKit at runtime. On non-iOS platforms the
/// repository is still registered but every call will return 0 / false.
void _setupHealthRepository() {
  getIt.registerLazySingleton<HealthKitDatasource>(HealthKitDatasource.new);
  getIt.registerLazySingleton<HealthRepository>(
    () => HealthRepositoryImpl(datasource: getIt<HealthKitDatasource>()),
  );
  debugPrint('✅ [DI] HealthRepository registered');
}

/// Register User Profile feature repositories
void _setupUserProfileRepository() {
  // TODO: Implement UserProfileRepositoryImpl and register
  // getIt.registerSingleton<UserProfileRepository>(
  //   UserProfileRepositoryImpl(
  //     remoteDataSource: getIt<RemoteUserDataSource>(),
  //     localDataSource: getIt<LocalUserDataSource>(),
  //     healthKitDataSource: getIt<HealthKitDataSource>(),
  //   ),
  // );
}

/// Register Adaptive UI feature repositories
void _setupAdaptiveUiRepository() {
  // TODO: Implement AdaptiveUiRepositoryImpl and register
  // getIt.registerSingleton<AdaptiveUiRepository>(
  //   AdaptiveUiRepositoryImpl(
  //     preferencesDataSource: getIt<UiPreferencesDataSource>(),
  //   ),
  // );
}

/// Register use cases
void _setupUseCases() {
  // AR Use Cases
  // getIt.registerSingleton<PlaceArAnchor>(
  //   PlaceArAnchor(getIt<ArRepository>()),
  // );

  // Companion Use Cases
  // getIt.registerSingleton<GetCompanionResponse>(
  //   GetCompanionResponse(getIt<CompanionRepository>()),
  // );

  // Voice Use Cases
  // getIt.registerSingleton<TranscribeAudio>(
  //   TranscribeAudio(getIt<VoiceRepository>()),
  // );

  // Add more use cases as needed
}
