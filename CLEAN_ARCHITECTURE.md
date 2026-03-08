# Clean Architecture Refactoring - Implementation Guide

## What's New ✨

Your A.C.T.I.V.E Flutter project has been restructured using **Clean Architecture** principles. This provides:

- ✅ **Separation of Concerns**: Data, Domain, and Presentation layers are independent
- ✅ **Testability**: Each layer can be tested independently
- ✅ **Scalability**: Easy to add new features without affecting existing code
- ✅ **Maintainability**: Clear structure makes onboarding easier
- ✅ **Adaptive UI**: Built-in support for fatigue-based UI density and tone modulation

## Directory Structure

```
lib/
├── core/                    # Shared across entire app
│   ├── constants/           # App-wide constants & routes
│   ├── di/                  # Dependency injection setup
│   ├── errors/              # Exception & failure classes
│   └── theme/               # Colors, text styles, themes
│
├── features/                # Feature modules (self-contained)
│   ├── adaptive_ui/         # Adaptive density & tone modulation
│   ├── ar_experience/       # AR POI visualization
│   ├── companion/           # GPT-4o AI companion
│   ├── navigation/          # Maps & navigation
│   ├── user_profile/        # User state & biometrics
│   └── voice/               # Whisper STT & ElevenLabs TTS
│
├── main.dart                # Entry point
└── app.dart                 # Root widget configuration
```

## Key Classes Overview

### Core Services (Domain Layer)

1. **ArRepository** - `lib/features/ar_experience/domain/repositories/ar_repository.dart`
   - Methods: `placeArAnchor()`, `updateUserLocation()`, `getNearbyArAnchors()`
   - Handles Google ARCore & Geospatial API integration

2. **CompanionRepository** - `lib/features/companion/domain/repositories/companion_repository.dart`
   - Methods: `getCompanionResponse()`, `analyzeUserState()`, `queryKnowledgeBase()`
   - Manages GPT-4o reasoning with LangChain RAG

3. **VoiceRepository** - `lib/features/voice/domain/repositories/voice_repository.dart`
   - Methods: `transcribeAudio()`, `synthesizeSpeech()`, `streamRealTimeTranscription()`
   - Handles Whisper STT & ElevenLabs TTS

4. **UserProfileRepository** - `lib/features/user_profile/domain/repositories/user_profile_repository.dart`
   - Methods: `calculateFatigueLevel()`, `uploadHealthMetrics()`, `getNasaTlxScore()`
   - Tracks user state for cognitive load adaptation

5. **AdaptiveUiRepository** - `lib/features/adaptive_ui/domain/repositories/adaptive_ui_repository.dart`
   - Methods: `calculateOptimalUiDensity()`, `getModulatedTone()`
   - Adapts UI and response tone based on fatigue

## State Management (Riverpod)

All features use **Riverpod** providers for reactive state management:

### Available Providers

```dart
// Get repository instances
final userProfileRepositoryProvider
final arRepositoryProvider
final companionRepositoryProvider
final voiceRepositoryProvider

// State notifiers for complex state
final userProfileNotifierProvider      // Manages user profile state
final arExperienceNotifierProvider     // Manages AR session
final companionNotifierProvider        // Manages conversation
final voiceControllerNotifierProvider  // Manages voice state
final adaptiveUiNotifierProvider       // Manages UI adaptation

// Stream providers for real-time data
final healthMetricsStreamProvider      // Streams biometric data
final nearbyArAnchorsProvider          // Streams nearby POIs
final conversationHistoryProvider      // Streams chat messages
final uiDensityStreamProvider          // Streams UI density updates
```

### Usage Example

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:active/features/user_profile/presentation/controllers/user_profile_provider.dart';

