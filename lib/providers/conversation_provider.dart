import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/conversation_model.dart';
import '../services/api_client.dart';
import '../services/conversation_service.dart';

class ConversationState {
  final List<ConversationModel> conversations;
  final bool isLoading;
  final String? error;

  const ConversationState({
    this.conversations = const [],
    this.isLoading     = false,
    this.error,
  });

  ConversationState copyWith({
    List<ConversationModel>? conversations,
    bool? isLoading,
    Object? error = _keep,
  }) => ConversationState(
        conversations: conversations ?? this.conversations,
        isLoading:     isLoading     ?? this.isLoading,
        error:         error == _keep ? this.error : error as String?,
      );
}

const _keep = Object();

class ConversationNotifier extends StateNotifier<ConversationState> {
  final _service = ConversationService();

  ConversationNotifier() : super(const ConversationState());

  Future<void> load() async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final list = await _service.getConversations();
      if (!mounted) return;
      state = state.copyWith(conversations: list, isLoading: false);
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(
        isLoading: false,
        error: e is ApiException ? e.message : e.toString(),
      );
    }
  }

  /// Elimina en el servidor y, solo si funcionó, la quita de la lista.
  /// Devuelve el mensaje de error o null si se eliminó.
  Future<String?> delete(int id) async {
    try {
      await _service.deleteConversation(id);
    } catch (e) {
      return e is ApiException ? e.message : e.toString();
    }
    if (mounted) {
      state = state.copyWith(
        conversations: state.conversations.where((c) => c.id != id).toList(),
      );
    }
    return null;
  }
}

final conversationProvider =
    StateNotifierProvider<ConversationNotifier, ConversationState>(
  (ref) => ConversationNotifier(),
);
