import 'package:active/features/companion/domain/entities/companion_response_entity.dart';
import 'package:active/features/companion/domain/entities/user_context_entity.dart';

abstract class CompanionRepository {
  Future<CompanionResponseEntity> getCompanionResponse({
    required String userMessage,
    required UserContextEntity context,
  });

  Stream<String> getCompanionResponseStream({
    required String userMessage,
    required UserContextEntity context,
  });

  Future<void> updateContext(UserContextEntity context);

  Future<Map<String, dynamic>> analyzeUserState(UserContextEntity context);

  Future<List<String>> queryKnowledgeBase({
    required String query,
    required double latitude,
    required double longitude,
  });

  Future<List<String>> generateJourneySuggestions({
    required double currentLat,
    required double currentLng,
    required UserContextEntity userContext,
  });

  Stream<List<CompanionResponseEntity>> getConversationHistory();

  Future<void> resetConversation();
}