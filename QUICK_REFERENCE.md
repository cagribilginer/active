# A.C.T.I.V.E. Architecture Quick Reference

## Data Flow Diagram

```
┌─────────────────────────────────────────────────────────────┐
│                     PRESENTATION LAYER                       │
│  (Pages, Widgets, State Management via Riverpod Providers)  │
│                                                               │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────────┐   │
│  │ AR Experience│  │  Companion   │  │  Voice Control   │   │
│  │     Page     │  │   Chat Page  │  │      Page        │   │
│  └──────────────┘  └──────────────┘  └──────────────────┘   │
│  ┌──────────────┐  ┌──────────────┐                          │
│  │ User Profile │  │  Adaptive UI │                          │
│  │     Page     │  │   Widgets    │                          │
│  └──────────────┘  └──────────────┘                          │
└─────────────────────┬────────────────────────────────────────┘
                      │ (watches & notifies)
                      ↓
┌─────────────────────────────────────────────────────────────┐
│                      DOMAIN LAYER                            │
│        (Business Logic, Entities, Use Cases)                │
│                                                               │
│  ┌────────────────────┐  ┌────────────────────────────┐    │
│  │   AR Repository    │  │ Companion Repository       │    │
│  │  (Abstract)        │  │ (Abstract)                 │    │
│  └────────────────────┘  └────────────────────────────┘    │
│  ┌────────────────────┐  ┌────────────────────────────┐    │
│  │ Voice Repository   │  │ User Profile Repository    │    │
│  │ (Abstract)         │  │ (Abstract)                 │    │
│  └────────────────────┘  └────────────────────────────┘    │
│  ┌────────────────────────────────────────────────────┐    │
│  │     Adaptive UI Repository (Abstract)              │    │
│  └────────────────────────────────────────────────────┘    │
│                                                               │
│  🔹 Entities: UserEntity, HealthMetricsEntity, etc.         │
│  🔹 Use Cases: GetUserProfile, TranscribeAudio, etc.        │
└─────────────────────┬────────────────────────────────────────┘
                      │ (implements)
                      ↓
┌─────────────────────────────────────────────────────────────┐
│                       DATA LAYER                             │
│  (Repository Implementations, Datasources, Models)          │
│                                                               │
│  ┌────────────────────────┐  ┌──────────────────────────┐  │
│  │ AR Repository Impl     │  │ Companion Repository Impl│  │
│  ├────────────────────────┤  ├──────────────────────────┤  │
│  │ • Remote Datasource    │  │ • Remote LLM Datasource  │  │
│  │ • ARCore Integration   │  │ • RAG Datasource         │  │
│  │ • Location Services    │  │ • Local Knowledge Base   │  │
│  └────────────────────────┘  └──────────────────────────┘  │
│  ┌────────────────────────┐  ┌──────────────────────────┐  │
│  │ Voice Repository Impl  │  │ User Profile Repo. Impl  │  │
│  ├────────────────────────┤  ├──────────────────────────┤  │
│  │ • STT Datasource       │  │ • Remote User Datasource │  │
│  │ • TTS Datasource       │  │ • Local User Datasource  │  │
│  │ • Audio Streaming      │  │ • HealthKit Datasource   │  │
│  └────────────────────────┘  └──────────────────────────┘  │
│                                                               │
│  📦 Models: UserModel, HealthMetricsModel, etc.             │
└─────────────────────┬────────────────────────────────────────┘
                      │ (calls)
                      ↓
┌─────────────────────────────────────────────────────────────┐
│                   EXTERNAL SERVICES                          │
│                                                               │
│  🔗 APIs: OpenAI (GPT-4o), Google ARCore, Whisper, ElevenLabs
│  📱 SDKs: HealthKit, Google Fit                              │
│  💾 Storage: Shared Preferences, Hive, Local Cache           │
└─────────────────────────────────────────────────────────────┘
```

## Feature Modules Responsibility Matrix

| Feature | Primary Responsibility | Key APIs | State |
|---------|----------------------|----------|-------|
| **AR Experience** | Render AR anchors at geo-spatial locations | ARCore, Geospatial API | `ArExperienceState` |
| **Companion** | Generate context-aware responses | GPT-4o, LangChain RAG | `CompanionState` |
| **Voice** | STT & TTS multimodal interaction | Whisper, ElevenLabs | `VoiceState` |
| **User Profile** | Track user metrics & fatigue | HealthKit, Google Fit | `UserProfileState` |
| **Adaptive UI** | Adjust UI density & tone modulation | NASA-TLX algorithms | `AdaptiveUiState` |
| **Navigation** | Map display & POI discovery | Google Maps | (Feature to implement) |

## Riverpod Provider Integration Pattern

```dart
// 1. Create repository provider
final repositoryProvider = Provider<MyRepository>((ref) {
  return getIt<MyRepository>();
});

// 2. Create state notifier
final notifierProvider = StateNotifierProvider<MyNotifier, MyState>(
  (ref) => MyNotifier(ref.watch(repositoryProvider)),
);

// 3. Watch in widget
@override
Widget build(BuildContext context, WidgetRef ref) {
  final state = ref.watch(notifierProvider);
  final notifier = ref.read(notifierProvider.notifier);
  
  // Use state and call notifier methods
}
```

