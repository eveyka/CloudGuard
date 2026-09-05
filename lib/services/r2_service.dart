import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:minio/minio.dart';
import 'package:path/path.dart' as path;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';


class R2UploadResult {
  final String downloadUrl;
  final String objectName;

  R2UploadResult({required this.downloadUrl, required this.objectName});
}

class CloudflareR2Service {
  static Minio? _minio;
  static String? _bucketName;
  static final Map<String, String> _urlCache = {};
  static final Map<String, DateTime> _urlCacheTimestamps = {};
  static final Map<String, Future<String>> _inFlightRequests = {};
  static const Duration _cacheTtl = Duration(days: 6);

  CloudflareR2Service();

  /// Helper to ensure the Minio client is initialized with credentials from Firestore.
  Future<void> _ensureInitialized() async {
    if (_minio != null) return;

    const secureStorage = FlutterSecureStorage();
    final prefs = await SharedPreferences.getInstance();

    String accessKey = await secureStorage.read(key: 'r2_access_key') ?? '';
    String secretKey = await secureStorage.read(key: 'r2_secret_key') ?? '';
    String endpoint = prefs.getString('r2_endpoint') ?? '';
    _bucketName = prefs.getString('r2_bucket_name') ?? '';

    // Migration from old plaintext SharedPreferences if present
    final oldAccessKey = prefs.getString('r2_access_key');
    final oldSecretKey = prefs.getString('r2_secret_key');
    if (oldAccessKey != null && oldAccessKey.isNotEmpty && accessKey.isEmpty) {
      accessKey = oldAccessKey;
      await secureStorage.write(key: 'r2_access_key', value: accessKey);
      await prefs.remove('r2_access_key');
    }
    if (oldSecretKey != null && oldSecretKey.isNotEmpty && secretKey.isEmpty) {
      secretKey = oldSecretKey;
      await secureStorage.write(key: 'r2_secret_key', value: secretKey);
      await prefs.remove('r2_secret_key');
    }

    if (accessKey.isEmpty ||
        secretKey.isEmpty ||
        endpoint.isEmpty ||
        _bucketName == null ||
        _bucketName!.isEmpty) {
      // Try fetching from Firestore with retry and backoff
      int retries = 3;
      Duration delay = const Duration(seconds: 1);
      bool fetchSuccess = false;

      for (int i = 0; i < retries; i++) {
        try {
          final doc = await FirebaseFirestore.instance
              .collection('settings')
              .doc('app_config')
              .get();

          if (doc.exists && doc.data() != null) {
            final data = doc.data()!;
            accessKey = data['r2_access_key'] as String? ?? '';
            secretKey = data['r2_secret_key'] as String? ?? '';
            endpoint = data['r2_endpoint'] as String? ?? '';
            _bucketName = data['r2_bucket_name'] as String? ?? '';
            fetchSuccess = true;
          }
          break; // Success, break retry loop
        } catch (e) {
          debugPrint('R2 config fetch attempt ${i + 1} failed: $e');
          if (i == retries - 1) {
            break;
          }
          await Future.delayed(delay);
          delay = delay * 2;
        }
      }

      // If Firestore fetch succeeded, save to cache
      if (fetchSuccess && accessKey.isNotEmpty) {
        try {
          await secureStorage.write(key: 'r2_access_key', value: accessKey);
          await secureStorage.write(key: 'r2_secret_key', value: secretKey);
          await prefs.setString('r2_endpoint', endpoint);
          await prefs.setString('r2_bucket_name', _bucketName!);
          
          // Ensure old insecure keys are deleted if we successfully retrieved new ones
          await prefs.remove('r2_access_key');
          await prefs.remove('r2_secret_key');
        } catch (e) {
          debugPrint('Error caching R2 config securely: $e');
        }
      }
    }

    if (accessKey.isEmpty ||
        secretKey.isEmpty ||
        endpoint.isEmpty ||
        _bucketName == null ||
        _bucketName!.isEmpty) {
      throw Exception('Cloud storage is not configured by the administrator.');
    }

    // Minio's endPoint must be a plain hostname — strip scheme and trailing slashes
    // e.g. "https://abc.r2.cloudflarestorage.com/" → "abc.r2.cloudflarestorage.com"
    String cleanEndpoint = endpoint.trim();
    final bool useSSL = !cleanEndpoint.toLowerCase().startsWith('http://');

    if (cleanEndpoint.startsWith('https://')) {
      cleanEndpoint = cleanEndpoint.substring('https://'.length);
    } else if (cleanEndpoint.startsWith('http://')) {
      cleanEndpoint = cleanEndpoint.substring('http://'.length);
    }
    cleanEndpoint = cleanEndpoint.replaceAll(RegExp(r'/+$'), ''); // remove trailing /

    // Resolve localhost / 127.0.0.1 for Android emulator to connect to local MinIO host machine
    if (Platform.isAndroid) {
      if (cleanEndpoint.startsWith('localhost')) {
        cleanEndpoint = cleanEndpoint.replaceFirst('localhost', '10.0.2.2');
      } else if (cleanEndpoint.startsWith('127.0.0.1')) {
        cleanEndpoint = cleanEndpoint.replaceFirst('127.0.0.1', '10.0.2.2');
      }
    }

    int? portVal;
    if (cleanEndpoint.contains(':')) {
      final parts = cleanEndpoint.split(':');
      cleanEndpoint = parts[0];
      portVal = int.tryParse(parts[1]);
    }

    _minio = Minio(
      endPoint: cleanEndpoint,
      port: portVal,
      accessKey: accessKey,
      secretKey: secretKey,
      useSSL: useSSL,
      region: 'auto',
    );
  }

