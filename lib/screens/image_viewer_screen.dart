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
import 'package:cached_network_image/cached_network_image.dart';
import 'package:personalcloud/widgets/enhanced_dialogs.dart';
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

  void _toggleUI() {
    setState(() => _showUI = !_showUI);
  }

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _pageController = PageController(initialPage: widget.initialIndex);

    // Pre-fetch URLs for current + adjacent images
    _prefetchUrls();
  }

  void _prefetchUrls() {
    final images = widget.allImages.isEmpty ? [widget.file] : widget.allImages;
    for (int i = 0; i < images.length; i++) {
      if (images[i].path.isNotEmpty) {
        _getCachedUrl(images[i].path);
      }
    }
  }

  Future<String> _getCachedUrl(String filePath) async {
    if (_urlCache.containsKey(filePath)) return _urlCache[filePath]!;
    final url = await _r2Service.getPresignedUrl(filePath);
    _urlCache[filePath] = url;
    return url;
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  FileModel get _currentFile {
    if (widget.allImages.isEmpty) return widget.file;
    return widget.allImages[_currentIndex];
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
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: Container(
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.82),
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
                              gradient: const LinearGradient(
                                colors: [Color(0xFF1565C0), Color(0xFF42A5F5)],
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
                          padding: const EdgeInsets.all(20),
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
          .resolve(const ImageConfiguration())
          .addListener(
            ImageStreamListener(
              (info, _) {
                metadata['dimensions'] =
                    '${info.image.width} × ${info.image.height}';
                metadata['resolution'] =
                    '${(info.image.width * info.image.height / 1000000).toStringAsFixed(1)} MP';
                if (!completer.isCompleted) completer.complete(metadata);
              },
              onError: (_, __) {
                if (!completer.isCompleted) completer.complete(metadata);
              },
            ),
          );
      return completer.future.timeout(
        const Duration(seconds: 5),
        onTimeout: () => metadata,
      );
    } catch (_) {
      return metadata;
    }
  }

  // ─────────────────── Download ───────────────────
  Future<void> _downloadImage(FileModel file) async {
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

      if (!mounted) return;
      _showProgressDialog('Saving to Gallery…');

      Uint8List imageBytes;
      if (file.localFile != null) {
        imageBytes = await file.localFile!.readAsBytes();
      } else {
        final dio = Dio();
        String url = file.downloadUrl ?? '';
        if (file.path.isNotEmpty) {
          url = await _getCachedUrl(file.path);
        }
        final response = await dio.get(
          url,
          options: Options(responseType: ResponseType.bytes),
        );
        imageBytes = Uint8List.fromList(response.data);
      }

      await Gal.putImageBytes(
        imageBytes,
        name: file.name.replaceAll(RegExp(r'[^\w\s\-\.]'), '_'),
      );

      if (mounted) Navigator.pop(context);
      _showSnackBar('Saved to Gallery ✓');
    } catch (e) {
      if (mounted) Navigator.pop(context);
      _showSnackBar('Download failed: $e', isError: true);
    }
  }

  void _showProgressDialog(String message) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => Dialog(
        backgroundColor: Colors.transparent,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
            child: Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.75),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.white12),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(
                    color: Colors.lightBlueAccent,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    message,
                    style: const TextStyle(color: Colors.white, fontSize: 14),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ─────────────────── Copy / Move ───────────────────
  Future<void> _runWithProgress(
    String label,
    Future<void> Function() action,
  ) async {
    if (!mounted) return;
    _showProgressDialog(label);
    try {
      await action();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) Navigator.pop(context);
      _showSnackBar('Failed: $e', isError: true);
    }
  }

  Future<void> _copyToImportant() async {
    final userId = FirebaseAuth.instance.currentUser?.uid;
    if (userId == null) return;
    final file = _currentFile;
    await _runWithProgress('Copying to Important…', () async {
      final copy = FileModel(
        id: '',
        name: file.name,
        path: file.path,
        type: file.type,
        dateAdded: DateTime.now(),
        isImportant: true,
        size: file.size,
        downloadUrl: file.downloadUrl,
        categoryId: null,
        section: file.section,
      );
      await FirestoreService().addFile(userId, copy);
      _showSnackBar('Copied to Important ✓');
    });
  }

  Future<void> _moveToImportant() async {
    final userId = FirebaseAuth.instance.currentUser?.uid;
    if (userId == null) return;
    final file = _currentFile;
    await _runWithProgress('Moving to Important…', () async {
      final updated = FileModel(
        id: file.id,
        name: file.name,
        path: file.path,
        type: file.type,
        dateAdded: file.dateAdded,
        isImportant: true,
        size: file.size,
        downloadUrl: file.downloadUrl,
        categoryId: null,
        section: file.section,
      );
      await FirestoreService().updateFile(userId, updated);
      _showSnackBar('Moved to Important ✓');
      if (mounted) Navigator.pop(context);
    });
  }

  Future<void> _copyToImages() async {
    final userId = FirebaseAuth.instance.currentUser?.uid;
    if (userId == null) return;
    final file = _currentFile;
    await _runWithProgress('Copying to Images…', () async {
      final copy = FileModel(
        id: '',
        name: file.name,
        path: file.path,
        type: file.type,
        dateAdded: DateTime.now(),
        isImportant: false,
        size: file.size,
        downloadUrl: file.downloadUrl,
        categoryId: null,
        section: file.section,
      );
      await FirestoreService().addFile(userId, copy);
      _showSnackBar('Copied to Images ✓');
    });
  }

  Future<void> _moveToImages() async {
    final userId = FirebaseAuth.instance.currentUser?.uid;
    if (userId == null) return;
    final file = _currentFile;
    await _runWithProgress('Moving to Images…', () async {
      final updated = FileModel(
        id: file.id,
        name: file.name,
        path: file.path,
        type: file.type,
        dateAdded: file.dateAdded,
        isImportant: false,
        size: file.size,
        downloadUrl: file.downloadUrl,
        categoryId: null,
        section: file.section,
      );
      await FirestoreService().updateFile(userId, updated);
      _showSnackBar('Moved to Images ✓');
      if (mounted) Navigator.pop(context);
    });
  }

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
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              isError ? Icons.error_outline : Icons.check_circle_outline,
              color: Colors.white,
              size: 18,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(message, style: const TextStyle(color: Colors.white)),
            ),
          ],
        ),
        backgroundColor: isError
            ? Colors.red.shade700
            : const Color(0xFF1DB954),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  // ─────────────────── BUILD ───────────────────
  @override
  Widget build(BuildContext context) {
    final hasMultiple = widget.allImages.length > 1;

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
                      onPageChanged: (i) => setState(() => _currentIndex = i),
                      itemCount: widget.allImages.length,
                      scrollPhysics: const BouncingScrollPhysics(),
                      backgroundDecoration: const BoxDecoration(
                        color: Colors.black,
                      ),
                      builder: (context, i) {
                        return PhotoViewGalleryPageOptions.customChild(
                          child: AnimatedBuilder(
                            animation: _pageController,
                            // Pass child so it's not rebuilt every animation frame
                            child: _buildImageViewerWidget(widget.allImages[i]),
                            builder: (context, child) {
                              double page = _currentIndex.toDouble();
                              try {
                                if (_pageController.position.hasContentDimensions) {
                                  page = _pageController.page ?? _currentIndex.toDouble();
                                }
                              } catch (_) {}

                              final double delta = (page - i).abs().clamp(0.0, 1.0);
                              // Cubic ease: smooth deceleration
                              final double t = Curves.easeOutCubic.transform(1.0 - delta);
                              final double scale = 0.88 + 0.12 * t;
                              final double opacity = 0.45 + 0.55 * t;

                              return Opacity(
                                opacity: opacity,
                                child: Transform.scale(
                                  scale: scale,
                                  child: child,
                                ),
                              );
                            },
                          ),
                          initialScale: PhotoViewComputedScale.contained,
                          minScale: PhotoViewComputedScale.contained,
                          maxScale: PhotoViewComputedScale.covered * 4.1,
                          heroAttributes: PhotoViewHeroAttributes(tag: widget.allImages[i].id),
                        );
                      },
                    )
                  : PhotoView.customChild(
                      child: _buildImageViewerWidget(_currentFile),
                      initialScale: PhotoViewComputedScale.contained,
                      minScale: PhotoViewComputedScale.contained,
                      maxScale: PhotoViewComputedScale.covered * 4.1,
                      heroAttributes: PhotoViewHeroAttributes(tag: _currentFile.id),
                    ),
            ),
          ),

          // ── Top bar ──
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: AnimatedSlide(
              duration: const Duration(milliseconds: 250),
              offset: _showUI ? Offset.zero : const Offset(0, -1),
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 250),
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
              duration: const Duration(milliseconds: 250),
              offset: _showUI ? Offset.zero : const Offset(0, 1),
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 250),
                opacity: _showUI ? 1.0 : 0.0,
                child: IgnorePointer(
                  ignoring: !_showUI,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (hasMultiple)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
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
        4,
      ),
      decoration: const BoxDecoration(
        color: Color(0xFF0F0F1A), // Dark premium color
      ),
      child: Row(
        children: [
          // Back button
          IconButton(
            icon: const Icon(
              Icons.arrow_back_ios_new_rounded,
              color: Colors.white,
              size: 20,
            ),
            onPressed: () => Navigator.pop(context),
          ),
          const SizedBox(width: 4),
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
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (hasMultiple)
                  Text(
                    '${_currentIndex + 1} of ${widget.allImages.length}',
                    style: const TextStyle(color: Colors.white60, fontSize: 13),
                  ),
              ],
            ),
          ),
          // More button
          IconButton(
            icon: const Icon(
              Icons.more_vert_rounded,
              color: Colors.white,
              size: 22,
            ),
            onPressed: _showOptionsMenu,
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
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            decoration: BoxDecoration(
              color: Colors.black.withOpacity(0.82),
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
                if (widget.isImageCategory) ...[
                  if (!widget.isFromImportantCategory) ...[
                    _optionTile(
                      Icons.copy_rounded,
                      'Copy to Important',
                      Colors.amber,
                      () {
                        Navigator.pop(context);
                        _copyToImportant();
                      },
                    ),
                    _optionTile(
                      Icons.drive_file_move_rounded,
                      'Move to Important',
                      Colors.orange,
                      () {
                        Navigator.pop(context);
                        _moveToImportant();
                      },
                    ),
                  ] else ...[
                    _optionTile(
                      Icons.copy_rounded,
                      'Copy to Images',
                      Colors.greenAccent,
                      () {
                        Navigator.pop(context);
                        _copyToImages();
                      },
                    ),
                    _optionTile(
                      Icons.drive_file_move_rounded,
                      'Move to Images',
                      Colors.tealAccent,
                      () {
                        Navigator.pop(context);
                        _moveToImages();
                      },
                    ),
                  ],
                ],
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
    return Container(
      padding: EdgeInsets.fromLTRB(
        24,
        14,
        24,
        MediaQuery.of(context).padding.bottom + 14,
      ),
      decoration: const BoxDecoration(
        color: Color(0xFF0F0F1A), // Dark premium color matching top bar
        border: Border(top: BorderSide(color: Colors.white12, width: 1)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _bottomAction(
            Icons.download_rounded,
            'Save',
            () => _downloadImage(_currentFile),
          ),
          _bottomAction(
            Icons.info_outline_rounded,
            'Details',
            _showImageDetails,
          ),
          _bottomAction(Icons.share_rounded, 'More', _showOptionsMenu),
        ],
      ),
    );
  }

  Widget _bottomAction(IconData icon, String label, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white12,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white10),
            ),
            child: Icon(icon, color: Colors.white, size: 22),
          ),
          const SizedBox(height: 5),
          Text(
            label,
            style: const TextStyle(color: Colors.white70, fontSize: 11),
          ),
        ],
      ),
    );
  }

  // ─── Page dots ───
  Widget _buildPageDots() {
    final count = widget.allImages.length;
    if (count <= 1 || count > 20) return const SizedBox.shrink();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(count, (i) {
        final active = i == _currentIndex;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          margin: const EdgeInsets.symmetric(horizontal: 3),
          width: active ? 18 : 6,
          height: 6,
          decoration: BoxDecoration(
            color: active ? Colors.white : Colors.white38,
            borderRadius: BorderRadius.circular(3),
          ),
        );
      }),
    );
  }

  // ─── Image viewer content ───
  Widget _buildImageViewerWidget(FileModel file) {
    Widget imageWidget;

    if (file.localFile != null) {
      imageWidget = Image.file(file.localFile!, fit: BoxFit.contain);
    } else if (file.path.isNotEmpty) {
      // Always generate a fresh presigned URL via file.path.
      // If we already cached it in memory during init prefetch, load it synchronously to prevent blinking spinner
      if (_urlCache.containsKey(file.path)) {
        imageWidget = CachedNetworkImage(
          imageUrl: _urlCache[file.path]!,
          cacheKey: file.path,
          fit: BoxFit.contain,
          errorWidget: (_, __, ___) => const Center(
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
              return const Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CircularProgressIndicator(
                      color: Colors.white54,
                      strokeWidth: 2,
                    ),
                    SizedBox(height: 12),
                    Text(
                      'Loading image…',
                      style: TextStyle(color: Colors.white54, fontSize: 13),
                    ),
                  ],
                ),
              );
            }
            return CachedNetworkImage(
              imageUrl: snapshot.data!,
              cacheKey: file.path,
              fit: BoxFit.contain,
              progressIndicatorBuilder: (_, __, progress) => Center(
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
              errorWidget: (_, __, ___) => const Center(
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
      imageWidget = const Center(
        child: Icon(
          Icons.broken_image_outlined,
          color: Colors.white38,
          size: 60,
        ),
      );
    }

    return imageWidget;
  }
}
