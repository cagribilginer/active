import 'package:get_it/get_it.dart';
import 'package:active/features/ar_experience/data/datasources/ar_native_datasource.dart';
import 'package:active/features/ar_experience/data/services/ar_session_service.dart';
import 'package:active/features/ar_experience/domain/repositories/ar_repository.dart';
import 'package:active/features/ar_experience/data/repositories/ar_repository_impl.dart';
import 'package:active/features/ar_experience/data/datasources/mock_ar_datasource.dart';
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
  print('🔧 [DI] Setting up service locator...');
  
  // Core Services
  _setupCoreServices();

  // Feature Repositories
  _setupArRepository();

  _setupCompanionRepository();
  _setupVoiceRepository();
  _setupUserProfileRepository();
  _setupAdaptiveUiRepository();

  // Use Cases (optional - can be added later)
  _setupUseCases();
  
  print('✅ [DI] Service locator setup complete');
}

/// Register core/shared services
void _setupCoreServices() {
  // Logger
  // getIt.registerSingleton<AppLogger>(AppLogger());

  // Shared preferences / local storage
  // getIt.registerSingletonAsync<LocalStorageService>(
  //   () async => await LocalStorageService().init(),
  // );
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

  print('✅ [DI] ArRepository + Geospatial use cases registered');
}

/// Register Companion/AI feature repositories
void _setupCompanionRepository() {
  // TODO: Implement CompanionRepositoryImpl and register
  // getIt.registerSingleton<CompanionRepository>(
  //   CompanionRepositoryImpl(
  //     remoteDataSource: getIt<CompanionRemoteDataSource>(),
  //     ragDataSource: getIt<RagDataSource>(),
  //     localDataSource: getIt<LocalKnowledgeDataSource>(),
  //   ),
  // );
}

/// Register Voice feature repositories
void _setupVoiceRepository() {
  // TODO: Implement VoiceRepositoryImpl and register
  // getIt.registerSingleton<VoiceRepository>(
  //   VoiceRepositoryImpl(
  //     sttDataSource: getIt<SpeechToTextDataSource>(),
  //     ttsDataSource: getIt<TextToSpeechDataSource>(),
  //   ),
  // );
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
