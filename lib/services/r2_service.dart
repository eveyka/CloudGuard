import 'dart:io';
import 'dart:typed_data';
import 'package:minio/minio.dart';
import 'package:minio/models.dart';
import 'package:path/path.dart' as path;

class R2UploadResult {
  final String downloadUrl;
  final String objectName;

  R2UploadResult({required this.downloadUrl, required this.objectName});
}

class CloudflareR2Service {
  // Using user provided credentials
  // IMPORTANT: In a production app, these should safely stored or proxied via backend.
  static const String _accessKey = '57c445f708005d52e10505b5b5c18390';
  static const String _secretKey =
      '3190b0d9fafb9c00e6bc9584482279b1e2d5deb2dfb0d93fa575eea3ec12806e';
  // The specific endpoint + bucket logic for R2
  // R2 Endpoint: https://<accountid>.r2.cloudflarestorage.com
  static const String _endpoint =
      '36a8bb867350b82ee35884892f318b8c.r2.cloudflarestorage.com';
  static const String _bucketName =
      'personalcloud-files'; // User didn't specify bucket, picking a sensible default or will need to ask.

  late Minio _minio;

  CloudflareR2Service() {
    _minio = Minio(
      endPoint: _endpoint,
      accessKey: _accessKey,
      secretKey: _secretKey,
      useSSL: true,
      region: 'auto',
    );
  }

  Future<R2UploadResult> uploadFile(
    File file,
    String userId,
    String categoryName,
  ) async {
    final fileName =
        '${DateTime.now().millisecondsSinceEpoch}_${path.basename(file.path)}';

    // Sanitize category name (lowercase, replace spaces with underscores)
    final safeCategory = categoryName.trim().toLowerCase().replaceAll(
      RegExp(r'\s+'),
      '_',
    );

    // New Structure: userId/category_name/filename
    final objectName = '$userId/$safeCategory/$fileName';

    // Check if bucket exists
    if (!(await _minio.bucketExists(_bucketName))) {
      await _minio.makeBucket(_bucketName);
    }

    // Upload
    await _minio.putObject(
      _bucketName,
      objectName,
      file.openRead().cast<Uint8List>(),
      size: await file.length(),
    );

    // Generate a presigned URL for viewing
    final url = await _minio.presignedGetObject(
      _bucketName,
      objectName,
      expires: 60 * 60 * 24 * 7,
    ); // 7 days

    return R2UploadResult(downloadUrl: url, objectName: objectName);
  }

  Future<String> getPresignedUrl(String objectName) async {
    try {
      return await _minio.presignedGetObject(
        _bucketName,
        objectName,
        expires: 60 * 60 * 24 * 7, // 7 days
      );
    } catch (e) {
      print('Error generating presigned URL: $e');
      rethrow;
    }
  }

  Future<void> deleteFile(String objectName) async {
    try {
      await _minio.removeObject(_bucketName, objectName);
    } catch (e) {
      print('Error deleting file from R2: $e');
      rethrow;
    }
  }
}
