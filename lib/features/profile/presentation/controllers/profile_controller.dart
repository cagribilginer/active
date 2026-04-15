import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:active/features/profile/data/services/profile_local_storage_service.dart';
import 'package:active/features/profile/data/services/profile_supabase_service.dart';
import 'package:active/features/profile/domain/models/user_profile.dart';

class ProfileState {
  const ProfileState({
    required this.profile,
    required this.isLoading,
    required this.isAuthenticating,
    required this.errorMessage,
  });

  factory ProfileState.initial() {
    return ProfileState(
      profile: UserProfile.empty(),
      isLoading: true,
      isAuthenticating: false,
      errorMessage: null,
    );
  }

  final UserProfile profile;
  final bool isLoading;
  final bool isAuthenticating;
  final String? errorMessage;

  ProfileState copyWith({
    UserProfile? profile,
    bool? isLoading,
    bool? isAuthenticating,
    String? errorMessage,
    bool clearError = false,
  }) {
    return ProfileState(
      profile: profile ?? this.profile,
      isLoading: isLoading ?? this.isLoading,
      isAuthenticating: isAuthenticating ?? this.isAuthenticating,
      errorMessage: clearError ? null : errorMessage ?? this.errorMessage,
    );
  }
}

class ProfileController extends StateNotifier<ProfileState> {
  ProfileController(
    this.localStorageService,
    this.supabaseService,
  ) : super(ProfileState.initial()) {
    _bootstrap();
    _observeAuthState();
  }

  final ProfileLocalStorageService localStorageService;
  final ProfileSupabaseService supabaseService;
  final ImagePicker _imagePicker = ImagePicker();

  Timer? _debounceTimer;
  StreamSubscription<Session?>? _authSubscription;
  Session? _currentSession;

  Future<void> _bootstrap() async {
    try {
      final localProfile = await localStorageService.loadProfile();
      final session = supabaseService.currentSession;
      _currentSession = session;

      if (session == null) {
        state = state.copyWith(
          profile: localProfile ?? state.profile,
          isLoading: false,
          clearError: true,
        );
        return;
      }

      final remoteProfile = await supabaseService.fetchProfile(session.user.id);
      final merged = mergeProfiles(
        localProfile: localProfile,
        remoteProfile: remoteProfile,
      );

      state = state.copyWith(
        profile: merged,
        isLoading: false,
        clearError: true,
      );

      await saveLocal(merged);
      await syncToSupabase(merged);
    } catch (error) {
      debugPrint('[ProfileController] bootstrap failed: $error');
      state = state.copyWith(
        profile: state.profile,
        isLoading: false,
        errorMessage: error.toString(),
      );
    }
  }

  void _observeAuthState() {
    _authSubscription = supabaseService.authStateChanges().listen((session) {
      if (session?.user.id == _currentSession?.user.id) {
        return;
      }

      _currentSession = session;
      if (session == null) {
        unawaited(_restoreLocalProfile());
      } else {
        unawaited(_syncOnLogin(session.user.id));
      }
    });
  }

  Future<void> _restoreLocalProfile() async {
    try {
      final localProfile = await localStorageService.loadProfile();
      state = state.copyWith(
        profile: localProfile ?? state.profile,
        isLoading: false,
        clearError: true,
      );
    } catch (error) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: error.toString(),
      );
    }
  }

  Future<void> _syncOnLogin(String userId) async {
    try {
      state = state.copyWith(isLoading: true, clearError: true);

      final localProfile = await localStorageService.loadProfile();
      final remoteProfile = await supabaseService.fetchProfile(userId);
      final merged = mergeProfiles(
        localProfile: localProfile,
        remoteProfile: remoteProfile,
      );

      state = state.copyWith(
        profile: merged,
        isLoading: false,
        clearError: true,
      );

      await saveLocal(merged);
      await syncToSupabase(merged);
    } catch (error) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: error.toString(),
      );
    }
  }

  Future<void> signIn({required String email, required String password}) async {
    state = state.copyWith(isAuthenticating: true, clearError: true);
    try {
      await supabaseService.signIn(email: email, password: password);
    } catch (error) {
      state = state.copyWith(
        isAuthenticating: false,
        errorMessage: error.toString(),
      );
      rethrow;
    } finally {
      state = state.copyWith(isAuthenticating: false);
    }
  }

  Future<void> signUp({required String email, required String password}) async {
    state = state.copyWith(isAuthenticating: true, clearError: true);
    try {
      await supabaseService.signUp(email: email, password: password);
    } catch (error) {
      state = state.copyWith(
        isAuthenticating: false,
        errorMessage: error.toString(),
      );
      rethrow;
    } finally {
      state = state.copyWith(isAuthenticating: false);
    }
  }

  Future<void> signOut() async {
    try {
      await supabaseService.signOut();
      await _restoreLocalProfile();
    } catch (error) {
      state = state.copyWith(errorMessage: error.toString());
      rethrow;
    }
  }

  void updateProfileImage(String url) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return;

    updateProfile(
      (current) => current.copyWith(profileImageUrl: trimmed),
    );
  }

  Future<void> pickAndUploadProfileImage() async {
    final selected = await _imagePicker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 80,
    );
    if (selected == null) return;

    try {
      final session = _currentSession ?? supabaseService.currentSession;
      if (session == null || !supabaseService.isConfigured) {
        updateProfileImage(selected.path);
        return;
      }

      final bytes = await selected.readAsBytes();
      final uploadedUrl = await supabaseService.uploadProfileImage(
        userId: session.user.id,
        bytes: bytes,
      );

      updateProfileImage(uploadedUrl);
    } catch (error) {
      state = state.copyWith(errorMessage: error.toString());
    }
  }

  void updateProfile(UserProfile Function(UserProfile current) transform) {
    final updatedProfile = transform(state.profile).copyWith(
      updatedAt: DateTime.now().toUtc(),
    );

    state = state.copyWith(
      profile: updatedProfile,
      clearError: true,
    );
    _schedulePersist();
  }

  Future<void> saveLocal(UserProfile profile) async {
    await localStorageService.saveProfile(profile);
  }

  Future<void> syncToSupabase(UserProfile profile) async {
    final session = _currentSession ?? supabaseService.currentSession;
    if (session == null) return;

    debugPrint('SESSION USER ID: ${session.user.id}');
    debugPrint('PROFILE SAVE START');

    await supabaseService.upsertProfile(
      userId: session.user.id,
      profile: profile,
    );
  }

  UserProfile mergeProfiles({
    required UserProfile? localProfile,
    required UserProfile? remoteProfile,
  }) {
    if (localProfile == null && remoteProfile == null) {
      return UserProfile.empty();
    }
    if (localProfile == null) return remoteProfile!;
    if (remoteProfile == null) return localProfile;

    if (localProfile.updatedAt.isAfter(remoteProfile.updatedAt)) {
      return localProfile;
    }

    return remoteProfile;
  }

  void _schedulePersist() {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 650), () async {
      try {
        await saveLocal(state.profile);
        await syncToSupabase(state.profile);
      } catch (error) {
        state = state.copyWith(errorMessage: error.toString());
      }
    });
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _authSubscription?.cancel();
    super.dispose();
  }
}
