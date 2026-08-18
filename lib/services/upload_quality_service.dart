import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_compress/video_compress.dart';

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

  /// Maps to video_compress VideoQuality enum
  VideoQuality get videoQuality {
    switch (this) {
      case UploadQuality.original:
        return VideoQuality.DefaultQuality;
      case UploadQuality.medium:
        return VideoQuality.MediumQuality;
      case UploadQuality.low:
        return VideoQuality.LowQuality;
    }
  }
}

class UploadQualityService {
  static const _imageKey = 'upload_quality';
  static const _videoKey = 'video_upload_quality';

  static Future<UploadQuality> getImageQuality() async {
    final prefs = await SharedPreferences.getInstance();
    final index = prefs.getInt(_imageKey) ?? UploadQuality.medium.index;
    return UploadQuality.values[index.clamp(
      0,
      UploadQuality.values.length - 1,
    )];
  }

  static Future<void> setImageQuality(UploadQuality quality) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_imageKey, quality.index);
  }

  static Future<UploadQuality> getVideoQuality() async {
    final prefs = await SharedPreferences.getInstance();
    final index = prefs.getInt(_videoKey) ?? UploadQuality.medium.index;
    return UploadQuality.values[index.clamp(
      0,
      UploadQuality.values.length - 1,
    )];
  }

  static Future<void> setVideoQuality(UploadQuality quality) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_videoKey, quality.index);
  }

  // Deprecated / backwards-compatible helpers pointing to image quality
  static Future<UploadQuality> getQuality() => getImageQuality();
  static Future<void> setQuality(UploadQuality quality) => setImageQuality(quality);

  /// Compress image file based on saved upload quality preference.
  /// Returns the original file if quality = original, or if file is not an image.
  static Future<File> compressImageIfNeeded(File file, String fileName) async {
    final ext = fileName.split('.').last.toLowerCase();
    final isImage = ['jpg', 'jpeg', 'png', 'webp', 'heic', 'bmp'].contains(ext);
    if (!isImage) return file;

    final quality = await getImageQuality();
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

  /// Compress video file based on saved upload quality preference.
  /// Returns the original file if quality = original, or if compression fails.
  static Future<File> compressVideoIfNeeded(
    File file,
    String fileName, {
    void Function(double progress)? onProgress,
  }) async {
    final ext = fileName.split('.').last.toLowerCase();
    final isVideo = ['mp4', 'mov', 'avi', 'mkv', 'webm', '3gp', 'm4v'].contains(ext);
    if (!isVideo) return file;

    final quality = await getVideoQuality();
    if (quality == UploadQuality.original) return file;

    // Skip compression for tiny videos (< 2 MB) to save time and battery
    try {
      final originalSize = await file.length();
      if (originalSize < 2 * 1024 * 1024) {
        debugPrint('Video is under 2MB (${_formatBytes(originalSize)}), skipping compression');
        return file;
      }
    } catch (_) {}

    dynamic subscription;
    try {
      debugPrint('Compressing video: ${file.path} at quality ${quality.videoQuality}');

      if (onProgress != null) {
        subscription = VideoCompress.compressProgress$.subscribe((progress) {
          onProgress(progress);
        });
      }

      // Optimize encoding: 30fps for medium, 24fps for low to maximize compression speed
      final int targetFrameRate = quality == UploadQuality.low ? 24 : 30;

      final MediaInfo? info = await VideoCompress.compressVideo(
        file.path,
        quality: quality.videoQuality,
        deleteOrigin: false,
        includeAudio: true,
        frameRate: targetFrameRate,
      );

      if (info != null && info.file != null) {
        final compressedFile = info.file!;
        final originalSize = await file.length();
        final newSize = await compressedFile.length();

        debugPrint(
          'Video compression completed: ${_formatBytes(originalSize)} → ${_formatBytes(newSize)}',
        );

        // If compression increased the file size, use the original
        if (newSize >= originalSize) {
          return file;
        }

        return compressedFile;
      }
    } catch (e) {
      debugPrint('Video compression failed, using original: $e');
    } finally {
      try {
        subscription?.unsubscribe();
      } catch (_) {}
    }
    return file;
  }

  static String _formatBytes(int bytes) {
    if (bytes < 1048576) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / 1048576).toStringAsFixed(1)} MB';
  }
}
