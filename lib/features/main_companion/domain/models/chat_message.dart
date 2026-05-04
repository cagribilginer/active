import 'package:active/features/companion/domain/entities/map_pin_entity.dart';

enum ChatRole { user, assistant }

class ChatMessage {
  final String id;
  final ChatRole role;
  final String text;
  final bool isStreaming;
  final DateTime timestamp;

  /// The `@PlaceName ` mention prefix for user messages, if any.
  /// Used to render the mention in blue without regex parsing.
  final String? mention;

  /// Google Places ID for the mentioned place, if any.
  /// Sent to the backend so it can fetch place details directly.
  final String? placeId;

  /// Places returned by the AI agent for this message — rendered as
  /// place-result cards inside the AI bubble.
  final List<MapPinEntity> mapPins;

  const ChatMessage({
    required this.id,
    required this.role,
    required this.text,
    required this.isStreaming,
    required this.timestamp,
    this.mention,
    this.placeId,
    this.mapPins = const [],
  });

  ChatMessage copyWith({
    String? text,
    bool? isStreaming,
    String? mention,
    String? placeId,
    List<MapPinEntity>? mapPins,
  }) {
    return ChatMessage(
      id: id,
      role: role,
      text: text ?? this.text,
      isStreaming: isStreaming ?? this.isStreaming,
      timestamp: timestamp,
      mention: mention ?? this.mention,
      placeId: placeId ?? this.placeId,
      mapPins: mapPins ?? this.mapPins,
    );
  }
}
