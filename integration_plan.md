# A.C.T.I.V.E. Frontend Integration Plan

## Global Rules for the Coding Agent
1. **No Hallucinations:** Do NOT invent new business logic, new UI paradigms, or new API calls. You must reuse the existing logic in `lib/features/ar_experience/`, `lib/features/navigation/`, `lib/features/companion/`, and `lib/features/voice/`.
2. **Strict Phasing:** Only execute the Phase that the user explicitly requests. Do not look ahead and do not modify files outside the scope of the current Phase.
3. **Verify Before Proceeding:** At the end of every Phase, the app must be in a buildable, runnable state.

---

# PHASE 1: Build the MainCompanionScreen skeleton and new state providers.

You are working on the A.C.T.I.V.E. Flutter app at `c:\Users\merta\CursorProjects\active`. The app uses Riverpod for state management and GetIt for DI. Read the existing codebase before making changes.

**Goal:** Create the MainCompanionScreen scaffold and the minimal new state providers needed for the integrated screen. Do NOT import or place any existing feature widgets yet — that comes in later phases.

**Steps:**

* **Create `lib/features/main_companion/presentation/controllers/main_companion_providers.dart`:**
  * Add a `StateProvider<bool>` called `mapVisibleProvider` (default false) — controls whether the map overlay is shown.
  * Add a `StateProvider<bool>` called `arActiveProvider` (default false) — controls whether the AR session is running.
  * Import from `flutter_riverpod`.

* **Create `lib/features/main_companion/presentation/pages/main_companion_screen.dart`:**
  * This is a `ConsumerStatefulWidget`.
  * Its `build()` method returns a `Scaffold` with no `AppBar` (the entire screen is edge-to-edge).
  * Inside the Scaffold body, place a `Stack` with `fit: StackFit.expand`.
  * Add 4 placeholder `Container` widgets inside the Stack, one for each plane, each with a temporary colored background and a centered Text label so we can visually verify the layering:
    * Index 0: "AR Layer" (dark grey background)
    * Index 1: "POI Overlay" (transparent with a light border)
    * Index 2: "UI Chrome" (transparent)
    * Index 3: "Map Overlay" — wrap this in a `Visibility` widget controlled by watching `mapVisibleProvider`. Default hidden.
  * In `initState()`, the screen should auto-set `arActiveProvider` to true (the AR session will start when the real AR widget is wired in Phase 2).
  * Add a `ref.listen` on the existing `voiceControllerNotifierProvider` (from `lib/features/voice/presentation/controllers/voice_provider.dart`). When the state becomes `VoiceStateTranscribed`, store the `transcript.text` in a local `TextEditingController` named `_inputController`. This controller will be used by the input bar in Phase 3. Declare `_inputController` as a field and dispose it properly.

* **Update `lib/core/constants/routes.dart`:**
  * Add a new route constant: `static const String mainCompanion = '/main-companion';`

* **Update `lib/core/navigation/app_router.dart`:**
  * Import `MainCompanionScreen`.
  * Add the new route to both the routes map and the `onGenerateRoute` switch.
  * Change `initialRoute` from `Routes.home` to `Routes.mainCompanion` so the app boots directly into the new screen for testing.
  * Keep the old `Routes.home` route registered (do not delete it) — we are deprecating it, not removing it yet.

**Verify:** The app should build and launch showing the 4 colored placeholder layers stacked on top of each other, with the Map layer hidden by default.

**Constraints:**
* Do NOT touch any files inside `lib/features/ar_experience/`, `lib/features/voice/`, `lib/features/companion/`, or `lib/features/navigation/` in this phase.
* Reuse existing imports and provider patterns from the codebase.
* Use `ConsumerStatefulWidget` (not HookConsumerWidget).

---

# PHASE 2: Import and position the existing AR and Map widgets into the Stack background layers.

You are continuing the A.C.T.I.V.E. integration. In Phase 1 we created `MainCompanionScreen` with placeholder containers. Now replace Plane 0 and Plane 3 with the real widgets.

Read the existing code in `lib/features/ar_experience/presentation/pages/ar_experience_page.dart` and `lib/features/navigation/presentation/pages/navigation_page.dart` thoroughly before starting. Understand every piece of state and callback they use.

**Goal:** Wire the AR view into Plane 0 and the Google Map into Plane 3.

**Steps:**

