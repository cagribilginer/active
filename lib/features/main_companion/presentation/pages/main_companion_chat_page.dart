import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:active/features/main_companion/presentation/controllers/main_companion_message_controller.dart';
import 'package:active/features/main_companion/presentation/widgets/chat_message_list.dart';
import 'package:active/features/main_companion/presentation/widgets/companion_input_bar.dart';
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
    _inputController.clear();
    await MainCompanionMessageController.sendMessage(
      ref: ref,
      text: text,
    );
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