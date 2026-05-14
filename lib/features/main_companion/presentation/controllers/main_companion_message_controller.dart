import 'dart:async';

import 'package:active/core/di/service_locator.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import 'package:active/features/companion/data/models/context_packet/history_turn_model.dart';
import 'package:active/features/companion/domain/entities/agent_stream_event.dart';
import 'package:active/features/companion/domain/entities/companion_response_entity.dart';
import 'package:active/features/companion/domain/entities/map_pin_entity.dart';
import 'package:active/features/companion/domain/repositories/ai_agent_repository.dart';
import 'package:active/features/companion/presentation/controllers/device_status_provider.dart';
import 'package:active/features/companion/presentation/controllers/location_provider.dart';
import 'package:active/features/companion/presentation/controllers/weather_provider.dart';
import 'package:active/features/main_companion/domain/models/chat_message.dart';
import 'package:active/features/main_companion/presentation/controllers/main_companion_providers.dart';
import 'package:active/features/navigation/data/services/routing_service.dart';
import 'package:active/features/navigation/presentation/controllers/active_route_provider.dart';
import 'package:active/features/navigation/presentation/controllers/map_pins_provider.dart';
import 'package:active/features/profile/presentation/providers/profile_providers.dart';
import 'package:active/features/navigation/presentation/controllers/safe_route_data_provider.dart';
import 'package:active/features/voice/domain/models/gemini_voice.dart';
import 'package:active/features/voice/presentation/controllers/tts_provider.dart';

/// Single entry point for sending a chat turn through the ACTIVE backend.
///
/// Flow:
///   1. Append user message + streaming assistant placeholder to
///      [chatMessagesProvider].
///   2. Fetch live location / device-status / weather.
///   3. POST the ContextPacket to `/v1/process` via [AIAgentRepository].
///   4. Replace the placeholder with `reply_text`, speak `tts_text` through
///      the Gemini TTS [ttsProvider] (unless muted), and push `map_pins` to
///      [mapPinsProvider] for the map layer.
///
/// All chat entry points — the main companion screen input bar, the chat
/// page input bar, and voice STT auto-send — go through this method so the
/// UI and the backend agent stay in sync.
class MainCompanionMessageController {
  const MainCompanionMessageController._();

  static int _requestCounter = 0;
  static final Set<int> _stoppedRequests = <int>{};

  /// Stops the current AI generation on the UI side:
  /// - marks the streaming placeholder as completed
  /// - unlocks input so user can send a new message
  ///
  /// Note: backend request may still complete in background; the completion
  /// will be ignored if it belongs to a stopped request.
  static void stopCurrentResponse(WidgetRef ref) {
    if (!ref.read(aiResponseInProgressProvider)) return;

    final messages = ref.read(chatMessagesProvider);
    final idx = messages.lastIndexWhere(
      (m) => m.role == ChatRole.assistant && m.isStreaming,
    );
    if (idx >= 0) {
      final updated = List<ChatMessage>.from(messages);
      final current = updated[idx];
      final text = current.text.trim().isEmpty
          ? 'Response stopped.'
          : '${current.text}\n\n[stopped]';
      updated[idx] = current.copyWith(text: text, isStreaming: false);
      ref.read(chatMessagesProvider.notifier).state = updated;
    }

    _stoppedRequests.add(_requestCounter);
    ref.read(aiResponseInProgressProvider.notifier).state = false;
  }

