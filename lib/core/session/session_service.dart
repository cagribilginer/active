import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

/// Provides stable `user_id` and `session_id` values for the lifetime of the
/// install, persisted across app restarts via SharedPreferences.
///
/// The backend relies on `session_id` to retrieve semantically-relevant
/// memories from Qdrant; a fresh id every launch would break continuity.
class SessionService {
  SessionService(this._prefs);

  static const _kUserIdKey = 'active.session.user_id';
  static const _kSessionIdKey = 'active.session.session_id';

  final SharedPreferences _prefs;
  final _uuid = const Uuid();

  String? _cachedUserId;
  String? _cachedSessionId;

  Future<String> userId() async {
    final cached = _cachedUserId ?? _prefs.getString(_kUserIdKey);
    if (cached != null) {
      _cachedUserId = cached;
      return cached;
    }
    final fresh = _uuid.v4();
    await _prefs.setString(_kUserIdKey, fresh);
    _cachedUserId = fresh;
    return fresh;
  }

  Future<String> sessionId() async {
    final cached = _cachedSessionId ?? _prefs.getString(_kSessionIdKey);
    if (cached != null) {
      _cachedSessionId = cached;
      return cached;
    }
    final fresh = _uuid.v4();
    await _prefs.setString(_kSessionIdKey, fresh);
    _cachedSessionId = fresh;
    return fresh;
  }

  /// Rotate the session id (e.g. user starts a new trip). User id is kept.
  Future<String> rotateSession() async {
    final fresh = _uuid.v4();
    await _prefs.setString(_kSessionIdKey, fresh);
    _cachedSessionId = fresh;
    return fresh;
  }
}
