import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/auth/auth_session.dart';
import '../../../core/logging/logger.dart';

/// Cover photos kept on this phone, one per account. The server has no field
/// for a cover yet (see `coverSavesToServer`), so until it does the cover
/// lives here: only on this device, and gone after a reinstall.
///
/// Each save is a new file (`cover_<time>.<ext>`) and the older ones are
/// deleted. A new name rather than overwriting, so the image cache, which
/// keys on the path, can't keep showing the previous cover.
class DeviceCovers {
  DeviceCovers(this._root);

  /// Where every account's folder goes. A function so tests can point it at a
  /// temp folder.
  final Future<Directory> Function() _root;

  Future<Directory> _dirFor(String userId) async =>
      Directory('${(await _root()).path}/covers/$userId');

  /// The account's cover, or null without one.
  Future<File?> current(String userId) async {
    final dir = await _dirFor(userId);
    if (!await dir.exists()) return null;
    final files = await dir.list().where((e) => e is File).cast<File>().toList();
    if (files.isEmpty) return null;
    files.sort((a, b) => b.path.compareTo(a.path)); // newest name first
    return files.first;
  }

  /// Copies [picked] in as the account's cover and returns the copy.
  Future<File> save(String userId, File picked, {required String extension}) async {
    final dir = await _dirFor(userId);
    await dir.create(recursive: true);
    final stale = await dir.list().where((e) => e is File).toList();
    final copy = await picked.copy(
      '${dir.path}/cover_${DateTime.now().microsecondsSinceEpoch}.$extension',
    );
    for (final old in stale) {
      try {
        await old.delete();
      } on FileSystemException catch (e) {
        Log.warn('[Cover] Could not delete an old cover: $e');
      }
    }
    return copy;
  }
}

final deviceCoversProvider = Provider((_) => DeviceCovers(getApplicationSupportDirectory));

/// The signed-in account's cover on this phone, if it has one.
final myDeviceCoverProvider = AsyncNotifierProvider<MyDeviceCover, File?>(MyDeviceCover.new);

class MyDeviceCover extends AsyncNotifier<File?> {
  @override
  Future<File?> build() async {
    final userId = ref.watch(currentUserProvider.select((u) => u?.id));
    if (userId == null) return null;
    return ref.read(deviceCoversProvider).current(userId);
  }

  /// Keeps [picked] as the cover and shows it.
  Future<void> save(File picked, {required String extension}) async {
    final userId = ref.read(currentUserProvider)?.id;
    if (userId == null) return;
    final file = await ref.read(deviceCoversProvider).save(userId, picked, extension: extension);
    state = AsyncData(file);
  }
}
