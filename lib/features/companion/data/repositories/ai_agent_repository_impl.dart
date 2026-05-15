import 'dart:async';
import 'dart:convert';

import 'package:active/core/session/session_service.dart';
import 'package:active/features/companion/data/models/context_packet/context_packet.dart';
import 'package:active/features/companion/data/models/process_response/process_response.dart';
import 'package:active/features/companion/data/models/sse_parser.dart';
import 'package:active/features/companion/domain/entities/agent_stream_event.dart';
import 'package:active/features/companion/domain/entities/companion_response_entity.dart';
import 'package:active/features/companion/domain/entities/device_status_entity.dart';
import 'package:active/features/companion/domain/entities/map_pin_entity.dart';
import 'package:active/features/companion/domain/repositories/ai_agent_repository.dart';
import 'package:active/features/profile/domain/models/user_profile.dart';
import 'package:active/features/navigation/data/models/safe_navigate_response.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

// ---------------------------------------------------------------------------
// AIAgentRepositoryImpl
// ---------------------------------------------------------------------------

class AIAgentRepositoryImpl implements AIAgentRepository {
  AIAgentRepositoryImpl({required Dio dio, required SessionService session})
    : _dio = dio,
      _session = session;

  final Dio _dio;
  final SessionService _session;
  final _uuid = const Uuid();

  // Fallback used when the caller does not supply a live WeatherModel
  // (e.g. Open-Meteo returned an error).  Zero values are intentional
  // sentinel values the backend must tolerate.
  static const _fallbackWeather = WeatherModel(
    condition: 'clear',
    temperatureC: 0.0,
    humidityPct: 0.0,
  );

  // ---------------------------------------------------------------------------
  // Preferences builder
  // ---------------------------------------------------------------------------

  /// Converts the saved [UserProfile] into the preferences sub-object that the
  /// backend expects.  All values are read dynamically from state — no
  /// hard-coded defaults.
  static Map<String, dynamic> _buildPreferencesPayload(UserProfile profile) {
    final persona = profile.travelPersona;
    final prefs = profile.preferences;
    final beh = profile.behavior;

    final travelPace = switch (persona.pace) {
      TravelPace.slow => 'Slow',
      TravelPace.balanced => 'Balanced',
      TravelPace.fast => 'Fast',
    };

    final voice = prefs.voice?.trim();
    return {
      'interests': persona.interests.map((i) => i.label).toList(),
      'travel_pace': travelPace,
      'health_conditions': prefs.healthConditions.isEmpty
          ? null
          : prefs.healthConditions,
      'dietary_needs': prefs.dietPreferences.isEmpty
          ? null
          : prefs.dietPreferences,
      // Binary toggle (replaces the legacy 'safety_sensitivity' string).
      // Backend gates SafetyNode routing and get_route_summary on this field.
      'safety_routing': prefs.safetyRouting,
      // Optional Gemini TTS voice override; backend defaults to Callirrhoe
      // when omitted.
      if (voice != null && voice.isNotEmpty) 'voice': voice,
      'behavioral_settings': {'likes': beh.likes, 'dislikes': beh.dislikes},
    };
  }

  @override
  Future<CompanionResponseEntity> processInteraction({
    required String text,
    required String modality,
    required LocationModel location,
    required DeviceStatusData status,
    required UserProfile profile,
    WeatherModel? weather,
    String? placeId,
    List<HistoryTurnModel> history = const [],
  }) async {
    final startedAt = DateTime.now();

    debugPrint(
      '[Repository] 🚀 processInteraction called with placeId=$placeId',
    );

    // Ensure we have a fresh session — the SDK may not have auto-refreshed yet.
    var session = Supabase.instance.client.auth.currentSession;
    if (session == null || session.isExpired) {
      try {
        final refreshed = await Supabase.instance.client.auth.refreshSession();
        session = refreshed.session;
      } catch (_) {
        session = null;
      }
    }
    final accessToken = session?.accessToken;
    final userId = session?.user.id ?? await _session.userId();
    debugPrint(
      '[AIAgent] auth: token=${accessToken != null ? "present (${accessToken.length} chars)" : "NULL"} userId=$userId',
    );

    final packet = ContextPacketModel(
      userId: userId,
      sessionId: await _session.sessionId(),
      requestId: _uuid.v4(),
      timestamp: startedAt.toUtc().toIso8601String(),

      input: InputModel(modality: modality, text: text, placeId: placeId),

      location: location,

      physical: PhysicalModel(
        stepCount: status.stepCount,
        timeOfDay: status.timeOfDay,
        batteryLevel: status.batteryLevel,
        weather: weather ?? _fallbackWeather,
      ),

      history: history,

      // Placeholder — overridden below with the full dynamic preferences map.
      preferences: const PreferencesModel(
        interests: [],
        avoidances: [],
        pace: '',
      ),
    );

    final payload = packet.toJson()
      ..['preferences'] = _buildPreferencesPayload(profile);

    final prettyJson = const JsonEncoder.withIndent('  ').convert(payload);
    debugPrint('');
    debugPrint('════════════════════════════════════════════════');
    debugPrint('=== OUTGOING JSON PACKET ===');
    debugPrint('════════════════════════════════════════════════');
    debugPrint(prettyJson);
    debugPrint('════════════════════════════════════════════════');
    debugPrint('');

    debugPrint('[Repository] 📤 Sending to backend... placeId=$placeId');

    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/v1/process',
        data: payload,
        options: accessToken != null
            ? Options(headers: {'Authorization': 'Bearer $accessToken'})
            : null,
      );

