import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:personalcloud/models/file_model.dart';
import 'package:personalcloud/services/auth_service.dart';
import 'package:personalcloud/services/r2_service.dart';
import 'package:personalcloud/widgets/skeleton_loader.dart';

/// Global in-memory cache for decrypted image bytes to prevent repeated decryptions while scrolling
class _DecryptedMemoryCache {
  static final _DecryptedMemoryCache instance = _DecryptedMemoryCache._internal();
  _DecryptedMemoryCache._internal();

  final Map<String, Uint8List> _cache = {};

  Uint8List? get(String key) => _cache[key];
  void put(String key, Uint8List bytes) {
    if (_cache.length > 200) {
      _cache.remove(_cache.keys.first); // Evict oldest
    }
    _cache[key] = bytes;
  }
}

/// A high-performance widget that automatically handles on-the-fly decryption of Zero-Knowledge E2EE images
class EncryptedImageWidget extends StatelessWidget {
  final FileModel file;
  final BoxFit fit;
  final double? width;
  final double? height;
  final double borderRadius;
  final Widget? placeholder;
  final Widget? errorWidget;

  const EncryptedImageWidget({
    super.key,
    required this.file,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.borderRadius = 0,
    this.placeholder,
    this.errorWidget,
  });

  Future<Uint8List?> _loadDecryptedBytes(BuildContext context) async {
    final user = AuthService().currentUser;
    if (user == null) return null;

    final cacheKey = file.path.isNotEmpty ? file.path : file.id;

    // Check Memory Cache
    final cached = _DecryptedMemoryCache.instance.get(cacheKey);
    if (cached != null) return cached;

    // Download & Decrypt
    try {
      final r2Service = CloudflareR2Service();
      final bytes = await r2Service.downloadAndDecryptBytes(
        file.path.isNotEmpty ? file.path : (file.downloadUrl ?? ''),
        user.uid,
        isEncrypted: file.isEncrypted,
      );

      _DecryptedMemoryCache.instance.put(cacheKey, bytes);
      return bytes;
    } catch (e) {
      debugPrint('Error decrypting image ($cacheKey): $e');
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    // 1. Optimistic local file display
    if (file.localFile != null && file.localFile!.existsSync()) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: Image.file(
          file.localFile!,
          fit: fit,
          width: width,
          height: height,
        ),
      );
    }

    // 2. Legacy unencrypted files
    if (!file.isEncrypted && file.downloadUrl != null && file.downloadUrl!.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: CachedNetworkImage(
          imageUrl: file.downloadUrl!,
          cacheKey: file.path.isNotEmpty ? file.path : file.id,
          fit: fit,
          width: width,
          height: height,
          placeholder: (context, url) =>
              placeholder ??
              ShimmerImagePlaceholder(
                borderRadius: borderRadius,
                icon: Icons.image_rounded,
              ),
          errorWidget: (context, url, error) =>
              errorWidget ??
              _fallbackError(),
        ),
      );
    }

    // 3. Zero-Knowledge E2EE Decrypted Rendering
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: FutureBuilder<Uint8List?>(
        key: ValueKey('e2ee_${file.id}_${file.path}'),
        future: _loadDecryptedBytes(context),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return placeholder ??
                ShimmerImagePlaceholder(
                  borderRadius: borderRadius,
                  icon: Icons.lock_rounded,
                );
          }

          if (snapshot.hasData && snapshot.data != null && snapshot.data!.isNotEmpty) {
            return Image.memory(
              snapshot.data!,
              fit: fit,
              width: width,
              height: height,
              errorBuilder: (context, error, stackTrace) => errorWidget ?? _fallbackError(),
            );
          }

          return errorWidget ?? _fallbackError();
        },
      ),
    );
  }

  Widget _fallbackError() {
    return Container(
      width: width,
      height: height,
      color: Colors.red.withValues(alpha: 0.08),
      child: const Center(
        child: Icon(Icons.broken_image_rounded, color: Colors.redAccent, size: 24),
      ),
    );
  }
}
