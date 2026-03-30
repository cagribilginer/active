import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:active/core/theme/app_colors.dart';
import 'package:active/core/theme/text_styles.dart';
import 'package:active/features/companion/presentation/controllers/companion_provider.dart';
import 'package:active/features/companion/domain/entities/user_context_entity.dart';
import 'package:active/features/user_profile/domain/repositories/user_profile_repository.dart';
import 'package:active/features/ar_experience/domain/entities/geospatial_location_entity.dart';

class CompanionChatPage extends ConsumerStatefulWidget {
  const CompanionChatPage({super.key});

  @override
  ConsumerState<CompanionChatPage> createState() => _CompanionChatPageState();
}

class _CompanionChatPageState extends ConsumerState<CompanionChatPage> {
  final TextEditingController _messageController = TextEditingController();
  bool _isSending = false;

  final List<_ChatMessage> _messages = [
    _ChatMessage(
      text: 'Hello! I\'m your AI travel companion. How can I help you explore today? 🌍',
      isUser: false,
      timestamp: DateTime.now().subtract(const Duration(minutes: 2)),
    ),
  ];

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _sendMessage() async {
    final trimmed = _messageController.text.trim();
    if (trimmed.isEmpty || _isSending) return;

    final userMessage = trimmed;
    _messageController.clear();

    setState(() {
      _isSending = true;

      _messages.add(_ChatMessage(
        text: userMessage,
        isUser: true,
        timestamp: DateTime.now(),
      ));

      _messages.add(_ChatMessage(
        text: '',
        isUser: false,
        timestamp: DateTime.now(),
        isStreaming: true,
      ));
    });

    final aiMessageIndex = _messages.length - 1;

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
      additionalMetadata: {
        'location_is_mock': true,
      },
    );

    try {
      final repository = ref.read(companionRepositoryProvider);

      await for (final chunk in repository.getCompanionResponseStream(
        userMessage: userMessage,
        context: mockContext,
      )) {
        if (!mounted) return;

        setState(() {
          final current = _messages[aiMessageIndex];
          _messages[aiMessageIndex] = current.copyWith(
            text: current.text + chunk,
          );
        });
      }

      if (!mounted) return;

      setState(() {
        _messages[aiMessageIndex] = _messages[aiMessageIndex].copyWith(
          isStreaming: false,
          timestamp: DateTime.now(),
        );
        _isSending = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _messages[aiMessageIndex] = _messages[aiMessageIndex].copyWith(
          text: 'Sorry, I encountered an error: $e',
          isStreaming: false,
          timestamp: DateTime.now(),
        );
        _isSending = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Travel Companion'),
            SizedBox(height: 2),
            Text(
              'AI-Powered Assistant',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w400),
            ),
          ],
        ),
        elevation: 0,
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              reverse: true,
              padding: const EdgeInsets.all(16),
              itemCount: _messages.length,
              itemBuilder: (context, index) {
                final message = _messages[_messages.length - 1 - index];
                return _buildChatBubble(message);
              },
            ),
          ),
          Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(
                top: BorderSide(color: AppColors.border),
              ),
            ),
            padding: const EdgeInsets.all(12),
            child: SafeArea(
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _messageController,
                      decoration: InputDecoration(
                        hintText: _isSending ? 'AI is typing...' : 'Ask me anything...',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                      ),
                      maxLines: 1,
                      onSubmitted: (_) => _sendMessage(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FloatingActionButton(
                    mini: true,
                    onPressed: _isSending ? null : _sendMessage,
                    child: Icon(_isSending ? Icons.hourglass_top : Icons.send),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChatBubble(_ChatMessage message) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Align(
        alignment: message.isUser ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.75,
          ),
          decoration: BoxDecoration(
            color: message.isUser ? AppColors.primary : AppColors.surface,
            borderRadius: BorderRadius.circular(12),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                message.text.isEmpty && message.isStreaming
                    ? '...'
                    : message.text,
                style: TextStyles.body2.copyWith(
                  color: message.isUser ? Colors.white : AppColors.textPrimary,
                ),
              ),
              if (message.isStreaming) ...[
                const SizedBox(height: 6),
                Text(
                  'typing...',
                  style: TextStyles.caption.copyWith(
                    color: AppColors.textSecondary,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ],
              const SizedBox(height: 4),
              Text(
                _formatTime(message.timestamp),
                style: TextStyles.caption.copyWith(
                  color: message.isUser ? Colors.white70 : AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatTime(DateTime timestamp) {
    final hour = timestamp.hour.toString().padLeft(2, '0');
    final minute = timestamp.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }
}

class _ChatMessage {
  final String text;
  final bool isUser;
  final DateTime timestamp;
  final bool isStreaming;

  _ChatMessage({
    required this.text,
    required this.isUser,
    required this.timestamp,
    this.isStreaming = false,
  });

  _ChatMessage copyWith({
    String? text,
    bool? isUser,
    DateTime? timestamp,
    bool? isStreaming,
  }) {
    return _ChatMessage(
      text: text ?? this.text,
      isUser: isUser ?? this.isUser,
      timestamp: timestamp ?? this.timestamp,
      isStreaming: isStreaming ?? this.isStreaming,
    );
  }
}