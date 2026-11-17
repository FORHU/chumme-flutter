import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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
  const PickedImage({required this.file, required this.contentType});

  final File file;
  final String contentType;

  String get extension => contentType.split('/').last;
}

/// Picks an image from the photo library. Swapped in tests.
class ImagePickerDevice {
  const ImagePickerDevice();

  /// Null when the user backs out. Throws [FormatException] for a type the
  /// upload won't take, such as a GIF.
  Future<PickedImage?> pick() async {
    final picked = (await FilePicker.pickFiles(
      type: FileType.image,
      // iOS: a HEIC photo comes back as JPEG. Android: a camera photo is
      // shrunk before it goes up. The package won't take both at once.
      compressionQuality: Platform.isIOS ? 0 : 80,
      darwinOptions: Platform.isIOS
          ? const DarwinOptions(assetRepresentationMode: DarwinAssetRepresentationMode.compatible)
          : const DarwinOptions(),
    )).firstOrNull;
    if (picked == null) return null;

    final file = await localCopyOf(picked);
    final head = await file.openRead(0, 12).fold(<int>[], (bytes, chunk) => bytes..addAll(chunk));
    final type = sniffImageType(Uint8List.fromList(head));
    if (type == null) throw const FormatException('Choose a JPEG, PNG or WebP image.');
    return PickedImage(file: file, contentType: type);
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
