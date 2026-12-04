import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;
import 'api_client.dart';

class R2UploadResult {
  final String downloadUrl;
  final String objectName;

  R2UploadResult({required this.downloadUrl, required this.objectName});
}

class CloudflareR2Service {
  static final ApiClient _api = ApiClient();
  static final Map<String, String> _urlCache = {};
  static final Map<String, DateTime> _urlCacheTimestamps = {};
  static const Duration _cacheTtl = Duration(days: 6);

  CloudflareR2Service();

  String _buildAuthenticatedUrl(String objectName) {
    final token = _api.token ?? '';
    return Uri.parse('${ApiClient.baseUrl}/api/r2/download')
        .replace(
          queryParameters: {
            'key': objectName,
            if (token.isNotEmpty) 'token': token,
          },
        )
        .toString();
  }

  /// Resolves a live, non-expiring Worker URL from `photoPath` or an old R2 presigned `photoUrl`.
  String? resolveMediaUrl(String? objectPath, String? fallbackUrl) {
    if (objectPath != null && objectPath.trim().isNotEmpty) {
      return _buildAuthenticatedUrl(objectPath.trim());
    }
    if (fallbackUrl == null || fallbackUrl.trim().isEmpty) return null;
    final trimmed = fallbackUrl.trim();
    // Repair legacy R2 presigned URLs or old Worker URLs with expired JWTs
    try {
      final uri = Uri.parse(trimmed);
      final keyParam = uri.queryParameters['key'];
      if (keyParam != null && keyParam.isNotEmpty) {
        return _buildAuthenticatedUrl(keyParam);
      }
      if (trimmed.contains('r2.cloudflarestorage.com') && uri.pathSegments.isNotEmpty) {
        final startIdx = uri.pathSegments[0] == 'personalcloud-files' ? 1 : 0;
        if (startIdx < uri.pathSegments.length) {
          final extractedKey = uri.pathSegments.sublist(startIdx).join('/');
          if (extractedKey.isNotEmpty) {
            return _buildAuthenticatedUrl(extractedKey);
          }
        }
      }
    } catch (_) {}
    return trimmed;
  }

  Future<R2UploadResult> uploadFile(
    File file,
    String userId,
    String? category, {
    String? customFileName,
    void Function(int sent, int total)? onProgress,
  }) => _uploadImpl(
    file,
    userId,
    category,
    customFileName: customFileName,
    onProgress: onProgress,
  );

  Future<R2UploadResult> _uploadImpl(
    File file,
    String userId,
    String? category, {
    String? customFileName,
    void Function(int sent, int total)? onProgress,
  }) async {
    final fileName = customFileName ?? path.basename(file.path);
    final sanitizedName = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final folder = (category != null && category.isNotEmpty)
        ? category
        : 'files';
    final objectName = 'users/$userId/$folder/${timestamp}_$sanitizedName';

    final bytes = await file.readAsBytes();
    onProgress?.call(0, bytes.length);
    await _api.uploadBytes(objectName, bytes);
    onProgress?.call(bytes.length, bytes.length);

    final url = _buildAuthenticatedUrl(objectName);
    _urlCache[objectName] = url;
    _urlCacheTimestamps[objectName] = DateTime.now();
    return R2UploadResult(downloadUrl: url, objectName: objectName);
  }

  String? getCachedUrlSync(String objectName) {
    if (objectName.isEmpty) return null;
    final now = DateTime.now();
    if (_urlCache.containsKey(objectName)) {
      final timestamp = _urlCacheTimestamps[objectName];
      if (timestamp != null && now.difference(timestamp) < _cacheTtl) {
        return _urlCache[objectName];
      }
    }
    return null;
  }

  Future<String> getPresignedUrl(
    String objectName, {
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh) {
      final cached = getCachedUrlSync(objectName);
      if (cached != null) return cached;
    }
    final url = _buildAuthenticatedUrl(objectName);
    _urlCache[objectName] = url;
    _urlCacheTimestamps[objectName] = DateTime.now();
    return url;
  }

  void clearUrlCache([String? objectName]) {
    if (objectName != null) {
      _urlCache.remove(objectName);
      _urlCacheTimestamps.remove(objectName);
    } else {
      _urlCache.clear();
      _urlCacheTimestamps.clear();
    }
  }

  Future<void> deleteFile(String objectName) async {
    try {
      clearUrlCache(objectName);
      await _api.deleteObject(objectName);
    } catch (e) {
      debugPrint('Error deleting file from R2: $e');
      rethrow;
    }
  }
}
