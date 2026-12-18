import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/files/device_files.dart';
import '../../../../ds/sheets.dart';
import '../../data/chat_limits.dart';
import '../../providers/chat_room_controller.dart';
import '../chat_input.dart' show chatMessageMaxLength, confirmVideoTrim;

Future<void> showPostComposer(BuildContext context, {required ChatRoomArgs room}) =>
    showChummeSheet<void>(context, maxHeightFactor: 0.9, builder: (_) => _PostComposer(room: room));

class _PostComposer extends ConsumerStatefulWidget {
  const _PostComposer({required this.room});
  final ChatRoomArgs room;

  @override
  ConsumerState<_PostComposer> createState() => _PostComposerState();
}

class _PostComposerState extends ConsumerState<_PostComposer> {
  final _caption = TextEditingController();
  PickedImage? _image;
  PickedVideo? _video;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _caption.dispose();
    super.dispose();
  }

  Future<void> _pick(bool photo) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (photo) {
        final image = await ref.read(imagePickerDeviceProvider).pick();
        if (mounted && image != null) {
          setState(() {
            _image = image;
            _video = null;
          });
        }
      } else {
        final video = await ref.read(videoPickerDeviceProvider).pick();
        if (!mounted || video == null) return;
        if (video.duration > communityAdminVideoMaxDuration &&
            !await confirmVideoTrim(context, video.duration)) {
          return;
        }
        if (mounted) {
          setState(() {
            _video = video;
            _image = null;
          });
        }
      }
    } on FormatException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not add media. Please try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _share() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await ref
        .read(chatRoomControllerProvider(widget.room).notifier)
        .createPost(caption: _caption.text, image: _image, video: _video);
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _busy = false;
        _error = error;
      });
      return;
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final room = ref.watch(chatRoomControllerProvider(widget.room));
    return PopScope(
      canPop: !_busy,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(child: Text('New post', style: Theme.of(context).textTheme.titleLarge)),
                TextButton(
                  onPressed: _busy || !room.isJoined ? null : _share,
                  child: const Text('Share'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _caption,
              enabled: !_busy,
              minLines: 3,
              maxLines: 6,
              maxLength: chatMessageMaxLength,
              decoration: const InputDecoration(
                hintText: 'Share an update with your community…',
                border: InputBorder.none,
              ),
            ),
            if (_image case final image?)
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.file(image.file, height: 220, fit: BoxFit.contain),
              ),
            if (_video case final video?)
              ListTile(
                leading: const Icon(Icons.videocam_outlined),
                title: Text(
                  video.file.path.split(RegExp(r'[/\\]')).last,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text('${video.duration.inSeconds} seconds'),
              ),
            if (_image != null || _video != null)
              TextButton(
                onPressed: _busy
                    ? null
                    : () => setState(() {
                        _image = null;
                        _video = null;
                      }),
                child: const Text('Remove media'),
              ),
            Row(
              children: [
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _pick(true),
                  icon: const Icon(Icons.image_outlined),
                  label: const Text('Photo'),
                ),
                const SizedBox(width: 12),
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _pick(false),
                  icon: const Icon(Icons.videocam_outlined),
                  label: const Text('Video'),
                ),
              ],
            ),
            if (_busy) ...[
              const SizedBox(height: 16),
              const LinearProgressIndicator(),
              if (room.postUpload != null)
                TextButton(
                  onPressed: () =>
                      ref.read(chatRoomControllerProvider(widget.room).notifier).cancelPostUpload(),
                  child: const Text('Cancel upload'),
                ),
            ],
            if (!room.isJoined) const Text('Reconnect to share your post.'),
            if (_error case final error?)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(error, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
          ],
        ),
      ),
    );
  }
}
