import 'package:active/features/companion/domain/entities/map_pin_entity.dart';

enum ChatRole { user, assistant }

class ChatMessage {
  final String id;
  final ChatRole role;
  final String text;
  final bool isStreaming;
  final DateTime timestamp;

  /// Places returned by the AI agent for this message — rendered as
  /// place-result cards inside the AI bubble.
  final List<MapPinEntity> mapPins;

  const ChatMessage({
    required this.id,
    required this.role,
    required this.text,
    required this.isStreaming,
    required this.timestamp,
    this.mapPins = const [],
  });

  ChatMessage copyWith({
    String? text,
    bool? isStreaming,
    List<MapPinEntity>? mapPins,
  }) {
    return ChatMessage(
      id: id,
      role: role,
      text: text ?? this.text,
      isStreaming: isStreaming ?? this.isStreaming,
      timestamp: timestamp,
      mapPins: mapPins ?? this.mapPins,
    );
  }
}
