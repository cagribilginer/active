import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:active/core/di/service_locator.dart';
import 'package:active/features/health/domain/repositories/health_repository.dart';

/// How often the step count is refreshed in the background.
const _kRefreshInterval = Duration(minutes: 5);

/// Provides today's cumulative step count, refreshed every [_kRefreshInterval]
/// and again each time the app returns to the foreground.
///
/// Exposes [AsyncValue<int>] so the UI can cleanly handle loading / error
/// states without null checks.
final stepCountProvider = AsyncNotifierProvider<StepCountNotifier, int>(
  StepCountNotifier.new,
);

class StepCountNotifier extends AsyncNotifier<int> {
  Timer? _timer;
  AppLifecycleListener? _lifecycleListener;

  @override
  Future<int> build() async {
    // Cancel previous resources when the provider rebuilds or is disposed.
    ref.onDispose(() {
      _timer?.cancel();
      _lifecycleListener?.dispose();
    });

    // Periodic background refresh.
    _timer = Timer.periodic(_kRefreshInterval, (_) => ref.invalidateSelf());

    // Foreground refresh: re-fetch whenever the app resumes from background.
    _lifecycleListener = AppLifecycleListener(onResume: ref.invalidateSelf);

    return _fetch();
  }

  Future<int> _fetch() async {
    try {
      final repo = getIt<HealthRepository>();

      final granted = await repo.requestPermissions().timeout(
        const Duration(seconds: 8),
        onTimeout: () => false,
      );

      if (!granted) {
        debugPrint(
          '[StepCount] Health permission unavailable; showing 0 steps',
        );
        return 0;
      }

      return await repo.getTodayStepCount().timeout(
        const Duration(seconds: 8),
        onTimeout: () => 0,
      );
    } catch (e) {
      // Keep the status pill stable even if DI/plugin fails.
      debugPrint('[StepCount] fetch failed; showing 0 steps: $e');
      return 0;
    }
  }

  /// Manually triggers a one-off refresh (e.g. pulled-to-refresh).
  Future<void> refresh() async => ref.invalidateSelf();
}
