import 'dart:convert';

import 'package:active/features/companion/data/models/context_packet/context_packet.dart';
import 'package:active/features/companion/domain/entities/device_status_entity.dart';
import 'package:active/features/companion/domain/repositories/ai_agent_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

// ---------------------------------------------------------------------------
// AIAgentRepositoryImpl
// ---------------------------------------------------------------------------

class AIAgentRepositoryImpl implements AIAgentRepository {
  AIAgentRepositoryImpl({required Dio dio}) : _dio = dio;

  final Dio _dio;
  final _uuid = const Uuid();

  // TODO: Replace with real user / session IDs once auth is wired up.
  static const _kTempUserId = 'temp-user-001';
  static const _kTempSessionId = 'temp-session-001';

  // Fallback used when the caller does not supply a live WeatherModel
  // (e.g. Open-Meteo returned an error).  Zero values are intentional
  // sentinel values the backend must tolerate.
  static const _fallbackWeather = WeatherModel(
    condition: 'unknown',
    temperatureC: 0.0,
    humidityPct: 0.0,
  );

  // ---------------------------------------------------------------------------
  // AIAgentRepository
  // ---------------------------------------------------------------------------

  @override
  Future<void> processInteraction({
    required String text,
    required String modality,
    required LocationModel location,
    required DeviceStatusData status,
    WeatherModel? weather,
  }) async {
    final packet = ContextPacketModel(
      userId: _kTempUserId,
      sessionId: _kTempSessionId,
      requestId: _uuid.v4(),
      timestamp: DateTime.now().toUtc().toIso8601String(),

      input: InputModel(
        modality: modality,
        text: text,
        // language defaults to 'en' via @Default('en') on InputModel
      ),

      location: location,

      physical: PhysicalModel(
        timeOfDay: status.timeOfDay,
        batteryLevel: status.batteryLevel,
        // Use live weather if provided; fall back to safe sentinel values.
        weather: weather ?? _fallbackWeather,
        // stepCount: 0 — handled by @Default(0) on PhysicalModel.
      ),

      // MOCK: empty history — real history will come from a conversation store.
      history: const [],

      // MOCK: hardcoded preferences — replace with per-user profile data.
      preferences: const PreferencesModel(
        interests: ['history', 'food', 'culture'],
        avoidances: [],
        pace: 'moderate',
      ),
    );

    final payload = packet.toJson();

    // ── Log the full outgoing contract ───────────────────────────────────────
    // Pretty-printed before the network call so we always see what was sent,
    // even if the request itself never completes (timeout, kill, etc.).
    final prettyJson = const JsonEncoder.withIndent('  ').convert(payload);
    debugPrint('');
    debugPrint('════════════════════════════════════════════════');
    debugPrint('=== OUTGOING JSON PACKET ===');
    debugPrint('════════════════════════════════════════════════');
    debugPrint(prettyJson);
    debugPrint('════════════════════════════════════════════════');
    debugPrint('');

    try {
      // TODO: Verify with the backend team if this endpoint should be
      //       /api/interact instead of /v1/process.
      final response = await _dio.post<Map<String, dynamic>>(
        '/v1/process',
        data: payload,        // serialised Map<String, dynamic> — Dio encodes to JSON
      );

      debugPrint('[AIAgent] ✅ ${response.statusCode}: ${response.data}');
    } on DioException catch (e, st) {
      final msg = _friendlyDioError(e);
      debugPrint('[AIAgent] ❌ $msg\n$st');
      throw AIAgentException(
        message: msg,
        statusCode: e.response?.statusCode,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Private helpers
  // ---------------------------------------------------------------------------

  /// Converts a raw [DioException] into a human-readable message.
  ///
  /// Each case maps to a distinct failure mode so the presentation layer can
  /// display an actionable error without parsing raw Dio internals.
  String _friendlyDioError(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return 'Request timed out — check your connection and try again.';
      case DioExceptionType.connectionError:
        return 'Cannot reach the AI backend. Is the server running?';
      case DioExceptionType.badResponse:
        final code = e.response?.statusCode ?? 0;
        final body = e.response?.data?.toString() ?? '(empty body)';
        return 'Server responded with $code: $body';
      default:
        return e.message ?? 'An unknown network error occurred.';
    }
  }
}

// ---------------------------------------------------------------------------
// AIAgentException
// ---------------------------------------------------------------------------

/// Thrown by [AIAgentRepositoryImpl] when the backend call fails.
///
/// Carries an optional [statusCode] so the UI can distinguish between
/// client errors (4xx), server errors (5xx), and network failures (null).
class AIAgentException implements Exception {
  const AIAgentException({required this.message, this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => statusCode != null
      ? 'AIAgentException($statusCode): $message'
      : 'AIAgentException: $message';
}
