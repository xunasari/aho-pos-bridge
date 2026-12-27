import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../config/test_environment.dart';

class LocalRealtimeService {
  LocalRealtimeService();

  static const _connectionTimeout = Duration(seconds: 10);
  static const _reconnectDelays = [
    Duration(seconds: 2),
    Duration(seconds: 5),
    Duration(seconds: 10),
  ];

  final _tableChangesController = StreamController<void>.broadcast();

  WebSocket? _socket;
  Timer? _reconnectTimer;
  var _isConnecting = false;
  var _isDisposed = false;
  var _reconnectAttempt = 0;

  Stream<void> get tableChanges => _tableChangesController.stream;

  void start() {
    _connect();
  }

  Future<void> _connect() async {
    if (_isDisposed || _isConnecting || _socket != null) return;

    _isConnecting = true;

    try {
      final socket = await WebSocket.connect(
        TestEnvironment.localWebSocketUri().toString(),
      ).timeout(_connectionTimeout);

      if (_isDisposed) {
        await socket.close();
        return;
      }

      _socket = socket;
      _reconnectAttempt = 0;
      _tableChangesController.add(null);

      socket.listen(
        _handleMessage,
        onDone: () => _handleDisconnected(socket),
        onError: (_, __) => _handleDisconnected(socket),
        cancelOnError: false,
      );
    } catch (_) {
      _scheduleReconnect();
    } finally {
      _isConnecting = false;
    }
  }

  void _handleMessage(dynamic data) {
    if (data is! String) return;

    try {
      final message = jsonDecode(data);

      if (message is Map && message['type'] == 'tables.changed') {
        _tableChangesController.add(null);
      }
    } on FormatException {
      // Ignore malformed messages so realtime never interrupts normal API use.
    }
  }

  void _handleDisconnected(WebSocket socket) {
    if (_socket != socket) return;

    _socket = null;
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (_isDisposed || _reconnectTimer?.isActive == true) return;

    final delay = _reconnectDelays[
        _reconnectAttempt.clamp(0, _reconnectDelays.length - 1)] as Duration;
    _reconnectAttempt += 1;
    _reconnectTimer = Timer(delay, _connect);
  }

  Future<void> dispose() async {
    _isDisposed = true;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;

    final socket = _socket;
    _socket = null;
    await socket?.close();
    await _tableChangesController.close();
  }
}
