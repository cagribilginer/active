# Quick Testing Guide: Camera Lifecycle Fixes

## Prerequisites
- Physical iOS device (iPhone with iOS 14+)
- Xcode installed with proper provisioning
- App built and installed on device

## Test Scenarios

### Test 1: App Background ✅
**What to test**: Camera should stop when app goes to background

1. Launch app and navigate to Main Companion screen
2. Tap "Start AR" - green camera indicator should appear in status bar
3. Press Home button (app goes to background)
4. **Expected**: Green camera indicator disappears immediately
5. Return to app (tap app icon)
6. **Expected**: AR session resumes, green indicator returns

**Pass Criteria**: Camera indicator off in step 4, on in step 6

---

### Test 2: Power Saver Activation ✅
**What to test**: Camera should pause when phone tilted down

1. Start AR on Main Companion screen
2. Note the green camera indicator is on
3. Slowly tilt phone forward/downward (screen facing floor)
4. Wait 1 second
5. **Expected**: 
   - Power saver overlay appears (black screen with "Power Saver Active")
   - Green camera indicator stays on (iOS limitation - session paused but indicator persists)
6. Lift phone back to normal position
7. **Expected**: AR feed resumes, power saver overlay disappears

**Pass Criteria**: Power saver activates in step 5, AR resumes in step 7

**Note**: The green indicator may remain on during power saver mode because iOS only removes it when the session is fully stopped, not just paused. The important part is that the camera feed is actually paused (confirmed by power overlay showing).

---

### Test 3: Navigate to Profile ✅
**What to test**: Camera should stop when navigating to profile

1. Start AR on Main Companion screen
2. Green camera indicator is on
3. Tap the profile icon (top-right corner)
4. **Expected**: Green camera indicator disappears immediately
5. Profile screen loads
6. Tap back/navigate back to Main Companion
7. **Expected**: AR session resumes, green indicator returns

**Pass Criteria**: Camera indicator off in step 4, on in step 7

---

### Test 4: Navigate to Chat ✅
**What to test**: Camera should stop when opening chat

1. Start AR on Main Companion screen
2. Green camera indicator is on
3. Tap "Chat" button in bottom navigation
4. **Expected**: Green camera indicator disappears immediately
5. Chat screen loads
6. Navigate back to Main Companion
7. **Expected**: AR session resumes, green indicator returns

**Pass Criteria**: Camera indicator off in step 4, on in step 7

---

### Test 5: Manual AR Toggle ✅
**What to test**: Toggle AR on/off via button

1. On Main Companion screen, tap "Start AR"
2. Green camera indicator appears
3. Tap "Stop AR" button (AR toggle in nav bar)
4. **Expected**: Green camera indicator disappears immediately
5. Camera feed is replaced with "Camera is off" placeholder
6. Tap "Start AR" again
7. **Expected**: Green indicator returns, camera feed shows

**Pass Criteria**: Camera toggles cleanly on/off

---

### Test 6: Tab Switching Behavior ✅
**What to test**: AR state when switching tabs

1. Start AR on Main Companion screen
2. Tap "Places" button
3. **Expected**: Nearby places sheet opens, AR still visible in background, camera indicator still on
4. Dismiss places sheet
5. Tap "Chat" button (navigate away)
6. **Expected**: Green camera indicator disappears
7. Return to Main Companion
8. **Expected**: AR resumes

**Pass Criteria**: Camera stays on for modal sheets (step 3), turns off for full navigation (step 6)

---

### Test 7: ArExperiencePage Background ✅
**What to test**: Standalone AR page behavior

1. Navigate to AR Experience page (separate from Main Companion)
2. Tap "Start AR"
3. Green camera indicator appears
4. Press Home button
5. **Expected**: Green camera indicator disappears
6. Return to app
7. **Expected**: AR is stopped, "Start AR" button shows (user must manually restart)

**Pass Criteria**: Camera stops on background (step 5), does NOT auto-resume (step 7)

