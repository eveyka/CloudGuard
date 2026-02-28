import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:personalcloud/models/file_model.dart';
import 'package:intl/intl.dart';
import 'package:dio/dio.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:gal/gal.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:personalcloud/services/firestore_service.dart';
import 'package:personalcloud/services/r2_service.dart';

class ImageViewerScreen extends StatefulWidget {
  final FileModel file;
  final List<FileModel> allImages;
  final int initialIndex;
  final bool isFromImportantCategory;
  final bool isImageCategory; // Only show copy/move for image categories

  const ImageViewerScreen({
    super.key,
    required this.file,
    this.allImages = const [],
    this.initialIndex = 0,
    this.isFromImportantCategory = false,
    this.isImageCategory = true, // Default to true for backward compatibility
  });

  @override
  State<ImageViewerScreen> createState() => _ImageViewerScreenState();
}

class _ImageViewerScreenState extends State<ImageViewerScreen> {
  late PageController _pageController;
  late int _currentIndex;
  bool _showAppBar = true;
  final Map<int, TransformationController> _transformationControllers = {};
  bool _isZoomed = false;
  final CloudflareR2Service _r2Service = CloudflareR2Service();

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _pageController = PageController(initialPage: widget.initialIndex);
  }

  TransformationController _getTransformationController(int index) {
    if (!_transformationControllers.containsKey(index)) {
      final controller = TransformationController();
      controller.addListener(() => _onTransformationChanged(controller));
      _transformationControllers[index] = controller;
    }
    return _transformationControllers[index]!;
  }

  void _onTransformationChanged(TransformationController controller) {
    final scale = controller.value.getMaxScaleOnAxis();
    final wasZoomed = _isZoomed;
    _isZoomed = scale > 1.0;

    // Update state if zoom status changed
    if (wasZoomed != _isZoomed) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    for (var controller in _transformationControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  FileModel get _currentFile {
    if (widget.allImages.isEmpty) return widget.file;
    return widget.allImages[_currentIndex];
  }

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
      initialChildSize: 0.5,
      minChildSize: 0.3,
      maxChildSize: 0.9,
      builder: (context, scrollController) {
        return Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            children: [
              // Handle bar
              Container(
                margin: const EdgeInsets.only(top: 12, bottom: 8),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              // Title with Download button
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    const Icon(Icons.info_outline, size: 24),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text(
                        'Image Details',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.download_rounded),
                      onPressed: () => _downloadImage(file),
                      tooltip: 'Download Image',
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.blue.withOpacity(0.1),
                        foregroundColor: Colors.blue,
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              // Details list
              Expanded(
                child: FutureBuilder<Map<String, String>>(
                  future: _getImageMetadata(file),
                  builder: (context, snapshot) {
                    return ListView(
                      controller: scrollController,
                      padding: const EdgeInsets.all(20),
                      children: [
                        _buildDetailRow(
                          icon: Icons.image_outlined,
                          label: 'File Name',
                          value: file.name,
                        ),
                        const SizedBox(height: 16),
                        _buildDetailRow(
                          icon: Icons.storage_outlined,
                          label: 'File Size',
                          value: file.size,
                        ),
                        const SizedBox(height: 16),
                        if (snapshot.hasData &&
                            snapshot.data!['resolution'] != null) ...[
                          _buildDetailRow(
                            icon: Icons.photo_size_select_large_outlined,
                            label: 'Resolution',
                            value: snapshot.data!['resolution']!,
                          ),
                          const SizedBox(height: 16),
                        ],
                        if (snapshot.hasData &&
                            snapshot.data!['dimensions'] != null) ...[
                          _buildDetailRow(
                            icon: Icons.aspect_ratio_outlined,
                            label: 'Dimensions',
                            value: snapshot.data!['dimensions']!,
                          ),
                          const SizedBox(height: 16),
                        ],
                        _buildDetailRow(
                          icon: Icons.calendar_today_outlined,
                          label: 'Date Added',
                          value: dateFormat.format(file.dateAdded),
                        ),
                        const SizedBox(height: 16),
                        _buildDetailRow(
                          icon: Icons.category_outlined,
                          label: 'Type',
                          value: file.type
                              .toString()
                              .split('.')
                              .last
                              .toUpperCase(),
                        ),
                        const SizedBox(height: 16),
                        _buildDetailRow(
                          icon: file.isImportant
                              ? Icons.star
                              : Icons.star_border,
                          label: 'Important',
                          value: file.isImportant ? 'Yes' : 'No',
                          valueColor: file.isImportant ? Colors.amber : null,
                        ),
                        const SizedBox(height: 24),
                        // Image preview thumbnail
                        if (file.path.isNotEmpty || file.downloadUrl != null)
                          Container(
                            height: 200,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              color: Colors.grey[100],
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: FutureBuilder<String>(
                                future: _r2Service.getPresignedUrl(file.path),
                                builder: (context, snapshot) {
                                  if (snapshot.hasData) {
                                    return Image.network(
                                      snapshot.data!,
                                      fit: BoxFit.contain,
                                    );
                                  }
                                  if (file.downloadUrl != null) {
                                    return Image.network(
                                      file.downloadUrl!,
                                      fit: BoxFit.contain,
                                    );
                                  }
                                  return const Center(
                                    child: CircularProgressIndicator(),
                                  );
                                },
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
        );
      },
    );
  }

  Future<Map<String, String>> _getImageMetadata(FileModel file) async {
    final metadata = <String, String>{};

    try {
      ImageProvider imageProvider;
      if (file.localFile != null) {
        imageProvider = FileImage(file.localFile!);
      } else if (file.path.isNotEmpty) {
        final url = await _r2Service.getPresignedUrl(file.path);
        imageProvider = NetworkImage(url);
      } else if (file.downloadUrl != null) {
        imageProvider = NetworkImage(file.downloadUrl!);
      } else {
        return metadata;
      }

      final imageStream = imageProvider.resolve(const ImageConfiguration());

      final completer = Completer<Map<String, String>>();

      imageStream.addListener(
        ImageStreamListener(
          (ImageInfo info, bool _) {
            final width = info.image.width;
            final height = info.image.height;
            final megapixels = (width * height / 1000000).toStringAsFixed(1);

            metadata['dimensions'] = '$width × $height';
            metadata['resolution'] = '$megapixels MP';

            completer.complete(metadata);
          },
          onError: (exception, stackTrace) {
            completer.complete(metadata);
          },
        ),
      );

      return completer.future;
    } catch (e) {
      return metadata;
    }
  }

  Future<void> _downloadImage(FileModel file) async {
    if (file.path.isEmpty &&
        file.downloadUrl == null &&
        file.localFile == null) {
      _showSnackBar('No image source available', isError: true);
      return;
    }

    try {
      // Request storage/photos permission with better error handling
      PermissionStatus status = PermissionStatus.denied;

      try {
        if (Platform.isAndroid) {
          // Try photos permission first (Android 13+)
          try {
            status = await Permission.photos.request();
          } catch (e) {
            // If photos permission fails, try storage
            print('Photos permission not available, trying storage: $e');
          }

          // If photos didn't work, try storage
          if (!status.isGranted) {
            status = await Permission.storage.request();
          }
        } else {
          status = await Permission.photos.request();
        }
      } catch (e) {
        print('Permission request error: $e');
        // Continue anyway - some devices might not need explicit permission
        status = PermissionStatus.granted;
      }

      if (!status.isGranted && status != PermissionStatus.limited) {
        _showSnackBar('Storage permission denied', isError: true);
        return;
      }

      // Show downloading dialog
      if (!mounted) return;
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const Center(
          child: Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text('Saving to Gallery...'),
                ],
              ),
            ),
          ),
        ),
      );

      Uint8List imageBytes;

      if (file.localFile != null) {
        imageBytes = await file.localFile!.readAsBytes();
      } else {
        // Download image to memory
        final dio = Dio();
        String url = file.downloadUrl ?? '';
        if (file.path.isNotEmpty) {
          try {
            url = await _r2Service.getPresignedUrl(file.path);
          } catch (e) {
            print('Error getting url: $e');
          }
        }
        final response = await dio.get(
          url,
          options: Options(responseType: ResponseType.bytes),
        );
        imageBytes = Uint8List.fromList(response.data);
      }

      // Save to gallery using gal
      await Gal.putImageBytes(
        imageBytes,
        name: file.name.replaceAll(RegExp(r'[^\w\s\-\.]'), '_'),
      );

      // Close loading dialog
      if (mounted) Navigator.pop(context);

      // Show success message
      _showSnackBar('Image saved to Gallery! ✓');
    } catch (e) {
      // Close loading dialog if open
      if (mounted) Navigator.pop(context);
      _showSnackBar('Download failed: $e', isError: true);
    }
  }

  void _showSnackBar(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : Colors.green,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Future<void> _copyToImportant() async {
    try {
      final userId = FirebaseAuth.instance.currentUser?.uid;
      if (userId == null) {
        _showSnackBar('User not authenticated', isError: true);
        return;
      }

      final file = _currentFile;

      // Show loading dialog
      if (!mounted) return;
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const Center(
          child: Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text('Copying to Important...'),
                ],
              ),
            ),
          ),
        ),
      );

      // Create a copy of the file with isImportant set to true
      // and categoryId set to null so it appears in Important category
      final copiedFile = FileModel(
        id: '', // Will be generated by Firestore
        name: file.name,
        path: file.path,
        type: file.type,
        dateAdded: DateTime.now(),
        isImportant: true,
        size: file.size,
        downloadUrl: file.downloadUrl,
        categoryId: null, // Clear categoryId so it shows in Important
        section: file.section,
      );

      // Add the copied file to Firestore
      final firestoreService = FirestoreService();
      await firestoreService.addFile(userId, copiedFile);

      // Close loading dialog
      if (mounted) Navigator.pop(context);

      _showSnackBar('Image copied to Important! ✓');
    } catch (e) {
      // Close loading dialog if open
      if (mounted) Navigator.pop(context);
      _showSnackBar('Failed to copy: $e', isError: true);
    }
  }

  Future<void> _moveToImportant() async {
    try {
      final userId = FirebaseAuth.instance.currentUser?.uid;
      if (userId == null) {
        _showSnackBar('User not authenticated', isError: true);
        return;
      }

      final file = _currentFile;

      // Show loading dialog
      if (!mounted) return;
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const Center(
          child: Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text('Moving to Important...'),
                ],
              ),
            ),
          ),
        ),
      );

      // Update the file to mark it as important
      // and clear categoryId so it moves to Important category
      final updatedFile = FileModel(
        id: file.id,
        name: file.name,
        path: file.path,
        type: file.type,
        dateAdded: file.dateAdded,
        isImportant: true,
        size: file.size,
        downloadUrl: file.downloadUrl,
        categoryId: null, // Clear categoryId to move to Important
        section: file.section,
      );

      // Update the file in Firestore
      final firestoreService = FirestoreService();
      await firestoreService.updateFile(userId, updatedFile);

      // Close loading dialog
      if (mounted) Navigator.pop(context);

      _showSnackBar('Image moved to Important! ✓');

      // Close the image viewer and go back
      if (mounted) Navigator.pop(context);
    } catch (e) {
      // Close loading dialog if open
      if (mounted) Navigator.pop(context);
      _showSnackBar('Failed to move: $e', isError: true);
    }
  }

  Future<void> _copyToImages() async {
    try {
      final userId = FirebaseAuth.instance.currentUser?.uid;
      if (userId == null) {
        _showSnackBar('User not authenticated', isError: true);
        return;
      }

      final file = _currentFile;

      // Show loading dialog
      if (!mounted) return;
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const Center(
          child: Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text('Copying to Images...'),
                ],
              ),
            ),
          ),
        ),
      );

      // Create a copy of the file with isImportant set to false
      // and categoryId set to null so it appears in regular Images category
      final copiedFile = FileModel(
        id: '', // Will be generated by Firestore
        name: file.name,
        path: file.path,
        type: file.type,
        dateAdded: DateTime.now(),
        isImportant: false,
        size: file.size,
        downloadUrl: file.downloadUrl,
        categoryId: null, // Clear categoryId so it shows in regular Images
        section: file.section,
      );

      // Add the copied file to Firestore
      final firestoreService = FirestoreService();
      await firestoreService.addFile(userId, copiedFile);

      // Close loading dialog
      if (mounted) Navigator.pop(context);

      _showSnackBar('Image copied to Images! ✓');
    } catch (e) {
      // Close loading dialog if open
      if (mounted) Navigator.pop(context);
      _showSnackBar('Failed to copy: $e', isError: true);
    }
  }

  Future<void> _moveToImages() async {
    try {
      final userId = FirebaseAuth.instance.currentUser?.uid;
      if (userId == null) {
        _showSnackBar('User not authenticated', isError: true);
        return;
      }

      final file = _currentFile;

      // Show loading dialog
      if (!mounted) return;
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const Center(
          child: Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text('Moving to Images...'),
                ],
              ),
            ),
          ),
        ),
      );

      // Update the file to mark it as not important
      // and clear categoryId so it moves to regular Images category
      final updatedFile = FileModel(
        id: file.id,
        name: file.name,
        path: file.path,
        type: file.type,
        dateAdded: file.dateAdded,
        isImportant: false,
        size: file.size,
        downloadUrl: file.downloadUrl,
        categoryId: null, // Clear categoryId to move to regular Images
        section: file.section,
      );

      // Update the file in Firestore
      final firestoreService = FirestoreService();
      await firestoreService.updateFile(userId, updatedFile);

      // Close loading dialog
      if (mounted) Navigator.pop(context);

      _showSnackBar('Image moved to Images! ✓');

      // Close the image viewer and go back
      if (mounted) Navigator.pop(context);
    } catch (e) {
      // Close loading dialog if open
      if (mounted) Navigator.pop(context);
      _showSnackBar('Failed to move: $e', isError: true);
    }
  }

  Widget _buildDetailRow({
    required IconData icon,
    required String label,
    required String value,
    Color? valueColor,
    bool isPath = false,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.blue.withOpacity(0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 20, color: Colors.blue),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey[600],
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                value,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: valueColor ?? Colors.black87,
                ),
                maxLines: isPath ? 2 : 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasMultipleImages = widget.allImages.length > 1;

    return Scaffold(
      backgroundColor: Colors.black,
      extendBodyBehindAppBar: true,
      appBar: _showAppBar
          ? AppBar(
              backgroundColor: Colors.black.withOpacity(0.5),
              iconTheme: const IconThemeData(color: Colors.white),
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _currentFile.name,
                    style: const TextStyle(color: Colors.white, fontSize: 16),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (hasMultipleImages)
                    Text(
                      '${_currentIndex + 1} of ${widget.allImages.length}',
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.7),
                        fontSize: 12,
                      ),
                    ),
                ],
              ),
              elevation: 0,
              actions: [
                PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert, color: Colors.white),
                  color: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  onSelected: (value) {
                    switch (value) {
                      case 'details':
                        _showImageDetails();
                        break;
                      case 'copy_important':
                        _copyToImportant();
                        break;
                      case 'move_important':
                        _moveToImportant();
                        break;
                      case 'copy_images':
                        _copyToImages();
                        break;
                      case 'move_images':
                        _moveToImages();
                        break;
                    }
                  },
                  itemBuilder: (context) => [
                    const PopupMenuItem(
                      value: 'details',
                      child: Row(
                        children: [
                          Icon(Icons.info_outline, size: 20),
                          SizedBox(width: 12),
                          Text('Details'),
                        ],
                      ),
                    ),
                    // Only show copy/move options for Image categories, not Documents
                    if (widget.isImageCategory) ...[
                      if (!widget.isFromImportantCategory) ...[
                        const PopupMenuItem(
                          value: 'copy_important',
                          child: Row(
                            children: [
                              Icon(Icons.copy, size: 20),
                              SizedBox(width: 12),
                              Text('Copy to Important'),
                            ],
                          ),
                        ),
                        const PopupMenuItem(
                          value: 'move_important',
                          child: Row(
                            children: [
                              Icon(Icons.drive_file_move, size: 20),
                              SizedBox(width: 12),
                              Text('Move to Important'),
                            ],
                          ),
                        ),
                      ] else ...[
                        const PopupMenuItem(
                          value: 'copy_images',
                          child: Row(
                            children: [
                              Icon(Icons.copy, size: 20),
                              SizedBox(width: 12),
                              Text('Copy to Images'),
                            ],
                          ),
                        ),
                        const PopupMenuItem(
                          value: 'move_images',
                          child: Row(
                            children: [
                              Icon(Icons.drive_file_move, size: 20),
                              SizedBox(width: 12),
                              Text('Move to Images'),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ],
                ),
              ],
            )
          : null,
      body: GestureDetector(
        onTap: () {
          setState(() {
            _showAppBar = !_showAppBar;
          });
        },
        onVerticalDragEnd: (details) {
          // Swipe up to show details
          if (details.primaryVelocity! < -500) {
            _showImageDetails();
          }
        },
        child: hasMultipleImages
            ? PageView.builder(
                controller: _pageController,
                physics: _isZoomed
                    ? const NeverScrollableScrollPhysics()
                    : const PageScrollPhysics(),
                onPageChanged: (index) {
                  setState(() {
                    _currentIndex = index;
                  });
                },
                itemCount: widget.allImages.length,
                itemBuilder: (context, index) {
                  return _buildImageViewer(widget.allImages[index], index);
                },
              )
            : _buildImageViewer(_currentFile, 0),
      ),
    );
  }

  Widget _buildImageViewer(FileModel file, int index) {
    return Center(
      child: InteractiveViewer(
        transformationController: _getTransformationController(index),
        minScale: 0.5,
        maxScale: 4.0,
        child: Hero(
          tag: file.id,

          child: file.localFile != null
              ? Image.file(
                  file.localFile!,
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stackTrace) => const Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.error_outline,
                          color: Colors.white,
                          size: 50,
                        ),
                        SizedBox(height: 16),
                        Text(
                          'Failed to load pending image',
                          style: TextStyle(color: Colors.white),
                        ),
                      ],
                    ),
                  ),
                )
              : FutureBuilder<String>(
                  future: _r2Service.getPresignedUrl(file.path),
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return const Center(
                        child: Icon(Icons.error, color: Colors.white),
                      );
                    }
                    if (!snapshot.hasData) {
                      return const Center(
                        child: CircularProgressIndicator(color: Colors.white),
                      );
                    }
                    return Image.network(
                      snapshot.data!,
                      fit: BoxFit.contain,
                      loadingBuilder: (context, child, loadingProgress) {
                        if (loadingProgress == null) return child;
                        return Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              CircularProgressIndicator(
                                color: Colors.white,
                                value:
                                    loadingProgress.expectedTotalBytes != null
                                    ? loadingProgress.cumulativeBytesLoaded /
                                          loadingProgress.expectedTotalBytes!
                                    : null,
                              ),
                              const SizedBox(height: 16),
                              Text(
                                loadingProgress.expectedTotalBytes != null
                                    ? '${((loadingProgress.cumulativeBytesLoaded / loadingProgress.expectedTotalBytes!) * 100).toStringAsFixed(0)}%'
                                    : 'Loading...',
                                style: const TextStyle(color: Colors.white),
                              ),
                            ],
                          ),
                        );
                      },
                    );
                  },
                ),
        ),
      ),
    );
  }
}