class MyWidget extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Watch state changes
    final profileState = ref.watch(userProfileNotifierProvider);
    
    // Call notifier methods
    final notifier = ref.read(userProfileNotifierProvider.notifier);
    notifier.loadUserProfile();
    
    // Watch async data
    final nasaTlx = ref.watch(nasaTlxScoreProvider);
    
    return profileState.maybeMap(
      success: (state) => Text('User: ${state.user.name}'),
      loading: () => CircularProgressIndicator(),
      error: (state) => Text('Error: ${state.message}'),
      orElse: () => SizedBox.shrink(),
    );
  }
}
```

## Getting Started

### 1. Install Dependencies

```bash
flutter pub get
```

### 2. Generate Code (Serialization)

```bash
dart run build_runner build
```

### 3. Run the App

```bash
flutter run
```

### 4. Next Steps

- [ ] Implement Data Layer (datasources) for each repository
- [ ] Integrate with APIs (ARCore, OpenAI, Whisper, ElevenLabs)
- [ ] Create UI pages and widgets for each feature
- [ ] Add unit tests in `test/` directory
- [ ] Update `android/`, `ios/`, `web/` platform-specific code
- [ ] Add permissions in `AndroidManifest.xml` and `Info.plist`

## Implementation Checklist

### Data Layer Implementations Needed

- [ ] `ArRepositoryImpl` - Implement ARCore integration
- [ ] `CompanionRepositoryImpl` - Integrate GPT-4o & RAG
- [ ] `VoiceRepositoryImpl` - Implement Whisper & TTS
- [ ] `UserProfileRepositoryImpl` - Connect HealthKit/Google Fit
- [ ] `AdaptiveUiRepositoryImpl` - Cognitive load calculations

### Datasources to Create

#### AR Feature
- `lib/features/ar_experience/data/datasources/arcore_datasource.dart`

#### Companion Feature
- `lib/features/companion/data/datasources/remote_llm_datasource.dart`
- `lib/features/companion/data/datasources/rag_datasource.dart`
- `lib/features/companion/data/datasources/local_knowledge_datasource.dart`

#### Voice Feature
- `lib/features/voice/data/datasources/speech_to_text_datasource.dart`
- `lib/features/voice/data/datasources/text_to_speech_datasource.dart`

#### User Profile Feature
- `lib/features/user_profile/data/datasources/remote_user_datasource.dart`
- `lib/features/user_profile/data/datasources/local_user_datasource.dart`
- `lib/features/user_profile/data/datasources/health_kit_datasource.dart`

### UI Pages to Create

- [ ] `lib/features/navigation/presentation/pages/navigation_page.dart`
- [ ] `lib/features/ar_experience/presentation/pages/ar_experience_page.dart`
- [ ] `lib/features/companion/presentation/pages/companion_chat_page.dart`
- [ ] `lib/features/voice/presentation/pages/voice_interaction_page.dart`
- [ ] `lib/features/user_profile/presentation/pages/profile_page.dart`

## Naming Convention Quick Reference

| Component | Pattern | Example |
|-----------|---------|---------|
| Entity | `{name}Entity` | `UserEntity` |
| Model | `{name}Model` | `UserModel` |
| Repository (abstract) | `{name}Repository` | `UserRepository` |
| Repository Impl | `{name}RepositoryImpl` | `UserRepositoryImpl` |
| Datasource (abstract) | `{name}DataSource` or `Remote/Local{name}DataSource` | `RemoteUserDataSource` |
| Use Case | `{VerbAction}{Noun}` | `GetUserProfile` |
| Provider | `{name}Provider` | `userProfileProvider` |
| State | `{name}State` | `UserProfileState` |
| Notifier | `{name}Notifier` | `UserProfileNotifier` |
| Page | `{name}Page` | `ProfilePage` |
| Widget | `{name}Widget` | `UserCardWidget` |

## Cognitive Load Adaptation (Main Innovation)

The architecture includes automatic adaptation based on NASA-TLX fatigue metrics:

### Fatigue Levels
- `rested` (0) → Full UI density, verbose responses
- `lowFatigue` (1) → Normal UI density, standard responses
- `moderate` (2) → Reduced UI density, simplified responses
- `high` (3) → Minimal UI density, focused responses
- `severe` (4) → Crisis mode, emergency assistance only

### UI Density Adjustments
```swift
rested      → Normal spacing, icons + text, all features visible
lowFatigue  → Compact spacing, icons + text, main features visible
moderate    → Minimal spacing, icons only, top 3 features
high        → Extreme spacing, large touch targets, 1 feature at a time
severe      → Emergency UI, large buttons, voice-only mode
```

### Tone Modulation
```swift
rested      → Energetic, detailed, multi-option suggestions
moderate    → Calm, concise, single best option
high        → Supportive, very concise, one step at a time
severe      → Empathetic, urgent, immediate assistance
```

## Service Locator Setup

All repositories are registered in `lib/core/di/service_locator.dart`:

```dart
// In main.dart
await setupServiceLocator();

// Then use anywhere
final userRepo = getIt<UserProfileRepository>();
final arRepo = getIt<ArRepository>();
```

## Documentation Files

- 📖 `ARCHITECTURE.md` - Comprehensive architecture documentation
- 📋 `CLEAN_ARCHITECTURE.md` - This file (implementation guide)
- 📌 See inline comments in code for specific implementations

## Debugging Tips

1. **Check Service Locator**
   ```dart
   // In DevTools console
   getIt.allSingletons()  // List all registered instances
   ```

2. **Monitor Riverpod State**
   ```dart
   // Add to main.dart for debugging
   ref.listen(userProfileNotifierProvider, (previous, next) {
     print('Profile state: $next');
   });
   ```

3. **Enable Logs**
   ```dart
   // In core/utils/logger.dart
   Logger.setLevel(Level.debug);
   ```

## Next: API Integration

See `lib/core/constants/api_endpoints.dart` for defined endpoints.

Example implementation:
```dart
// features/user_profile/data/datasources/remote_user_datasource.dart
class RemoteUserDataSourceImpl implements RemoteUserDataSource {
  final Dio _dio;
  
  @override
  Future<UserModel> fetchUserProfile() async {
    final response = await _dio.get(ApiEndpoints.userProfile);
    return UserModel.fromJson(response.data);
  }
}
```

---

**For comprehensive architecture details, see [ARCHITECTURE.md](./ARCHITECTURE.md)**
