import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

class ProductImageStorage {
  ProductImageStorage._();

  static final _picker = ImagePicker();
  static const _uuid = Uuid();

  static bool get supportsCamera =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  /// Picks an image from [source] and copies it into persistent app storage.
  static Future<String?> pickAndSave(ImageSource source) async {
    final XFile? picked = await _picker.pickImage(
      source: source,
      maxWidth: 1024,
      maxHeight: 1024,
      imageQuality: 82,
    );
    if (picked == null) return null;

    final Directory baseDir = Platform.isWindows
        ? await getApplicationSupportDirectory()
        : await getApplicationDocumentsDirectory();
    final imagesDir = Directory(
      '${baseDir.path}${Platform.pathSeparator}product_images',
    );
    await imagesDir.create(recursive: true);

    final ext = _extensionOf(picked.path);
    final destination = File(
      '${imagesDir.path}${Platform.pathSeparator}${_uuid.v4()}$ext',
    );
    await File(picked.path).copy(destination.path);
    return destination.path;
  }

  static String _extensionOf(String filePath) {
    final dot = filePath.lastIndexOf('.');
    if (dot < 0 || dot == filePath.length - 1) return '.jpg';
    final raw = filePath.substring(dot).toLowerCase();
    if (raw.length > 5) return '.jpg';
    return raw;
  }
}
