import 'package:flutter_test/flutter_test.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

/// Pins the socket_io_client quirk `SocketService` works around with
/// `enableForceNew()`: for a URL with no path, `io()` caches the namespace
/// under '/' but looks it up under '', so a second `io()` for the same host
/// returns the first socket, even after it was disposed, with its old options.
void main() {
  io.OptionBuilder options(String token) =>
      io.OptionBuilder().disableAutoConnect().setAuth({'token': token});

  test('without forceNew, io() returns the disposed first socket', () {
    final first = io.io('https://cache-quirk.test', options('old').build());
    first.dispose();
    final second = io.io('https://cache-quirk.test', options('new').build());

    expect(second, same(first));
    expect(second.auth, {'token': 'old'});
  });

  test('with forceNew, io() makes a fresh socket with the new options', () {
    final first = io.io('https://force-new.test', options('old').enableForceNew().build());
    first.dispose();
    final second = io.io('https://force-new.test', options('new').enableForceNew().build());

    expect(second, isNot(same(first)));
    expect(second.auth, {'token': 'new'});
  });
}
