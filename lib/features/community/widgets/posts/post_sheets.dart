import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../../core/files/device_files.dart';
import '../../../../ds/chumme_theme.dart';
import '../../../../ds/sheets.dart';
import '../../../../ds/tokens.dart';

/// Shows the picked [image] with a caption box and Share. Returns the caption
/// (maybe empty) when shared, null when backed out.
Future<String?> showPhotoPostSheet(BuildContext context, PickedImage image) =>
    showChummeSheet<String>(context, builder: (_) => _PhotoPostSheet(image: image));

class _PhotoPostSheet extends StatefulWidget {
  const _PhotoPostSheet({required this.image});

  final PickedImage image;

  @override
  State<_PhotoPostSheet> createState() => _PhotoPostSheetState();
}

class _PhotoPostSheetState extends State<_PhotoPostSheet> {
  final _caption = TextEditingController();

  @override
  void dispose() {
    _caption.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    final screen = MediaQuery.sizeOf(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(ChummeSpace.s4, 0, ChummeSpace.s4, ChummeSpace.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: ChummeSpace.s3,
        children: [
          Semantics(
            header: true,
            child: Text('New post', textAlign: TextAlign.center, style: t.titleSmall),
          ),
          ClipRRect(
            borderRadius: BorderRadius.circular(ChummeRadius.md),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: screen.height * 0.4),
              child: Image.file(
                widget.image.file,
                fit: BoxFit.contain,
                cacheWidth: (screen.width * MediaQuery.devicePixelRatioOf(context)).round(),
                semanticLabel: 'The photo you picked',
              ),
            ),
          ),
          TextField(
            controller: _caption,
            minLines: 1,
            maxLines: 4,
            maxLength: 1000,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              hintText: 'Write a caption...',
              counterText: '',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(ChummeRadius.md),
                borderSide: BorderSide(color: c.borderStrong),
              ),
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, _caption.text),
            child: const Text('Share'),
          ),
        ],
      ),
    );
  }
}

enum PostAction { pin, unpin, viewProfile, report, delete }

/// The ⋯ menu on a post. Pin and unpin for a Community Admin; Delete on your
/// own; View profile and Report on someone else's.
Future<PostAction?> showPostOptions(
  BuildContext context, {
  required bool isOwn,
  required bool canPin,
  required bool isPinned,
}) => showChummeSheet<PostAction>(
  context,
  builder: (context) {
    final c = context.chumme.colors;
    Widget item(PostAction action, IconData icon, String label, {bool destructive = false}) {
      final color = destructive ? ChummePalette.coral400 : c.textPrimary;
      return ListTile(
        leading: Icon(icon, color: color),
        title: Text(label, style: TextStyle(color: color)),
        onTap: () => Navigator.pop(context, action),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (canPin)
          isPinned
              ? item(PostAction.unpin, PhosphorIconsRegular.pushPinSlash, 'Unpin from top')
              : item(PostAction.pin, PhosphorIconsRegular.pushPin, 'Pin to top'),
        if (!isOwn) ...[
          item(PostAction.viewProfile, PhosphorIconsRegular.user, 'View profile'),
          item(PostAction.report, PhosphorIconsRegular.flag, 'Report', destructive: true),
        ],
        if (isOwn) item(PostAction.delete, PhosphorIconsRegular.trash, 'Delete', destructive: true),
        const SizedBox(height: ChummeSpace.s2),
      ],
    );
  },
);
