import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:personalcloud/models/file_model.dart';
import 'package:intl/intl.dart';
import 'package:dio/dio.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:gal/gal.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:personalcloud/services/firestore_service.dart';
import 'package:personalcloud/services/r2_service.dart';
import 'package:personalcloud/services/notification_service.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:personalcloud/widgets/enhanced_dialogs.dart';
import 'package:personalcloud/widgets/skeleton_loader.dart';
import 'package:photo_view/photo_view.dart';
import 'package:photo_view/photo_view_gallery.dart';
import 'package:personalcloud/widgets/encrypted_image_widget.dart';

class ImageViewerScreen extends StatefulWidget {
  final FileModel file;
  final List<FileModel> allImages;
  final int initialIndex;
  final bool isFromImportantCategory;
  final bool isImageCategory;

  const ImageViewerScreen({
    super.key,
    required this.file,
    this.allImages = const [],
    this.initialIndex = 0,
    this.isFromImportantCategory = false,
    this.isImageCategory = true,
  });

  @override
  State<ImageViewerScreen> createState() => _ImageViewerScreenState();
}

class _ImageViewerScreenState extends State<ImageViewerScreen>
    with TickerProviderStateMixin {
  late PageController _pageController;
  late int _currentIndex;
  final CloudflareR2Service _r2Service = CloudflareR2Service();

  // ── URL cache: prevents re-fetching on every rebuild ──
  final Map<String, String> _urlCache = {};

  bool _showUI = true;

  // Tracks local important state so the star updates instantly without
  // waiting for a Firestore stream rebuild.
  late bool _isImportant;
  late List<FileModel> _images;
  OverlayEntry? _notificationEntry;

  // ── Download loading & progress state ──
  final Set<String> _downloadingFileIds = {};
  final Map<String, double?> _downloadProgressMap = {};

  void _toggleUI() {
    setState(() => _showUI = !_showUI);
  }

  @override
  void initState() {
    super.initState();
    _images = List<FileModel>.from(widget.allImages.isEmpty ? [widget.file] : widget.allImages);
    _currentIndex = widget.initialIndex;
    _isImportant = _images[_currentIndex].isImportant;
    _pageController = PageController(initialPage: widget.initialIndex);

    // Pre-fetch URLs for current + adjacent images
    _prefetchUrls();
  }

  void _prefetchUrls() {
    if (_images.isEmpty) return;
    // 1. Prefetch current image first
    if (_images[_currentIndex].path.isNotEmpty) {
      _getCachedUrl(_images[_currentIndex].path);
    }
    // 2. Prefetch adjacent next & previous images immediately
    for (int offset = 1; offset < _images.length; offset++) {
      final nextIdx = _currentIndex + offset;
      if (nextIdx < _images.length && _images[nextIdx].path.isNotEmpty) {
        _getCachedUrl(_images[nextIdx].path);
      }
      final prevIdx = _currentIndex - offset;
      if (prevIdx >= 0 && _images[prevIdx].path.isNotEmpty) {
        _getCachedUrl(_images[prevIdx].path);
      }
    }
  }

  Future<String> _getCachedUrl(String filePath) async {
    if (_urlCache.containsKey(filePath)) return _urlCache[filePath]!;
    try {
      final url = await _r2Service.getPresignedUrl(filePath);
      _urlCache[filePath] = url;
      if (mounted) {
        if (url.isNotEmpty) {
          precacheImage(CachedNetworkImageProvider(url, cacheKey: filePath), context).catchError((_) {});
        }
        setState(() {});
      }
      return url;
    } catch (e) {
      _urlCache.remove(filePath);
      return '';
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    if (_notificationEntry != null) {
      try {
        _notificationEntry!.remove();
      } catch (_) {}
      _notificationEntry = null;
    }
    super.dispose();
  }

  FileModel get _currentFile {
    return _images[_currentIndex];
  }

  // ─────────────────── Toggle Important ───────────────────
  Future<void> _toggleImportant() async {
    final userId = FirebaseAuth.instance.currentUser?.uid;
    if (userId == null) return;
    final file = _currentFile;
    final newValue = !_isImportant;

    final updated = FileModel(
      id: file.id,
      name: file.name,
      path: file.path,
      type: file.type,
      dateAdded: file.dateAdded,
      isImportant: newValue,
      size: file.size,
      downloadUrl: file.downloadUrl,
      categoryId: file.categoryId,
      section: file.section,
    );

    // Optimistic local update for instant UI feedback
    setState(() {
      _isImportant = newValue;
      _images[_currentIndex] = updated;
    });

    try {
      await FirestoreService().updateFile(userId, updated);
      _showSnackBar(
        newValue ? '⭐ Added to Important' : 'Removed from Important',
      );
    } catch (e) {
      // Revert on failure
      setState(() {
        _isImportant = !newValue;
        _images[_currentIndex] = file;
      });
      _showSnackBar('Failed to update: $e', isError: true);
    }
  }

  // ─────────────────── Details Sheet ───────────────────
  void _showImageDetails() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => _buildDetailsSheet(),
    );
  }

  Widget _buildDetailsSheet() {
    final file = _currentFile;
    final dateFormat = DateFormat('MMM dd, yyyy • hh:mm a');

    return DraggableScrollableSheet(
      initialChildSize: 0.55,
      minChildSize: 0.35,
      maxChildSize: 0.92,
      builder: (ctx, scrollController) {
        return ClipRRect(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: Container(
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.88),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
                border: Border.all(color: Colors.white12),
              ),
              child: Column(
                children: [
                  // Handle
                  Container(
                    margin: const EdgeInsets.only(top: 12, bottom: 16),
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white30,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  // Header
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.info_outline_rounded,
                          color: Colors.white70,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                            'Image Details',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 18,
                            ),
                          ),
                        ),
                        // Download button
                        GestureDetector(
                          onTap: () {
                            Navigator.pop(ctx);
                            _downloadImage(file);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  Theme.of(context).colorScheme.primary,
                                  Theme.of(context).colorScheme.secondary,
                                ],
                              ),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.download_rounded,
                                  color: Colors.white,
                                  size: 16,
                                ),
                                SizedBox(width: 6),
                                Text(
                                  'Save',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Divider(color: Colors.white12, height: 1),
                  // Details list
                  Expanded(
                    child: FutureBuilder<Map<String, String>>(
                      future: _getImageMetadata(file),
                      builder: (context, metaSnap) {
                        return ListView(
                          controller: scrollController,
                          padding: EdgeInsets.all(20),
                          children: [
                            _detailTile(
                              Icons.image_outlined,
                              'File Name',
                              file.name,
                            ),
                            _detailTile(
                              Icons.storage_outlined,
                              'File Size',
                              file.size,
                            ),
                            if (metaSnap.hasData &&
                                metaSnap.data!['resolution'] != null)
                              _detailTile(
                                Icons.photo_size_select_large_outlined,
                                'Resolution',
                                metaSnap.data!['resolution']!,
                              ),
                            if (metaSnap.hasData &&
                                metaSnap.data!['dimensions'] != null)
                              _detailTile(
                                Icons.aspect_ratio_outlined,
                                'Dimensions',
                                metaSnap.data!['dimensions']!,
                              ),
                            _detailTile(
                              Icons.calendar_today_outlined,
                              'Added On',
                              dateFormat.format(file.dateAdded),
                            ),
                            _detailTile(
                              file.isImportant ? Icons.star : Icons.star_border,
                              'Important',
                              file.isImportant ? 'Yes' : 'No',
                              valueColor: file.isImportant
                                  ? Colors.amber
                                  : Colors.white60,
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _detailTile(
    IconData icon,
    String label,
    String value, {
    Color? valueColor,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.white10,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: Colors.lightBlueAccent),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(color: Colors.white54, fontSize: 11),
                ),
                const SizedBox(height: 3),
                Text(
                  value,
                  style: TextStyle(
                    color: valueColor ?? Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<Map<String, String>> _getImageMetadata(FileModel file) async {
    final metadata = <String, String>{};
    try {
      ImageProvider imageProvider;
      if (file.localFile != null) {
        imageProvider = FileImage(file.localFile!);
      } else if (file.path.isNotEmpty) {
        final url = await _getCachedUrl(file.path);
        imageProvider = CachedNetworkImageProvider(url, cacheKey: file.path);
      } else if (file.downloadUrl != null) {
        imageProvider = CachedNetworkImageProvider(file.downloadUrl!);
      } else {
        return metadata;
      }

      final completer = Completer<Map<String, String>>();
      imageProvider
          .resolve(ImageConfiguration())
          .addListener(
            ImageStreamListener(
              (info, _) {
                metadata['dimensions'] =
                    '${info.image.width} × ${info.image.height}';
                metadata['resolution'] =
                    '${(info.image.width * info.image.height / 1000000).toStringAsFixed(1)} MP';
                if (!completer.isCompleted) completer.complete(metadata);
              },
              onError: (_, _) {
                if (!completer.isCompleted) completer.complete(metadata);
              },
            ),
          );
      return completer.future.timeout(
        Duration(seconds: 5),
        onTimeout: () => metadata,
      );
    } catch (_) {
      return metadata;
    }
  }

  // ─────────────────── Download ───────────────────
  Future<void> _downloadImage(FileModel file) async {
    if (_downloadingFileIds.contains(file.id)) return;

    if (file.path.isEmpty &&
        file.downloadUrl == null &&
        file.localFile == null) {
      _showSnackBar('No image source available', isError: true);
      return;
    }

    try {
      PermissionStatus status = PermissionStatus.denied;
      if (Platform.isAndroid) {
        try {
          status = await Permission.photos.request();
        } catch (_) {}
        if (!status.isGranted) status = await Permission.storage.request();
      } else {
        status = await Permission.photos.request();
      }

      if (!status.isGranted && status != PermissionStatus.limited) {
        _showSnackBar('Storage permission denied', isError: true);
        return;
      }

      if (mounted) {
        setState(() {
          _downloadingFileIds.add(file.id);
          _downloadProgressMap[file.id] = null;
        });
      }

      Uint8List imageBytes;
      if (file.localFile != null) {
        imageBytes = await file.localFile!.readAsBytes();
      } else {
        final dio = Dio();
        String url = file.downloadUrl ?? '';
        if (file.path.isNotEmpty) {
          url = await _getCachedUrl(file.path);
        }

        final notificationId = file.id.hashCode;
        await NotificationService().showProgressNotification(
          id: notificationId,
          title: 'Downloading ${file.name}',
          body: '0%',
          progress: 0,
          maxProgress: 100,
        );

        final response = await dio.get(
          url,
          options: Options(responseType: ResponseType.bytes),
          onReceiveProgress: (received, total) {
            if (total > 0 && mounted) {
              final progress = (received / total * 100).toInt();
              setState(() {
                _downloadProgressMap[file.id] = received / total;
              });
              NotificationService().showProgressNotification(
                id: notificationId,
                title: 'Downloading ${file.name}',
                body: '$progress%',
                progress: progress,
                maxProgress: 100,
              );
            }
          },
        );
        imageBytes = Uint8List.fromList(response.data);

        await NotificationService().showFinishedNotification(
          id: notificationId,
          title: 'Download Complete',
          body: '${file.name} downloaded successfully',
          isSuccess: true,
        );
      }

      await Gal.putImageBytes(
        imageBytes,
        name: file.name.replaceAll(RegExp(r'[^\w\s\-\.]'), '_'),
      );

      _showSnackBar('Saved to Gallery ✓');
    } catch (e) {
      await NotificationService().showFinishedNotification(
        id: file.id.hashCode,
        title: 'Download Failed ✗',
        body: file.name,
        isSuccess: false,
      );
      _showSnackBar('Download failed: $e', isError: true);
    } finally {
      if (mounted) {
        setState(() {
          _downloadingFileIds.remove(file.id);
          _downloadProgressMap.remove(file.id);
        });
      }
    }
  }

  // ─────────────────── Copy / Move ───────────────────



  void _showRenameDialog(BuildContext context, FileModel file) async {
    final newName = await EnhancedDialog.showRenameDialog(
      context: context,
      currentName: file.name,
      title: 'Rename File',
      hint: 'Enter new name',
    );

    if (newName != null && newName != file.name) {
      final userId = FirebaseAuth.instance.currentUser?.uid;
      if (userId != null) {
        final updatedFile = FileModel(
          id: file.id,
          name: newName,
          path: file.path,
          type: file.type,
          dateAdded: file.dateAdded,
          isImportant: file.isImportant,
          size: file.size,
          downloadUrl: file.downloadUrl,
          categoryId: file.categoryId,
          section: file.section,
        );
        await FirestoreService().updateFile(userId, updatedFile);
        if (mounted) {
          _showSnackBar('File renamed successfully ✓');
          Navigator.pop(
            context,
          ); // Optional: close it so parent can show the fresh data
        }
      }
    }
  }

  void _confirmDelete(BuildContext context, FileModel file) async {
    final confirmed = await EnhancedDialog.showDeleteConfirmation(
      context: context,
      title: 'Delete File?',
      message: 'Are you sure you want to move "${file.name}" to Trash?',
      confirmText: 'Delete',
      cancelText: 'Cancel',
    );

    if (confirmed == true) {
      final userId = FirebaseAuth.instance.currentUser?.uid;
      if (userId != null) {
        await FirestoreService().softDeleteFile(userId, file.id);
        if (mounted) {
          _showSnackBar('Moved to Trash ✓');
          Navigator.pop(context); // Close the image viewer after delete
        }
      }
    }
  }

  void _showSnackBar(String message, {bool isError = false}) {
    if (!mounted) return;
    EnhancedDialog.showNotification(context, message, isError: isError);
  }

  // ─────────────────── BUILD ───────────────────
  @override
  Widget build(BuildContext context) {
    final hasMultiple = _images.length > 1;

    return Scaffold(
      backgroundColor: Colors.black,
      extendBodyBehindAppBar: true,
      extendBody: true,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // ── Image viewer ──
          GestureDetector(
            onTap: _toggleUI,
            onVerticalDragEnd: (d) {
              if ((d.primaryVelocity ?? 0) > 600) Navigator.pop(context);
              if ((d.primaryVelocity ?? 0) < -600) _showImageDetails();
            },
            child: Container(
              color: Colors.black,
              width: double.infinity,
              height: double.infinity,
              child: hasMultiple
                  ? PhotoViewGallery.builder(
                      pageController: _pageController,
                      onPageChanged: (i) => setState(() {
                        _currentIndex = i;
                        _isImportant = _images[i].isImportant;
                      }),
                      itemCount: _images.length,
                      scrollPhysics: const BouncingScrollPhysics(
                        parent: AlwaysScrollableScrollPhysics(),
                      ),
                      backgroundDecoration: const BoxDecoration(
                        color: Colors.black,
                      ),
                      gaplessPlayback: true,
                      builder: (context, i) {
                        final file = _images[i];
                        if (file.localFile != null) {
                          return PhotoViewGalleryPageOptions(
                            imageProvider: FileImage(file.localFile!),
                            initialScale: PhotoViewComputedScale.contained,
                            minScale: PhotoViewComputedScale.contained,
                            maxScale: PhotoViewComputedScale.covered * 4.1,
                            heroAttributes: PhotoViewHeroAttributes(tag: 'img_${file.id}'),
                          );
                        }

                        if (file.isEncrypted) {
                          return PhotoViewGalleryPageOptions.customChild(
                            child: EncryptedImageWidget(
                              file: file,
                              fit: BoxFit.contain,
                            ),
                            initialScale: PhotoViewComputedScale.contained,
                            minScale: PhotoViewComputedScale.contained,
                            maxScale: PhotoViewComputedScale.covered * 4.1,
                            heroAttributes: PhotoViewHeroAttributes(tag: 'img_${file.id}'),
                          );
                        }

                        final String? cachedUrl = _urlCache[file.path] ??
                            ((file.path.isEmpty && file.downloadUrl != null && file.downloadUrl!.isNotEmpty)
                                ? file.downloadUrl
                                : null);
                        if (cachedUrl != null && cachedUrl.isNotEmpty) {
                          return PhotoViewGalleryPageOptions(
                            imageProvider: CachedNetworkImageProvider(
                              cachedUrl,
                              cacheKey: file.path.isNotEmpty ? file.path : file.id,
                            ),
                            initialScale: PhotoViewComputedScale.contained,
                            minScale: PhotoViewComputedScale.contained,
                            maxScale: PhotoViewComputedScale.covered * 4.1,
                            heroAttributes: PhotoViewHeroAttributes(tag: 'img_${file.id}'),
                            errorBuilder: (context, error, stackTrace) => Center(
                              child: Icon(
                                Icons.broken_image_outlined,
                                color: Theme.of(context).brightness == Brightness.dark ? Colors.white38 : Colors.black38,
                                size: 60,
                              ),
                            ),
                          );
                        }

                        return PhotoViewGalleryPageOptions.customChild(
                          child: _buildImageViewerWidget(file),
                          initialScale: PhotoViewComputedScale.contained,
                          minScale: PhotoViewComputedScale.contained,
                          maxScale: PhotoViewComputedScale.covered * 4.1,
                        );
                      },
                    )
                  : (_currentFile.localFile != null ||
                          (!_currentFile.isEncrypted &&
                              _urlCache[_currentFile.path] != null &&
                              _urlCache[_currentFile.path]!.isNotEmpty))
                      ? PhotoView(
                          imageProvider: _currentFile.localFile != null
                              ? FileImage(_currentFile.localFile!)
                              : CachedNetworkImageProvider(
                                  _urlCache[_currentFile.path]!,
                                  cacheKey: _currentFile.path,
                                ),
                          initialScale: PhotoViewComputedScale.contained,
                          minScale: PhotoViewComputedScale.contained,
                          maxScale: PhotoViewComputedScale.covered * 4.1,
                          gaplessPlayback: true,
                          heroAttributes:
                              PhotoViewHeroAttributes(tag: 'img_${_currentFile.id}'),
                        )
                      : PhotoView.customChild(
                          initialScale: PhotoViewComputedScale.contained,
                          minScale: PhotoViewComputedScale.contained,
                          maxScale: PhotoViewComputedScale.covered * 4.1,
                          child: _buildImageViewerWidget(_currentFile),
                        ),
            ),
          ),

          // ── Top bar ──
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: AnimatedSlide(
              duration: Duration(milliseconds: 250),
              offset: _showUI ? Offset.zero : Offset(0, -1),
              child: AnimatedOpacity(
                duration: Duration(milliseconds: 250),
                opacity: _showUI ? 1.0 : 0.0,
                child: IgnorePointer(
                  ignoring: !_showUI,
                  child: _buildTopBar(hasMultiple),
                ),
              ),
            ),
          ),

          // ── Bottom action bar ──
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: AnimatedSlide(
              duration: Duration(milliseconds: 250),
              offset: _showUI ? Offset.zero : Offset(0, 1),
              child: AnimatedOpacity(
                duration: Duration(milliseconds: 250),
                opacity: _showUI ? 1.0 : 0.0,
                child: IgnorePointer(
                  ignoring: !_showUI,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (hasMultiple)
                        Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: _buildPageDots(),
                        ),
                      _buildBottomBar(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─── Top bar content ───
  Widget _buildTopBar(bool hasMultiple) {
    return Container(
      padding: EdgeInsets.fromLTRB(
        8,
        MediaQuery.of(context).padding.top + 4,
        8,
        16,
      ),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.black.withValues(alpha: 0.78),
            Colors.transparent,
          ],
        ),
      ),
      child: Row(
        children: [
          // Back button
          GestureDetector(
            onTap: () => Navigator.pop(context),
            child: Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.55),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
              ),
              child: const Icon(
                Icons.arrow_back_ios_new_rounded,
                color: Colors.white,
                size: 18,
              ),
            ),
          ),
          const SizedBox(width: 10),
          // Title
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _currentFile.name,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
                    shadows: [
                      Shadow(color: Colors.black87, blurRadius: 6),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (hasMultiple)
                  Text(
                    '${_currentIndex + 1} / ${_images.length}',
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 12,
                      shadows: [
                        Shadow(color: Colors.black87, blurRadius: 4),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          // More button
          GestureDetector(
            onTap: _showOptionsMenu,
            child: Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.55),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
              ),
              child: const Icon(
                Icons.more_vert_rounded,
                color: Colors.white,
                size: 20,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showOptionsMenu() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => ClipRRect(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            padding: EdgeInsets.fromLTRB(20, 16, 20, 32),
            decoration: BoxDecoration(
              color: Colors.black.withOpacity(0.88),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(24),
              ),
              border: Border.all(color: Colors.white12),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 20),
                  decoration: BoxDecoration(
                    color: Colors.white30,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                _optionTile(
                  Icons.info_outline_rounded,
                  'Image Details',
                  Colors.lightBlueAccent,
                  () {
                    Navigator.pop(context);
                    _showImageDetails();
                  },
                ),
                const SizedBox(height: 16),
                // Divider with label
                Row(
                  children: [
                    const Expanded(child: Divider(color: Colors.white12)),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Text(
                        'Danger Zone',
                        style: TextStyle(
                          color: Colors.red.shade300,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 1,
                        ),
                      ),
                    ),
                    const Expanded(child: Divider(color: Colors.white12)),
                  ],
                ),
                const SizedBox(height: 12),
                _optionTile(
                  Icons.edit_rounded,
                  'Rename File',
                  Colors.orangeAccent,
                  () {
                    Navigator.pop(context);
                    _showRenameDialog(context, _currentFile);
                  },
                ),
                _optionTile(
                  Icons.delete_rounded,
                  'Delete File',
                  Colors.redAccent,
                  () {
                    Navigator.pop(context);
                    _confirmDelete(context, _currentFile);
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _optionTile(
    IconData icon,
    String label,
    Color color,
    VoidCallback onTap,
  ) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: color.withOpacity(0.15),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, color: color, size: 20),
      ),
      title: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w500,
          fontSize: 15,
        ),
      ),
      trailing: const Icon(
        Icons.arrow_forward_ios_rounded,
        color: Colors.white30,
        size: 14,
      ),
      onTap: onTap,
    );
  }

  // ─── Bottom action bar content ───
  Widget _buildBottomBar() {
    final isDownloading = _downloadingFileIds.contains(_currentFile.id);
    final progress = _downloadProgressMap[_currentFile.id];

    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          padding: EdgeInsets.fromLTRB(
            24,
            16,
            24,
            MediaQuery.of(context).padding.bottom + 16,
          ),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.bottomCenter,
              end: Alignment.topCenter,
              colors: [
                Colors.black.withValues(alpha: 0.85),
                Colors.black.withValues(alpha: 0.4),
              ],
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _bottomAction(
                Icons.download_rounded,
                isDownloading
                    ? (progress != null ? '${(progress * 100).toInt()}%' : 'Saving…')
                    : 'Save',
                isDownloading ? () {} : () => _downloadImage(_currentFile),
                isLoading: isDownloading,
                progress: progress,
              ),
              _bottomAction(
                Icons.info_outline_rounded,
                'Details',
                _showImageDetails,
              ),
              // ── Star / Favourite button ──
              GestureDetector(
                onTap: _toggleImportant,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      curve: Curves.easeOut,
                      padding: const EdgeInsets.all(13),
                      decoration: BoxDecoration(
                        color: _isImportant
                            ? Colors.amber.withValues(alpha: 0.22)
                            : Colors.white.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: _isImportant
                              ? Colors.amber.withValues(alpha: 0.6)
                              : Colors.white.withValues(alpha: 0.25),
                        ),
                        boxShadow: _isImportant
                            ? [
                                BoxShadow(
                                  color: Colors.amber.withValues(alpha: 0.35),
                                  blurRadius: 12,
                                  spreadRadius: 1,
                                ),
                              ]
                            : null,
                      ),
                      child: Icon(
                        _isImportant
                            ? Icons.star_rounded
                            : Icons.star_border_rounded,
                        color: _isImportant ? Colors.amber : Colors.white,
                        size: 22,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _isImportant ? 'Starred' : 'Star',
                      style: TextStyle(
                        color: _isImportant ? Colors.amber : Colors.white70,
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              _bottomAction(Icons.tune_rounded, 'More', _showOptionsMenu),
            ],
          ),
        ),
      ),
    );
  }

  Widget _bottomAction(
    IconData icon,
    String label,
    VoidCallback onTap, {
    bool isLoading = false,
    double? progress,
  }) {
    final primaryColor = Theme.of(context).colorScheme.primary;
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: isLoading
                  ? primaryColor.withValues(alpha: 0.22)
                  : Colors.white.withValues(alpha: 0.12),
              shape: BoxShape.circle,
              border: Border.all(
                color: isLoading
                    ? primaryColor.withValues(alpha: 0.7)
                    : Colors.white.withValues(alpha: 0.25),
              ),
              boxShadow: isLoading
                  ? [
                      BoxShadow(
                        color: primaryColor.withValues(alpha: 0.35),
                        blurRadius: 12,
                        spreadRadius: 1,
                      ),
                    ]
                  : null,
            ),
            child: isLoading
                ? SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      value: progress,
                      strokeWidth: 2.4,
                      valueColor: AlwaysStoppedAnimation<Color>(primaryColor),
                      backgroundColor: Colors.white24,
                    ),
                  )
                : Icon(icon, color: Colors.white, size: 22),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: TextStyle(
              color: isLoading ? primaryColor : Colors.white70,
              fontSize: 11,
              fontWeight: isLoading ? FontWeight.bold : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  // ─── Page dots ───
  Widget _buildPageDots() {
    final count = _images.length;
    if (count <= 1 || count > 20) return SizedBox.shrink();
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(count, (i) {
          final active = i == _currentIndex;
          return GestureDetector(
            onTap: () {
              _pageController.animateToPage(
                i,
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
              );
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOutCubic,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: active ? 20 : 6,
              height: 6,
              decoration: BoxDecoration(
                color: active
                    ? Theme.of(context).colorScheme.primary
                    : Colors.white.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(3),
                boxShadow: active
                    ? [
                        BoxShadow(
                          color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.6),
                          blurRadius: 6,
                        ),
                      ]
                    : null,
              ),
            ),
          );
        }),
      ),
    );
  }

  // ─── Image viewer content ───
  Widget _buildImageViewerWidget(FileModel file) {
    Widget imageWidget;

    if (file.localFile != null) {
      imageWidget = Image.file(file.localFile!, fit: BoxFit.contain);
    } else if (file.isEncrypted) {
      imageWidget = EncryptedImageWidget(
        file: file,
        fit: BoxFit.contain,
        placeholder: const ShimmerImagePlaceholder(
          borderRadius: 0,
          icon: Icons.lock_rounded,
        ),
      );
    } else if (file.path.isNotEmpty) {
      if (_urlCache.containsKey(file.path)) {
        imageWidget = CachedNetworkImage(
          imageUrl: _urlCache[file.path]!,
          cacheKey: file.path,
          fit: BoxFit.contain,
          fadeInDuration: const Duration(milliseconds: 80),
          errorWidget: (_, _, _) => const Center(
            child: Icon(
              Icons.broken_image_outlined,
              color: Colors.white38,
              size: 60,
            ),
          ),
        );
      } else {
        imageWidget = FutureBuilder<String>(
          key: ValueKey(file.path),
          future: _getCachedUrl(file.path),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const Center(
                child: Icon(
                  Icons.broken_image_outlined,
                  color: Colors.white38,
                  size: 60,
                ),
              );
            }
            if (!snapshot.hasData) {
              return const ShimmerImagePlaceholder(
                borderRadius: 0,
                icon: Icons.photo_outlined,
              );
            }
            return CachedNetworkImage(
              imageUrl: snapshot.data!,
              cacheKey: file.path,
              fit: BoxFit.contain,
              fadeInDuration: const Duration(milliseconds: 80),
              progressIndicatorBuilder: (_, _, progress) => Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 48,
                      height: 48,
                      child: CircularProgressIndicator(
                        color: Colors.white70,
                        value: progress.progress,
                        strokeWidth: 2.5,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      progress.progress != null
                          ? '${(progress.progress! * 100).toStringAsFixed(0)}%'
                          : 'Loading…',
                      style: const TextStyle(color: Colors.white60, fontSize: 13),
                    ),
                  ],
                ),
              ),
              errorWidget: (_, _, _) => const Center(
                child: Icon(
                  Icons.broken_image_outlined,
                  color: Colors.white38,
                  size: 60,
                ),
              ),
            );
          },
        );
      }
    } else {
      // Edge case: no localFile, no path, no downloadUrl
      imageWidget = Center(
        child: Icon(
          Icons.broken_image_outlined,
          color: (Theme.of(context).brightness == Brightness.dark ? Colors.white38 : Colors.black38),
          size: 60,
        ),
      );
    }

    return imageWidget;
  }
}

