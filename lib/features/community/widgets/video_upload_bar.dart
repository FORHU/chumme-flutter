import 'dart:async';

import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../ds/chumme_theme.dart';
import '../../../ds/tokens.dart';
import '../providers/chat_room_controller.dart' show VideoUpload;

/// How long an upload may go without a byte moving before the bar says so.
const videoUploadStallAfter = Duration(seconds: 15);

/// Upload status above the composer: how much of the clip has gone up, a
/// warning when nothing has moved for [videoUploadStallAfter], and a way out.
///
/// Without it a slow upload and a dead one look the same: a spinner that
/// never ends.
class VideoUploadBar extends StatefulWidget {
  const VideoUploadBar({super.key, required this.upload, this.onCancel});

  final VideoUpload upload;
  final VoidCallback? onCancel;

  @override
  State<VideoUploadBar> createState() => _VideoUploadBarState();
}

class _VideoUploadBarState extends State<VideoUploadBar> {
  Timer? _stallTimer;
  bool _stalled = false;

  @override
  void initState() {
    super.initState();
    _watch();
  }

  @override
  void didUpdateWidget(VideoUploadBar old) {
    super.didUpdateWidget(old);
    final moved = widget.upload.sent != old.upload.sent || widget.upload.total != old.upload.total;
    if (moved) _watch();
  }

  /// Starts the stall clock over: bytes just moved.
  void _watch() {
    _stallTimer?.cancel();
    if (_stalled) setState(() => _stalled = false);
    _stallTimer = Timer(videoUploadStallAfter, () {
      if (mounted) setState(() => _stalled = true);
    });
  }

  @override
  void dispose() {
    _stallTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final upload = widget.upload;
    final caption = t.bodySmall?.copyWith(color: c.textPrimary.withValues(alpha: 0.6));

    final String status;
    if (upload.fraction == null) {
      status = 'Preparing video…';
    } else if (upload.isFinishing) {
      status = 'Finishing up…';
    } else if (_stalled) {
      status = 'Upload stalled. Check your connection.';
    } else {
      status = 'Uploading video… ${upload.percent}%';
    }
    // Indeterminate while there is no byte count to show: before the upload
    // link is ready, and while the server registers the finished file.
    final value = upload.fraction == null || upload.isFinishing ? null : upload.fraction;
    final stalled = _stalled && !upload.isFinishing && upload.fraction != null;
    final barColor = stalled ? ChummePalette.orange400 : c.brandPrimary;

    return Semantics(
      liveRegion: true,
      label: status,
      child: Padding(
        padding: const EdgeInsets.only(bottom: ChummeSpace.s2),
        child: Row(
          spacing: ChummeSpace.s2,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 6,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: ExcludeSemantics(
                          child: Text(
                            status,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: stalled
                                ? caption?.copyWith(color: ChummePalette.orange400)
                                : caption,
                          ),
                        ),
                      ),
                      if (upload.total > 0)
                        ExcludeSemantics(
                          child: Text(
                            '${_mb(upload.sent)} / ${_mb(upload.total)} MB',
                            style: caption?.copyWith(
                              fontSize: ChummeType.caption,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                    ],
                  ),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: LinearProgressIndicator(
                      value: value,
                      minHeight: 4,
                      color: barColor,
                      backgroundColor: c.textPrimary.withValues(alpha: 0.08),
                    ),
                  ),
                ],
              ),
            ),
            if (widget.onCancel != null)
              IconButton(
                tooltip: 'Cancel upload',
                onPressed: widget.onCancel,
                visualDensity: VisualDensity.compact,
                color: c.textPrimary.withValues(alpha: 0.5),
                icon: const Icon(PhosphorIconsBold.x, size: 16),
              ),
          ],
        ),
      ),
    );
  }

  static String _mb(int bytes) => (bytes / (1024 * 1024)).toStringAsFixed(1);
}