* **Plane 0 — AR Session Widget:**
  * In `main_companion_screen.dart`, replace the grey placeholder Container at index 0 with the AR view logic extracted from `ArExperiencePage`.
  * Specifically, reuse:
    * `ArPowerSaverWrapper` wrapping the `ARView` widget (from `ar_flutter_plugin`).
    * The `_onARViewCreated` callback that calls `ArSessionService.onArViewCreated(...)`.
    * The `_isArViewReady` local state boolean.
    * The confidence subscription (`_confidenceSub`) and the `_onConfidenceChanged` handler that calls `geospatialProvider.notifier` methods.
    * The `_placeGeospatialNodes()` method and its helper `_resolveActivePois()`.
    * The `_renderedPoiIds` tracking set and `_activePois` list.
    * The `_onSphereTapped` handler and `_showPoiDetail` bottom sheet.
    * The scan-hint timer logic (`_scanHintTimer`, `_showScanHint`, etc.)
    * The snap-test node placement after 1 second delay.
    * Giant mode enablement.
  * Watch `arActiveProvider` from Phase 1 to conditionally show the `ARView` vs. a dark placeholder.
  * Move all the AR-related `StreamSubscription` fields, `initState` subscriptions, and `dispose` cancellations into `MainCompanionScreen`'s state.
  * Keep the AR overlay widgets (status overlay, debug overlay, compass overlay, scan-hint banner, confidence gate overlay, bottom gradient, and bottom control panel with Start/Stop button) as children in the same Stack — they are part of Plane 0 and 1.

* **Plane 1 — POI Overlay:**
  * Replace the POI placeholder with the existing `ArStatusOverlay()`, `ArDebugOverlay(...)`, `ArPoiCompassOverlay(...)` widgets.
  * These are already `Positioned` widgets — place them directly as Stack children.
  * Conditionally show them only when `arActiveProvider` is true.

* **Plane 3 — Map Overlay:**
  * Replace the Map placeholder Container with a widget that contains a `GoogleMap` (reuse the map-building logic from `NavigationPage._buildMap()`).
  * Include the `_mapController` (Completer), `_markers`, `_polylines`, `_userLocationCircles`, user location initialization, and the POI card list.
  * Wrap the entire map layer in an `AnimatedSwitcher` (or `AnimatedOpacity` with 300ms duration) controlled by `mapVisibleProvider`.
  * When `mapVisible` is false, render `SizedBox.shrink()` so the map does not consume resources.
  * For now, keep the map as a full-screen overlay. We will add a MapFAB toggle button in Phase 3.

* **Remove the old bottom control panel from ArExperiencePage's position.** The Start/Stop AR button logic should now live in `MainCompanionScreen`. However, do NOT delete `ArExperiencePage` — it should still work as a standalone page if navigated to directly from the old routes.

**Constraints:**
* REUSE the existing widget classes (`ArPowerSaverWrapper`, `ArStatusOverlay`, `ArDebugOverlay`, `ArPoiCompassOverlay`, `HoldToTalkButton`) by importing them — do NOT duplicate their code.
* REUSE the existing providers (`arExperienceNotifierProvider`, `geospatialProvider`) — do NOT create new ones for the same purpose.
* The AR `ARView` must be created only once and never rebuilt after mount. Use a local `_isArActive` boolean gated by `arActiveProvider` to control this — once the `ARView` is mounted, do not unmount it.
* Import `ArSessionService` from GetIt: `getIt<ArSessionService>()`.

---

# PHASE 3: Build the UI Chrome layer and connect Voice STT output to the LLM Chat input.

You are completing the A.C.T.I.V.E. integration. Phases 1-2 wired up the AR background and Map overlay. Now build Plane 2 (UI Chrome) — the glassmorphism status bar, the unified input bar with text + mic + send, and the MapFAB.

Read these files before starting:
* `lib/features/voice/presentation/controllers/voice_provider.dart` (the `VoiceState` sealed class and `VoiceControllerNotifier`)
* `lib/features/voice/presentation/widgets/hold_to_talk_button.dart` (the `HoldToTalkButton` widget)
* `lib/features/companion/presentation/pages/companion_chat_page.dart` (the `_sendMessage()` streaming logic and `CompanionRepositoryImpl`)
* `lib/features/companion/presentation/controllers/companion_provider.dart` (the `companionRepositoryProvider`)
* `lib/features/main_companion/presentation/pages/main_companion_screen.dart` (current state from Phases 1-2)

**Goal:** Overlay the unified input bar, map toggle FAB, and status pill on top of the AR view. Bridge the voice transcription output into the chat input.

**Steps:**

