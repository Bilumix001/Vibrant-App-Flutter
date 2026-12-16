// ════════════════════════════════════════════════════════
// lib/services/destination_service.dart
// ════════════════════════════════════════════════════════

import '../models/destination_model.dart';
import 'api_client.dart';

class DestinationService {
  final _api = ApiClient.instance;

  Future<List<DestinationModel>> getDestinations() async {
    final res  = await _api.get('/api/destinations/');
    final data = ApiClient.decode(res) as List;
    return data
        .map((json) => DestinationModel.fromJson(json as Map<String, dynamic>))
        .toList();
  }
}
