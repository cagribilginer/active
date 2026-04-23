import 'package:active/features/companion/data/datasources/companion_remote_datasource.dart';
import 'package:active/features/companion/domain/entities/companion_response_entity.dart';
import 'package:active/features/companion/domain/entities/user_context_entity.dart';
import 'package:active/features/companion/domain/repositories/companion_repository.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

class CompanionRepositoryImpl implements CompanionRepository {
  final CompanionRemoteDataSource remoteDataSource;
  final _uuid = const Uuid();

  final List<CompanionResponseEntity> _conversationHistory = [];

  CompanionRepositoryImpl({
    required this.remoteDataSource,
  });

  @override
  Future<CompanionResponseEntity> getCompanionResponse({
    required String userMessage,
    required UserContextEntity context,
  }) async {
    final startTime = DateTime.now();

    try {
      final response = await remoteDataSource.sendChatMessage(
        userMessage,
        context: {
          'user_id': context.userId,
          'location':
              '${context.currentLocation.latitude}, ${context.currentLocation.longitude}',
          'fatigue_level': context.fatigueLevel.toString(),
          'travel_duration_minutes': context.travelDuration.inMinutes,
          'step_count': context.stepCount,
          'heart_rate': context.heartRate,
          'current_activity': context.currentActivity,
          'preferred_tone': context.preferredTone,
          'additional_metadata': context.additionalMetadata,
        },
      );

      final responseTime = DateTime.now().difference(startTime);

      final companionResponse = CompanionResponseEntity(
        id: _uuid.v4(),
        messageText:
            response['response'] ?? 'I\'m sorry, I couldn\'t generate a response.',
        contextMetadata: {
          'user_context': {
            'location':
                '${context.currentLocation.latitude}, ${context.currentLocation.longitude}',
            'fatigue_level': context.fatigueLevel.toString(),
            'travel_duration': context.travelDuration.inMinutes,
          },
        },
        confidenceScore: 0.8,
        responseTime: responseTime,
        timestamp: DateTime.now(),
      );

      _conversationHistory.add(companionResponse);
      return companionResponse;
    } catch (e) {
      final responseTime = DateTime.now().difference(startTime);
      return CompanionResponseEntity(
        id: _uuid.v4(),
        messageText:
            'Sorry, I\'m having trouble connecting to the AI service. Please try again later.',
        contextMetadata: {'error': e.toString()},
        responseTime: responseTime,
        timestamp: DateTime.now(),
      );
    }
  }

  @override
  Stream<String> getCompanionResponseStream({
    required String userMessage,
    required UserContextEntity context,
  }) async* {
    yield* remoteDataSource.sendChatMessageStream(
      userMessage,
      context: {
        'user_id': context.userId,
        'location':
            '${context.currentLocation.latitude}, ${context.currentLocation.longitude}',
        'fatigue_level': context.fatigueLevel.toString(),
        'travel_duration_minutes': context.travelDuration.inMinutes,
        'step_count': context.stepCount,
        'heart_rate': context.heartRate,
        'current_activity': context.currentActivity,
      },
    );
  }

  @override
  Future<void> updateContext(UserContextEntity context) async {
    debugPrint('Context updated: ${context.userId} at ${context.currentLocation}');
  }

  @override
  Future<Map<String, dynamic>> analyzeUserState(UserContextEntity context) async {
    final analysis = {
      'fatigue_level': context.fatigueLevel.toString(),
      'travel_duration_minutes': context.travelDuration.inMinutes,
      'step_count': context.stepCount,
      'heart_rate': context.heartRate,
      'recommendations': _generateRecommendations(context),
    };

    return analysis;
  }

  @override
  Future<List<String>> queryKnowledgeBase({
    required String query,
    required double latitude,
    required double longitude,
  }) async {
    return [
      'Based on your location, here are some nearby attractions.',
      'Consider the weather when planning your activities.',
      'Check local transportation options.',
    ];
  }

  @override
  Future<List<String>> generateJourneySuggestions({
    required double currentLat,
    required double currentLng,
    required UserContextEntity userContext,
  }) async {
    return [
      'Visit the nearby museum',
      'Try local cuisine at a restaurant',
      'Take a walk in the park',
    ];
  }

  @override
  Stream<List<CompanionResponseEntity>> getConversationHistory() async* {
    yield _conversationHistory;
  }

  @override
  Future<void> resetConversation() async {
    _conversationHistory.clear();
  }

  List<String> _generateRecommendations(UserContextEntity context) {
    final recommendations = <String>[];

    if (context.stepCount > 10000) {
      recommendations.add('You\'ve been active! Great job!');
    }

    if (context.travelDuration.inHours > 4) {
      recommendations.add('You\'ve been traveling for a while');
      recommendations.add('Consider finding accommodation');
    }

    return recommendations;
  }
}