* **Create `lib/features/main_companion/presentation/widgets/companion_input_bar.dart`:**
  * A `ConsumerStatefulWidget` that receives a `TextEditingController` (the `_inputController` from `MainCompanionScreen`) as a constructor parameter.
  * **Layout:** A glassmorphism container (use `ClipRRect` + `BackdropFilter` with `ImageFilter.blur(sigmaX: 20, sigmaY: 20)` + semi-transparent dark background `Colors.black.withOpacity(0.35)`), with rounded corners (24 radius).
  * Inside: a `Row` containing:
    * An `Expanded` `TextField` (use the passed-in controller, maxLines: 3, minLines: 1, hint text: "Ask your companion..."). Style the text white, hint text white54.
    * A MicButton in the trailing position: Reuse the existing `HoldToTalkButton` but create a smaller inline version. Watch `voiceControllerNotifierProvider` — when `VoiceStateListening`, show a pulsing red mic icon; otherwise show a white mic icon. Wire `onHoldStart` to `ref.read(voiceControllerNotifierProvider.notifier).startHoldToTalk()` and `onHoldEnd` to `ref.read(voiceControllerNotifierProvider.notifier).stopHoldToTalk()`. Use `GestureDetector` with `onTapDown`/`onTapUp` (same pattern as `HoldToTalkButton`) to preserve the browser user-gesture context for `getUserMedia`.
    * A SendButton that appears (animated) only when the TextField has non-empty text. On tap, call a callback `onSend(String text)` passed from the parent.
  * Wrap the whole bar in `SafeArea(top: false)`.

* **Create `lib/features/main_companion/presentation/widgets/status_bar_pill.dart`:**
  * A small glassmorphism pill positioned at the top of the screen (inside `SafeArea`).
  * Shows: compass heading placeholder text, current time (from a periodic timer), and a step count indicator placeholder.
  * Same backdrop-blur styling as the input bar.
  * This is a cosmetic placeholder for now — real sensor data integration comes later.

* **Create `lib/features/main_companion/presentation/widgets/map_fab.dart`:**
  * A `ConsumerWidget` with a `FloatingActionButton`.
  * Icon: `Icons.map` when map is hidden, `Icons.close` when map is visible.
  * On tap: toggles `mapVisibleProvider` via `ref.read(mapVisibleProvider.notifier).state = !current`.
  * Style: glassmorphism (semi-transparent dark background with blur).

* **Wire everything into `MainCompanionScreen` Plane 2:**
  * Replace the Plane 2 placeholder with three `Positioned` children:
    * `Positioned(top: 0, left: 0, right: 0)` → `SafeArea` → `StatusBarPill`
    * `Positioned(bottom: 0, left: 0, right: 0)` → `SafeArea(top: false)` → `CompanionInputBar(controller: _inputController, onSend: _handleSend)`
    * `Positioned(bottom: 100, right: 16)` → `MapFab()` (positioned above the input bar)

* **Implement `_handleSend(String text)` in `MainCompanionScreen`:**
  * This method reuses the streaming chat logic from `CompanionChatPage._sendMessage()`.
  * Call `ref.read(companionRepositoryProvider).getCompanionResponseStream(userMessage: text, context: mockContext)` and collect the streamed chunks.
  * For now, print the AI response chunks to the debug console. We will add a visual response bubble in a future phase.
  * Clear `_inputController` after sending.

* **Complete the Voice-to-Chat bridge:**
  * The `ref.listen` on `voiceControllerNotifierProvider` was added in Phase 1. Now ensure it works end-to-end:
  * When `VoiceStateTranscribed` is detected, set `_inputController.text = transcript.text` and move the cursor to the end.
  * Then reset the voice provider: `ref.read(voiceControllerNotifierProvider.notifier).reset()`.
  * Optionally auto-send after a 500ms delay (use a `Timer`) so the user can see the text before it fires.

**Constraints:**
* REUSE `companionRepositoryProvider` from `lib/features/companion/presentation/controllers/companion_provider.dart` — do NOT create a new repository.
* REUSE `voiceControllerNotifierProvider` from `lib/features/voice/presentation/controllers/voice_provider.dart` — do NOT create a new voice provider.
* The MicButton inside the input bar should use `GestureDetector` with `onTapDown`/`onTapUp` (not `onLongPress`) to preserve the browser user-gesture context needed for Chrome microphone permissions, exactly as documented in `hold_to_talk_button.dart`.
* All glassmorphism widgets should use `BackdropFilter` with `ImageFilter.blur` — this gives the frosted-glass effect over the live AR camera feed behind them.
* Do NOT modify any files in `lib/features/voice/`, `lib/features/companion/`, or `lib/features/ar_experience/`. Only create new files under `lib/features/main_companion/` and edit `main_companion_screen.dart`.