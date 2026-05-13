import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Tells the backend to drop its cached copy of the current user's profile.
///
/// The backend keeps Supabase profile rows in a Redis cache for 10 minutes
/// (see active-backend `SupabaseClient.get_user_profile_cached`). Flutter
/// writes profile updates straight to Supabase, so without this hook the
/// backend would keep serving the stale row in /v1/process prompts until
/// the TTL expires. This service is fire-and-forget: failures are logged
/// and swallowed — a stale prompt is undesirable but not user-blocking.
class ProfileCacheClient {
  ProfileCacheClient({required Dio dio}) : _dio = dio;

  final Dio _dio;

  /// Issues `DELETE /v1/profile/cache` with the current Supabase JWT.
  ///
  /// Never throws — wrap call sites in this method, not the other way.
  Future<void> invalidate() async {
    final session = Supabase.instance.client.auth.currentSession;
    final accessToken = session?.accessToken;
    if (accessToken == null || accessToken.isEmpty) {
      debugPrint(
        '[ProfileCacheClient] No active Supabase session; skipping cache invalidate',
      );
      return;
    }
    try {
      await _dio.delete<void>(
        '/v1/profile/cache',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      );
      debugPrint('[ProfileCacheClient] Profile cache invalidated');
    } on DioException catch (e) {
      // Backend transient failure shouldn't break the Flutter profile save.
      debugPrint(
        '[ProfileCacheClient] Invalidate failed (${e.response?.statusCode}): '
        '${e.message}',
      );
    } catch (e) {
      debugPrint('[ProfileCacheClient] Invalidate unexpected error: $e');
    }
  }
}
