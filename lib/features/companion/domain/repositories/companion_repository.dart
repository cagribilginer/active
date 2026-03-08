import 'package:active/features/companion/domain/entities/companion_response_entity.dart';
import 'package:active/features/companion/domain/entities/user_context_entity.dart';

/// Abstract repository for AI companion operations following the Repository Pattern
abstract class CompanionRepository {
  /// Get adaptive companion response based on user context
  /// Integrates GPT-4o reasoning with LangChain RAG pipeline
  Future<CompanionResponseEntity> getCompanionResponse({
    required String userMessage,
    required UserContextEntity context,
  });

  /// Update conversation context with user state (fatigue, location, etc.)
  Future<void> updateContext(UserContextEntity context);

  /// Analyze user state for adaptive tone and detail level
  /// Returns recommendations for UI density and response style
  Future<Map<String, dynamic>> analyzeUserState(UserContextEntity context);

  /// Query RAG knowledge base for travel-related information
  Future<List<String>> queryKnowledgeBase({
    required String query,
    required double latitude,
    required double longitude,
  });

  /// Generate context-aware journey suggestions
  Future<List<String>> generateJourneySuggestions({
    required double currentLat,
    required double currentLng,
    required UserContextEntity userContext,
  });

  /// Stream conversation history
  Stream<List<CompanionResponseEntity>> getConversationHistory();

  /// Clear conversation context (new trip or reset)
  Future<void> resetConversation();
}
