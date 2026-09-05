import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_thumbnail/video_thumbnail.dart';

/// Generates and disk-caches video thumbnail images.
///
/// Thumbnails are written to the app's temp directory and keyed by a
/// sanitized version of the video's object path so they survive hot-restarts
/// but are cleared when the OS purges the cache.
class VideoThumbnailService {
  VideoThumbnailService._();
  static final VideoThumbnailService instance = VideoThumbnailService._();

  // In-memory cache: objectPath → thumbnail file path (or null if failed)
  final Map<String, String?> _memCache = {};

  /// Returns the path to a thumbnail JPEG for the given video [url].
  /// [cacheKey] is used as the file name — usually the R2 object path.
  ///
  /// Returns `null` if thumbnail generation fails (network error, unsupported
  /// codec, etc.) — callers should fall back to a placeholder icon.
  Future<String?> getThumbnail({
    required String url,
    required String cacheKey,
    int quality = 60,        // JPEG quality 0-100
    int maxHeight = 200,     // px — enough for a 3-column grid cell
  }) async {
    // 1. In-memory hit
    if (_memCache.containsKey(cacheKey)) {
      return _memCache[cacheKey];
    }

    // 2. Disk hit — check if file already exists
    final thumbPath = await _thumbFilePath(cacheKey);
    if (await File(thumbPath).exists()) {
      _memCache[cacheKey] = thumbPath;
      return thumbPath;
    }

    // 3. Generate thumbnail from URL
    try {
      print('VideoThumbnailService: Attempting to generate thumbnail for key: $cacheKey');
      print('VideoThumbnailService: URL: $url');
      
      final tempDir = await getTemporaryDirectory();
      
      String? generatedPath;
      try {
        generatedPath = await VideoThumbnail.thumbnailFile(
          video: url,
          thumbnailPath: tempDir.path, // Pass the directory!
          imageFormat: ImageFormat.JPEG,
          maxHeight: maxHeight,
          quality: quality,
        );
      } catch (directErr) {
        print('VideoThumbnailService: Direct generation from URL failed: $directErr. Trying partial download fallback...');
      }

      // If direct generation failed or returned null, try the partial download fallback
      if (generatedPath == null || generatedPath.isEmpty) {
        generatedPath = await _generateFromPartialDownload(
          url: url,
          cacheKey: cacheKey,
          tempDirPath: tempDir.path,
          maxHeight: maxHeight,
          quality: quality,
        );
      }
      
      if (generatedPath != null && generatedPath.isNotEmpty) {
        final generatedFile = File(generatedPath);
        if (await generatedFile.exists()) {
          // Rename/move to the predictable disk cache path
          File movedFile;
          try {
            movedFile = await generatedFile.rename(thumbPath);
          } catch (renameErr) {
            print('VideoThumbnailService: Rename failed, trying copy fallback: $renameErr');
            await generatedFile.copy(thumbPath);
            try {
              await generatedFile.delete();
            } catch (_) {}
            movedFile = File(thumbPath);
          }
          print('VideoThumbnailService: Success! Generated and cached thumbnail to: ${movedFile.path}');
          _memCache[cacheKey] = movedFile.path;
          return movedFile.path;
        }
      }
      print('VideoThumbnailService: All generation attempts failed for key: $cacheKey');
      _memCache[cacheKey] = null;
      return null;
    } catch (e, st) {
      print('VideoThumbnailService error for $cacheKey: $e');
      print('VideoThumbnailService stacktrace: $st');
      // Generation failed — cache the failure so we don't retry on every build
      _memCache[cacheKey] = null;
      return null;
    }
  }

  /// Downloads the first 1.5MB of a remote video and extracts a thumbnail locally.
  /// This bypasses severe native network player/decoder limitations on Android/iOS.
  Future<String?> _generateFromPartialDownload({
    required String url,
    required String cacheKey,
    required String tempDirPath,
    required int maxHeight,
    required int quality,
  }) async {
    final tempVideoFile = File('$tempDirPath/vthumb_temp_${_sanitize(cacheKey)}.mp4');
    try {
      print('VideoThumbnailService: Downloading first 1.5MB of video for local thumbnail generation...');
      final dio = Dio(BaseOptions(
        connectTimeout: const Duration(seconds: 8),
        receiveTimeout: const Duration(seconds: 8),
      ));
      
      // Download first 1.5 MB using Range header (or fallback to full if smaller than 1.5MB)
      try {
        await dio.download(
          url,
          tempVideoFile.path,
          options: Options(
            headers: {
              'Range': 'bytes=0-1500000', // First 1.5 MB
            },
            validateStatus: (status) => status != null && (status == 200 || status == 206),
          ),
        );
      } on DioException catch (dioErr) {
        if (dioErr.response?.statusCode == 416 || dioErr.response?.statusCode == 400) {
          debugPrint('VideoThumbnailService: Range 416 returned. Downloading full small video...');
          await dio.download(url, tempVideoFile.path);
        } else {
          rethrow;
        }
      }
      
      if (await tempVideoFile.exists()) {
        final length = await tempVideoFile.length();
        print('VideoThumbnailService: Successfully downloaded $length bytes chunk.');
        
        final localGenerated = await VideoThumbnail.thumbnailFile(
          video: tempVideoFile.path, // Pass local temp video file path!
          thumbnailPath: tempDirPath,
          imageFormat: ImageFormat.JPEG,
          maxHeight: maxHeight,
          quality: quality,
        );
        return localGenerated;
      }
    } catch (e) {
      print('VideoThumbnailService: Partial download fallback failed: $e');
    } finally {
      // Clean up the temporary video file chunk
      try {
        if (await tempVideoFile.exists()) {
          await tempVideoFile.delete();
        }
      } catch (_) {}
    }
    return null;
  }

  /// Evicts a cached thumbnail (e.g. when a video is deleted).
  Future<void> evict(String cacheKey) async {
    _memCache.remove(cacheKey);
    final path = await _thumbFilePath(cacheKey);
    final file = File(path);
    if (await file.exists()) await file.delete();
  }

  // ── Helpers ──────────────────────────────────────────────────────────────

  Future<String> _thumbFilePath(String cacheKey) async {
    final dir = await getTemporaryDirectory();
    final safeKey = _sanitize(cacheKey);
    return '${dir.path}/vthumb_$safeKey.jpg';
  }

  /// Replaces any character that is not alphanumeric or underscore with '_'
  String _sanitize(String key) =>
      key.replaceAll(RegExp(r'[^a-zA-Z0-9_]'), '_').substring(
        0,
        key.length.clamp(0, 120), // keep paths short
      );
}
