import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:get_it/get_it.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:active/features/profile/data/services/profile_cache_client.dart';
import 'package:active/features/profile/data/services/profile_supabase_service.dart';
import 'package:active/features/profile/domain/models/user_profile.dart';
import 'package:active/features/profile/presentation/controllers/profile_controller.dart';


final profileSupabaseServiceProvider =
    Provider<ProfileSupabaseService>((ref) {
  return ProfileSupabaseService();
});

/// Backend cache invalidator — read from the GetIt service locator so the
/// provider doesn't need to know how the Dio singleton is configured.
final profileCacheClientProvider = Provider<ProfileCacheClient>((ref) {
  return GetIt.instance<ProfileCacheClient>();
});

final authStateProvider = StreamProvider<Session?>((ref) {
  final service = ref.watch(profileSupabaseServiceProvider);
  return service.authStateChanges();
});

final authProvider = authStateProvider;

final profileStateProvider =
    StateNotifierProvider<ProfileController, ProfileState>((ref) {
  return ProfileController(
    ref.read(profileSupabaseServiceProvider),
    cacheClient: ref.read(profileCacheClientProvider),
  );
});

final profileControllerProvider = Provider<ProfileController>((ref) {
  return ref.read(profileStateProvider.notifier);
});

final profileProvider = Provider<UserProfile>((ref) {
  return ref.watch(profileStateProvider).profile;
});

final safetyRoutingProvider = Provider<bool>((ref) {
  return ref.watch(profileProvider).preferences.safetyRouting;
});

// ── Guest / App-level auth state ─────────────────────────────────────────────

/// True when the user deliberately chose "Continue as Guest".
///
/// [appAuthStateProvider] already returns [AppAuthState.authenticated] when a
/// real session exists, so there is no need to eagerly reset this flag —
/// authenticated always takes priority in the derived provider.
final isGuestProvider = StateProvider<bool>((ref) => false);

enum AppAuthState { loading, authenticated, guest, unauthenticated }

/// Derived provider that merges the Supabase session with the guest flag.
///
/// Consumed by [AppGate] in `app.dart` to decide which top-level screen to show.
final appAuthStateProvider = Provider<AppAuthState>((ref) {
  final sessionAsync = ref.watch(authStateProvider);
  final isGuest = ref.watch(isGuestProvider);

  return sessionAsync.when(
    loading: () => AppAuthState.loading,
    error: (_, __) => AppAuthState.unauthenticated,
    data: (session) {
      if (session != null) return AppAuthState.authenticated;
      if (isGuest) return AppAuthState.guest;
      return AppAuthState.unauthenticated;
    },
  );
});