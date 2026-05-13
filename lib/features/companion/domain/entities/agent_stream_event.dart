import 'package:active/features/companion/domain/entities/companion_response_entity.dart';

sealed class AgentStreamEvent {
  const AgentStreamEvent();
}

class AgentStreamStart extends AgentStreamEvent {
  const AgentStreamStart({
    required this.requestId,
    required this.mode,
    this.voice,
    this.performancePrompt,
  });

  final String requestId;
  final String mode;
  final String? voice;
  final String? performancePrompt;
}

class AgentStreamUsingTool extends AgentStreamEvent {
  const AgentStreamUsingTool({required this.name, this.mode});

  final String name;
  final String? mode;
}

class AgentStreamSegment extends AgentStreamEvent {
  const AgentStreamSegment({
    required this.index,
    required this.replyText,
    required this.ttsText,
    required this.isFinalSegment,
  });

  final int index;
  final String replyText;
  final String ttsText;
  final bool isFinalSegment;
}

class AgentStreamMetadata extends AgentStreamEvent {
  const AgentStreamMetadata(this.response);

  final CompanionResponseEntity response;
}

class AgentStreamSuppress extends AgentStreamEvent {
  const AgentStreamSuppress({required this.requestId});

  final String requestId;
}

class AgentStreamError extends AgentStreamEvent {
  const AgentStreamError({required this.message, this.requestId});

  final String message;
  final String? requestId;
}

class AgentStreamDone extends AgentStreamEvent {
  const AgentStreamDone({required this.requestId});

  final String requestId;
}
