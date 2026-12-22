# Power Saver Testing Guide

## Quick Reference

### New Thresholds
- **Suspend**: Tilt > 45° for 0.7 seconds
- **Resume**: Raise < 30° for 0.2 seconds
- **Hysteresis**: 15° gap prevents flickering

### Visual Guide

```
Phone Angle          Power Saver State       Action
────────────────────────────────────────────────────────
    0°  |            [  ACTIVE  ]           Normal AR use
        |
   15°  │            [  ACTIVE  ]           Slight tilt
        │
   30°  ├─────────   [  ACTIVE  ]           ← Resume threshold
        │  
   35°  │            [  ACTIVE  ]           Hysteresis zone
        │            (or SUSPENDED)         (depends on history)
   45°  ├─────────   [ SUSPENDED ]          ← Suspend threshold
        │
   60°  │            [ SUSPENDED ]          Resting position
        │
   90°  │            [ SUSPENDED ]          Flat / horizontal
        │
 -90°   └            [ SUSPENDED ]          Face-down
```

## Detailed Test Scenarios

### Test 1: Basic Suspend/Resume

**Objective**: Verify power saver activates at 45° and resumes at 30°

**Steps:**
1. Start AR on MainCompanionScreen
2. Hold phone upright (0°) - **verify AR is active**
3. Slowly tilt phone forward to ~45-50°
4. Hold steady for 1 second
5. **Expected**: Power saver overlay appears after 0.7 seconds
6. Lift phone back to upright (~25-30°)
7. **Expected**: AR resumes within 0.2 seconds

**Visual Test Aid:**
- At 0°: You're looking straight at the screen
- At 45°: Screen tilted down, like reading a book on a desk
- At 30°: Slightly more upright than 45°, but still comfortable

**Pass Criteria:**
- ✅ Power saver activates between 0.7-0.9 seconds after reaching 45°
- ✅ AR resumes within 0.3 seconds of reaching 30°
- ✅ No flickering or stuttering during transition

---

### Test 2: Walking Stability

**Objective**: Ensure normal walking doesn't trigger power saver

**Steps:**
1. Start AR and hold phone at normal viewing angle (~20-25°)
2. Walk normally for 30 seconds
3. Tilt phone slightly up and down as you walk (±10° variation)
4. **Expected**: Power saver should NOT activate

**Why This Works:**
- Walking causes brief tilts, but not sustained 45°+ angles
- 0.7s debounce filters out transient movement

**Pass Criteria:**
- ✅ No false power saver triggers during 30 seconds of walking
- ✅ AR remains stable and responsive

---

### Test 3: Rapid Angle Changes

**Objective**: Verify debounce prevents flickering

**Steps:**
1. Start AR
2. Quickly tilt phone from 0° → 50° → 20° → 50° → 0° (over 2 seconds)
3. **Expected**: Power saver does NOT activate (too rapid)
4. Now hold phone at 50° steadily for 1 second
5. **Expected**: Power saver activates after 0.7 seconds
6. Quickly lift to 25°, then back to 50°, then to 25° (rapid movements)
7. **Expected**: Eventually resumes when held at <30° for 0.2 seconds

**Pass Criteria:**
- ✅ No activation during rapid movements
- ✅ Activates only when angle held steady
- ✅ Resume is responsive even after erratic movements

---

### Test 4: Hysteresis Zone (30-45°)

**Objective**: Verify hysteresis prevents toggling in the "gray area"

**Steps:**
1. Start AR (active)
2. Tilt to 35° and hold - **should stay active** (below 45°)
3. Tilt to 46° and hold for 1 second - **should suspend**
4. Tilt back to 35° - **should stay suspended** (above 30°)
5. Tilt to 29° - **should resume within 0.2 seconds**
6. Tilt to 35° - **should stay active** (below 45°)

**Visual:**
```
Step 1-2: Active at 35° (below suspend threshold)
          │
Step 3:   │ Tilt to 46° → SUSPEND
          ▼
          Suspended at 46°
          │
Step 4:   │ Tilt back to 35° → STAY SUSPENDED (hysteresis)
          │
Step 5:   │ Tilt to 29° → RESUME
          ▼
          Active at 29°
          │
Step 6:   │ Tilt to 35° → STAY ACTIVE (hysteresis)
          │
```

**Pass Criteria:**
- ✅ No flickering when hovering around 30-45°
- ✅ State changes only at clear thresholds (45° suspend, 30° resume)

---

### Test 5: Face-Down Detection

**Objective**: Verify face-down placement triggers power saver

**Steps:**
1. Start AR
2. Place phone face-down on a desk (screen facing down)
3. Wait 1 second
4. **Expected**: Power saver activates after 0.7 seconds
5. Pick up phone and turn it upright
6. **Expected**: AR resumes within 0.2 seconds

**Technical Note:**
- Face-down = pitch < -60°
- This catches "phone in pocket screen-side" scenario

**Pass Criteria:**
- ✅ Power saver activates when face-down
- ✅ Quick resume when picked back up

---

### Test 6: Resting on Surface

**Objective**: Verify power saver activates when phone is at rest

**Real-world scenario**: Phone placed on table at comfortable reading angle

**Steps:**
1. Start AR
2. Place phone on a desk at ~50-60° angle (like a kickstand)
3. Let it sit for 1 second
4. **Expected**: Power saver activates
5. Pick up and raise to normal angle
6. **Expected**: AR resumes

**Pass Criteria:**
- ✅ Activates when phone is resting (not moving) at 45°+
- ✅ Battery drain stops while resting

---

### Test 7: Disabled AR State

**Objective**: Verify power saver exits when AR is manually turned off

