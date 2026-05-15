# ArExperiencePage Async Callback Fix

## Problem

Syntax errors in `ar_experience_page.dart` after async callback changes:

```
The argument type 'void Function()' can't be assigned to the parameter type 'Future<void> Function()?'
```

**Location**: Lines 464-467

## Root Cause

The ArPowerSaverWrapper now expects async callbacks that return `Future<void>`, but ArExperiencePage was using arrow syntax with void methods:

```dart
// WRONG - returns void, not Future<void>
onPowerSaveStart: () => _arSessionService.updateTrackingState('paused'),
onPowerSaveEnd: () => _arSessionService.updateTrackingState('normal'),
```

## Fix

Changed to proper async function syntax with curly braces:

```dart
// CORRECT - returns Future<void>
onPowerSaveStart: () async {
  _arSessionService.updateTrackingState('paused');
},
onPowerSaveEnd: () async {
  _arSessionService.updateTrackingState('normal');
},
```

## Why This Syntax?

### Arrow Function (Old)
```dart
() => expression
```
- Returns the **value** of `expression`
- If `expression` is void, returns void ❌

### Async Function with Braces (New)
```dart
() async { statements }
```
- Always returns `Future<void>` ✅
- Can contain multiple statements
- Matches expected callback signature

## Note on ArExperiencePage vs MainCompanionScreen

**ArExperiencePage**:
```dart
// Simple state update only - no hardware pause needed
onPowerSaveStart: () async {
  _arSessionService.updateTrackingState('paused');
},
```

**MainCompanionScreen**:
```dart
// Full hardware pause with await
onPowerSaveStart: () async {
  await _arSessionService.pauseCameraHardware();
  _arSessionService.updateTrackingState('paused');
},
```

The difference:
- **ArExperiencePage**: Standalone AR page, uses soft tracking pause
- **MainCompanionScreen**: Main screen, uses full hardware pause for camera indicator

## File Modified

- `lib/features/ar_experience/presentation/pages/ar_experience_page.dart`
  - Line 464: Changed `onPowerSaveStart` to async function with braces
  - Line 467: Changed `onPowerSaveEnd` to async function with braces

## Verification

```bash
dart analyze ar_experience_page.dart
```

**Result**: No errors ✅ (only 2 pre-existing info-level warnings unrelated to this change)

## Summary

✅ **Syntax error fixed**  
✅ **Callbacks now return `Future<void>`**  
✅ **Code compiles without errors**  
✅ **ArExperiencePage power saver callbacks working**  

The page is now compatible with the async ArPowerSaverWrapper!