  static Future<void> sendMessage({
    required WidgetRef ref,
    required String text,
    String modality = 'text',
    String? mention,
    String? placeId,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    final requestId = ++_requestCounter;

    // Auto (proactive monitor) checks run silently in the background — do not
    // lock the input bar or show a loading indicator for the user.
    final bool isAuto = modality == 'auto';
    if (!isAuto) {
      ref.read(aiResponseInProgressProvider.notifier).state = true;
    }

    debugPrint(
      '[Controller] 🎯 sendMessage called: placeId=$placeId, modality=$modality',
    );

    ref.read(ttsProvider.notifier).stop().ignore();

    // Snapshot ordered history BEFORE appending this turn's user message so
    // the current input isn't duplicated in the packet. Auto modality sends
    // a smaller window — enough for the monitor to infer language without
    // flooding tokens.
    final priorMessages = ref
        .read(chatMessagesProvider)
        .where((m) => !m.isStreaming && m.text.isNotEmpty)
        .toList(growable: false);
    final int historyCap = isAuto ? 4 : 10;
    final historySlice = priorMessages.length > historyCap
        ? priorMessages.sublist(priorMessages.length - historyCap)
        : priorMessages;
    final history = historySlice
        .map((m) => HistoryTurnModel(
              role: m.role == ChatRole.user ? 'user' : 'assistant',
              text: m.text,
            ))
        .toList(growable: false);

    const uuid = Uuid();

    // Auto modality is a proactive background check — no user message bubble.
    if (!isAuto) {
      final userMsg = ChatMessage(
        id: uuid.v4(),
        role: ChatRole.user,
        text: trimmed,
        isStreaming: false,
        timestamp: DateTime.now(),
        mention: mention,
        placeId: placeId,
      );
      ref.read(chatMessagesProvider.notifier).state = [
        ...ref.read(chatMessagesProvider),
        userMsg,
      ];
    }

    final placeholderId = uuid.v4();
    ref.read(chatMessagesProvider.notifier).state = [
      ...ref.read(chatMessagesProvider),
      ChatMessage(
        id: placeholderId,
        role: ChatRole.assistant,
        text: '',
        isStreaming: true,
        timestamp: DateTime.now(),
      ),
    ];

    void removePlaceholder() {
      final current = ref.read(chatMessagesProvider);
      ref.read(chatMessagesProvider.notifier).state =
          current.where((m) => m.id != placeholderId).toList(growable: false);
    }

    void replacePlaceholder(
      String value, {
      required bool isStreaming,
      List<MapPinEntity> mapPins = const [],
      String? replyToPlaceId,
    }) {
      final current = ref.read(chatMessagesProvider);
      final idx = current.indexWhere((m) => m.id == placeholderId);
      if (idx < 0) return;
      final updated = List<ChatMessage>.from(current);
      updated[idx] = updated[idx].copyWith(
        text: value,
        isStreaming: isStreaming,
        mapPins: mapPins.isNotEmpty ? mapPins : null,
        placeId: replyToPlaceId,
      );
      ref.read(chatMessagesProvider.notifier).state = updated;
    }

    try {
      await ref.read(locationNotifierProvider.notifier).fetch();
      await ref.read(deviceStatusNotifierProvider.notifier).fetch();

      final location = ref.read(locationNotifierProvider).valueOrNull;
      final status = ref.read(deviceStatusNotifierProvider).valueOrNull;

      if (location == null || status == null) {
        throw StateError('Missing location or device status context.');
      }

      final weather = await ref
          .read(weatherNotifierProvider.notifier)
          .fetchWeather(location.latitude, location.longitude);

      final profile = ref.read(profileProvider);

      debugPrint(
        '[Controller] 📡 Calling repository.processInteractionStream '
        'with placeId=$placeId',
      );

      var streamedText = '';
      String? streamVoice;
      String? streamPerformancePrompt;
      var queuedSpeechStarted = false;

      await for (final event in getIt<AIAgentRepository>().processInteractionStream(
        text: trimmed,
        modality: modality,
        location: location,
        status: status,
        profile: profile,
        weather: weather,
        placeId: placeId,
        history: history,
      )) {
        if (_stoppedRequests.contains(requestId)) {
          debugPrint('[Controller] ⏹️ Ignoring stopped stream $requestId.');
          if (isAuto) removePlaceholder();
          return;
        }

        switch (event) {
          case AgentStreamStart():
            streamVoice = event.voice;
            streamPerformancePrompt = event.performancePrompt;
            if (!isAuto) {
              await ref.read(ttsProvider.notifier).startQueuedSpeech();
              queuedSpeechStarted = true;
            }
          case AgentStreamUsingTool():
            debugPrint('[Controller] 🧰 stream tool: ${event.name}');
          case AgentStreamSegment():
            streamedText = _appendStreamText(streamedText, event.replyText);
            replacePlaceholder(streamedText, isStreaming: true);
            if (!isAuto && event.ttsText.trim().isNotEmpty) {
              final prompt = streamPerformancePrompt?.trim();
              unawaited(
                ref.read(ttsProvider.notifier).enqueueSpeechSegment(
                      event.ttsText,
                      voice: GeminiVoice.fromBackend(streamVoice),
                      performancePrompt: (prompt == null || prompt.isEmpty)
                          ? kDefaultGeminiTtsPerformancePrompt
                          : prompt,
                    ),
              );
            }
          case AgentStreamSuppress():
            removePlaceholder();
            debugPrint('[Controller] 🔕 Stream suppressed — no bubble or TTS.');
            return;
          case AgentStreamMetadata():
            final response = event.response;
            if (response.suppress) {
              removePlaceholder();
              return;
            }
            final finalText = streamedText.trim().isEmpty
                ? response.messageText
                : streamedText.trim();
            replacePlaceholder(
              finalText,
              isStreaming: false,
              mapPins: response.mapPins,
              replyToPlaceId: placeId,
            );
            _applyResponseMetadata(
              ref: ref,
              response: response,
              originLatitude: location.latitude,
              originLongitude: location.longitude,
            );
            debugPrint(
              '[AIAgent] ✅ stream reply=${finalText.length}ch '
              'pins=${response.mapPins.length} mode=${response.mode}',
            );
          case AgentStreamError():
            if (streamedText.trim().isEmpty) {
              throw StateError(event.message);
            }
            debugPrint('[AIAgent] ⚠️ stream error after partial text: ${event.message}');
          case AgentStreamDone():
            if (queuedSpeechStarted) {
              unawaited(ref.read(ttsProvider.notifier).finishQueuedSpeech());
            }
        }
      }
    } catch (e) {
      debugPrint('[AIAgent] ❌ dispatch failed: $e');

      // Auto checks are silent — errors don't show a bubble.
      if (isAuto) {
        removePlaceholder();
        return;
      }

      final errorText = e.toString();
      var userMessage =
          'Sorry, the AI backend is unreachable right now. Please try again.';
      if (errorText.contains('429') ||
          errorText.contains('RESOURCE_EXHAUSTED') ||
          errorText.contains('quota')) {
        userMessage =
            'AI usage limit reached. Please wait a moment and try again.';
      }

      replacePlaceholder(userMessage, isStreaming: false);
    } finally {
      _stoppedRequests.remove(requestId);
      if (!isAuto && requestId == _requestCounter) {
        ref.read(aiResponseInProgressProvider.notifier).state = false;
      }
    }
  }

  static String _appendStreamText(String current, String segment) {
    final trimmed = segment.trim();
    if (trimmed.isEmpty) return current;
    if (current.trim().isEmpty) return trimmed;
    return '${current.trimRight()} $trimmed';
  }

  static void _applyResponseMetadata({
    required WidgetRef ref,
    required CompanionResponseEntity response,
    required double originLatitude,
    required double originLongitude,
  }) {
    if (response.mapPins.isNotEmpty) {
      ref.read(mapPinsProvider.notifier).state = response.mapPins;
    }

    // Defensive filter: if the user toggled safety routing OFF, ignore any
    // route_data the backend mistakenly returned.
    if (response.routeData != null && ref.read(safetyRoutingProvider)) {
      ref.read(safeRouteDataProvider.notifier).state = response.routeData;
      final rd = response.routeData!;
      final routeLabel = rd.destinationName.trim();
      final primary = rd.primaryRoute.toRouteResult(
        origin: rd.originLatLng,
        destination: rd.destinationLatLng,
        destinationName: routeLabel.isEmpty ? null : routeLabel,
      );
      if (primary.polylinePoints.isNotEmpty) {
        ref.read(activeRouteProvider.notifier).set(primary);
      }
    }

    // Toggle-OFF chat route request: backend captured the destination but did
    // not compute a route. Draw a plain Google route locally.
    if (response.routeIntent != null && !ref.read(safetyRoutingProvider)) {
      final intent = response.routeIntent!;
      final originLat = intent.originLat ?? originLatitude;
      final originLng = intent.originLng ?? originLongitude;
      final routingService = getIt<RoutingService>();
      final activeRouteNotifier = ref.read(activeRouteProvider.notifier);
      final routeStatusNotifier = ref.read(
        routeRequestStatusProvider.notifier,
      );
      routeStatusNotifier.state = RouteRequestStatus.loading;
      debugPrint(
        '[Controller] 🛣️ routeIntent received — '
        'origin=($originLat,$originLng) '
        'dest=(${intent.destinationLat},${intent.destinationLng}) '
        'name="${intent.destinationName}" mode=${intent.travelMode}',
      );
      unawaited(() async {
        try {
          final routeResult = await routingService.getRoute(
            originLat: originLat,
            originLng: originLng,
            destLat: intent.destinationLat,
            destLng: intent.destinationLng,
          );
          if (routeResult.polylinePoints.isNotEmpty) {
            activeRouteNotifier.set(routeResult);
            routeStatusNotifier.state = RouteRequestStatus.idle;
            debugPrint(
              '[Controller] ✅ routeIntent direct route published — '
              '${routeResult.polylinePoints.length} pts, '
              '${routeResult.distanceMeters}m, '
              '${routeResult.durationSeconds}s',
            );
          } else {
            routeStatusNotifier.state = RouteRequestStatus.failed;
            debugPrint(
              '[Controller] ⚠️ routeIntent direct route returned empty '
              'polyline — minimap will not render '
              '(dest=${intent.destinationLat},${intent.destinationLng})',
            );
          }
        } catch (e) {
          routeStatusNotifier.state = RouteRequestStatus.failed;
          debugPrint(
            '[Controller] ⚠️ routeIntent direct-route fetch failed '
            '(dest=${intent.destinationLat},${intent.destinationLng}): $e',
          );
        }
      }());
    }
  }
}
