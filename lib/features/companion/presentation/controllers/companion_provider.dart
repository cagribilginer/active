import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:active/features/companion/domain/repositories/companion_repository.dart';
import 'package:active/features/companion/domain/entities/companion_response_entity.dart';
import 'package:active/features/companion/domain/entities/user_context_entity.dart';
import 'package:active/core/di/service_locator.dart';

/// Provider for CompanionRepository
final companionRepositoryProvider = Provider<CompanionRepository>((ref) {
  return getIt<CompanionRepository>();
});

/// StateNotifier for managing AI Companion conversation state
class CompanionStateNotifier extends StateNotifier<CompanionState> {
  final CompanionRepository _repository;

  CompanionStateNotifier(this._repository)
      : super(const CompanionState.initial());

  /// Get AI companion response
  Future<void> getCompanionResponse({
    required String userMessage,
    required UserContextEntity context,
  }) async {
    state = const CompanionState.loading();
    try {
      final response = await _repository.getCompanionResponse(
        userMessage: userMessage,
        context: context,
      );
      state = CompanionState.responseReceived(response: response);
    } catch (e) {
      state = CompanionState.error(message: e.toString());
    }
  }

  /// Update conversation context
  Future<void> updateContext(UserContextEntity context) async {
    try {
      await _repository.updateContext(context);
    } catch (e) {
      state = CompanionState.error(message: e.toString());
    }
  }

  /// Analyze user state for adaptive tone
  Future<void> analyzeUserState(UserContextEntity context) async {
    try {
      final analysis = await _repository.analyzeUserState(context);
      state = CompanionState.stateAnalyzed(analysis: analysis);
    } catch (e) {
      state = CompanionState.error(message: e.toString());
    }
  }

  /// Reset conversation
  Future<void> resetConversation() async {
    await _repository.resetConversation();
    state = const CompanionState.initial();
  }
}

/// Companion State
sealed class CompanionState {
  const CompanionState();

  const factory CompanionState.initial() = _Initial;
  const factory CompanionState.loading() = _Loading;
  const factory CompanionState.responseReceived({
    required CompanionResponseEntity response,
  }) = _ResponseReceived;
  const factory CompanionState.stateAnalyzed({
    required Map<String, dynamic> analysis,
  }) = _StateAnalyzed;
  const factory CompanionState.error({required String message}) = _Error;
}

class _Initial extends CompanionState {
  const _Initial();
}

class _Loading extends CompanionState {
  const _Loading();
}

class _ResponseReceived extends CompanionState {
  final CompanionResponseEntity response;
  const _ResponseReceived({required this.response});
}

class _StateAnalyzed extends CompanionState {
  final Map<String, dynamic> analysis;
  const _StateAnalyzed({required this.analysis});
}

class _Error extends CompanionState {
  final String message;
  const _Error({required this.message});
}

/// Provider for CompanionStateNotifier
final companionNotifierProvider =
    StateNotifierProvider<CompanionStateNotifier, CompanionState>(
  (ref) => CompanionStateNotifier(ref.watch(companionRepositoryProvider)),
);

/// Provider for streaming conversation history
final conversationHistoryProvider =
    StreamProvider<List<CompanionResponseEntity>>((ref) {
  final repo = ref.watch(companionRepositoryProvider);
  return repo.getConversationHistory();
});
