# A.C.T.I.V.E - Team Work Distribution

**Project**: Adaptive Context-aware Travel Intelligent Virtual Explorer  
**Team Size**: 4 developers  
**Status**: Phase 2 (Data Layer & APIs)  
**Repository**: https://github.com/yourusername/active

---

## 👥 Team Assignments

### **Person 1: AR Experience Lead (Backend + Integration)**
**Role**: AR feature module owner + API integration

#### Phase 2: Data Layer (Week 1-2)
- [ ] Create `ArDatasource` (abstract interface)
  - `fetchArAnchors(lat, lon, radius)` → List<ArAnchorEntity>
  - `createArAnchor(location, metadata)` → ArAnchorEntity
  - `updateArView(anchorId, userContext)` → void
  
- [ ] Create `ArRepositoryImpl` (concrete implementation)
  - Implement `ArRepository` interface
  - Call `ArDatasource`
  - Handle errors → `Failure` objects

- [ ] Create AR data models
  - `ArAnchorModel` (JSON serializable)
  - `GeospatialLocationModel`
  - Add `.toEntity()` conversion methods

#### Phase 3: API Integration (Week 3-4)
- [ ] Integrate with Google AR Core API (or alternative)
- [ ] Implement geospatial POI fetching
- [ ] Create mock AR data service (for testing)
- [ ] Wire `ArRepositoryImpl` to Riverpod `arExperienceProvider`

#### Deliverables
```
lib/features/ar_experience/
├── data/
│   ├── datasources/ar_datasource.dart
│   ├── models/ar_anchor_model.dart
│   └── repositories/ar_repository_impl.dart
└── (domain layer already exists)
```

---

### **Person 2: Companion AI Lead (Backend + GPT Integration)**
**Role**: AI companion feature + API integration

#### Phase 2: Data Layer (Week 1-2)
- [ ] Create `CompanionDatasource` (abstract interface)
  - `sendMessage(message, userContext)` → CompanionResponseEntity
  - `fetchConversationHistory(userId)` → List<MessageEntity>
  - `generateContextualResponse(context, preferences)` → String

- [ ] Create `CompanionRepositoryImpl`
  - Implement `CompanionRepository` interface
  - Call `CompanionDatasource`
  - Handle API errors

- [ ] Create companion data models
  - `CompanionResponseModel` (JSON serializable)
  - `UserContextModel`
  - `MessageModel`

#### Phase 3: API Integration (Week 3-4)
- [ ] Integrate OpenAI GPT-4 API
- [ ] Implement RAG (Retrieval-Augmented Generation) for context
- [ ] Create conversation state management
- [ ] Add message persistence (local storage)
- [ ] Wire to Riverpod `companionNotifierProvider`

#### Deliverables
```
lib/features/companion/
├── data/
│   ├── datasources/companion_datasource.dart
│   ├── models/companion_response_model.dart
│   └── repositories/companion_repository_impl.dart
└── (domain layer already exists)
```

---

### **Person 3: Voice & Profile Lead (Backend + Health APIs)**
**Role**: Voice interaction + user profile data

#### Phase 2: Data Layer (Week 1-2)

**Part A: Voice Module**
- [ ] Create `VoiceDatasource`
  - `transcribeAudio(audioBytes)` → TranscriptEntity
  - `synthesizeSpeech(text, voice)` → AudioBytes
  - `recognizeVoiceCommand(transcript)` → CommandType

- [ ] Create `VoiceRepositoryImpl`
  - Implement `VoiceRepository`
  - Call `VoiceDatasource`

- [ ] Create voice data models
  - `AudioModel` (with file path, duration, format)
  - `TranscriptModel`
  - `VoiceCommandModel`

**Part B: User Profile Module**
- [ ] Create `UserProfileDatasource`
  - `getUserProfile(userId)` → UserEntity
  - `updateHealthMetrics(userId, metrics)` → HealthMetricsEntity
  - `getNasaTlxScore(userId)` → double (fatigue level 0-100)

- [ ] Create `UserProfileRepositoryImpl`
  - Implement `UserProfileRepository`

- [ ] Create user profile data models
  - `UserModel`
  - `HealthMetricsModel` (heart rate, steps, water, sleep)
  - `NasaTlxModel` (6 dimensions)

#### Phase 3: API Integration (Week 3-4)
- [ ] Integrate Whisper (OpenAI) for STT
- [ ] Integrate ElevenLabs TTS for speech synthesis
- [ ] Integrate Apple HealthKit (iOS) / Google Fit (Android) for health data
- [ ] Implement NASA-TLX scoring algorithm
- [ ] Local storage for user preferences
- [ ] Wire to Riverpod providers: `voiceControllerNotifierProvider`, `userProfileNotifierProvider`

