import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

enum RelayConnectionState { disconnected, connecting, connected, reconnecting }

class RelayService {
  final StreamController<Map<String, dynamic>> _events =
      StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<RelayConnectionState> _states =
      StreamController<RelayConnectionState>.broadcast();

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _subscription;
  Timer? _reconnectTimer;
  Timer? _pingTimer;
  String? _baseUrl;
  String? _token;
  int _attempt = 0;
  bool _manualClose = false;
  bool _disposed = false;
  RelayConnectionState _state = RelayConnectionState.disconnected;

  Stream<Map<String, dynamic>> get events => _events.stream;
  Stream<RelayConnectionState> get states => _states.stream;
  RelayConnectionState get state => _state;
  bool get isConnected => _state == RelayConnectionState.connected;

  Future<void> connect({required String baseUrl, required String token}) async {
    if (_disposed) {
      return;
    }
    if (_state == RelayConnectionState.connected &&
        _baseUrl == baseUrl &&
        _token == token) {
      return;
    }
    _baseUrl = baseUrl;
    _token = token;
    _manualClose = false;
    _attempt = 0;
    await _closeSocket();
    await _open();
  }

  bool send(Map<String, dynamic> message) {
    final channel = _channel;
    if (channel == null || _state != RelayConnectionState.connected) {
      return false;
    }
    try {
      channel.sink.add(jsonEncode(message));
      return true;
    } catch (error) {
      debugPrint('Invio WebSocket fallito: $error');
      return false;
    }
  }

  Future<void> close() async {
    _manualClose = true;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    await _closeSocket();
    _setState(RelayConnectionState.disconnected);
  }

  Future<void> dispose() async {
    _disposed = true;
    await close();
    await _events.close();
    await _states.close();
  }

  Future<void> _open() async {
    if (_disposed || _manualClose) {
      return;
    }
    final baseUrl = _baseUrl;
    final token = _token;
    if (baseUrl == null || token == null) {
      return;
    }
    _setState(
      _attempt == 0 ? RelayConnectionState.connecting : RelayConnectionState.reconnecting,
    );
    try {
      final channel = WebSocketChannel.connect(_wsUri(baseUrl));
      _channel = channel;
      await channel.ready.timeout(const Duration(seconds: 12));
      _subscription = channel.stream.listen(
        _onData,
        onError: _onSocketError,
        onDone: _onSocketDone,
        cancelOnError: false,
      );
      channel.sink.add(jsonEncode({'type': 'auth', 'token': token}));
      _attempt = 0;
      _setState(RelayConnectionState.connected);
      _pingTimer?.cancel();
      _pingTimer = Timer.periodic(const Duration(seconds: 20), (_) {
        send({'type': 'ping', 'at': DateTime.now().millisecondsSinceEpoch});
      });
    } catch (error) {
      debugPrint('Connessione relay fallita: $error');
      await _closeSocket();
      _scheduleReconnect();
    }
  }

  void _onData(dynamic data) {
    if (data is! String) {
      return;
    }
    try {
      final decoded = jsonDecode(data);
      if (decoded is Map<String, dynamic>) {
        _events.add(decoded);
      }
    } catch (error) {
      debugPrint('Evento WebSocket non valido: $error');
    }
  }

  void _onSocketError(Object error, [StackTrace? stackTrace]) {
    debugPrint('WebSocket errore: $error');
    _events.add({'type': '__socket_error', 'message': error.toString()});
    unawaited(_closeSocket().then((_) => _scheduleReconnect()));
  }

  void _onSocketDone() {
    unawaited(_closeSocket().then((_) {
      if (!_manualClose && !_disposed) {
        _scheduleReconnect();
      }
    }));
  }

  void _scheduleReconnect() {
    if (_manualClose || _disposed) {
      _setState(RelayConnectionState.disconnected);
      return;
    }
    if (_reconnectTimer?.isActive ?? false) {
      return;
    }
    _attempt += 1;
    final seconds = min(30, 1 << min(_attempt, 5));
    _setState(RelayConnectionState.reconnecting);
    _reconnectTimer = Timer(Duration(seconds: seconds), () {
      if (!_manualClose && !_disposed) {
        unawaited(_open());
      }
    });
  }

  Future<void> _closeSocket() async {
    _pingTimer?.cancel();
    _pingTimer = null;
    final subscription = _subscription;
    _subscription = null;
    if (subscription != null) {
      await subscription.cancel();
    }
    final channel = _channel;
    _channel = null;
    if (channel != null) {
      try {
        await channel.sink.close();
      } catch (_) {
        /* already closed */
      }
    }
  }

  void _setState(RelayConnectionState next) {
    if (_state == next) {
      return;
    }
    _state = next;
    if (!_states.isClosed) {
      _states.add(next);
    }
  }

  Uri _wsUri(String baseUrl) {
    final uri = Uri.parse(baseUrl);
    var path = uri.path;
    if (path.endsWith('/')) {
      path = path.substring(0, path.length - 1);
    }
    return uri.replace(
      scheme: uri.scheme == 'https' ? 'wss' : 'ws',
      path: '$path/ws',
      query: '',
    );
  }
}
