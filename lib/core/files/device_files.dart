import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

import '../logging/logger.dart';

/// [picked] on local disk: its own path, or a copy in the temp folder when the
/// picker only gave a `content://` URI.
Future<File> localCopyOf(PlatformFile picked) async {
  final path = picked.path;
  if (path != null && await File(path).exists()) return File(path);
  final dir = await getTemporaryDirectory();
  final file = File('${dir.path}/upload_${DateTime.now().millisecondsSinceEpoch}_${picked.name}');
  final sink = file.openWrite();
  await sink.addStream(picked.readAsByteStream());
  await sink.close();
  return file;
}

/// The image type of [bytes], from their first bytes rather than a name or a
/// label, which are often wrong (or ID3v2.2's three-letter `JPG`). Null for
/// anything but JPEG, PNG and WebP.
String? sniffImageType(Uint8List bytes) {
  bool at(int offset, List<int> signature) =>
      bytes.length >= offset + signature.length &&
      signature.indexed.every((e) => bytes[offset + e.$1] == e.$2);

  if (at(0, const [0xFF, 0xD8, 0xFF])) return 'image/jpeg';
  if (at(0, const [0x89, 0x50, 0x4E, 0x47])) return 'image/png';
  if (at(0, const [0x52, 0x49, 0x46, 0x46]) && at(8, const [0x57, 0x45, 0x42, 0x50])) {
    return 'image/webp';
  }
  return null;
}

/// An image from the device, on local disk, ready for
/// `FileUploadRepository.upload` with category `images`.
class PickedImage {
  const PickedImage({required this.file, required this.contentType, this.width, this.height});

  final File file;
  final String contentType;

  /// The picture's size the right way up, when known.
  final int? width;
  final int? height;

  String get extension => contentType.split('/').last;
}

/// Whether [bytes] start an ISO media file, which for a picked image means the
/// HEIC some phones shoot in.
bool _isHeif(Uint8List bytes) => bytes.length >= 8 && String.fromCharCodes(bytes, 4, 8) == 'ftyp';

/// The longest side a photo is uploaded at.
const _photoMaxSide = 2048;

/// The stored size of the image in [file], read without decoding its pixels.
/// Null when it can't be read.
Future<({int width, int height})?> imageSize(File file) async {
  try {
    final buffer = await ui.ImmutableBuffer.fromFilePath(file.path);
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    final size = (width: descriptor.width, height: descriptor.height);
    descriptor.dispose();
    buffer.dispose();
    return size;
  } on Object catch (e) {
    Log.warn('[ImagePicker] Could not measure ${file.path}: $e');
    return null;
  }
}

typedef UprightPhoto = ({Uint8List jpeg, int width, int height});

/// The photo in [file] as a JPEG with its pixels the right way up, no longer
/// than [maxSide].
///
/// Phones store a portrait shot sideways with an EXIF tag saying how to turn
/// it. Flutter's decoder applies the tag; re-encoding from there means nothing
/// downstream has to know about it (and leaves the photo's location behind).
Future<UprightPhoto> uprightPhoto(File file, {int maxSide = _photoMaxSide}) async {
  final buffer = await ui.ImmutableBuffer.fromFilePath(file.path);
  final codec = await ui.instantiateImageCodecWithSize(
    buffer,
    getTargetSize: (w, h) {
      final scale = maxSide / math.max(w, h);
      return scale < 1
          ? ui.TargetImageSize(width: (w * scale).round(), height: (h * scale).round())
          : const ui.TargetImageSize();
    },
  );
  final ui.Image image;
  try {
    image = (await codec.getNextFrame()).image;
  } finally {
    codec.dispose();
  }
  final (width, height) = (image.width, image.height);
  final ByteData? pixels;
  try {
    pixels = await image.toByteData();
  } finally {
    image.dispose();
  }
  if (pixels == null) throw const FormatException('Could not open that image.');
  final jpeg = await compute(_encodeJpeg, (pixels: pixels, width: width, height: height));
  return (jpeg: jpeg, width: width, height: height);
}

Uint8List _encodeJpeg(({ByteData pixels, int width, int height}) photo) => img.encodeJpg(
  img.Image.fromBytes(
    width: photo.width,
    height: photo.height,
    bytes: photo.pixels.buffer,
    numChannels: 4,
  ),
  quality: 85,
  chroma: img.JpegChroma.yuv420,
);

/// Picks an image from the photo library. Swapped in tests.
class ImagePickerDevice {
  const ImagePickerDevice();

