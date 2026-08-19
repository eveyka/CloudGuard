import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:minio/minio.dart';
import 'package:path/path.dart' as path;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:personalcloud/services/encryption_service.dart';

class R2UploadResult {
  final String downloadUrl;
  final String objectName;
  final bool isEncrypted;

  R2UploadResult({
    required this.downloadUrl,
    required this.objectName,
    this.isEncrypted = true,
  });
}

class CloudflareR2Service {
  static Minio? _minio;
  static String? _bucketName;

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
      throw Exception('Cloudflare R2 is not configured by the administrator.');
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

  /// Uploads a file to Cloudflare R2 with Zero-Knowledge Client-Side AES-256 Encryption.
  Future<R2UploadResult> uploadFile(
    File file,
    String userId,
    String categoryName, {
    bool encrypt = true,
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

    // 1. Perform Client-Side Encryption if requested
    File uploadTargetFile = file;
    File? tempEncryptedFile;

    if (encrypt) {
      tempEncryptedFile = await EncryptionService.instance.encryptLocalFile(file, userId);
      uploadTargetFile = tempEncryptedFile;
    }

    try {
      final totalSize = await uploadTargetFile.length();
      int bytesSent = 0;

      // Wrap the file read stream to intercept chunks and track progress in real-time
      final Stream<Uint8List> uploadStream = uploadTargetFile.openRead().cast<Uint8List>().map((chunk) {
        bytesSent += chunk.length;
        if (onProgress != null) {
          onProgress(bytesSent, totalSize);
        }
        return chunk;
      });

      // Upload encrypted payload to Cloudflare R2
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
        expires: 60 * 60 * 24 * 7, // 7 days
      );

      return R2UploadResult(
        downloadUrl: url,
        objectName: objectName,
        isEncrypted: encrypt,
      );
    } finally {
      // Clean up temporary encrypted local file
      if (tempEncryptedFile != null && await tempEncryptedFile.exists()) {
        try {
          await tempEncryptedFile.delete();
        } catch (_) {}
      }
    }
  }

  /// Generates a presigned GET URL for an object in R2.
  Future<String> getPresignedUrl(String objectName) async {
    try {
      await _ensureInitialized();
      return await _minio!.presignedGetObject(
        _bucketName!,
        objectName,
        expires: 60 * 60 * 24 * 7, // 7 days
      );
    } catch (e) {
      debugPrint('Error generating presigned URL: $e');
      rethrow;
    }
  }

  /// Downloads encrypted file from R2 and decrypts in-memory, returning raw plain bytes.
  Future<Uint8List> downloadAndDecryptBytes(
    String objectNameOrUrl,
    String userId, {
    bool isEncrypted = true,
  }) async {
    String url = objectNameOrUrl;
    if (!url.startsWith('http')) {
      url = await getPresignedUrl(objectNameOrUrl);
    }

    final response = await http.get(Uri.parse(url));
    if (response.statusCode != 200) {
      throw HttpException('Failed to download object from R2: ${response.statusCode}');
    }

    final rawBytes = response.bodyBytes;
    if (!isEncrypted) {
      return rawBytes;
    }

    return await EncryptionService.instance.decryptBytes(rawBytes, userId);
  }

  /// Downloads and decrypts an encrypted file to temporary disk storage for media playback.
  Future<File> downloadAndDecryptFile(
    String objectNameOrUrl,
    String userId, {
    bool isEncrypted = true,
    String? extension,
  }) async {
    final bytes = await downloadAndDecryptBytes(
      objectNameOrUrl,
      userId,
      isEncrypted: isEncrypted,
    );

    final tempDir = await getTemporaryDirectory();
    final ext = extension ?? '.dat';
    final tempFile = File(path.join(tempDir.path, 'e2ee_dec_${DateTime.now().millisecondsSinceEpoch}$ext'));
    await tempFile.writeAsBytes(bytes, flush: true);
    return tempFile;
  }

  Future<void> deleteFile(String objectName) async {
    try {
      await _ensureInitialized();
      await _minio!.removeObject(_bucketName!, objectName);
    } catch (e) {
      debugPrint('Error deleting file from R2: $e');
      rethrow;
    }
  }
}

