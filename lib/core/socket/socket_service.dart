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
  /// If the access token changed since the last call (a refresh), the same
  /// socket switches to the new token rather than being replaced: screens hold
  /// listeners on this object, and replacing it left them deaf. A connected
  /// socket stays up (the server checks the token at the handshake); a
  /// disconnected one reconnects with the new token.
  Future<io.Socket> ensureSocket() async {
    final token = await _storage.readAccessToken();
    if (token == null) Log.warn('[socket] No access token found');

    final existing = _socket;
    if (existing != null) {
      if (token != _currentToken) {
        Log.info('[socket] Token changed, using the new one');
        _useToken(existing, token);
      }
      if (existing.disconnected) {
        Log.info('[socket] Reconnecting...');
        existing.connect();
      }
      return existing;
    }

    final url = Env.apiBaseUrl;
    Log.info('[socket] Creating new connection to: $url');

    // Same handshake as RN: the token goes in auth, header and query, because
    // different chumme-api gateways read it from different places. Auth is
    // read at every (re)connect; header and query are updated by [_useToken].
    final options = io.OptionBuilder()
        // Websocket only, unlike RN's ['polling', 'websocket']: socket_io_client
        // can't long-poll outside the browser. Its polling handshake never
        // completes, so every attempt ended in a 20s "timeout" (see its README).
        .setTransports(['websocket'])
        .disableAutoConnect()
        // Without this, io() hands back the first socket it ever made for this
        // host, disposed and still holding the old token: socket_io_client
        // looks up the cached namespace as '' but stores it as '/'.
        .enableForceNew()
        .setAuthFn((send) {
          final t = _currentToken;
          send(t != null ? {'token': t} : <String, dynamic>{});
        })
        .build();

    final socket = io.io(url, options);
    _useToken(socket, token);
    // Name the target: "timeout" alone can't tell a wrong host from a down one.
    socket.onConnectError((err) {
      Log.error('[socket] Connection error ($url): $err');
      _retryWithRefreshedToken(socket);
    });
    socket.connect();
    _socket = socket;
    _watchNetwork();
    return socket;
  }

  /// Points [socket]'s next handshake at [token].
  void _useToken(io.Socket socket, String? token) {
    _currentToken = token;
    socket.io.options
      ?..['extraHeaders'] = token != null ? {'Authorization': 'Bearer $token'} : <String, String>{}
      ..['query'] = token != null ? {'token': token} : <String, dynamic>{};
  }

  /// A handshake the server rejects (an expired token) is not retried by
  /// socket.io. If the token has been refreshed since, try again with it.
  Future<void> _retryWithRefreshedToken(io.Socket socket) async {
    final latest = await _storage.readAccessToken();
    if (!identical(_socket, socket) || latest == null || latest == _currentToken) return;
    Log.info('[socket] Retrying with the refreshed token');
    _useToken(socket, latest);
    if (socket.disconnected) socket.connect();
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