**Steps:**
1. Start AR
2. Tilt phone to 50° → power saver activates
3. While still tilted, tap "Stop AR" button
4. **Expected**: Power saver overlay immediately disappears
5. Camera feed replaced with "Camera is off" placeholder

**Technical:**
- When `enabled: false`, widget calls `_forceExitPowerSave()`
- Sensor stream is stopped (`_stopListening()`)

**Pass Criteria:**
- ✅ Instant exit from power saver when AR disabled
- ✅ No sensor sampling when AR off

---

### Test 8: Background/Foreground Cycle

**Objective**: Ensure power saver state doesn't interfere with app lifecycle

**Steps:**
1. Start AR
2. Tilt to 50° → power saver activates
3. Press Home button (app to background)
4. Wait 5 seconds
5. Return to app
6. **Expected**: AR is stopped (app lifecycle paused it)
7. AR session resumes (app lifecycle resumed it)
8. Phone still at 50° → power saver should re-activate after 0.7 seconds

**Pass Criteria:**
- ✅ App lifecycle takes precedence over power saver
- ✅ Power saver state properly reconstructed after background cycle

---

### Test 9: Extreme Angles

**Objective**: Test boundary conditions

**Steps:**
1. Start AR
2. Test various extreme angles:
   - 90° (horizontal face-up) → should suspend
   - 120° (tilted back) → should stay suspended or resume (depends on atan2 result)
   - -90° (face-down) → should suspend
   - -45° (tilted back face-down-ish) → should suspend

**Pass Criteria:**
- ✅ No crashes at extreme angles
- ✅ Sensible behavior (when in doubt, suspend)

---

### Test 10: Sensor Failure Handling

**Objective**: Ensure app doesn't crash if accelerometer unavailable

**Steps:**
1. (Hard to test on real device, but verify in code review)
2. Check `_startListening()` has error handler: `onError: (_) {}`
3. Verify no exceptions thrown if sensor data is null/invalid

**Pass Criteria:**
- ✅ Graceful degradation if accelerometer fails
- ✅ No crashes from bad sensor data

---

## Performance Testing

### Battery Impact

**Test:**
1. Fully charge device
2. Run AR for 15 minutes with power saver enabled
3. Note battery drain
4. Compare to 15 minutes AR without power saver

**Expected:**
- With power saver: ~10-15% drain (AR active ~50% of time)
- Without power saver: ~20-25% drain (AR always active)
- **Target improvement**: 30-40% reduction

### Frame Rate

**Test:**
1. Start AR, verify 60 FPS
2. Activate power saver (tilt down)
3. Resume AR (lift up)
4. Verify frame rate returns to 60 FPS within 1 second

**Tools:**
- Xcode Instruments (FPS gauge)
- Or visual observation (AR anchors should move smoothly)

**Pass Criteria:**
- ✅ No FPS degradation during active AR
- ✅ Quick return to 60 FPS after resume

---

## Debug Mode Testing

### Enable Debug Logging

Add this to `ArPowerSaverWrapper`:
```dart
void _onAccelerometer(AccelerometerEvent event) {
  if (!widget.enabled) return;
  final pitch = _calculatePitchDegrees(event);
  debugPrint('[PowerSaver] pitch=$pitch° isPowerSaving=$_isPowerSaving');
  // ... rest of implementation
}
```

Run with: `flutter run --debug` and watch Xcode console

**What to look for:**
- Pitch values should be sensible (0-90° when upright/tilted forward)
- State changes logged: `[PowerSaver] ENTERING power save` / `EXITING power save`
- No rapid state flipping

---

## Common Issues & Fixes

### Issue: Power saver activates too easily
**Symptom**: Activates during normal use at 30-35°  
**Cause**: `_kSuspendPitchDegrees` too low  
**Fix**: Increase to 50° for less sensitivity

### Issue: Power saver doesn't activate
**Symptom**: Phone at 60° but AR stays active  
**Cause**: Pitch calculation bug or debounce not completing  
**Debug**: Add `debugPrint` to see actual pitch values  
**Fix**: Verify `_calculatePitchDegrees` returns correct values

### Issue: Takes too long to activate
**Symptom**: Hold at 50° for 2+ seconds before suspending  
**Cause**: `_kSuspendDebounce` too long  
**Fix**: Reduce to 500ms if needed (currently 700ms)

### Issue: Flickers on/off rapidly
**Symptom**: Power saver toggles every 0.5 seconds  
**Cause**: Hysteresis gap too small or debounce too short  
**Fix**: Increase gap to 20° or debounce to 1000ms

---

## Acceptance Criteria

✅ **All 10 test scenarios pass**  
✅ **No false positives during normal walking**  
✅ **Activates reliably at 45° resting angle**  
✅ **Resumes quickly (<0.5s) when lifted**  
✅ **No flickering or stuttering**  
✅ **Battery improvement measurable (20%+ reduction)**  
✅ **No crashes or exceptions**  
✅ **Works across iPhone models (Pro, standard, Max)**  

---

## Regression Testing

After confirming power saver works, verify:
- ✅ AR anchors still place correctly
- ✅ GPS/VPS accuracy updates work
- ✅ POI taps still detected
- ✅ Voice input still functional
- ✅ Chat navigation doesn't break
- ✅ Profile navigation doesn't break

---

## Sign-Off

Before marking complete:
- [ ] All 10 test scenarios documented and passed
- [ ] Battery impact measured and acceptable
- [ ] No new crashes introduced
- [ ] Code reviewed and approved
- [ ] Documentation updated (this file + power-saver-rewrite.md)

**Tested by**: _________________  
**Date**: _________________  
**Device**: _________________  
**iOS Version**: _________________  
**Result**: PASS / FAIL  
**Notes**: _________________
