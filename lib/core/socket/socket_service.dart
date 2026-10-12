import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

import '../../app/env.dart';
import '../logging/logger.dart';
import '../storage/token_storage.dart';

final socketServiceProvider = Provider<SocketService>((ref) {
  final service = SocketService(ref.read(tokenStorageProvider));
  ref.onDispose(service.dispose);
  return service;
});

/// One shared socket.io connection to chumme-api, the Flutter side of RN
/// `services/socket/client.ts`.
///
/// Usage from a feature:
/// ```dart
/// final socket = await ref.read(socketServiceProvider).ensureSocket();
/// socket.onConnect((_) => socket.emit('joinRoom', {...})); // rejoin on every (re)connect
/// socket.on('newMessage', handler);
/// // in dispose: socket.off('newMessage', handler);
/// ```
class SocketService {
  SocketService(this._storage);

  final TokenStorage _storage;
  io.Socket? _socket;
  String? _currentToken;
  StreamSubscription<List<ConnectivityResult>>? _network;

  io.Socket? get socket => _socket;

  /// Returns the socket, creating it on first call, WITHOUT waiting for the
  /// handshake. socket.io keeps retrying in the background, so register
  /// listeners right away and drive setup off `onConnect` — a caller that
  /// waits for the first connect and gives up on timeout stays deaf to the
  /// connection that succeeds later.
  ///
  /// Reconnects with the new token if the access token changed since the
  /// socket was made (e.g. after a refresh).
  Future<io.Socket> ensureSocket() async {
    final token = await _storage.readAccessToken();
    if (token == null) Log.warn('[socket] No access token found');

    if (_socket != null && _currentToken != token) {
      Log.info('[socket] Token changed, reconnecting...');
      _socket!
        ..dispose()
        ..destroy();
      _socket = null;
    }

    if (_socket == null) {
      final url = Env.apiBaseUrl;
      Log.info('[socket] Creating new connection to: $url');
      _currentToken = token;

      // Same handshake as RN: the token goes in auth, header and query, because
      // different chumme-api gateways read it from different places.
      final options = io.OptionBuilder()
          .setTransports(['polling', 'websocket'])
          .disableAutoConnect()
          .setAuth(token != null ? {'token': token} : <String, dynamic>{})
          .setExtraHeaders(token != null ? {'Authorization': 'Bearer $token'} : <String, String>{})
          .setQuery(token != null ? {'token': token} : <String, dynamic>{})
          .build();

      final socket = io.io(url, options);
      // Name the target: "timeout" alone can't tell a wrong host from a down one.
      socket.onConnectError((err) => Log.error('[socket] Connection error ($url): $err'));
      socket.connect();
      _socket = socket;
      _watchNetwork();
    } else if (_socket!.disconnected) {
      Log.info('[socket] Reconnecting...');
      _socket!.connect();
    }
    return _socket!;
  }

  /// Like [ensureSocket] but waits for the handshake. Throws on timeout.
  Future<io.Socket> connect({Duration timeout = const Duration(seconds: 20)}) async {
    final socket = await ensureSocket();
    if (socket.connected) return socket;
    final done = Completer<io.Socket>();
    void onConnect(dynamic _) {
      if (!done.isCompleted) done.complete(socket);
    }

    socket.onConnect(onConnect);
    try {
      return await done.future.timeout(timeout);
    } finally {
      socket.off('connect', onConnect);
    }
  }

  /// A dropped network doesn't close the TCP connection, so socket.io only
  /// notices on its heartbeat (up to ~45s). Disconnecting right away fires
  /// `disconnect` so screens can show an offline state; we reconnect when the
  /// network comes back, and each screen's `onConnect` rejoins its rooms.
  void _watchNetwork() {
    if (_network != null) return;
    var wasOnline = true;
    _network = Connectivity().onConnectivityChanged.listen((results) {
      final online = results.any((r) => r != ConnectivityResult.none);
      if (online == wasOnline) return;
      wasOnline = online;
      final socket = _socket;
      if (socket == null) return;
      if (!online) {
        Log.info('[socket] Network lost, disconnecting');
        socket.disconnect();
      } else if (socket.disconnected) {
        Log.info('[socket] Network back, reconnecting');
        socket.connect();
      }
    });
  }

  /// Call on logout so the next user doesn't inherit this connection.
  void disconnect() {
    _socket
      ?..dispose()
      ..destroy();
    _socket = null;
    _currentToken = null;
  }

  void dispose() {
    _network?.cancel();
    _network = null;
    disconnect();
  }
}