      final data = response.data;
      if (data == null) {
        throw AIAgentException(
          message: 'Backend returned empty body.',
          statusCode: response.statusCode,
        );
      }

      final parsed = ProcessResponseModel.fromJson(data);
      debugPrint(
        '[AIAgent] ✅ ${response.statusCode} mode=${parsed.mode} '
        'pins=${parsed.mapPins.length} time=${parsed.processingTimeMs}ms',
      );

      return _toEntity(parsed, startedAt, rawJson: data);
    } on DioException catch (e, st) {
      final msg = _friendlyDioError(e);
      debugPrint('[AIAgent] ❌ $msg\n$st');
      throw AIAgentException(message: msg, statusCode: e.response?.statusCode);
    }
  }

  @override
  Stream<AgentStreamEvent> processInteractionStream({
    required String text,
    required String modality,
    required LocationModel location,
    required DeviceStatusData status,
    required UserProfile profile,
    WeatherModel? weather,
    String? placeId,
    List<HistoryTurnModel> history = const [],
  }) async* {
    final startedAt = DateTime.now();
    var emittedSegment = false;

    var session = Supabase.instance.client.auth.currentSession;
    if (session == null || session.isExpired) {
      try {
        final refreshed = await Supabase.instance.client.auth.refreshSession();
        session = refreshed.session;
      } catch (_) {
        session = null;
      }
    }
    final accessToken = session?.accessToken;
    final userId = session?.user.id ?? await _session.userId();

    final packet = ContextPacketModel(
      userId: userId,
      sessionId: await _session.sessionId(),
      requestId: _uuid.v4(),
      timestamp: startedAt.toUtc().toIso8601String(),
      input: InputModel(modality: modality, text: text, placeId: placeId),
      location: location,
      physical: PhysicalModel(
        stepCount: status.stepCount,
        timeOfDay: status.timeOfDay,
        batteryLevel: status.batteryLevel,
        weather: weather ?? _fallbackWeather,
      ),
      history: history,
      preferences: const PreferencesModel(
        interests: [],
        avoidances: [],
        pace: '',
      ),
    );

    final payload = packet.toJson()
      ..['preferences'] = _buildPreferencesPayload(profile);

    try {
      final response = await _dio.post<ResponseBody>(
        '/v1/process/stream',
        data: payload,
        options: Options(
          responseType: ResponseType.stream,
          headers: accessToken != null
              ? {'Authorization': 'Bearer $accessToken'}
              : null,
        ),
      );

      final body = response.data;
      if (body == null) {
        throw const AIAgentException(message: 'Backend returned empty stream.');
      }

      final textStream = body.stream.cast<List<int>>().transform(utf8.decoder);
      await for (final parsed in parseSseEvents(textStream)) {
        final event = _toStreamEvent(parsed, startedAt);
        if (event is AgentStreamSegment) emittedSegment = true;
        yield event;
      }
    } on DioException catch (e, st) {
      final msg = _friendlyDioError(e);
      debugPrint('[AIAgent] ❌ stream failed: $msg\n$st');
      if (!emittedSegment) {
        final fallback = await processInteraction(
          text: text,
          modality: modality,
          location: location,
          status: status,
          profile: profile,
          weather: weather,
          placeId: placeId,
          history: history,
        );
        yield AgentStreamStart(
          requestId: fallback.id,
          mode: fallback.mode ?? 'companion',
          voice: fallback.voice,
          performancePrompt: fallback.performancePrompt,
        );
        if (fallback.suppress) {
          yield AgentStreamSuppress(requestId: fallback.id);
        } else if (fallback.messageText.isNotEmpty || fallback.ttsText.isNotEmpty) {
          yield AgentStreamSegment(
            index: 0,
            replyText: fallback.messageText,
            ttsText: fallback.ttsText,
            isFinalSegment: true,
          );
        }
        yield AgentStreamMetadata(fallback);
        yield AgentStreamDone(requestId: fallback.id);
        return;
      }
      yield AgentStreamError(message: msg);
    }
  }

  // ---------------------------------------------------------------------------
  // Private helpers
  // ---------------------------------------------------------------------------

  AgentStreamEvent _toStreamEvent(ParsedSseEvent parsed, DateTime startedAt) {
    final data = parsed.data;
    switch (parsed.event) {
      case 'start':
        return AgentStreamStart(
          requestId: data['request_id']?.toString() ?? '',
          mode: data['mode']?.toString() ?? 'companion',
          voice: data['voice']?.toString(),
          performancePrompt: data['performance_prompt']?.toString(),
        );
      case 'using_tool':
        return AgentStreamUsingTool(
          name: data['name']?.toString() ?? '',
          mode: data['mode']?.toString(),
        );
      case 'segment':
        return AgentStreamSegment(
          index: (data['index'] as num?)?.toInt() ?? 0,
          replyText: data['reply_text']?.toString() ?? '',
          ttsText: data['tts_text']?.toString() ?? '',
          isFinalSegment: data['is_final_segment'] == true,
        );
      case 'metadata':
        final parsedModel = ProcessResponseModel.fromJson(data);
        return AgentStreamMetadata(_toEntity(parsedModel, startedAt, rawJson: data));
      case 'suppress':
        return AgentStreamSuppress(
          requestId: data['request_id']?.toString() ?? '',
        );
      case 'error':
        return AgentStreamError(
          message: data['message']?.toString() ?? 'Stream failed.',
          requestId: data['request_id']?.toString(),
        );
      case 'done':
        return AgentStreamDone(
          requestId: data['request_id']?.toString() ?? '',
        );
      default:
        return AgentStreamError(message: 'Unknown stream event: ${parsed.event}');
    }
  }

  /// Strips markdown code fences from [raw].
  ///
  /// The backend's LLM occasionally leaks its JSON output format into
  /// reply_text. When there is readable prose before the first fence, keep it;
  /// otherwise try to extract reply_text from the embedded JSON object.
  static String _cleanReplyText(String raw) {
    final fenceIndex = raw.indexOf('```');
    if (fenceIndex >= 0) {
      final before = raw.substring(0, fenceIndex).trim();
      if (before.isNotEmpty) return before;
      final match = RegExp(
        r'"reply_text"\s*:\s*"((?:[^"\\]|\\.)*)"',
      ).firstMatch(raw);
      if (match != null) {
        return match.group(1)!.replaceAll(r'\"', '"').replaceAll(r'\n', '\n');
      }
    }
    return raw.trim();
  }

  CompanionResponseEntity _toEntity(
    ProcessResponseModel model,
    DateTime startedAt, {
    Map<String, dynamic>? rawJson,
  }) {
    SafeNavigateResponse? routeData;
    try {
      final raw = rawJson?['route_data'];
      if (raw is Map<String, dynamic>) {
        routeData = SafeNavigateResponse.fromJson(raw);
      }
    } catch (_) {}

    RouteIntent? routeIntent;
    try {
      final raw = rawJson?['route_intent'];
      if (raw is Map<String, dynamic>) {
        routeIntent = RouteIntent.fromJson(raw);
      }
    } catch (_) {}

    return CompanionResponseEntity(
      id: model.requestId,
      messageText: _cleanReplyText(model.replyText),
      ttsText: model.ttsText,
      voice: model.voice,
      performancePrompt: model.performancePrompt,
      mode: model.mode,
      suppress: model.suppress,
      mapPins: model.mapPins
          .map(
            (p) => MapPinEntity(
              placeId: p.placeId,
              label: p.label,
              latitude: p.latitude,
              longitude: p.longitude,
            ),
          )
          .toList(growable: false),
      responseTime: Duration(milliseconds: model.processingTimeMs),
      timestamp: DateTime.tryParse(model.timestamp) ?? DateTime.now().toUtc(),
      routeData: routeData,
      routeIntent: routeIntent,
    );
  }

  /// Converts a raw [DioException] into a human-readable message.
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
class AIAgentException implements Exception {
  const AIAgentException({required this.message, this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => statusCode != null
      ? 'AIAgentException($statusCode): $message'
      : 'AIAgentException: $message';
}
