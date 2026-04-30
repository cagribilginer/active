import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:get_it/get_it.dart';
import 'package:uuid/uuid.dart';

import 'package:active/features/companion/domain/repositories/ai_agent_repository.dart';
import 'package:active/features/companion/presentation/controllers/device_status_provider.dart';
import 'package:active/features/companion/presentation/controllers/location_provider.dart';
import 'package:active/features/companion/presentation/controllers/weather_provider.dart';
import 'package:active/features/main_companion/domain/models/chat_message.dart';
import 'package:active/features/main_companion/presentation/controllers/main_companion_providers.dart';
import 'package:active/features/navigation/presentation/controllers/map_pins_provider.dart';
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
/// All chat entry points — the main companion screen mic, the chat page
/// input bar, and voice STT auto-send — go through this method so the UI
/// and the backend agent stay in sync.
class MainCompanionMessageController {
  const MainCompanionMessageController._();

  static Future<void> sendMessage({
    required WidgetRef ref,
    required String text,
    String modality = 'text',
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;

    // Stop any in-progress TTS before starting a new turn.
    unawaited(ref.read(ttsProvider.notifier).stop());

    // ── 1. Append user message ──────────────────────────────────────────────
    const uuid = Uuid();
    final userMsg = ChatMessage(
      id: uuid.v4(),
      role: ChatRole.user,
      text: trimmed,
      isStreaming: false,
      timestamp: DateTime.now(),
    );
    ref.read(chatMessagesProvider.notifier).state = [
      ...ref.read(chatMessagesProvider),
      userMsg,
    ];

    // ── 2. Append streaming placeholder for the AI reply ────────────────────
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

    // Local helper — updates the placeholder in-place without rebuilding the
    // whole list from scratch.
    void replacePlaceholder(String value, {required bool isStreaming}) {
      final current = ref.read(chatMessagesProvider);
      final idx = current.indexWhere((m) => m.id == placeholderId);
      if (idx < 0) return;
      final updated = List<ChatMessage>.from(current);
      updated[idx] =
          updated[idx].copyWith(text: value, isStreaming: isStreaming);
      ref.read(chatMessagesProvider.notifier).state = updated;
    }

    try {
      // ── 3. Fetch live context (location + device status + weather) ─────────
      await Future.wait([
        ref.read(locationNotifierProvider.notifier).fetch(),
        ref.read(deviceStatusNotifierProvider.notifier).fetch(),
      ]);

      final location = ref.read(locationNotifierProvider).valueOrNull;
      final status = ref.read(deviceStatusNotifierProvider).valueOrNull;

      if (location == null) {
        replacePlaceholder(
          'Location unavailable — cannot reach the AI backend.',
          isStreaming: false,
        );
        return;
      }
      if (status == null) {
        replacePlaceholder(
          'Device status unavailable — cannot reach the AI backend.',
          isStreaming: false,
        );
        return;
      }

      final weather = await ref
          .read(weatherNotifierProvider.notifier)
          .fetchWeather(location.latitude, location.longitude);

      // ── 4. POST to the AI backend ──────────────────────────────────────────
      final response =
          await GetIt.instance<AIAgentRepository>().processInteraction(
        text: trimmed,
        modality: modality,
        location: location,
        status: status,
        weather: weather,
      );

      // ── 5. Finalise chat bubble ────────────────────────────────────────────
      replacePlaceholder(response.messageText, isStreaming: false);

      // ── 6. Push map pins if the backend returned any ───────────────────────
      if (response.mapPins.isNotEmpty) {
        ref.read(mapPinsProvider.notifier).state = response.mapPins;
      }

      // ── 7. Speak the response (unless muted) ──────────────────────────────
      final accumulatedText =
          response.ttsText.isNotEmpty ? response.ttsText : response.messageText;
      if (!ref.read(ttsMutedProvider) && accumulatedText.isNotEmpty) {
        ref.read(ttsProvider.notifier).speak(accumulatedText).ignore();
      }

      debugPrint(
        '[AIAgent] ✅ reply=${response.messageText.length}ch '
        'pins=${response.mapPins.length} mode=${response.mode}',
      );
    } catch (e) {
      debugPrint('[AIAgent] ❌ dispatch failed: $e');

      // Surface a user-friendly message; distinguish quota errors from
      // generic failures.
      final errorText = e.toString();
      String errorMessage;
      if (errorText.contains('429') ||
          errorText.contains('RESOURCE_EXHAUSTED') ||
          errorText.contains('quota')) {
        errorMessage =
            'AI usage limit reached. Please wait a moment and try again.';
      } else {
        errorMessage = 'Sorry, something went wrong. Try again.';
      }

      replacePlaceholder(errorMessage, isStreaming: false);
    }
  }
}
