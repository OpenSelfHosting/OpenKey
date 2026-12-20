import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:openkey/src/src.dart';

/// Keeps the unlocked vault aligned with the sync API in near real time.
///
/// Primary path: WebSocket `/sync/live` notifies that ciphertext changed.
/// Fallback: poll `GET /sync/revision` so reverse proxies without WebSocket
/// support still converge. Either signal triggers the existing `POST /sync`.
class SyncLiveService {
  SyncLiveService(this._sync, this._api, this._metadata, this._session, this._db);

  final SyncService _sync;
  final ApiClient _api;
  final VaultMetadataStore _metadata;
  final VaultSession _session;
  final DatabaseManager _db;

  static const _pollInterval = Duration(milliseconds: 1500);
  static const _reconnectDelay = Duration(seconds: 2);
  static const _pingInterval = Duration(seconds: 20);

  bool _wanted = false;
  bool _connecting = false;
  Timer? _pollTimer;
  Timer? _reconnectTimer;
  Timer? _pingTimer;
  WebSocket? _socket;
  StreamSubscription<dynamic>? _socketSub;
  int _seenRevision = 0;

  bool get isRunning => _wanted;

  /// Start watching the server while the vault is unlocked and linked.
  void start() {
    _wanted = true;
    _seenRevision = _metadata.serverRevision;
    _ensurePolling();
    unawaited(_connect());
    unawaited(_pullIfNewer(force: true));
  }

  /// Stop sockets and timers (vault lock / logout).
  Future<void> stop() async {
    _wanted = false;
    _connecting = false;
    _pollTimer?.cancel();
    _pollTimer = null;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _pingTimer?.cancel();
    _pingTimer = null;
    await _socketSub?.cancel();
    _socketSub = null;
    final socket = _socket;
    _socket = null;
    try {
      await socket?.close();
    } catch (_) {}
  }

  /// App returned to foreground — pull immediately and restore the socket.
  void onAppResumed() {
    if (!_wanted) return;
    unawaited(_pullIfNewer(force: true));
    unawaited(_connect());
  }

  void _ensurePolling() {
    _pollTimer ??= Timer.periodic(_pollInterval, (_) {
      unawaited(_pollRevision());
    });
  }

  Future<void> _connect() async {
    if (!_wanted || _connecting) return;
    if (!_canTalkToServer) return;
    if (_socket != null) return;

    _connecting = true;
    try {
      final url = _metadata.serverUrl;
      final token = _metadata.accessToken;
      if (url == null || url.isEmpty || token == null || token.isEmpty) {
        return;
      }
      final socket = await WebSocket.connect(
        syncLiveWebSocketUri(url).toString(),
        headers: {'Authorization': 'Bearer $token'},
      );
      if (!_wanted) {
        await socket.close();
        return;
      }
      _socket = socket;
      _socketSub = socket.listen(
        _onSocketMessage,
        onError: (_) => unawaited(_dropSocket()),
        onDone: () => unawaited(_dropSocket()),
        cancelOnError: true,
      );
      _pingTimer?.cancel();
      _pingTimer = Timer.periodic(_pingInterval, (_) {
        try {
          _socket?.add(jsonEncode({'type': 'ping'}));
        } catch (_) {}
      });
    } catch (_) {
      _scheduleReconnect();
    } finally {
      _connecting = false;
    }
  }

  void _onSocketMessage(dynamic raw) {
    Map<String, dynamic>? message;
    try {
      if (raw is String) {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) message = decoded;
      } else if (raw is Map) {
        message = Map<String, dynamic>.from(raw);
      }
    } catch (_) {
      return;
    }
    if (message == null) return;
    final type = message['type']?.toString();
    if (type == 'pong') return;
    final revision = message['server_revision'];
    if (revision is num) {
      final value = revision.toInt();
      if (value > _seenRevision) {
        _seenRevision = value;
        unawaited(_pullIfNewer());
        return;
      }
    }
    if (type == 'vault') {
      unawaited(_pullIfNewer(force: true));
    }
  }

  Future<void> _dropSocket() async {
    _pingTimer?.cancel();
    _pingTimer = null;
    await _socketSub?.cancel();
    _socketSub = null;
    _socket = null;
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (!_wanted) return;
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(_reconnectDelay, () {
      unawaited(_connect());
    });
  }

  Future<void> _pollRevision() async {
    if (!_canTalkToServer) return;
    try {
      _configureApi();
      final body = await _api.get('/sync/revision');
      final revision = body['server_revision'];
      if (revision is num && revision.toInt() > _metadata.serverRevision) {
        _seenRevision = revision.toInt();
        await _pullIfNewer();
      }
    } catch (_) {
      // Polling is best-effort; the next tick or WebSocket event retries.
    }
  }

  Future<void> _pullIfNewer({bool force = false}) async {
    if (!_canTalkToServer) return;
    if (!force && _metadata.serverRevision >= _seenRevision && _seenRevision > 0) {
      return;
    }
    await _sync.syncNow();
    _seenRevision = _metadata.serverRevision;
  }

  bool get _canTalkToServer {
    if (!_wanted || !_session.isUnlocked || !_db.isOpen) return false;
    final url = _metadata.serverUrl;
    final token = _metadata.accessToken;
    return url != null && url.isNotEmpty && token != null && token.isNotEmpty;
  }

  void _configureApi() {
    final url = _metadata.serverUrl;
    final token = _metadata.accessToken;
    if (url == null || token == null) return;
    _api.configure(baseUrl: url, accessToken: token);
  }
}
