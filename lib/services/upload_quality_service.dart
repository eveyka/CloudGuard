import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:path_provider/path_provider.dart';

enum UploadQuality { original, medium, low }

extension UploadQualityExtension on UploadQuality {
  String get label {
    switch (this) {
      case UploadQuality.original:
        return 'Original';
      case UploadQuality.medium:
        return 'Medium';
      case UploadQuality.low:
        return 'Low';
    }
  }

  String get description {
    switch (this) {
      case UploadQuality.original:
        return 'No compression, full size';
      case UploadQuality.medium:
        return 'Balanced — smaller size, good quality';
      case UploadQuality.low:
        return 'Maximum compression, smallest size';
    }
  }

  /// JPEG quality (1–100)
  int get jpegQuality {
    switch (this) {
      case UploadQuality.original:
        return 100;
      case UploadQuality.medium:
        return 70;
      case UploadQuality.low:
        return 40;
    }
  }

  /// Minimum dimension (resize longest side to this if > value). null = no resize.
  int? get minDimension {
    switch (this) {
      case UploadQuality.original:
        return null;
      case UploadQuality.medium:
        return 1920;
      case UploadQuality.low:
        return 960;
    }
  }
}

class UploadQualityService {
  static const _key = 'upload_quality';

  static Future<UploadQuality> getQuality() async {
    final prefs = await SharedPreferences.getInstance();
    final index = prefs.getInt(_key) ?? UploadQuality.medium.index;
    return UploadQuality.values[index.clamp(
      0,
      UploadQuality.values.length - 1,
    )];
  }

  static Future<void> setQuality(UploadQuality quality) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_key, quality.index);
  }

  /// Compress image file based on saved upload quality preference.
  /// Returns the original file if quality = original, or if file is not an image.
  static Future<File> compressImageIfNeeded(File file, String fileName) async {
    final ext = fileName.split('.').last.toLowerCase();
    final isImage = ['jpg', 'jpeg', 'png', 'webp', 'heic', 'bmp'].contains(ext);
    if (!isImage) return file;

    final quality = await getQuality();
    if (quality == UploadQuality.original) return file;

    try {
      final tempDir = await getTemporaryDirectory();
      final targetPath =
          '${tempDir.path}/compressed_${DateTime.now().millisecondsSinceEpoch}.jpg';

      final XFile? result = await FlutterImageCompress.compressAndGetFile(
        file.absolute.path,
        targetPath,
        quality: quality.jpegQuality,
        minWidth: quality.minDimension ?? 1920,
        minHeight: quality.minDimension ?? 1080,
        format: CompressFormat.jpeg,
      );

      if (result != null) {
        final compressedFile = File(result.path);
        final originalSize = await file.length();
        final newSize = await compressedFile.length();

        // If compression somehow increased the file size, use the original
        if (newSize > originalSize) {
          if (await compressedFile.exists()) {
            await compressedFile.delete(); // Cleanup
          }
          return file;
        }

        return compressedFile;
      }
    } catch (e) {
      debugPrint('Image compression failed, using original: $e');
    }
    return file;
  }
}