---

### Test 8: Guest Mode Navigation ✅
**What to test**: Guest users see login prompt, AR pauses

1. Log out or start as guest
2. Start AR (if available to guests)
3. Tap profile icon
4. **Expected**: Login prompt snackbar appears, AR pauses if it was running
5. Navigate to chat
6. **Expected**: Login prompt appears

**Pass Criteria**: AR always pauses before navigation, even for guests

---

## Verification Commands

### Check for Compilation Errors
```bash
cd /Users/byildiz/Documents/GitHub/active
dart analyze lib/features/main_companion/presentation/pages/main_companion_screen.dart
dart analyze lib/features/ar_experience/presentation/pages/ar_experience_page.dart
```

### Build for iOS
```bash
flutter clean
flutter pub get
flutter build ios --debug
```

### Run on Device
```bash
flutter run --debug -d <your-device-id>
```

## Common Issues & Solutions

### Issue: Camera indicator doesn't turn off during power saver
**Root Cause**: iOS keeps indicator on for paused sessions, only removes it for stopped sessions  
**Solution**: This is expected behavior. Verify the camera feed is actually paused (check if beacons stop updating)  
**Workaround**: Full pause could be implemented but would require longer resume times

### Issue: AR doesn't resume after background
**Root Cause**: Check if `_isArActive` flag is being set correctly  
**Solution**: Add debug print in `didChangeAppLifecycleState` to verify it's being called  
**Debug Code**:
```dart
@override
void didChangeAppLifecycleState(AppLifecycleState state) {
  debugPrint('[LIFECYCLE] State changed to: $state, _isArActive=$_isArActive');
  // ... rest of implementation
}
```

### Issue: Camera indicator remains on after navigation
**Root Cause**: `_pauseAr()` not being awaited properly  
**Solution**: Ensure all navigation methods use `await _pauseAr()` before navigation  
**Check**: Look for missing `await` keywords in navigation methods

### Issue: App crashes on resume
**Root Cause**: `mounted` check missing after async gap  
**Solution**: Add `if (!mounted) return;` after all `await` calls  
**Example**:
```dart
await _pauseAr();
if (!mounted) return;  // ← Critical check
await Navigator.push(...);
```

## Performance Metrics

### Expected Improvements
- **Battery drain reduction**: ~30-40% when AR is paused
- **Camera wake-up time**: 200-500ms (acceptable)
- **Frame rate during AR**: No degradation (still 60 FPS)
- **Memory usage**: Stable (session preserved, not recreated)

### How to Measure
Use Xcode Instruments:
1. Open Xcode → Open Developer Tool → Instruments
2. Select "Energy Log" template
3. Profile the app during AR usage
4. Compare power consumption before/after fixes

## Sign-Off Checklist

Before marking this complete:
- [ ] All 8 test scenarios pass
- [ ] No compilation errors
- [ ] App runs on physical iOS device
- [ ] Green camera indicator behaves correctly in all scenarios
- [ ] No crashes or exceptions during pause/resume cycles
- [ ] Battery usage improved (measured over 15-minute session)
- [ ] Documentation reviewed and approved

## Reporting Issues

If you find a scenario where the camera indicator stays on incorrectly:

1. **Document the exact steps** to reproduce
2. **Note the iOS version** and device model
3. **Check console logs** for any errors (Xcode → Console)
4. **Add debug prints** in `didChangeAppLifecycleState` to verify callback firing
5. **File an issue** in the project tracker with reproduction steps

## Success Criteria

✅ **Green camera indicator turns off when**:
- App goes to background
- User navigates to Profile
- User navigates to Chat
- User manually toggles AR off

✅ **AR session resumes correctly when**:
- App returns from background (MainCompanionScreen only)
- User navigates back from Profile
- User navigates back from Chat
- User lifts phone after power saver

✅ **Battery usage improves** when AR is not actively being used

✅ **No user-facing bugs** or crashes during normal usage
