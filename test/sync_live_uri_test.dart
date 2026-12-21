import 'package:flutter_test/flutter_test.dart';
import 'package:openkey/src/core/services/sync_live_uri.dart';

void main() {
  test('maps http API roots to ws /sync/live', () {
    expect(
      syncLiveWebSocketUri('http://localhost:8000').toString(),
      'ws://localhost:8000/sync/live',
    );
    expect(
      syncLiveWebSocketUri('https://vault.example/api/').toString(),
      'wss://vault.example/api/sync/live',
    );
  });
}
