import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:image_picker/image_picker.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:active/features/profile/data/services/location_service.dart';
import 'package:active/features/profile/data/services/profile_cache_client.dart';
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
    this.supabaseService, {
    required ProfileCacheClient cacheClient,
  })  : _cacheClient = cacheClient,
        super(ProfileState.initial()) {
    _bootstrap();
    _observeAuthState();
  }

  final ProfileSupabaseService supabaseService;
  final ProfileCacheClient _cacheClient;
  final ImagePicker _imagePicker = ImagePicker();
  final LocationService _locationService = LocationService();

  Timer? _debounceTimer;
  StreamSubscription<Session?>? _authSubscription;
  Session? _currentSession;

  // ✅ only remote
  Future<void> _bootstrap() async {
    try {
      final session = supabaseService.currentSession;
      _currentSession = session;

      if (session == null) {
        state = state.copyWith(profile: UserProfile.empty(), isLoading: false);
        return;
      }

      final remoteProfile = await supabaseService.fetchProfile(session.user.id);

      state = state.copyWith(
        profile: remoteProfile ?? UserProfile.empty(),
        isLoading: false,
      );
    } catch (error) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: _friendlyErrorMessage(error),
      );
    }
  }

  void _observeAuthState() {
    _authSubscription = supabaseService.authStateChanges().listen((session) {
      _currentSession = session;

      if (session == null) {
        state = state.copyWith(profile: UserProfile.empty());
      } else {
        _syncOnLogin(session.user.id);
      }
    });
  }

  Future<void> _syncOnLogin(String userId) async {
    try {
      state = state.copyWith(isLoading: true);

      final remoteProfile = await supabaseService.fetchProfile(userId);

      state = state.copyWith(
        profile: remoteProfile ?? UserProfile.empty(),
        isLoading: false,
      );
    } catch (error) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: _friendlyErrorMessage(error),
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
        errorMessage: _friendlyErrorMessage(error),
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
        errorMessage: _friendlyErrorMessage(error),
      );
      rethrow;
    } finally {
      state = state.copyWith(isAuthenticating: false);
    }
  }

  /// Signs in via Google OAuth and creates a Supabase session using the
  /// Google ID token.  On success, [_observeAuthState] automatically loads
  /// the user profile and the app gate routes to the companion screen.
  Future<void> signInWithGoogle() async {
    state = state.copyWith(isAuthenticating: true, clearError: true);

    try {
      final googleSignIn = GoogleSignIn(
        serverClientId:
            '607939689748-536sh6nsbgqeks9lk7386bjj9009t7eh.apps.googleusercontent.com',
        scopes: ['email', 'profile'],
      );
      // Sign out first so the account-picker always appears.
      await googleSignIn.signOut();

      final googleUser = await googleSignIn.signIn();
      if (googleUser == null) {
        // User dismissed the picker — treat as a silent cancellation.
        state = state.copyWith(isAuthenticating: false);
        return;
      }

      final googleAuth = await googleUser.authentication;
      final idToken = googleAuth.idToken;
      if (idToken == null) {
        throw Exception('Google Sign-In did not return an ID token.');
      }

      await supabaseService.signInWithGoogle(
        idToken: idToken,
        accessToken: googleAuth.accessToken,
      );
      // Supabase session is now live; _observeAuthState will pick it up
      // and load the profile automatically.
    } catch (error) {
      state = state.copyWith(
        isAuthenticating: false,
        errorMessage: _friendlyErrorMessage(error),
      );
      rethrow;
    } finally {
      state = state.copyWith(isAuthenticating: false);
    }
  }

  /// Signs in via Apple and creates a Supabase session using the Apple ID token.
  /// On success, [_observeAuthState] automatically loads the profile and the
  /// app gate routes to the companion screen.
  Future<void> signInWithApple() async {
    state = state.copyWith(isAuthenticating: true, clearError: true);

    try {
      final credential = await SignInWithApple.getAppleIDCredential(
        scopes: [
          AppleIDAuthorizationScopes.email,
          AppleIDAuthorizationScopes.fullName,
        ],
      );

      final idToken = credential.identityToken;
      if (idToken == null) {
        throw Exception('Apple Sign-In did not return an identity token.');
      }

      await supabaseService.signInWithApple(idToken: idToken);
      // Supabase session is now live; _observeAuthState will pick it up
      // and load the profile automatically.
    } on SignInWithAppleAuthorizationException catch (e) {
      if (e.code == AuthorizationErrorCode.canceled) {
        // User dismissed the sheet — treat as a silent cancellation.
        state = state.copyWith(isAuthenticating: false);
        return;
      }
      state = state.copyWith(
        isAuthenticating: false,
        errorMessage: _friendlyErrorMessage(e),
      );
      rethrow;
    } catch (error) {
      state = state.copyWith(
        isAuthenticating: false,
        errorMessage: _friendlyErrorMessage(error),
      );
      rethrow;
    } finally {
      state = state.copyWith(isAuthenticating: false);
    }
  }

  /// Detects the current country and city via GPS + reverse geocoding, then
  /// appends any new values to `visited_countries` / `visited_cities` in
  /// Supabase in a single update call.  Local state is only updated after a
  /// confirmed successful DB write.
  Future<void> checkAndUpdateLocationStats() async {
    final session = _currentSession ?? supabaseService.currentSession;
    if (session == null) {
      debugPrint('📍 0. checkAndUpdateLocationStats: no session — aborting.');
      return;
    }

    // Steps 1–3 are logged inside LocationService.detectCurrentLocationStats().
    final stats = await _locationService.detectCurrentLocationStats();
    if (stats == null) {
      debugPrint('📍 3a. detectCurrentLocationStats returned null — aborting.');
      return;
    }

    final detectedCountry = stats.country;
    final detectedCity = stats.city;

    try {
      debugPrint(
        '📍 3b. Fetching fresh visited_countries + visited_cities from Supabase...',
      );
      final db = await supabaseService.fetchVisitedStats(session.user.id);
      debugPrint(
        '📍 3c. DB countries: ${db.countries} | DB cities: ${db.cities}',
      );

      final countryMissing =
          detectedCountry != null && !db.countries.contains(detectedCountry);
      final cityMissing =
          detectedCity != null && !db.cities.contains(detectedCity);

      // Always sync local state with the fresh DB values.
      var updatedCountries = db.countries;
      var updatedCities = db.cities;

      if (!countryMissing && !cityMissing) {
        debugPrint(
          '📍 3d. Both "$detectedCountry" and "$detectedCity" already in DB — no update needed.',
        );
        state = state.copyWith(
          profile: state.profile.copyWith(
            visitedCountries: updatedCountries,
            visitedCities: updatedCities,
          ),
        );
        return;
      }

      if (countryMissing) updatedCountries = [...db.countries, detectedCountry];
      if (cityMissing) updatedCities = [...db.cities, detectedCity];

      debugPrint(
        '📍 4. Sending update to Supabase... '
        'countries=$updatedCountries | cities=$updatedCities',
      );
      await supabaseService.updateLocationStats(
        userId: session.user.id,
        countries: updatedCountries,
        cities: updatedCities,
      );
      state = state.copyWith(
        profile: state.profile.copyWith(
          visitedCountries: updatedCountries,
          visitedCities: updatedCities,
        ),
      );
      debugPrint(
        '✅ 5. Supabase update successful! countries=$updatedCountries | cities=$updatedCities',
      );
    } catch (e) {
      debugPrint('Supabase Update Error: $e');
    }
  }

  Future<void> signOut() async {
    try {
      await supabaseService.signOut();

      state = state.copyWith(profile: UserProfile.empty());
    } catch (error) {
      state = state.copyWith(errorMessage: error.toString());
      rethrow;
    }
  }

  // ✅ photo only if logged in
  Future<void> pickAndUploadProfileImage() async {
    final session = _currentSession ?? supabaseService.currentSession;

    if (session == null) {
      state = state.copyWith(
        errorMessage: 'Foto eklemek için giriş yapmalısın',
      );
      return;
    }

    final selected = await _imagePicker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 80,
    );
    if (selected == null) return;

    try {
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

  String _friendlyErrorMessage(Object error) {
    final message = error.toString().toLowerCase();

    if (message.contains('invalid login credentials')) {
      return 'Invalid email or password.';
    }

    if (message.contains('email not confirmed')) {
      return 'Your email is not verified.';
    }

    if (message.contains('user already registered')) {
      return 'An account with this email already exists.';
    }

    if (message.contains('password should be at least')) {
      return 'Password is too short.';
    }

    if (message.contains('network') ||
        message.contains('socket') ||
        message.contains('failed host lookup')) {
      return 'Please check your internet connection.';
    }

    if (message.contains('storage')) {
      return 'Failed to upload image. Please try again.';
    }

    if (message.contains('row-level security') ||
        message.contains('violates row-level security')) {
      return 'Permission denied. Please log in again.';
    }

    if (message.contains('timeout')) {
      return 'Request timed out. Please try again.';
    }

    return 'Something went wrong. Please try again.';
  }

  void updateProfileImage(String url) {
    if (url.trim().isEmpty) return;

    updateProfile((current) => current.copyWith(profileImageUrl: url));
  }

  void updateProfile(UserProfile Function(UserProfile current) transform) {
    final updated = transform(
      state.profile,
    ).copyWith(updatedAt: DateTime.now().toUtc());

    state = state.copyWith(profile: updated);
    _schedulePersist();
  }

  Future<void> syncToSupabase(UserProfile profile) async {
    final session = _currentSession ?? supabaseService.currentSession;
    if (session == null) return;

    await supabaseService.upsertProfile(
      userId: session.user.id,
      profile: profile,
    );
  }

  void _schedulePersist() {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 500), () async {
      try {
        await syncToSupabase(state.profile);
        // Profile row in Supabase is fresh — tell the backend to drop its
        // 10-min Redis cache so the next /v1/process call picks up the
        // change immediately. Fire-and-forget; failures are logged inside
        // the client and never surface to the user.
        unawaited(_cacheClient.invalidate());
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
