import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../ds/tokens.dart';
import 'device_files.dart';

/// Frames a picked image: the user drags and pinches it under a fixed frame
/// the shape it will be shown in, and gets what's inside back. Swapped in
/// tests, where images don't decode.
class ImageCropper {
  const ImageCropper();

  /// What's in the frame, as a PNG on local disk. Null when the user backs
  /// out. [aspectRatio] is the frame's width over its height. [round] marks a
  /// circle in a square frame, for a picture shown round; the corners still
  /// come back.
  Future<PickedImage?> crop(
    BuildContext context,
    PickedImage image, {
    double aspectRatio = 1,
    bool round = false,
  }) => Navigator.of(context).push<PickedImage>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _CropScreen(image: image, aspectRatio: aspectRatio, round: round),
    ),
  );
}

final imageCropperProvider = Provider((ref) => const ImageCropper());

/// How far in the image can be zoomed, past just covering the frame.
const cropMaxScale = 5.0;

/// The most pixels handed back along the crop's long and short sides.
const _outputLong = 1440;
const _outputShort = 1080;

/// Images are decoded no bigger than this on their short side: enough for a
/// sharp crop until zoomed in about twice.
const _decodeMax = 2048;

/// Where the image sits under the frame. Lengths are in frame widths: at
/// [scale] 1 the image just covers the frame. [offset] is how far the image's
/// centre is from the frame's.
typedef CropFraming = ({double scale, Offset offset});

/// Frame widths per image pixel at scale 1, where the image just covers a
/// frame of [aspectRatio].
double _coverFactor(Size imageSize, double aspectRatio) =>
    math.max(1 / imageSize.width, 1 / (aspectRatio * imageSize.height));

/// [offset] pulled back so an image of [imageSize] at [scale] still covers
/// the whole frame.
Offset clampCropOffset(Size imageSize, double scale, Offset offset, {double aspectRatio = 1}) {
  final k = _coverFactor(imageSize, aspectRatio) * scale;
  // Rounding can leave the side that just fits a hair under zero.
  final slackX = math.max(0.0, (imageSize.width * k - 1) / 2);
  final slackY = math.max(0.0, (imageSize.height * k - 1 / aspectRatio) / 2);
  return Offset(offset.dx.clamp(-slackX, slackX), offset.dy.clamp(-slackY, slackY));
}

/// The part of an image of [imageSize] pixels inside the frame.
Rect cropSourceRect(Size imageSize, CropFraming framing, {double aspectRatio = 1}) {
  // Image pixels per frame width.
  final width = 1 / (_coverFactor(imageSize, aspectRatio) * framing.scale);
  return Rect.fromLTWH(
    imageSize.width / 2 - (0.5 + framing.offset.dx) * width,
    imageSize.height / 2 - (0.5 / aspectRatio + framing.offset.dy) * width,
    width,
    width / aspectRatio,
  );
}

class _CropScreen extends StatefulWidget {
  const _CropScreen({required this.image, required this.aspectRatio, required this.round});

  final PickedImage image;
  final double aspectRatio;
  final bool round;

  @override
  State<_CropScreen> createState() => _CropScreenState();
}

class _CropScreenState extends State<_CropScreen> {
  ui.Image? _image;
  String? _failure;
  bool _saving = false;

  CropFraming _framing = (scale: 1, offset: Offset.zero);

  /// The framing and the touch point, in frame widths from its centre, when
  /// the gesture began.
  CropFraming _start = (scale: 1, offset: Offset.zero);
  Offset _startFocal = Offset.zero;

  double get _aspect => widget.aspectRatio;

  @override
  void initState() {
    super.initState();
    _decode(widget.image.file).then(
      (image) {
        if (mounted) {
          setState(() => _image = image);
        } else {
          image.dispose();
        }
      },
      onError: (Object _) {
        if (mounted) setState(() => _failure = 'Could not open that image.');
      },
    );
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  static Future<ui.Image> _decode(File file) async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(await file.readAsBytes());
    // One dimension only, so a photo turned by its EXIF data keeps its shape.
    final codec = await ui.instantiateImageCodecWithSize(
      buffer,
      getTargetSize: (w, h) {
        final shortSide = math.min(w, h);
        return shortSide > _decodeMax
            ? ui.TargetImageSize(width: (w * _decodeMax / shortSide).round())
            : const ui.TargetImageSize();
      },
    );
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  }

  Size get _imageSize => Size(_image!.width.toDouble(), _image!.height.toDouble());

  void _onScaleStart(ScaleStartDetails d, Offset center, double frameWidth) {
    _start = _framing;
    _startFocal = (d.localFocalPoint - center) / frameWidth;
  }

