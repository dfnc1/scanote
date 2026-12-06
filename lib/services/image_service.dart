import 'dart:io';

import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';

class ImageService {
  ImageService._();

  static Future<File?> pick(ImageSource source) async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: source,
      maxWidth: 1920,
      imageQuality: 90,
    );
    if (picked == null) return null;
    return File(picked.path);
  }

  static Future<File> compress(File file) async {
    try {
      final targetPath =
          '${Directory.systemTemp.path}${Platform.pathSeparator}scanote_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final compressed = await FlutterImageCompress.compressAndGetFile(
        file.absolute.path,
        targetPath,
        minWidth: 1280,
        quality: 80,
        format: CompressFormat.jpeg,
      );
      if (compressed != null) {
        return File(compressed.path);
      }
    } catch (_) {}
    return file;
  }
}
