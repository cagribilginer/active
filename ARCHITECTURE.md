# A.C.T.I.V.E - Clean Architecture Documentation

## Overview

This document outlines the Clean Architecture implementation for the A.C.T.I.V.E (Adaptive Context-aware Travel Intelligent Virtual Explorer) Flutter application. The architecture promotes separation of concerns, testability, and maintainability.

## Architecture Layers

### 1. **Presentation Layer** (`presentation/`)
- **Responsibility**: UI rendering and user interaction
- **Contains**:
  - `pages/`: Full-screen widgets/screens
  - `controllers/`: Providers and state management
  - `widgets/`: Reusable UI components
- **Dependencies**: Domain layer only
- **State Management**: Riverpod providers and StateNotifier

### 2. **Domain Layer** (`domain/`)
- **Responsibility**: Business logic and use cases
- **Contains**:
  - `entities/`: Data models representing core domain objects
  - `repositories/`: Abstract interfaces (contracts)
  - `usecases/`: Business logic operations
- **Dependencies**: None (framework agnostic)
- **Key Principle**: No external dependencies, pure Dart

### 3. **Data Layer** (`data/`)
- **Responsibility**: Data access and persistence
- **Contains**:
  - `datasources/`: Remote and local data access
  - `models/`: Data models (serializable versions of entities)
  - `repositories/`: Concrete implementations of domain repositories
- **Dependencies**: Domain layer
- **Pattern**: Repository Pattern + Datasource Pattern

## Naming Conventions

### Files

| Layer | Pattern | Example |
|-------|---------|---------|
| **Domain** | `{name}_entity.dart` | `user_entity.dart` |
| **Domain** | `{name}_repository.dart` | `user_profile_repository.dart` |
| **Domain** | `{name}.dart` (usecase) | `get_user_profile.dart` |
| **Data** | `{name}_model.dart` | `user_model.dart` |
| **Data** | `remote_{name}_datasource.dart` | `remote_user_datasource.dart` |
| **Data** | `local_{name}_datasource.dart` | `local_user_datasource.dart` |
| **Data** | `{name}_repository_impl.dart` | `user_profile_repository_impl.dart` |
| **Presentation** | `{name}_provider.dart` | `user_profile_provider.dart` |
| **Presentation** | `{name}_controller.dart` | `user_profile_controller.dart` |
| **Presentation** | `{name}_page.dart` | `profile_page.dart` |
| **Presentation** | `{name}_widget.dart` | `user_card_widget.dart` |

### Classes

#### Domain Layer

```dart
// Entity names
class UserEntity {}
class HealthMetricsEntity {}
class CompanionResponseEntity {}

// Repository (Abstract)
abstract class UserProfileRepository {
  Future<UserEntity> getUserProfile();
}

// Use Case
class GetUserProfile {
  final UserProfileRepository repository;
  
  GetUserProfile(this.repository);
  
  Future<UserEntity> call() => repository.getUserProfile();
}
```

#### Data Layer

```dart
// Model extends Entity
class UserModel extends UserEntity {
  factory UserModel.fromJson(Map<String, dynamic> json) => ...
  Map<String, dynamic> toJson() => ...
}

// Datasource (Abstract)
abstract class LocalUserDataSource {
  Future<UserModel> getCachedUser();
}

// Repository Implementation
class UserProfileRepositoryImpl implements UserProfileRepository {
  final RemoteUserDataSource remoteDataSource;
  final LocalUserDataSource localDataSource;
  
  UserProfileRepositoryImpl({
    required this.remoteDataSource,
    required this.localDataSource,
  });
  
  @override
  Future<UserEntity> getUserProfile() async {
    try {
      final userModel = await remoteDataSource.fetchUser();
      await localDataSource.cacheUser(userModel);
      return userModel;
    } catch (e) {
      return await localDataSource.getCachedUser();
    }
  }
}
```

#### Presentation Layer