## NASA-TLX Cognitive Load Calculation

```
NASA-TLX Score = (
  0.1 × Physical Demand +      // Activity intensity
  0.3 × Mental Demand +        // Decision-making load
  0.1 × Temporal Demand +      // Time pressure
  0.2 × Performance +          // Self-perceived success
  0.2 × Effort +               // Exhaustion level
  0.1 × Frustration            // Emotional response
) / 100

Result: 0-100 scale
  0-25   → Rested (Full UI)
  25-50  → Low fatigue (Normal UI)
  50-75  → Moderate fatigue (Compact UI)
  75-100 → High fatigue (Minimal UI)
```

## State Management State Machines

### User Profile State
```
Initial → Loading → Success (or) → Error
            ↑_____________↓
         (reload state)
```

### AR Experience State
```
Initial → Loading → Ready → AnchorPlaced → (or) → Error
            ↑_____________________________↓
              (session active/inactive)
```

### Voice Controller State
```
Idle → Listening → ProcessingTranscript → Transcribed → Synthesizing → Playing → Idle
  ↑          ↑                                    ↑         ↑          ↑
  └──────────┴────────────────────────────────────┴─────────┴──────────┘
  Error can occur at any step
```

### Companion State
```
Initial → Loading → ResponseReceived (or StateAnalyzed) → (or) → Error
   ↑_________________________↓
      (reset conversation)
```

### Adaptive UI State
```
Initial → Calculating → DensityCalculated (or ToneCalculated) → (or) → Error
   ↑                          ↓
   └──────────────────────────┘
       (continuous recomputation)
```

## Sealed Class Pattern (For Type-Safe States)

```dart
// ❌ OLD: Using abstract class (error-prone)
abstract class MyState {}
class Success extends MyState { final data; }
class Error extends MyState { final message; }

// ✅ NEW: Using sealed class (exhaustive checking)
sealed class MyState {
  const MyState();
  
  const factory MyState.initial() = Initial;
  const factory MyState.loading() = Loading;
  const factory MyState.success(data) = Success;
  const factory MyState.error(message) = Error;
}

// Pattern matching ensures all cases handled
myState.maybeMap(
  success: (s) => Text(s.data),
  error: (s) => Text(s.message),
  orElse: () => Container(),
);
```

## File Structure Template for New Feature

```
features/new_feature/
├── data/
│   ├── datasources/
│   │   ├── remote_new_datasource.dart
│   │   └── local_new_datasource.dart
│   ├── models/
│   │   └── new_model.dart
│   └── repositories/
│       └── new_repository_impl.dart
├── domain/
│   ├── entities/
│   │   └── new_entity.dart
│   ├── repositories/
│   │   └── new_repository.dart
│   └── usecases/
│       └── get_new_data.dart
└── presentation/
    ├── controllers/
    │   └── new_provider.dart
    ├── pages/
    │   └── new_page.dart
    └── widgets/
        └── new_widget.dart
```

## Dependency Injection Registration Order

```dart
1. Core Services (Logger, Cache, etc.)
   ↓
2. Remote Datasources (API clients)
   ↓
3. Local Datasources (Database, SharedPreferences)
   ↓
4. Repositories (combines datasources)
   ↓
5. Use Cases (optional, wraps repositories)
   ↓
6. Controllers/Providers (depends on repositories)
```

## Common Imports by Layer

```dart
// Presentation Layer
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:active/features/[feature]/presentation/controllers/[name]_provider.dart';

// Domain Layer (No external dependencies)
import 'package:active/features/[feature]/domain/repositories/[name]_repository.dart';
import 'package:active/features/[feature]/domain/entities/[name]_entity.dart';

// Data Layer
import 'package:active/features/[feature]/domain/repositories/[name]_repository.dart';
import 'package:active/features/[feature]/data/datasources/[name]_datasource.dart';
import 'package:active/core/errors/exceptions.dart';
```

## Cognitive Load Indicators

```
❌ Poor Adaptation
  - User drowsy, lost, or frustrated
  - NASA-TLX > 75
  - Response time > 5 seconds
  - Error rate increasing

✅ Good Adaptation
  - User confident and engaged
  - NASA-TLX 25-75
  - Response time < 2 seconds
  - Error rate < 5%
  - Natural conversation flow
```

## Quick Debug Checklist

- [ ] Service Locator initialized in `main.dart`
- [ ] All repositories registered in `setupServiceLocator()`
- [ ] Providers are watching correct repositories
- [ ] State transitions are covered by `maybeMap/map`
- [ ] Async operations use `FutureProvider` or `StreamProvider`
- [ ] Error handling is explicit (not swallowed)
- [ ] UI responds to state changes properly
- [ ] No direct repository instantiation outside DI
