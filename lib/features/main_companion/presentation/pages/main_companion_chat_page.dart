import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:get_it/get_it.dart';
import 'package:uuid/uuid.dart';

import 'package:active/features/ar_experience/domain/entities/geospatial_location_entity.dart';
import 'package:active/features/companion/domain/entities/user_context_entity.dart';
import 'package:active/features/companion/presentation/controllers/companion_provider.dart';
import 'package:active/features/main_companion/domain/models/chat_message.dart';
import 'package:active/features/main_companion/presentation/controllers/main_companion_providers.dart';
import 'package:active/features/main_companion/presentation/widgets/chat_message_list.dart';
import 'package:active/features/main_companion/presentation/widgets/companion_input_bar.dart';
import 'package:active/features/user_profile/domain/repositories/user_profile_repository.dart';
import 'package:active/features/voice/data/services/tts_service.dart';
import 'package:active/features/voice/presentation/controllers/voice_provider.dart';

class MainCompanionChatPage extends ConsumerStatefulWidget {
  const MainCompanionChatPage({super.key});

  @override
  ConsumerState<MainCompanionChatPage> createState() =>
      _MainCompanionChatPageState();
}

class _MainCompanionChatPageState extends ConsumerState<MainCompanionChatPage> {
  final TextEditingController _inputController = TextEditingController();
  Timer? _autoSendTimer;

  late final dynamic _voiceNotifier;

  @override
  void initState() {
    super.initState();
    _voiceNotifier = ref.read(voiceControllerNotifierProvider.notifier);
  }

  @override
  void dispose() {
    _voiceNotifier.reset();
    _autoSendTimer?.cancel();
    _inputController.dispose();
    super.dispose();
  }

  Future<void> _handleSend(String text) async {
    if (text.trim().isEmpty) return;

    FocusManager.instance.primaryFocus?.unfocus();
    unawaited(GetIt.instance<TtsService>().stop());
    _inputController.clear();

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

    final mockContext = UserContextEntity(
      userId: 'user123',
      currentLocation: GeospatialLocationEntity(
        latitude: 0.0,
        longitude: 0.0,
        altitude: 10.0,
        accuracy: 5.0,
        timestamp: DateTime.now(),
      ),
      fatigueLevel: FatigueLevel.lowFatigue,
      stepCount: 5000,
      heartRate: 70,
      travelDuration: const Duration(hours: 2),
      currentActivity: 'exploring',
      timestamp: DateTime.now(),
      preferredTone: 'concise',
      additionalMetadata: const {'location_is_mock': true},
    );

    try {
      var accumulatedText = '';

      await for (final chunk in ref
          .read(companionRepositoryProvider)
          .getCompanionResponseStream(
            userMessage: text,
            context: mockContext,
          )) {
        if (!mounted) return;
        accumulatedText += chunk;

        final current = ref.read(chatMessagesProvider);
        final updated = List<ChatMessage>.from(current);
        updated[updated.length - 1] =
            updated.last.copyWith(text: accumulatedText);
        ref.read(chatMessagesProvider.notifier).state = updated;
      }

      if (mounted) {
        final current = ref.read(chatMessagesProvider);
        final updated = List<ChatMessage>.from(current);
        updated[updated.length - 1] =
            updated.last.copyWith(isStreaming: false);
        ref.read(chatMessagesProvider.notifier).state = updated;

        if (!ref.read(ttsMutedProvider)) {
          unawaited(GetIt.instance<TtsService>().speak(accumulatedText));
        }
      }
    } catch (e) {
      if (mounted) {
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

  @override
  Widget build(BuildContext context) {
    ref.listen<VoiceState>(voiceControllerNotifierProvider, (_, next) {
      if (next is VoiceStateTranscribed) {
        _inputController.text = next.transcript.text;
        _inputController.selection = TextSelection.fromPosition(
          TextPosition(offset: _inputController.text.length),
        );
        _voiceNotifier.reset();

        _autoSendTimer?.cancel();
        _autoSendTimer = Timer(const Duration(milliseconds: 500), () {
          if (mounted) _handleSend(_inputController.text.trim());
        });
      }
    });

    return Scaffold(
      appBar: AppBar(
        title: const Text('Companion Chat'),
      ),
      body: Column(
        children: [
          Expanded(
            child: Container(
              color: const Color(0xFF0A0A1A),
              child: const ChatMessageList(),
            ),
          ),
          SafeArea(
            top: false,
            child: CompanionInputBar(
              controller: _inputController,
              onSend: _handleSend,
            ),
          ),
        ],
      ),
    );
  }
}