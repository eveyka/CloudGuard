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

    // Warm up cache synchronously from R2 memory cache
    for (final img in _images) {
      if (img.path.isNotEmpty) {
        final syncUrl = _r2Service.getCachedUrlSync(img.path);
        if (syncUrl != null && syncUrl.isNotEmpty) {
          _urlCache[img.path] = syncUrl;
        }
      }
    }

    // Pre-fetch URLs for current + adjacent images
    _prefetchUrls();
  }

  void _prefetchUrls() {
    if (_images.isEmpty) return;
    if (_images[_currentIndex].path.isNotEmpty) {
      _getCachedUrl(_images[_currentIndex].path, isCurrent: true);
    }
    _prefetchAdjacent(_currentIndex);
  }

  void _prefetchAdjacent(int index) {
    for (int offset = 1; offset <= 3; offset++) {
      final nextIdx = index + offset;
      if (nextIdx < _images.length && _images[nextIdx].path.isNotEmpty) {
        _getCachedUrl(_images[nextIdx].path, isCurrent: false);
      }
      final prevIdx = index - offset;
      if (prevIdx >= 0 && _images[prevIdx].path.isNotEmpty) {
        _getCachedUrl(_images[prevIdx].path, isCurrent: false);
      }
    }
  }

  Future<String> _getCachedUrl(String filePath, {bool isCurrent = false}) async {
    if (_urlCache.containsKey(filePath)) {
      final cached = _urlCache[filePath]!;
      if (mounted && cached.isNotEmpty) {
        precacheImage(CachedNetworkImageProvider(cached, cacheKey: filePath), context).catchError((_) {});
      }
      return cached;
    }

    final syncUrl = _r2Service.getCachedUrlSync(filePath);
    if (syncUrl != null && syncUrl.isNotEmpty) {
      _urlCache[filePath] = syncUrl;
      if (mounted) {
        precacheImage(CachedNetworkImageProvider(syncUrl, cacheKey: filePath), context).catchError((_) {});
      }
      return syncUrl;
    }

    try {
      final url = await _r2Service.getPresignedUrl(filePath);
      _urlCache[filePath] = url;
      if (mounted) {
        if (url.isNotEmpty) {
          precacheImage(CachedNetworkImageProvider(url, cacheKey: filePath), context).catchError((_) {});
        }
        // Only trigger setState if this image is currently visible on screen
        // to keep swiping transitions silky smooth without frame drops
        if (isCurrent || (_currentIndex < _images.length && _images[_currentIndex].path == filePath)) {
          setState(() {});
        }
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
      initialChildSize: 0.65,
      minChildSize: 0.4,
      maxChildSize: 0.92,
      builder: (ctx, scrollController) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
            child: Container(
              decoration: BoxDecoration(
                color: const Color(0xFF141419).withValues(alpha: 0.95),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(28),
                ),
                border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
              ),
              child: Column(
                children: [
                  // Handle
                  Container(
                    margin: const EdgeInsets.only(top: 12, bottom: 16),
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),

                  // Header
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.lightBlueAccent.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.info_outline_rounded,
                            color: Colors.lightBlueAccent,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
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
                        // Close button
                        GestureDetector(
                          onTap: () => Navigator.pop(ctx),
                          child: Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.08),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.close_rounded,
                              color: Colors.white70,
                              size: 18,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Divider(color: Colors.white.withValues(alpha: 0.08), height: 1),

                  // Details Body
                  Expanded(
                    child: FutureBuilder<Map<String, String>>(
                      future: _getImageMetadata(file),
                      builder: (context, metaSnap) {
                        final resolution = metaSnap.data?['resolution'] ?? '–';
                        final dimensions = metaSnap.data?['dimensions'] ?? '–';

                        return ListView(
                          controller: scrollController,
                          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                          children: [
                            // ── 1. Tech Specs Grid (3 cards) ──
                            Row(
                              children: [
                                _metricCard(
                                  icon: Icons.aspect_ratio_rounded,
                                  iconColor: Colors.lightBlueAccent,
                                  label: 'DIMENSIONS',
                                  value: dimensions,
                                ),
                                const SizedBox(width: 10),
                                _metricCard(
                                  icon: Icons.camera_alt_outlined,
                                  iconColor: Colors.tealAccent,
                                  label: 'RESOLUTION',
                                  value: resolution,
                                ),
                                const SizedBox(width: 10),
                                _metricCard(
                                  icon: Icons.data_usage_rounded,
                                  iconColor: Colors.purpleAccent,
                                  label: 'FILE SIZE',
                                  value: file.size,
                                ),
                              ],
                            ),

                            const SizedBox(height: 18),

                            // ── 2. Structured Properties Card ──
                            Container(
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.06),
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.08),
                                ),
                              ),
                              child: Column(
                                children: [
                                  // File Name
                                  _groupedDetailRow(
                                    icon: Icons.insert_drive_file_outlined,
                                    iconColor: Colors.blueAccent,
                                    label: 'File Name',
                                    value: file.name,
                                  ),
                                  Divider(
                                    height: 1,
                                    color: Colors.white.withValues(alpha: 0.06),
                                    indent: 54,
                                    endIndent: 16,
                                  ),
                                  // Added Date
                                  _groupedDetailRow(
                                    icon: Icons.calendar_today_rounded,
                                    iconColor: Colors.indigoAccent,
                                    label: 'Added On',
                                    value: dateFormat.format(file.dateAdded),
                                  ),
                                  Divider(
                                    height: 1,
                                    color: Colors.white.withValues(alpha: 0.06),
                                    indent: 54,
                                    endIndent: 16,
                                  ),
                                  // Vault / Starred Status
                                  _groupedDetailRow(
                                    icon: file.isImportant
                                        ? Icons.star_rounded
                                        : Icons.star_border_rounded,
                                    iconColor: file.isImportant
                                        ? Colors.amber
                                        : Colors.white60,
                                    label: 'Vault Status',
                                    value: file.isImportant
                                        ? 'Important File'
                                        : 'Normal File',
                                    trailingWidget: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: file.isImportant
                                            ? Colors.amber.withValues(alpha: 0.18)
                                            : Colors.white.withValues(alpha: 0.08),
                                        borderRadius: BorderRadius.circular(20),
                                        border: Border.all(
                                          color: file.isImportant
                                              ? Colors.amber.withValues(alpha: 0.5)
                                              : Colors.white12,
                                        ),
                                      ),
                                      child: Text(
                                        file.isImportant ? 'Starred ⭐' : 'Standard',
                                        style: TextStyle(
                                          color: file.isImportant
                                              ? Colors.amber
                                              : Colors.white60,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),

                            const SizedBox(height: 24),

                            // ── 3. Bottom Save Action Button ──
                            Material(
                              color: Colors.transparent,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(16),
                                onTap: () {
                                  Navigator.pop(ctx);
                                  _downloadImage(file);
                                },
                                child: Ink(
                                  height: 48,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [
                                        Theme.of(context).colorScheme.primary,
                                        Theme.of(context).colorScheme.secondary,
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(16),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .primary
                                            .withValues(alpha: 0.35),
                                        blurRadius: 14,
                                        offset: const Offset(0, 4),
                                      ),
                                    ],
                                  ),
                                  child: const Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.download_rounded,
                                        color: Colors.white,
                                        size: 20,
                                      ),
                                      SizedBox(width: 8),
                                      Text(
                                        'Save to Gallery',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 15,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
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

  Widget _metricCard({
    required IconData icon,
    required Color iconColor,
    required String label,
    required String value,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 14, color: iconColor),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    label,
                    style: const TextStyle(
                      color: Colors.white54,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.5,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              value,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.bold,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _groupedDetailRow({
    required IconData icon,
    required Color iconColor,
    required String label,
    required String value,
    Widget? trailingWidget,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: iconColor),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white54,
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  value,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          if (trailingWidget != null) trailingWidget,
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
      return await completer.future.timeout(
        const Duration(seconds: 5),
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
            behavior: HitTestBehavior.translucent,
            onTap: _toggleUI,
            child: Container(
              color: Colors.black,
              width: double.infinity,
              height: double.infinity,
              child: hasMultiple
                  ? PhotoViewGallery.builder(
                      pageController: _pageController,
                      onPageChanged: (i) {
                        setState(() {
                          _currentIndex = i;
                          _isImportant = _images[i].isImportant;
                        });
                        _prefetchAdjacent(i);
                      },
                      itemCount: _images.length,
                      scrollPhysics: const BouncingScrollPhysics(
                        parent: PageScrollPhysics(),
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
                            onTapUp: (context, details, controllerValue) => _toggleUI(),
                          );
                        }

                        final String? cachedUrl = _urlCache[file.path] ??
                            _r2Service.getCachedUrlSync(file.path) ??
                            ((file.path.isEmpty && file.downloadUrl != null && file.downloadUrl!.isNotEmpty)
                                ? file.downloadUrl
                                : null);
                        if (cachedUrl != null && cachedUrl.isNotEmpty) {
                          _urlCache[file.path] = cachedUrl;
                          return PhotoViewGalleryPageOptions(
                            imageProvider: CachedNetworkImageProvider(
                              cachedUrl,
                              cacheKey: file.path.isNotEmpty ? file.path : file.id,
                            ),
                            initialScale: PhotoViewComputedScale.contained,
                            minScale: PhotoViewComputedScale.contained,
                            maxScale: PhotoViewComputedScale.covered * 4.1,
                            heroAttributes: PhotoViewHeroAttributes(tag: 'img_${file.id}'),
                            onTapUp: (context, details, controllerValue) => _toggleUI(),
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
                          onTapUp: (context, details, controllerValue) => _toggleUI(),
                        );
                      },
                    )
                  : (_currentFile.localFile != null ||
                          (_urlCache[_currentFile.path] != null &&
                              _urlCache[_currentFile.path]!.isNotEmpty) ||
                          (_r2Service.getCachedUrlSync(_currentFile.path) != null &&
                              _r2Service.getCachedUrlSync(_currentFile.path)!.isNotEmpty))
                      ? PhotoView(
                          imageProvider: _currentFile.localFile != null
                              ? FileImage(_currentFile.localFile!)
                              : CachedNetworkImageProvider(
                                  _urlCache[_currentFile.path] ??
                                      _r2Service.getCachedUrlSync(_currentFile.path)!,
                                  cacheKey: _currentFile.path,
                                ),
                          initialScale: PhotoViewComputedScale.contained,
                          minScale: PhotoViewComputedScale.contained,
                          maxScale: PhotoViewComputedScale.covered * 4.1,
                          gaplessPlayback: true,
                          heroAttributes:
                              PhotoViewHeroAttributes(tag: 'img_${_currentFile.id}'),
                          onTapUp: (context, details, controllerValue) => _toggleUI(),
                        )
                      : PhotoView.customChild(
                          initialScale: PhotoViewComputedScale.contained,
                          minScale: PhotoViewComputedScale.contained,
                          maxScale: PhotoViewComputedScale.covered * 4.1,
                          onTapUp: (context, details, controllerValue) => _toggleUI(),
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
                  child: _buildBottomBar(),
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
        12,
        MediaQuery.of(context).padding.top + 6,
        12,
        16,
      ),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.black.withOpacity(0.8),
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
                color: Colors.black.withOpacity(0.55),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white.withOpacity(0.2)),
              ),
              child: const Icon(
                Icons.arrow_back_ios_new_rounded,
                color: Colors.white,
                size: 18,
              ),
            ),
          ),
          const SizedBox(width: 12),
          // Clean title without awkward counter
          Expanded(
            child: Text(
              _currentFile.name,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
                fontSize: 16,
                letterSpacing: 0.2,
                shadows: [
                  Shadow(color: Colors.black87, blurRadius: 8),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          // More options button
          GestureDetector(
            onTap: _showOptionsMenu,
            child: Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.55),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white.withOpacity(0.2)),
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

  // ─── More Options Sheet (Grouped Modern Structure) ───
  void _showOptionsMenu() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
          child: Container(
            padding: EdgeInsets.fromLTRB(
              20,
              12,
              20,
              MediaQuery.of(context).padding.bottom + 20,
            ),
            decoration: BoxDecoration(
              color: const Color(0xFF141419).withValues(alpha: 0.95),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(28),
              ),
              border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Pull handle
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 20),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),

                // Group 1: General Actions Card
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () {
                        Navigator.pop(context);
                        _showImageDetails();
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: Colors.lightBlueAccent.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Icon(
                                Icons.info_outline_rounded,
                                color: Colors.lightBlueAccent,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 14),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Image Details',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 15,
                                    ),
                                  ),
                                  SizedBox(height: 2),
                                  Text(
                                    'View resolution, dimensions & specs',
                                    style: TextStyle(
                                      color: Colors.white54,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              Icons.arrow_forward_ios_rounded,
                              color: Colors.white.withValues(alpha: 0.3),
                              size: 14,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 20),

                // Danger Zone Section Header
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 8),
                  child: Row(
                    children: [
                      Icon(
                        Icons.shield_outlined,
                        size: 14,
                        color: Colors.redAccent.shade100,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'DANGER ZONE',
                        style: TextStyle(
                          color: Colors.redAccent.shade100,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.2,
                        ),
                      ),
                    ],
                  ),
                ),

                // Group 2: Danger Zone Grouped Card
                Container(
                  decoration: BoxDecoration(
                    color: Colors.red.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.red.withValues(alpha: 0.2)),
                  ),
                  child: Column(
                    children: [
                      // Rename File
                      Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(16),
                          ),
                          onTap: () {
                            Navigator.pop(context);
                            _showRenameDialog(context, _currentFile);
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 13,
                            ),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: Colors.orangeAccent.withValues(alpha: 0.18),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Icon(
                                    Icons.edit_rounded,
                                    color: Colors.orangeAccent,
                                    size: 20,
                                  ),
                                ),
                                const SizedBox(width: 14),
                                const Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Rename File',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w600,
                                          fontSize: 15,
                                        ),
                                      ),
                                      SizedBox(height: 2),
                                      Text(
                                        'Change file display name',
                                        style: TextStyle(
                                          color: Colors.white54,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Icon(
                                  Icons.arrow_forward_ios_rounded,
                                  color: Colors.white.withValues(alpha: 0.3),
                                  size: 14,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),

                      Divider(
                        height: 1,
                        color: Colors.white.withValues(alpha: 0.08),
                        indent: 60,
                        endIndent: 16,
                      ),

                      // Delete File
                      Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: const BorderRadius.vertical(
                            bottom: Radius.circular(16),
                          ),
                          onTap: () {
                            Navigator.pop(context);
                            _confirmDelete(context, _currentFile);
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 13,
                            ),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: Colors.redAccent.withValues(alpha: 0.18),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Icon(
                                    Icons.delete_outline_rounded,
                                    color: Colors.redAccent,
                                    size: 20,
                                  ),
                                ),
                                const SizedBox(width: 14),
                                const Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Delete File',
                                        style: TextStyle(
                                          color: Colors.redAccent,
                                          fontWeight: FontWeight.w600,
                                          fontSize: 15,
                                        ),
                                      ),
                                      SizedBox(height: 2),
                                      Text(
                                        'Move to Trash vault',
                                        style: TextStyle(
                                          color: Colors.white54,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Icon(
                                  Icons.arrow_forward_ios_rounded,
                                  color: Colors.redAccent.withValues(alpha: 0.4),
                                  size: 14,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ─── Floating Glassmorphic Bottom Control Dock ───
  Widget _buildBottomBar() {
    final isDownloading = _downloadingFileIds.contains(_currentFile.id);
    final progress = _downloadProgressMap[_currentFile.id];

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        MediaQuery.of(context).padding.bottom + 12,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(26),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFF16161D).withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(26),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.14),
                width: 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.45),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                // 1. Save / Download Action
                _bottomAction(
                  icon: Icons.download_rounded,
                  label: isDownloading
                      ? (progress != null
                          ? '${(progress * 100).toInt()}%'
                          : 'Saving…')
                      : 'Save',
                  onTap: isDownloading
                      ? () {}
                      : () => _downloadImage(_currentFile),
                  isLoading: isDownloading,
                  progress: progress,
                  accentColor: Theme.of(context).colorScheme.primary,
                ),
                // 2. Details Action
                _bottomAction(
                  icon: Icons.info_outline_rounded,
                  label: 'Details',
                  onTap: _showImageDetails,
                  accentColor: Colors.lightBlueAccent,
                ),
                // 3. Star / Favourite Action
                _bottomAction(
                  icon: _isImportant
                      ? Icons.star_rounded
                      : Icons.star_border_rounded,
                  label: _isImportant ? 'Starred' : 'Star',
                  onTap: _toggleImportant,
                  isActive: _isImportant,
                  accentColor: Colors.amber,
                ),
                // 4. More Options Action
                _bottomAction(
                  icon: Icons.tune_rounded,
                  label: 'More',
                  onTap: _showOptionsMenu,
                  accentColor: Colors.white,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _bottomAction({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool isLoading = false,
    bool isActive = false,
    double? progress,
    Color accentColor = Colors.white,
  }) {
    return Expanded(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          splashColor: accentColor.withValues(alpha: 0.18),
          highlightColor: accentColor.withValues(alpha: 0.08),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  curve: Curves.easeOut,
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: isActive
                        ? accentColor.withValues(alpha: 0.2)
                        : (isLoading
                            ? accentColor.withValues(alpha: 0.16)
                            : Colors.white.withValues(alpha: 0.08)),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isActive
                          ? accentColor.withValues(alpha: 0.7)
                          : (isLoading
                              ? accentColor.withValues(alpha: 0.6)
                              : Colors.white.withValues(alpha: 0.12)),
                      width: isActive ? 1.4 : 1,
                    ),
                    boxShadow: isActive
                        ? [
                            BoxShadow(
                              color: accentColor.withValues(alpha: 0.35),
                              blurRadius: 10,
                              spreadRadius: 1,
                            ),
                          ]
                        : null,
                  ),
                  child: Center(
                    child: isLoading
                        ? SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              value: progress,
                              strokeWidth: 2.2,
                              valueColor:
                                  AlwaysStoppedAnimation<Color>(accentColor),
                              backgroundColor: Colors.white24,
                            ),
                          )
                        : Icon(
                            icon,
                            color: isActive ? accentColor : Colors.white,
                            size: 22,
                          ),
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: isActive
                        ? accentColor
                        : (isLoading
                            ? accentColor
                            : Colors.white.withValues(alpha: 0.85)),
                    fontSize: 11,
                    fontWeight:
                        isActive || isLoading ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ─── Image viewer content ───
  Widget _buildImageViewerWidget(FileModel file) {
    Widget imageWidget;

    if (file.localFile != null) {
      imageWidget = Image.file(file.localFile!, fit: BoxFit.contain);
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