  /// Null when the user backs out. Throws [FormatException] for a type the
  /// upload won't take, such as a GIF.
  Future<PickedImage?> pick() async {
    final picked = (await FilePicker.pickFiles(
      type: FileType.image,
      // Never the package's own compression: on Android it drops the EXIF
      // tag that turns a portrait photo upright. [uprightPhoto] shrinks it.
      compressionQuality: 0,
      // iOS: a HEIC photo comes back as JPEG.
      darwinOptions: Platform.isIOS
          ? const DarwinOptions(assetRepresentationMode: DarwinAssetRepresentationMode.compatible)
          : const DarwinOptions(),
    )).firstOrNull;
    if (picked == null) return null;

    final file = await localCopyOf(picked);
    final head = await file.openRead(0, 12).fold(<int>[], (bytes, chunk) => bytes..addAll(chunk));
    final bytes = Uint8List.fromList(head);
    final type = sniffImageType(bytes);
    // Screenshots and artwork: already upright, and may be see-through.
    if (type == 'image/png' || type == 'image/webp') {
      final size = await imageSize(file);
      return PickedImage(file: file, contentType: type!, width: size?.width, height: size?.height);
    }
    if (type == null && !_isHeif(bytes)) {
      throw const FormatException('Choose a JPEG, PNG or WebP image.');
    }

    final UprightPhoto photo;
    try {
      photo = await uprightPhoto(file);
    } on Object catch (e) {
      Log.warn('[ImagePicker] Could not read ${file.path}: $e');
      throw const FormatException('Could not open that image.');
    }
    final dir = await getTemporaryDirectory();
    final upright = File('${dir.path}/photo_${DateTime.now().millisecondsSinceEpoch}.jpg');
    await upright.writeAsBytes(photo.jpeg);
    return PickedImage(
      file: upright,
      contentType: 'image/jpeg',
      width: photo.width,
      height: photo.height,
    );
  }
}

final imagePickerDeviceProvider = Provider((ref) => const ImagePickerDevice());

/// A video from the device, with the length the composer enforces.
class PickedVideo {
  const PickedVideo({
    required this.file,
    required this.contentType,
    required this.duration,
    this.aspectRatio,
  });

  final File file;
  final String contentType;
  final Duration duration;

  /// Width over height the right way up, so a portrait clip's bubble is tall
  /// from the moment it's sent. Null when the player didn't report a size.
  final double? aspectRatio;
}

/// [value]'s on-screen shape. Phone clips are often stored landscape with a
/// quarter-turn flag; the player's [VideoPlayerValue.size] is already the
/// upright shape, and [VideoPlayerValue.rotationCorrection] only turns the
/// picture inside it, so it isn't applied here.
double? uprightAspectRatio(VideoPlayerValue value) {
  final size = value.size;
  return size.width > 0 && size.height > 0 ? size.width / size.height : null;
}

/// Picks a video from the gallery and reads its length. Swapped in tests.
class VideoPickerDevice {
  const VideoPickerDevice();

  /// Null when the user backs out. Throws [FormatException] for a type the
  /// upload won't take, or a file the player can't read.
  Future<PickedVideo?> pick() async {
    final picked = (await FilePicker.pickFiles(type: FileType.video)).firstOrNull;
    if (picked == null) return null;

    final file = await localCopyOf(picked);
    final contentType = videoContentType(file.path) ?? videoContentType(picked.name);
    if (contentType == null) throw const FormatException('Choose an MP4, MOV or M4V video.');

    final controller = VideoPlayerController.file(file);
    try {
      await controller.initialize();
      final duration = controller.value.duration;
      if (duration <= Duration.zero) throw const FormatException('Could not read that video.');
      return PickedVideo(
        file: file,
        contentType: contentType,
        duration: duration,
        aspectRatio: uprightAspectRatio(controller.value),
      );
    } on FormatException {
      rethrow;
    } on Object catch (e) {
      Log.warn('[VideoPicker] Could not read ${file.path}: $e');
      throw const FormatException('Could not read that video.');
    } finally {
      await controller.dispose();
    }
  }
}

final videoPickerDeviceProvider = Provider((ref) => const VideoPickerDevice());

/// The upload type for a video path, or null for a type the upload won't take.
String? videoContentType(String path) => switch (path.split('.').last.toLowerCase()) {
  'mp4' => 'video/mp4',
  'mov' => 'video/quicktime',
  'm4v' => 'video/x-m4v',
  _ => null,
};