  /// Zooms about the touch point, so what's under the fingers stays there.
  void _onScaleUpdate(ScaleUpdateDetails d, Offset center, double frameWidth) {
    final scale = (_start.scale * d.scale).clamp(1.0, cropMaxScale);
    final focal = (d.localFocalPoint - center) / frameWidth;
    final underFocal = (_startFocal - _start.offset) / _start.scale;
    setState(() {
      _framing = (
        scale: scale,
        offset: clampCropOffset(
          _imageSize,
          scale,
          focal - underFocal * scale,
          aspectRatio: _aspect,
        ),
      );
    });
  }

  Future<void> _done() async {
    final image = _image;
    if (image == null || _saving) return;
    setState(() => _saving = true);
    final navigator = Navigator.of(context);
    try {
      final src = cropSourceRect(_imageSize, _framing, aspectRatio: _aspect);
      final shrink = math.min(
        1.0,
        math.min(_outputLong / src.size.longestSide, _outputShort / src.size.shortestSide),
      );
      final w = math.max(1, (src.width * shrink).round());
      final h = math.max(1, (src.height * shrink).round());
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawImageRect(
        image,
        src,
        Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
        Paint()..filterQuality = FilterQuality.high,
      );
      final picture = recorder.endRecording();
      final cropped = await picture.toImage(w, h);
      picture.dispose();
      final bytes = await cropped.toByteData(format: ui.ImageByteFormat.png);
      cropped.dispose();

      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/crop_${DateTime.now().millisecondsSinceEpoch}.png');
      await file.writeAsBytes(bytes!.buffer.asUint8List());
      navigator.pop(PickedImage(file: file, contentType: 'image/png'));
    } on Object {
      if (mounted) {
        setState(() {
          _saving = false;
          _failure = 'Could not save that crop. Please try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final image = _image;
    // Photo editors are dark whatever the theme, so the picture reads true.
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Move and scale'),
        actions: [
          TextButton(
            onPressed: image == null || _saving ? null : _done,
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            child: _saving
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Text('Done'),
          ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final size = constraints.biggest;
            final frameWidth = math.min(
              size.width - 2 * ChummeSpace.s5,
              (size.height - 2 * ChummeSpace.s5) * _aspect,
            );
            final center = size.center(Offset.zero);
            final frame = Rect.fromCenter(
              center: center,
              width: frameWidth,
              height: frameWidth / _aspect,
            );
            final note = Positioned(
              left: ChummeSpace.s5,
              right: ChummeSpace.s5,
              top: frame.bottom + ChummeSpace.s4,
              child: Text(
                _failure ?? 'Drag to move, pinch to zoom',
                textAlign: TextAlign.center,
                style: t.bodyMedium?.copyWith(color: Colors.white70),
              ),
            );
            if (image == null) {
              return Stack(
                children: [
                  if (_failure == null)
                    const Center(child: CircularProgressIndicator(color: Colors.white)),
                  note,
                ],
              );
            }

            final shown =
                _imageSize * _coverFactor(_imageSize, _aspect) * _framing.scale * frameWidth;
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onScaleStart: _saving ? null : (d) => _onScaleStart(d, center, frameWidth),
              onScaleUpdate: _saving ? null : (d) => _onScaleUpdate(d, center, frameWidth),
              child: Stack(
                children: [
                  Positioned.fromRect(
                    rect: Rect.fromCenter(
                      center: center + _framing.offset * frameWidth,
                      width: shown.width,
                      height: shown.height,
                    ),
                    child: RawImage(
                      image: image,
                      fit: BoxFit.fill,
                      filterQuality: FilterQuality.medium,
                    ),
                  ),
                  Positioned.fill(
                    child: IgnorePointer(
                      child: CustomPaint(painter: _FramePainter(frame, round: widget.round)),
                    ),
                  ),
                  note,
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Dims all but [frame], or the circle in it when [round], and outlines it.
class _FramePainter extends CustomPainter {
  const _FramePainter(this.frame, {required this.round});

  final Rect frame;
  final bool round;

  @override
  void paint(Canvas canvas, Size size) {
    final hole = round ? (Path()..addOval(frame)) : (Path()..addRect(frame));
    canvas
      ..drawPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(Offset.zero & size)
          ..addPath(hole, Offset.zero),
        Paint()..color = Colors.black.withValues(alpha: 0.6),
      )
      ..drawPath(
        hole,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = Colors.white,
      );
  }

  @override
  bool shouldRepaint(_FramePainter old) => old.frame != frame || old.round != round;
}
