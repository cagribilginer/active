import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:active/features/main_companion/domain/models/chat_message.dart';

/// Controls whether the map overlay is shown.
final mapVisibleProvider = StateProvider<bool>((ref) => false);

/// Controls whether the AR session is running.
final arActiveProvider = StateProvider<bool>((ref) => false);

/// Ordered chat message list. Newest message is last.
final chatMessagesProvider =
    StateProvider<List<ChatMessage>>((ref) => const []);

/// Whether the TTS speaker is muted. Defaults to unmuted.
final ttsMutedProvider = StateProvider<bool>((ref) => false);
