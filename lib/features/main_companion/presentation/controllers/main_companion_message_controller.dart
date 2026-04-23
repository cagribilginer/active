import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:get_it/get_it.dart';
import 'package:uuid/uuid.dart';

import 'package:active/features/ar_experience/domain/entities/geospatial_location_entity.dart';
import 'package:active/features/companion/domain/entities/user_context_entity.dart';
import 'package:active/features/companion/presentation/controllers/companion_provider.dart';
import 'package:active/features/main_companion/domain/models/chat_message.dart';
import 'package:active/features/main_companion/presentation/controllers/main_companion_providers.dart';
import 'package:active/features/user_profile/domain/repositories/user_profile_repository.dart';
import 'package:active/features/voice/data/services/tts_service.dart';

class MainCompanionMessageController {
  const MainCompanionMessageController._();

  static Future<void> sendMessage({
    required WidgetRef ref,
    required String text,
    GeospatialLocationEntity? location,
  }) async {
    if (text.trim().isEmpty) return;

    unawaited(GetIt.instance<TtsService>().stop());

    final userMsg = ChatMessage(
      id: const Uuid().v4(),
      role: ChatRole.user,
      text: text,
      isStreaming: false,
      timestamp: DateTime.now(),
    );
    ref.read(chatMessagesProvider.notifier).state = [
      ...ref.read(chatMessagesProvider),
      userMsg,
    ];

    final aiMsg = ChatMessage(
      id: const Uuid().v4(),
      role: ChatRole.assistant,
      text: '',
      isStreaming: true,
      timestamp: DateTime.now(),
    );
    ref.read(chatMessagesProvider.notifier).state = [
      ...ref.read(chatMessagesProvider),
      aiMsg,
    ];

    final currentLocation = location ??
        GeospatialLocationEntity(
          latitude: 0.0,
          longitude: 0.0,
          altitude: 10.0,
          accuracy: 5.0,
          timestamp: DateTime.now(),
        );

    final context = UserContextEntity(
      userId: 'user123',
      currentLocation: currentLocation,
      fatigueLevel: FatigueLevel.lowFatigue,
      stepCount: 5000,
      heartRate: 70,
      travelDuration: const Duration(hours: 2),
      currentActivity: 'exploring',
      timestamp: DateTime.now(),
      preferredTone: 'concise',
      additionalMetadata: {
        'location_is_mock': location == null,
      },
    );

    try {
      var accumulatedText = '';

      await for (final chunk in ref
          .read(companionRepositoryProvider)
          .getCompanionResponseStream(
            userMessage: text,
            context: context,
          )) {
        accumulatedText += chunk;

        final current = ref.read(chatMessagesProvider);
        final updated = List<ChatMessage>.from(current);
        if (updated.isEmpty) return;
        updated[updated.length - 1] =
            updated.last.copyWith(text: accumulatedText);
        ref.read(chatMessagesProvider.notifier).state = updated;
      }

      final current = ref.read(chatMessagesProvider);
      if (current.isNotEmpty) {
        final updated = List<ChatMessage>.from(current);
        updated[updated.length - 1] =
            updated.last.copyWith(isStreaming: false);
        ref.read(chatMessagesProvider.notifier).state = updated;
      }

      if (!ref.read(ttsMutedProvider)) {
        unawaited(GetIt.instance<TtsService>().speak(accumulatedText));
      }
    } catch (e) {
      final current = ref.read(chatMessagesProvider);
      if (current.isNotEmpty &&
          current.last.role == ChatRole.assistant &&
          current.last.isStreaming) {
        final updated = List<ChatMessage>.from(current);

        final errorText = e.toString();
        var userMessage = 'Sorry, something went wrong. Try again.';

        if (errorText.contains('429') ||
            errorText.contains('RESOURCE_EXHAUSTED') ||
            errorText.contains('quota')) {
          userMessage =
              'AI usage limit reached. Please wait a moment and try again.';
        }

        updated[updated.length - 1] = updated.last.copyWith(
          text: userMessage,
          isStreaming: false,
        );

        ref.read(chatMessagesProvider.notifier).state = updated;
      }
    }
  }
}