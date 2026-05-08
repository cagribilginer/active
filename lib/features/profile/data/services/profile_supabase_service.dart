import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:active/features/profile/domain/models/user_profile.dart';

class ProfileSupabaseService {
  SupabaseClient? get _client {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  bool get isConfigured => _client != null;

  Session? get currentSession => _client?.auth.currentSession;

  Stream<Session?> authStateChanges() async* {
    final client = _client;
    if (client == null) {
      yield null;
      return;
    }

    yield client.auth.currentSession;
    await for (final authState in client.auth.onAuthStateChange) {
      yield authState.session;
    }
  }

  Future<AuthResponse> signIn({
    required String email,
    required String password,
  }) {
    final client = _client;
    if (client == null) {
      throw StateError('Supabase is not configured.');
    }

    return client.auth.signInWithPassword(email: email, password: password);
  }

  Future<AuthResponse> signUp({
    required String email,
    required String password,
  }) {
    final client = _client;
    if (client == null) {
      throw StateError('Supabase is not configured.');
    }

    return client.auth.signUp(email: email, password: password);
  }

  Future<AuthResponse> signInWithGoogle({
    required String idToken,
    String? accessToken,
  }) {
    final client = _client;
    if (client == null) throw StateError('Supabase is not configured.');
    return client.auth.signInWithIdToken(
      provider: OAuthProvider.google,
      idToken: idToken,
      accessToken: accessToken,
    );
  }

  Future<AuthResponse> signInWithApple({required String idToken}) {
    final client = _client;
    if (client == null) throw StateError('Supabase is not configured.');
    return client.auth.signInWithIdToken(
      provider: OAuthProvider.apple,
      idToken: idToken,
    );
  }

  Future<void> signOut() async {
    final client = _client;
    if (client == null) {
      return;
    }

    await client.auth.signOut();
  }

  Future<UserProfile?> fetchProfile(String userId) async {
    final client = _client;
    if (client == null) {
      return null;
    }

    final response = await client
        .from('profiles')
        .select('profile_data')
        .eq('id', userId)
        .maybeSingle();

    if (response == null) return null;

    final raw = response['profile_data'];
    if (raw is Map<String, dynamic>) {
      return UserProfile.fromJson(Map<String, dynamic>.from(raw));
    }

    if (raw is Map) {
      return UserProfile.fromJson(Map<String, dynamic>.from(raw));
    }

    return null;
  }

  Future<void> upsertProfile({
    required String userId,
    required UserProfile profile,
  }) async {
    final client = _client;
    if (client == null) {
      return;
    }

    await client.from('profiles').upsert({
      'id': userId,
      'profile_data': profile.toJson(),
    });
  }

  /// Fetches both `visited_countries` and `visited_cities` from Supabase in a
  /// single round-trip. Returns empty lists if the row / columns are null.
  Future<({List<String> countries, List<String> cities})> fetchVisitedStats(
    String userId,
  ) async {
    final client = _client;
    if (client == null) throw StateError('Supabase is not configured.');

    final response = await client
        .from('profiles')
        .select('visited_countries, visited_cities')
        .eq('id', userId)
        .maybeSingle();

    List<String> parseList(Object? raw) =>
        raw is List ? raw.whereType<String>().toList() : [];

    return (
      countries: parseList(response?['visited_countries']),
      cities: parseList(response?['visited_cities']),
    );
  }

  /// Updates both `visited_countries` and `visited_cities` in a single call.
  /// Throws on any Supabase / RLS error so the caller can handle it.
  Future<void> updateLocationStats({
    required String userId,
    required List<String> countries,
    required List<String> cities,
  }) async {
    final client = _client;
    if (client == null) throw StateError('Supabase is not configured.');

    await client.from('profiles').update({
      'visited_countries': countries,
      'visited_cities': cities,
    }).eq('id', userId);
  }

  Future<String> uploadProfileImage({
    required String userId,
    required Uint8List bytes,
  }) async {
    final client = _client;
    if (client == null) {
      throw StateError('Supabase is not configured.');
    }

    final path = '$userId/profile_${DateTime.now().millisecondsSinceEpoch}.jpg';
    await client.storage.from('profile-images').uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(
            upsert: true,
            contentType: 'image/jpeg',
          ),
        );

    return client.storage.from('profile-images').getPublicUrl(path);
  }
}
