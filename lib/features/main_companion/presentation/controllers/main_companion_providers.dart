import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:active/features/main_companion/domain/models/chat_message.dart';

/// Controls whether the map overlay is shown.
final mapVisibleProvider = StateProvider<bool>((ref) => false);

/// Controls whether the AR session is running.
final arActiveProvider = StateProvider<bool>((ref) => false);

/// Ordered chat message list. Newest message is last.
final chatMessagesProvider = StateProvider<List<ChatMessage>>(
  (ref) => const [],
);

/// Whether the TTS speaker is muted. Defaults to unmuted.
final ttsMutedProvider = StateProvider<bool>((ref) => false);

/// True when a new AI response has arrived on the Main Companion Screen while
/// the user has not yet opened the Chat page.
///
/// Set to `true` by [_dispatchToAIAgent] on a successful backend response.
/// Cleared to `false` by [_openChatPage] the moment the user navigates to chat.
final hasUnreadResponseProvider = StateProvider<bool>((ref) => false);

/// True while an AI reply request is in-flight for the current chat turn.
///
/// Used to:
/// - Disable sending additional user messages.
/// - Switch the input action from "Send" to "Stop".
final aiResponseInProgressProvider = StateProvider<bool>((ref) => false);
