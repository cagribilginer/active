# Team Sprint Board

## 👥 4-Person Team Structure

```
┌─────────────────────────────────────────────────────────────────┐
│                    A.C.T.I.V.E PROJECT                         │
│          Phase 2: Data Layer (Week 1-2 & 3-4)                  │
└─────────────────────────────────────────────────────────────────┘

┌──────────────────────┐  ┌──────────────────────┐
│   PERSON 1: AR       │  │  PERSON 2: COMPANION │
│  Experience Lead     │  │     AI Lead          │
│                      │  │                      │
│ • ArDatasource       │  │ • CompanionDatasrc   │
│ • ArRepositoryImpl    │  │ • CompanionRepoImpl   │
│ • AR Models          │  │ • AI Models          │
│ • Google AR Core API │  │ • GPT-4 Integration  │
│ • Mock AR Data       │  │ • RAG Implementation │
└──────────────────────┘  └──────────────────────┘
         ▲                          ▲
         └──────────┬───────────────┘
                    │
         ┌──────────▼──────────┐
         │   SHARED RESOURCES  │
         │  (Core theme, DI,   │
         │   error handling)   │
         └────────────┬────────┘
                    │
         ┌──────────▼──────────┐
         │   PERSON 4: UI/TEST │
         │   Navigation Lead   │
         │                     │
         │ • Reusable widgets  │
         │ • UI refinement     │
         │ • Integration tests │
         │ • CI/CD setup       │
         └─────────────────────┘
         ▲                    ▲
         └──────┬─────────────┘
                │
┌───────────────▼──────────────────┐
│ PERSON 3: Voice & Profile Lead   │
│                                  │
│ • VoiceDatasource (STT/TTS)       │
│ • UserProfileDatasource           │
│ • Health/NASA-TLX Models          │
│ • Whisper + ElevenLabs APIs       │
│ • HealthKit/Google Fit            │
└──────────────────────────────────┘
```

---

## 📋 Work Breakdown Summary

| Person | Feature | Files | Phase 2 Tasks | Phase 3 Tasks |
|--------|---------|-------|---------------|---------------|
| **1** | AR | 4 new | `ArDatasource`, `ArRepositoryImpl`, 2 models | Google AR API, Mock data service |
| **2** | Companion | 4 new | `CompanionDatasource`, `CompanionRepositoryImpl`, 2 models | GPT-4, RAG, Message persistence |
| **3** | Voice + Profile | 8 new | 2 datasources (Voice+Profile), 4 models, 2 impl | Whisper, ElevenLabs, HealthKit, NASA-TLX |
| **4** | Navigation + UI | 10+ new | `NavigationDatasource`, Widgets, Tests, CI/CD | Maps API, UX polish, Integration tests |

---

## 🗓️ Sprint Timeline

### **Week 1-2: Data Layer Implementation**

```
MON 9am  ← Sprint Planning & Git Setup
   ├─ Person 1: Start ArDatasource
   ├─ Person 2: Start CompanionDatasource  
   ├─ Person 3: Start VoiceDatasource + UserProfileDatasource
   └─ Person 4: Create reusable widgets (POICard, HealthMetric, etc)

WED 12pm ← Checkin: Any blockers?
   └─ Review PRs on develop branch

FRI 4pm  ← Demo: All datasources working with mock data
   └─ Prepare for API integration
```

### **Week 3-4: API Integration & Testing**

```
MON 9am  ← API Integration Sprint
   ├─ Person 1: Wire ArRepository to Riverpod provider
   ├─ Person 2: Integrate GPT-4 API
   ├─ Person 3: Integrate Whisper + HealthKit
   └─ Person 4: Wire Navigation + run integration tests

WED 12pm ← Demo real data flowing through app
   └─ Fix any race conditions

FRI 6pm  ← FINAL DEMO: Full working app with real APIs!
   └─ Merge develop → main
```

---

## ✅ Daily Checklist Template

**Each day, log:**
- [ ] What I completed yesterday
- [ ] What I'm working on today
- [ ] Any blockers/questions

**Example**:
```
## Person 1 - Monday Log
- ✅ Created ArDatasource interface with 3 methods
- ✅ Created ArAnchorModel with JSON serialization
- 🔄 Working on ArRepositoryImpl (60% done)
- ❓ BLOCKER: Do we need geolocation permission handling?
```

---

## 🔗 Key Files Everyone Shares

```
lib/core/
├── di/service_locator.dart          ← Register all repositories here
├── errors/
│   ├── exceptions.dart              ← Use for API errors
│   └── failure.dart                 ← Use for error handling
├── constants/
│   ├── api_endpoints.dart           ← Shared API URLs
│   └── routes.dart                  ← Navigation routes
└── theme/
    ├── app_colors.dart
    └── text_styles.dart
```

**Action items**:
- Person 1-3: Add your repository registrations to `service_locator.dart`
- Person 4: Update routes if new screens needed

---

## 🚀 Getting Started

### **Step 1: Create Feature Branches**
```bash
git checkout develop
git pull origin develop

# Each person:
git checkout -b feature/[YOUR-FEATURE]
```

### **Step 2: Implement Datasources** (Week 1)
```
lib/features/[YOUR_FEATURE]/data/
├── datasources/
│   └── [feature]_datasource.dart          # Abstract interface
└── repositories/
    └── [feature]_repository_impl.dart      # Implementation
```

### **Step 3: Create Models** (Week 1)
```
lib/features/[YOUR_FEATURE]/data/models/
├── [entity_name]_model.dart
└── ... (all your entities as models)
```

### **Step 4: Test Locally** (Week 1-2)
- Mock all API calls first
- Verify Riverpod provider works
- Test error handling

### **Step 5: Integrate APIs** (Week 3-4)
- Replace mock data with real API calls
- Add network error handling
- Test on device

### **Step 6: PR & Review** (Weekly)
- Push feature branch
- Create Pull Request to `develop`
- Get 1 review minimum
- Merge to develop

---

## 💬 Communication

- **Daily**: Brief Slack/Discord message with progress
- **Mon 9am**: Full team standup (15 min)
- **Wed 12pm**: Mid-week sync (10 min)
- **Fri 6pm**: Demo + retrospective (30 min)

---

## 📚 Helpful Resources

- **Clean Architecture**: See `ARCHITECTURE.md`
- **Riverpod Docs**: https://riverpod.dev
- **Flutter State Management**: Check `QUICK_REFERENCE.md`
- **Dart Best Practices**: https://dart.dev/guides

---

## 🎉 Definition of Done

Each feature is "done" when:
- ✅ Datasource & Repository implemented
- ✅ Models created & tested
- ✅ API integrated or mocked
- ✅ Riverpod provider wired up
- ✅ Error handling implemented
- ✅ At least one other person reviewed code
- ✅ Merged to `develop` without conflicts

---

**Let's build something amazing! 🚀**