#### Deliverables
```
lib/features/voice/
├── data/
│   ├── datasources/voice_datasource.dart
│   ├── models/audio_model.dart
│   └── repositories/voice_repository_impl.dart
└── (domain layer exists)

lib/features/user_profile/
├── data/
│   ├── datasources/user_profile_datasource.dart
│   ├── models/user_model.dart
│   ├── models/health_metrics_model.dart
│   └── repositories/user_profile_repository_impl.dart
└── (domain layer exists)
```

---

### **Person 4: Navigation, UI Refinement & Testing Lead**
**Role**: Navigation feature, UI polish, integration testing

#### Phase 2: Data Layer (Week 1-2)
- [ ] Create `NavigationDatasource`
  - `getMaps(lat, lon, radius)` → List<MapTileEntity>
  - `getRoutes(start, end, preferences)` → RouteEntity
  - `getPOIs(lat, lon, category, radius)` → List<POIEntity>

- [ ] Create `NavigationRepositoryImpl`
  - Implement `NavigationRepository`

- [ ] Create navigation data models
  - `POIModel` (name, location, category, rating)
  - `RouteModel` (waypoints, distance, duration)
  - `MapTileModel`

#### Phase 2.5: UI Refinement (Week 2-3)
- [ ] Create reusable UI widgets
  - `PoiCardWidget` (used in navigation & home)
  - `HealthMetricCard` (reusable for profile)
  - `ChatBubbleWidget` (for companion)
  - `MapTileWidget` (for navigation)
  - `FatigueIndicator` (shows cognitive load)

- [ ] Improve existing pages
  - Add loading states to all pages
  - Add error handling UI
  - Add empty state screens
  - Improve animations/transitions

- [ ] Create responsive layout
  - Test on different screen sizes
  - Tablet layout support

#### Phase 3: Integration Testing (Week 3-4)
- [ ] Create integration tests
  - Test navigation flow between pages
  - Test data state management (Riverpod)
  - Test error handling

- [ ] Integration with Maps API
  - Google Maps or Open Street Map
  - Real POI data

- [ ] Wire `NavigationRepositoryImpl` to Riverpod

- [ ] Create GitHub Actions CI/CD pipeline
  - Auto-run tests on PR
  - Build & deploy staging builds

#### Deliverables
```
lib/features/navigation/
├── data/
│   ├── datasources/navigation_datasource.dart
│   ├── models/poi_model.dart
│   └── repositories/navigation_repository_impl.dart

lib/core/widgets/
├── poi_card_widget.dart
├── health_metric_card.dart
├── chat_bubble_widget.dart
├── fatigue_indicator.dart
└── ...

test/
├── integration/navigation_flow_test.dart
├── widgets/reusable_widgets_test.dart
└── ...
```

---

## 📅 Timeline

### **Week 1-2: Data Layer (Phase 2)**
All 4 people work on their respective datasources and repository implementations in parallel.

**Sync Points**:
- Mon 9am: Sprint planning & checklist review
- Wed 12pm: Mid-week sync (blockers?)
- Fri 4pm: Demo reusable models & APIs

### **Week 3-4: API Integration (Phase 3)**
Integrate real APIs while Person 4 refines UI.

**Sync Points**:
- Mon 9am: API integration status
- Wed 12pm: Testing demos
- Fri 6pm: Full app showcase

---

## 🔄 Collaboration Points

### **Shared Files to Coordinate**
```
lib/core/errors/           # All use this for error handling
lib/core/di/               # All register their repositories here
lib/core/theme/            # All use for styling
lib/core/navigation/       # Updates as new routes needed
```

### **Key Dependencies**
1. **Person 4** provides reusable widgets that **Persons 1-3** use in their presentation layers
2. **Person 4** updates routes when new screens needed
3. All use **shared data models** from their feature folders

---

## 🎯 Success Criteria

By **end of Week 4**:
- ✅ All 5 repositories implemented & tested
- ✅ All APIs integrated (real or mocked)
- ✅ App navigation flows smoothly between all pages
- ✅ Data flows through Riverpod to UI
- ✅ User can see real data (or realistic mock data)
- ✅ NASA-TLX fatigue scoring working
- ✅ CI/CD pipeline running

---

## 📦 Git Workflow

### **Branch Strategy**
- `main` = production-ready
- `develop` = integration branch
- `feature/ar-datasource` = Person 1
- `feature/companion-api` = Person 2
- `feature/voice-profile-datasource` = Person 3
- `feature/navigation-widgets` = Person 4

### **PR Requirements**
- [ ] At least 1 other team member review
- [ ] Tests passing
- [ ] No merge conflicts

---

## 💡 Tips

- **Daily commits** on your feature branch (don't wait until Friday!)
- **Test your datasources** with mock data before API integration
- **Mock APIs first** (use fake data) → Then integrate real APIs
- **Use `const` constructors** for entities/models
- **Add `@immutable`** annotations
- **Document complex logic** with comments

---

## ❓ Questions?

Create a GitHub Issue or discuss in your team chat!

**Happy coding! 🚀**
