import 'dart:async';

import 'package:active/core/di/service_locator.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import 'package:active/features/companion/domain/entities/map_pin_entity.dart';
import 'package:active/features/companion/domain/repositories/ai_agent_repository.dart';
import 'package:active/features/companion/presentation/controllers/device_status_provider.dart';
import 'package:active/features/companion/presentation/controllers/location_provider.dart';
import 'package:active/features/companion/presentation/controllers/weather_provider.dart';
import 'package:active/features/main_companion/domain/models/chat_message.dart';
import 'package:active/features/main_companion/presentation/controllers/main_companion_providers.dart';
import 'package:active/features/navigation/presentation/controllers/map_pins_provider.dart';
import 'package:active/features/profile/presentation/providers/profile_providers.dart';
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
    if (ref.read(aiResponseInProgressProvider)) {
      final hasStreamingPlaceholder = ref
          .read(chatMessagesProvider)
          .any((m) => m.role == ChatRole.assistant && m.isStreaming);

      // Self-heal stale lock states (e.g. hot-reload / interrupted flow):
      // if the "in progress" flag is true but no streaming assistant message
      // exists, unlock and proceed with the new send.
      if (!hasStreamingPlaceholder) {
        debugPrint(
          '[Controller] 🧯 stale in-progress lock detected; auto-unlocking.',
        );
        ref.read(aiResponseInProgressProvider.notifier).state = false;
      } else {
        debugPrint('[Controller] ⏸️ blocked: AI response is still in progress.');
        return;
      }
    }

    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    final requestId = ++_requestCounter;
    ref.read(aiResponseInProgressProvider.notifier).state = true;

    debugPrint(
      '[Controller] 🎯 sendMessage called: placeId=$placeId, modality=$modality',
    );

    ref.read(ttsProvider.notifier).stop().ignore();

    const uuid = Uuid();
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

    void replacePlaceholder(
      String value, {
      required bool isStreaming,
      List<MapPinEntity> mapPins = const [],
    }) {
      final current = ref.read(chatMessagesProvider);
      final idx = current.indexWhere((m) => m.id == placeholderId);
      if (idx < 0) return;
      final updated = List<ChatMessage>.from(current);
      updated[idx] = updated[idx].copyWith(
        text: value,
        isStreaming: isStreaming,
        mapPins: mapPins.isNotEmpty ? mapPins : null,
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
        '[Controller] 📡 Calling repository.processInteraction with placeId=$placeId',
      );

      final response = await getIt<AIAgentRepository>().processInteraction(
        text: trimmed,
        modality: modality,
        location: location,
        status: status,
        profile: profile,
        weather: weather,
        placeId: placeId,
      );

      if (_stoppedRequests.contains(requestId)) {
        debugPrint('[Controller] ⏹️ Ignoring stopped request $requestId.');
        return;
      }
      replacePlaceholder(
        response.messageText,
        isStreaming: false,
        mapPins: response.mapPins,
      );
      debugPrint('[Controller] ✅ Got response from backend');

      if (response.mapPins.isNotEmpty) {
        ref.read(mapPinsProvider.notifier).state = response.mapPins;
      }

      if (!ref.read(ttsMutedProvider) && response.ttsText.isNotEmpty) {
        final selectedVoice = GeminiVoice.fromBackend(response.voice);
        unawaited(
          ref.read(ttsProvider.notifier).speak(
                response.ttsText,
                voice: selectedVoice,
              ),
        );
      }

      debugPrint(
        '[AIAgent] ✅ reply=${response.messageText.length}ch '
        'pins=${response.mapPins.length} mode=${response.mode}',
      );
    } catch (e) {
      debugPrint('[AIAgent] ❌ dispatch failed: $e');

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
      if (requestId == _requestCounter) {
        ref.read(aiResponseInProgressProvider.notifier).state = false;
      }
    }
  }
}