```dart
// State definition using sealed classes
sealed class UserProfileState {
  const UserProfileState();
  
  const factory UserProfileState.initial() = _Initial;
  const factory UserProfileState.loading() = _Loading;
  const factory UserProfileState.success({required UserEntity user}) = _Success;
  const factory UserProfileState.error({required String message}) = _Error;
}

// StateNotifier
class UserProfileNotifier extends StateNotifier<UserProfileState> {
  final UserProfileRepository _repository;
  
  UserProfileNotifier(this._repository)
      : super(const UserProfileState.initial());
  
  Future<void> loadProfile() async {
    state = const UserProfileState.loading();
    try {
      final user = await _repository.getUserProfile();
      state = UserProfileState.success(user: user);
    } catch (e) {
      state = UserProfileState.error(message: e.toString());
    }
  }
}

// Provider
final userProfileNotifierProvider =
    StateNotifierProvider<UserProfileNotifier, UserProfileState>(
  (ref) => UserProfileNotifier(
    ref.watch(userProfileRepositoryProvider),
  ),
);
```

## Dependency Injection

All dependencies are managed via Service Locator (`GetIt`) registered in `core/di/service_locator.dart`.

### Registration Hierarchy

```
Core Services (Logger, Cache, etc.)
    ↓
Data Layer (Datasources, Repositories)
    ↓
Domain Layer (Use Cases)
    ↓
Presentation Layer (Controllers, Providers)
```

### Usage

```dart
// In any controller/provider
final userRepository = getIt<UserProfileRepository>();
final companion = getIt<CompanionRepository>();
```

## Feature Structure Example

```
features/user_profile/
├── data/
│   ├── datasources/
│   │   ├── remote_user_datasource.dart
│   │   └── local_user_datasource.dart
│   ├── models/
│   │   └── user_model.dart
│   └── repositories/
│       └── user_profile_repository_impl.dart
├── domain/
│   ├── entities/
│   │   └── user_entity.dart
│   ├── repositories/
│   │   └── user_profile_repository.dart
│   └── usecases/
│       ├── get_user_profile.dart
│       └── update_user_profile.dart
└── presentation/
    ├── controllers/
    │   └── user_profile_provider.dart
    ├── pages/
    │   └── profile_page.dart
    └── widgets/
        ├── user_card_widget.dart
        └── health_metrics_card_widget.dart
```

## State Management Strategy

### Riverpod Provider Types

1. **Simple Provider** - For dependencies
   ```dart
   final userRepositoryProvider = Provider((ref) => 
       UserProfileRepositoryImpl(...)
   );
   ```

2. **StateNotifier Provider** - For complex state
   ```dart
   final userProfileNotifierProvider = 
       StateNotifierProvider<UserProfileNotifier, UserProfileState>((ref) =>
       UserProfileNotifier(ref.watch(userRepositoryProvider))
   );
   ```

3. **Stream Provider** - For real-time data
   ```dart
   final healthMetricsStreamProvider = 
       StreamProvider<HealthMetricsEntity>((ref) {
     final repo = ref.watch(userProfileRepositoryProvider);
     return repo.streamHealthMetrics();
   });
   ```

4. **Future Provider** - For async operations
   ```dart
   final nasaTlxScoreProvider = 
       FutureProvider<double>((ref) async {
     final repo = ref.watch(userProfileRepositoryProvider);
     return repo.getNasaTlxScore();
   });
   ```

## Adaptive UI & Tone Modulation

### Cognitive Load Based Adaptation

```dart
// Flow:
//
// 1. User Metrics Collected
//    ↓
// 2. Fatigue Level Calculated (NASA-TLX)
//    ↓
// 3. Adaptive UI Density Determined
//    ↓
// 4. Tone Modulation Applied to Responses
//    ↓
// 5. UI Rerendered with New Configuration

// In UI widget:
@override
Widget build(BuildContext context, WidgetRef ref) {
  final densityAsync = ref.watch(
    adaptiveUiNotifierProvider.select(
      (state) => state.maybeMap(
        densityCalculated: (state) => state.density,
        orElse: () => null,
      ),
    ),
  );
  
  return densityAsync.when(
    data: (density) => _buildAdaptiveLayout(density),
    loading: () => const LoadingWidget(),
    error: (err, _) => ErrorWidget(error: err),
  );
}
```

