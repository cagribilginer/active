import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:active/features/profile/data/services/profile_local_storage_service.dart';
import 'package:active/features/profile/data/services/profile_supabase_service.dart';
import 'package:active/features/profile/domain/models/user_profile.dart';
import 'package:active/features/profile/presentation/controllers/profile_controller.dart';

final profileLocalStorageServiceProvider =
    Provider<ProfileLocalStorageService>((ref) {
  return ProfileLocalStorageService();
});

final profileSupabaseServiceProvider =
    Provider<ProfileSupabaseService>((ref) {
  return ProfileSupabaseService();
});

final authStateProvider = StreamProvider<Session?>((ref) {
  final service = ref.watch(profileSupabaseServiceProvider);
  return service.authStateChanges();
});

final authProvider = authStateProvider;

final profileStateProvider =
    StateNotifierProvider<ProfileController, ProfileState>((ref) {
  return ProfileController(
    ref.read(profileLocalStorageServiceProvider),
    ref.read(profileSupabaseServiceProvider),
  );
});

final profileControllerProvider = Provider<ProfileController>((ref) {
  return ref.read(profileStateProvider.notifier);
});

final profileProvider = Provider<UserProfile>((ref) {
  return ref.watch(profileStateProvider).profile;
});
