import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Chat media lives in a private bucket, so every video, poster and voice
/// note comes with a signed link that the server makes last an hour. A room
/// left open longer than that is full of dead links.
///
/// A bubble whose media wouldn't load bumps this; the open room hears it and,
/// if its links could have gone stale, fetches them again. See
/// `ChatRoomController.refreshMediaLinks`.
final mediaLinkFailuresProvider = NotifierProvider<MediaLinkFailures, int>(
  MediaLinkFailures.new,
);

class MediaLinkFailures extends Notifier<int> {
  @override
  int build() => 0;

  void report() => state++;
}

/// A signed link without its signature: the same file whatever the expiry.
String mediaLinkKey(String url) {
  final q = url.indexOf('?');
  return q == -1 ? url : url.substring(0, q);
}