  Future<R2UploadResult> uploadFile(
    File file,
    String userId,
    String categoryName, {
    void Function(int sent, int total)? onProgress,
  }) async {
    await _ensureInitialized();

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
    if (!(await _minio!.bucketExists(_bucketName!))) {
      await _minio!.makeBucket(_bucketName!);
    }

    final totalSize = await file.length();
    int bytesSent = 0;

    // Wrap the file read stream to intercept chunks and track progress in real-time
    final Stream<Uint8List> uploadStream = file.openRead().cast<Uint8List>().map((chunk) {
      bytesSent += chunk.length;
      if (onProgress != null) {
        onProgress(bytesSent, totalSize);
      }
      return chunk;
    });

    // Upload
    await _minio!.putObject(
      _bucketName!,
      objectName,
      uploadStream,
      size: totalSize,
    );

    // Generate a presigned URL for viewing
    final url = await _minio!.presignedGetObject(
      _bucketName!,
      objectName,
      expires: 60 * 60 * 24 * 7,
    ); // 7 days

    _urlCache[objectName] = url;
    _urlCacheTimestamps[objectName] = DateTime.now();
    return R2UploadResult(downloadUrl: url, objectName: objectName);
  }

  /// Returns a cached presigned URL immediately if available and valid, without async delay.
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

  Future<String> getPresignedUrl(String objectName, {bool forceRefresh = false}) async {
    final now = DateTime.now();
    if (!forceRefresh && _urlCache.containsKey(objectName)) {
      final timestamp = _urlCacheTimestamps[objectName];
      if (timestamp != null && now.difference(timestamp) < _cacheTtl) {
        return _urlCache[objectName]!;
      }
    }

    // Reuse pending in-flight future to avoid duplicate concurrent calls
    if (!forceRefresh && _inFlightRequests.containsKey(objectName)) {
      return _inFlightRequests[objectName]!;
    }

    final future = _generateAndCachePresignedUrl(objectName);
    _inFlightRequests[objectName] = future;
    try {
      final result = await future;
      return result;
    } finally {
      _inFlightRequests.remove(objectName);
    }
  }

  Future<String> _generateAndCachePresignedUrl(String objectName) async {
    try {
      await _ensureInitialized();
      final url = await _minio!.presignedGetObject(
        _bucketName!,
        objectName,
        expires: 60 * 60 * 24 * 7, // 7 days
      );
      _urlCache[objectName] = url;
      _urlCacheTimestamps[objectName] = DateTime.now();
      return url;
    } catch (e) {
      debugPrint('Error generating presigned URL for $objectName: $e');
      rethrow;
    }
  }

  void clearUrlCache([String? objectName]) {
    if (objectName != null) {
      _urlCache.remove(objectName);
      _urlCacheTimestamps.remove(objectName);
      _inFlightRequests.remove(objectName);
    } else {
      _urlCache.clear();
      _urlCacheTimestamps.clear();
      _inFlightRequests.clear();
    }
  }

  Future<void> deleteFile(String objectName) async {
    try {
      clearUrlCache(objectName);
      await _ensureInitialized();
      await _minio!.removeObject(_bucketName!, objectName);
    } catch (e) {
      debugPrint('Error deleting file from R2: $e');
      rethrow;
    }
  }
}