## Error Handling

### Exception Hierarchy

```dart
AppException
├── NetworkException
├── ApiException
├── ValidationException
├── PermissionException
├── HardwareException
├── CacheException
└── UnknownException
```

### Failure Hierarchy for Use Cases

```dart
Failure
├── NetworkFailure
├── ServerFailure
├── CacheFailure
├── PermissionFailure
├── HardwareFailure
└── GeneralFailure
```

## Testing Strategy

### Unit Tests (Domain & Data layers)
- Test repositories without UI
- Mock datasources
- Test error handling

### Widget Tests (Presentation layer)
- Test UI state changes
- Mock providers using `ProviderContainer`
- Verify UI renders correctly for different states

### Integration Tests
- Test full feature flows
- Real API calls (staging environment)
- Test adaptation mechanisms

## Performance Optimization

1. **Caching**
   - Local cache in Data layer
   - Riverpod automatic memoization

2. **Lazy Loading**
   - Use FutureProvider for async data
   - StreamProvider for real-time updates

3. **Debouncing**
   - Voice input: debounce STT updates
   - Sensor data: throttle health metrics

4. **Code Splitting**
   - Each feature is independent
   - Can be lazy-loaded if needed

## Adding New Features

### Step 1: Define Domain Layer

```dart
// domain/entities/new_entity.dart
class NewEntity {
  final String id;
  NewEntity({required this.id});
}

// domain/repositories/new_repository.dart
abstract class NewRepository {
  Future<NewEntity> getData();
}
```

### Step 2: Implement Data Layer

```dart
// data/datasources/remote_new_datasource.dart
abstract class RemoteNewDataSource {
  Future<NewModel> fetchData();
}

// data/models/new_model.dart
class NewModel extends NewEntity {
  factory NewModel.fromJson(Map<String, dynamic> json) => ...;
}

// data/repositories/new_repository_impl.dart
class NewRepositoryImpl implements NewRepository {
  // Implementation
}
```

### Step 3: Create Presentation Layer

```dart
// presentation/controllers/new_provider.dart
final newRepositoryProvider = Provider((ref) => 
    NewRepositoryImpl(...)
);

final newNotifierProvider = 
    StateNotifierProvider<NewNotifier, NewState>((ref) =>
    NewNotifier(ref.watch(newRepositoryProvider))
);
```

### Step 4: Register in Service Locator

```dart
// core/di/service_locator.dart
void _setupNewRepository() {
  getIt.registerSingleton<NewRepository>(
    NewRepositoryImpl(...)
  );
}
```

## Naming Best Practices

✅ **DO**
- Use descriptive, explicit names: `userHealthMetricsRepository`
- Use domain language in entities: `FatigueLevel`, `UserContext`
- Suffix implementations with `Impl`: `UserRepositoryImpl`
- Suffix abstract classes with nothing or specific suffix: `Repository`, `DataSource`
- Use PascalCase for classes: `GetUserProfile`
- Use snake_case for files: `get_user_profile.dart`

❌ **DON'T**
- Use abbreviations: ❌ `usrRepo`, ✅ `userRepository`
- Mix naming styles in same file
- Give ambiguous names: ❌ `getData()`, ✅ `fetchUserHealthMetrics()`
- Ignore Dart linting rules (run `dartfmt` and `dart analyze`)

## References

- [Flutter Clean Architecture](https://resocoder.com/flutter-clean-architecture-tdd)
- [Riverpod Documentation](https://riverpod.dev)
- [GetIt Service Locator](https://pub.dev/packages/get_it)
- [Dart Linting Rules](https://dart.dev/guides/language/analysis-options)
