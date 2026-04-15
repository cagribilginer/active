import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'package:active/features/profile/domain/models/user_profile.dart';

class ProfileLocalStorageService {
  static const String _storageKey = 'active.profile.user_profile.v1';

  Future<SharedPreferences> get _prefs async => SharedPreferences.getInstance();

  Future<UserProfile?> loadProfile() async {
    final prefs = await _prefs;
    final raw = prefs.getString(_storageKey);
    if (raw == null || raw.isEmpty) return null;

    try {
      final jsonMap = jsonDecode(raw) as Map<String, dynamic>;
      return UserProfile.fromJson(jsonMap);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveProfile(UserProfile profile) async {
    final prefs = await _prefs;
    await prefs.setString(_storageKey, jsonEncode(profile.toJson()));
  }

  Future<void> clearProfile() async {
    final prefs = await _prefs;
    await prefs.remove(_storageKey);
  }
}
