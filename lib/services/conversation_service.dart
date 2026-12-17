import '../models/conversation_model.dart';
import '../models/message.dart';
import 'api_client.dart';

class ConversationService {
  final _api = ApiClient.instance;

  Future<List<ConversationModel>> getConversations() async {
    final res  = await _api.get('/api/chat/conversations/');
    final data = ApiClient.decode(res) as List;
    return data
        .map((e) => ConversationModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<List<Message>> getMessages(int conversationId) async {
    final res  = await _api.get('/api/chat/conversations/$conversationId/');
    final data = ApiClient.decode(res) as Map<String, dynamic>;
    final msgs = (data['messages'] as List?) ?? const [];
    return msgs.map((m) {
      final map = m as Map<String, dynamic>;
      return Message(
        text: map['text'] as String? ?? '',
        role: map['role'] == 'user' ? MessageRole.user : MessageRole.assistant,
        sources: (map['fuentes'] as List?)?.map((e) => e.toString()).toList() ??
            const [],
        timestamp: DateTime.tryParse(map['created_at'] as String? ?? '')?.toLocal(),
      );
    }).toList();
  }

  /// Lanza [ApiException] si el servidor no la eliminó.
  Future<void> deleteConversation(int id) async {
    final res = await _api.delete('/api/chat/conversations/$id/');
    // 404: ya no existía; para el usuario el resultado es el mismo
    ApiClient.decode(res, ok: const {204, 404});
  }
}
