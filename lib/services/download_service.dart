import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:gal/gal.dart';
import 'package:mime/mime.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:personalcloud/models/file_model.dart';
import 'package:personalcloud/services/notification_service.dart';
import 'package:personalcloud/services/r2_service.dart';

class DownloadService {
  static final DownloadService _instance = DownloadService._internal();
  factory DownloadService() => _instance;
  DownloadService._internal();

  static const MethodChannel _channel = MethodChannel('com.shell.cloud/file_saver');
  final CloudflareR2Service _r2Service = CloudflareR2Service();

  bool _isImage(FileModel file) {
    if (file.type == FileType.image) return true;
    final ext = file.name.split('.').last.toLowerCase();
    return ['jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp', 'heic', 'svg'].contains(ext);
  }

  bool _isVideo(FileModel file) {
    if (file.type == FileType.video) return true;
    final ext = file.name.split('.').last.toLowerCase();
    return ['mp4', 'mov', 'avi', 'mkv', 'webm', '3gp', 'm4v', 'flv'].contains(ext);
  }

  /// Downloads and saves a file directly to the device's public Downloads (or Gallery for media).
  /// Returns a user-friendly string describing where the file was saved.
  Future<String> downloadFile({
    required FileModel file,
    void Function(int received, int total)? onProgress,
  }) async {
    // 1. Resolve source URL
    String? downloadUrl = file.downloadUrl;
    if (file.path.isNotEmpty && !file.path.startsWith('http')) {
      try {
        downloadUrl = await _r2Service.getPresignedUrl(file.path);
      } catch (e) {
        debugPrint('DownloadService: Failed to get fresh presigned URL: $e');
      }
    }
    downloadUrl ??= file.downloadUrl;

    if ((downloadUrl == null || downloadUrl.isEmpty) && file.localFile == null) {
      throw Exception('No valid download URL or source file found');
    }

    // 2. Request appropriate permissions
    await _requestPermissions(file);

    // 3. Prepare Notification
    final notificationId = file.id.hashCode;
    await NotificationService().showProgressNotification(
      id: notificationId,
      title: 'Downloading ${file.name}',
      body: '0%',
      progress: 0,
      maxProgress: 100,
    );

    File? tempFile;
    try {
      String localSourcePath;

      if (file.localFile != null && await file.localFile!.exists()) {
        localSourcePath = file.localFile!.path;
      } else {
        // Download to temporary directory first
        final tempDir = await getTemporaryDirectory();
        final sanitizedName = file.name.replaceAll(RegExp(r'[^\w\s\-\.]'), '_');
        final tempPath = '${tempDir.path}/${DateTime.now().millisecondsSinceEpoch}_$sanitizedName';
        tempFile = File(tempPath);

        await Dio().download(
          downloadUrl!,
          tempPath,
          onReceiveProgress: (received, total) {
            if (total > 0) {
              final progress = (received / total * 100).toInt();
              NotificationService().showProgressNotification(
                id: notificationId,
                title: 'Downloading ${file.name}',
                body: '$progress%',
                progress: progress,
                maxProgress: 100,
              );
              onProgress?.call(received, total);
            }
          },
        );
        localSourcePath = tempPath;
      }

      // 4. Save to target location
      String resultMessage;

      if (_isImage(file)) {
        try {
          await Gal.putImage(localSourcePath);
          resultMessage = 'Saved to Gallery';
        } catch (galError) {
          debugPrint('Gal save failed, falling back to Downloads: $galError');
          resultMessage = await _saveToPublicDownloads(localSourcePath, file.name);
        }
      } else if (_isVideo(file)) {
        try {
          await Gal.putVideo(localSourcePath);
          resultMessage = 'Saved to Gallery';
        } catch (galError) {
          debugPrint('Gal save failed, falling back to Downloads: $galError');
          resultMessage = await _saveToPublicDownloads(localSourcePath, file.name);
        }
      } else {
        // Documents, Audio, Archives, and all other files -> Save to Downloads
        resultMessage = await _saveToPublicDownloads(localSourcePath, file.name);
      }

      // 5. Complete notification
      await NotificationService().showFinishedNotification(
        id: notificationId,
        title: 'Download Complete',
        body: '${file.name} downloaded successfully',
        isSuccess: true,
      );

      return resultMessage;
    } catch (e) {
      await NotificationService().showFinishedNotification(
        id: notificationId,
        title: 'Download Failed ✗',
        body: file.name,
        isSuccess: false,
      );
      rethrow;
    } finally {
      // Clean up temporary download file if created
      if (tempFile != null && await tempFile.exists()) {
        try {
          await tempFile.delete();
        } catch (_) {}
      }
    }
  }

  /// Saves a local file to the public Downloads directory via Platform Channel or standard storage.
  Future<String> _saveToPublicDownloads(String tempFilePath, String fileName) async {
    final mimeType = lookupMimeType(fileName) ?? 'application/octet-stream';

    if (Platform.isAndroid) {
      try {
        final result = await _channel.invokeMethod<String>('saveToDownloads', {
          'tempFilePath': tempFilePath,
          'fileName': fileName,
          'mimeType': mimeType,
          'subFolder': 'PersonalCloud',
        });
        if (result != null && result.isNotEmpty) {
          return 'Saved to $result';
        }
        return 'Saved to Downloads/PersonalCloud';
      } catch (e) {
        debugPrint('Platform Channel saveToDownloads error: $e. Using fallback.');
      }
    }

    // Fallback for iOS or Android channel fallback
    Directory? baseDir;
    try {
      if (Platform.isAndroid) {
        baseDir = Directory('/storage/emulated/0/Download');
        if (!await baseDir.exists()) {
          baseDir = await getExternalStorageDirectory();
        }
      } else {
        baseDir = await getApplicationDocumentsDirectory();
      }
    } catch (_) {
      baseDir = await getApplicationDocumentsDirectory();
    }

    if (baseDir == null) {
      throw Exception('Could not determine save path');
    }

    final targetDir = Directory('${baseDir.path}/PersonalCloud');
    if (!await targetDir.exists()) {
      try {
        await targetDir.create(recursive: true);
      } catch (_) {}
    }

    final actualDir = await targetDir.exists() ? targetDir : baseDir;
    final targetFile = File('${actualDir.path}/$fileName');
    await File(tempFilePath).copy(targetFile.path);

    return 'Saved to ${actualDir.path}/$fileName';
  }

  Future<void> _requestPermissions(FileModel file) async {
    if (Platform.isAndroid) {
      if (_isImage(file) || _isVideo(file)) {
        try {
          await Permission.photos.request();
          await Permission.videos.request();
        } catch (_) {}
      }
      try {
        await Permission.storage.request();
      } catch (_) {}
    } else if (Platform.isIOS) {
      if (_isImage(file) || _isVideo(file)) {
        try {
          await Permission.photos.request();
        } catch (_) {}
      }
    }
  }
}
