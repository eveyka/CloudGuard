import 'dart:io';
import 'dart:typed_data' as td;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart' as fp;
import 'package:image_picker/image_picker.dart';
import 'package:personalcloud/models/category_model.dart';
import 'package:personalcloud/models/file_model.dart';
import 'package:personalcloud/widgets/enhanced_dialogs.dart';
import 'package:personalcloud/widgets/skeleton_loader.dart';
import '../services/auth_service.dart';
import '../services/firestore_service.dart';
import '../services/r2_service.dart';
import '../services/upload_quality_service.dart';
import '../services/notification_service.dart';
import '../services/download_service.dart';
import 'package:personalcloud/screens/image_viewer_screen.dart';
import 'package:personalcloud/screens/music_player_screen.dart';
import 'package:personalcloud/screens/video_player_screen.dart';
import 'package:personalcloud/screens/document_viewer_screen.dart';
import 'package:personalcloud/screens/document_scanner_screen.dart';
import 'package:personalcloud/screens/trash_screen.dart';
import 'package:personalcloud/utils/app_router.dart';
import 'package:path/path.dart' as path;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:video_thumbnail/video_thumbnail.dart';

class HiddenFolderScreen extends StatefulWidget {
  final CategoryModel category;

  const HiddenFolderScreen({super.key, required this.category});

  @override
  State<HiddenFolderScreen> createState() => _HiddenFolderScreenState();
}

class _HiddenFolderScreenState extends State<HiddenFolderScreen> {
  final FirestoreService _firestoreService = FirestoreService();
  final AuthService _authService = AuthService();
  final CloudflareR2Service _r2Service = CloudflareR2Service();
  final List<FileModel> _uploadingFiles = [];
  final Map<String, td.Uint8List?> _videoThumbnailCache = {};
  final Set<String> _selectedFileIds = {};
  List<FileModel> _currentDisplayFiles = [];
  bool _isPrivacyBlurEnabled = false;
  final Set<String> _revealedFileIds = {};
  bool _isFabExpanded = false;

  bool get _isSelectionMode => _selectedFileIds.isNotEmpty;

  void _toggleSelection(String fileId) {
    setState(() {
      if (_selectedFileIds.contains(fileId)) {
        _selectedFileIds.remove(fileId);
      } else {
        _selectedFileIds.add(fileId);
      }
    });
  }

  void _clearSelection() {
    setState(() {
      _selectedFileIds.clear();
    });
  }

  void _selectAll(List<FileModel> files) {
    setState(() {
      if (_selectedFileIds.length == files.length) {
        _selectedFileIds.clear();
      } else {
        _selectedFileIds.addAll(files.map((f) => f.id));
      }
    });
  }

  // ─── Show upload type chooser ────────────────────────────────────────────
  void _showUploadOptions() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: EdgeInsets.fromLTRB(24, 16, 24, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40, height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            SizedBox(height: 20),
            Text(
              'Upload to Hidden Folder',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 17,
                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
              ),
            ),
            SizedBox(height: 16),
            Row(
              children: [
                _uploadTypeBtn(
                  icon: Icons.image_rounded,
                  label: 'Image',
                  color: Colors.blue,
                  onTap: () { Navigator.pop(ctx); _pickAndUploadFile(FileType.image); },
                ),
                const SizedBox(width: 8),
                _uploadTypeBtn(
                  icon: Icons.videocam_rounded,
                  label: 'Video',
                  color: const Color(0xFF1976D2),
                  onTap: () { Navigator.pop(ctx); _pickAndUploadFile(FileType.video); },
                ),
                const SizedBox(width: 8),
                _uploadTypeBtn(
                  icon: Icons.music_note_rounded,
                  label: 'Music',
                  color: Colors.purple,
                  onTap: () { Navigator.pop(ctx); _pickAndUploadFile(FileType.music); },
                ),
                const SizedBox(width: 8),
                _uploadTypeBtn(
                  icon: Icons.description_rounded,
                  label: 'Doc',
                  color: Colors.orange,
                  onTap: () { Navigator.pop(ctx); _pickAndUploadFile(FileType.document); },
                ),
                const SizedBox(width: 8),
                _uploadTypeBtn(
                  icon: Icons.document_scanner_rounded,
                  label: 'Scan',
                  color: Colors.teal,
                  onTap: () { Navigator.pop(ctx); _scanDocument(); },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _scanDocument() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => DocumentScannerScreen(
          targetCategory: widget.category,
          targetIsHidden: true,
        ),
      ),
    );
  }

  Widget _uploadTypeBtn({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: EdgeInsets.symmetric(vertical: 16),
          decoration: BoxDecoration(
            color: color.withOpacity(0.1),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: color.withOpacity(0.25)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: color, size: 28),
              SizedBox(height: 6),
              Text(
                label,
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─── Pick & Upload ───────────────────────────────────────────────────────
  Future<void> _pickAndUploadFile(FileType uploadType) async {
    final user = _authService.currentUser;
    if (user == null) return;

    File? fileToUpload;
    String? fileName;
    FileType fileType = uploadType;
    String? tempId;
    String? finalFileName;

    try {
      if (uploadType == FileType.image) {
        final ImagePicker picker = ImagePicker();
        final XFile? image = await picker.pickImage(source: ImageSource.gallery);
        if (image != null) {
          fileToUpload = File(image.path);
          fileName = path.basename(image.path);
        }
      } else if (uploadType == FileType.video) {
        final ImagePicker picker = ImagePicker();
        final XFile? video = await picker.pickVideo(source: ImageSource.gallery);
        if (video != null) {
          fileToUpload = File(video.path);
          fileName = path.basename(video.path);
        }
      } else if (uploadType == FileType.music) {
        final result = await fp.FilePicker.platform.pickFiles(type: fp.FileType.audio);
        if (result != null && result.files.single.path != null) {
          fileToUpload = File(result.files.single.path!);
          fileName = result.files.single.name;
        }
      } else {
        final result = await fp.FilePicker.platform.pickFiles(
          type: fp.FileType.any,
        );
        if (result != null && result.files.single.path != null) {
          fileToUpload = File(result.files.single.path!);
          fileName = result.files.single.name;
          final ext = path.extension(fileName).toLowerCase().replaceAll('.', '');
          if (['jpg', 'jpeg', 'png', 'webp', 'gif', 'bmp'].contains(ext)) {
            fileType = FileType.image;
          } else if (['mp4', 'mov', 'avi', 'mkv', 'webm', '3gp'].contains(ext)) {
            fileType = FileType.video;
          } else if (['mp3', 'wav', 'aac', 'm4a', 'flac', 'ogg'].contains(ext)) {
            fileType = FileType.music;
          } else {
            fileType = FileType.document;
          }
        }
      }

      if (fileToUpload == null || fileName == null) return;

      // Ask for custom name
      if (!mounted) return;
      final customName = await EnhancedDialog.showFileNameDialog(
        context: context,
        defaultName: fileName,
        title: 'Hidden File Name',
        hint: 'Enter name for hidden file',
      );
      if (customName == null || !mounted) return;

      finalFileName = customName.isNotEmpty ? customName : fileName;
      final actualSize = await fileToUpload.length();
      tempId = DateTime.now().millisecondsSinceEpoch.toString();

      final tempFile = FileModel(
        id: tempId,
        name: finalFileName,
        path: '',
        type: fileType,
        dateAdded: DateTime.now(),
        size: _formatBytes(actualSize),
        downloadUrl: null,
        categoryId: widget.category.id,
        isHidden: true,
        localFile: fileToUpload,
      );

      setState(() { _uploadingFiles.insert(0, tempFile); });

      // Compress image/video if needed based on quality setting
      final notificationId = tempId.hashCode;
      File fileToUploadFinal = fileToUpload;
      if (fileType == FileType.image) {
        fileToUploadFinal = await UploadQualityService.compressImageIfNeeded(fileToUpload, fileName);
      } else if (fileType == FileType.video) {
        fileToUploadFinal = await UploadQualityService.compressVideoIfNeeded(
          fileToUpload,
          fileName,
          onProgress: (progress) {
            NotificationService().showProgressNotification(
              id: notificationId,
              title: 'Optimizing $finalFileName',
              body: '${progress.toInt()}%',
              progress: progress.toInt(),
              maxProgress: 100,
            );
          },
        );
      }
      final compressedSize = await fileToUploadFinal.length();

      // Upload to R2
      await NotificationService().showProgressNotification(
        id: notificationId,
        title: 'Uploading $finalFileName to Hidden Folder',
        body: '0%',
        progress: 0,
        maxProgress: 100,
      );

      final uploadResult = await _r2Service.uploadFile(
        fileToUploadFinal,
        user.uid,
        finalFileName,
        onProgress: (sent, total) {
          if (total > 0) {
            final progress = (sent / total * 100).toInt();
            NotificationService().showProgressNotification(
              id: notificationId,
              title: 'Uploading $finalFileName to Hidden Folder',
              body: '$progress%',
              progress: progress,
              maxProgress: 100,
            );
          }
        },
      );

      final fileModel = FileModel(
        id: '',
        name: finalFileName,
        path: uploadResult.objectName,
        type: fileType,
        dateAdded: DateTime.now(),
        size: _formatBytes(compressedSize),
        downloadUrl: uploadResult.downloadUrl,
        categoryId: widget.category.id,
        isHidden: true,
      );

      await _firestoreService.addFile(user.uid, fileModel, customId: tempId);
      await _firestoreService.updateUsedStorage(user.uid, compressedSize);

      await NotificationService().showFinishedNotification(
        id: notificationId,
        title: 'Upload Successful ✓',
        body: '$finalFileName saved in Hidden Folder',
        isSuccess: true,
      );

      if (mounted) {
        EnhancedDialog.showSuccessSnackbar(context, 'Hidden file uploaded successfully');
      }
    } catch (e) {
      if (tempId != null) {
        await NotificationService().showFinishedNotification(
          id: tempId.hashCode,
          title: 'Upload Failed ✗',
          body: finalFileName ?? 'File upload',
          isSuccess: false,
        );
      }
      if (mounted) EnhancedDialog.showErrorSnackbar(context, 'Upload failed: $e');
    } finally {
      if (mounted && tempId != null) {
        setState(() { _uploadingFiles.removeWhere((f) => f.id == tempId); });
      }
    }
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1048576) return '${(bytes / 1024).toStringAsFixed(2)} KB';
    if (bytes < 1073741824) {
      return '${(bytes / 1048576).toStringAsFixed(2)} MB';
    }
    return '${(bytes / 1073741824).toStringAsFixed(2)} GB';
  }

  void _showFileOptions(FileModel file) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor, // Dark premium color
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(height: 12),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white24 : Colors.black12),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            SizedBox(height: 24),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 24),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          file.name,
                          style: TextStyle(
                            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        SizedBox(height: 4),
                        Text(
                          file.size,
                          style: TextStyle(
                            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Colors.black45),
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: 20),
            Divider(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white10 : Colors.black12), height: 1),
            ListTile(
              contentPadding: EdgeInsets.symmetric(
                horizontal: 24,
                vertical: 4,
              ),
              leading: Container(
                padding: EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.blue.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.edit_rounded, color: Colors.blueAccent),
              ),
              title: Text(
                'Rename',
                style: TextStyle(
                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                ),
              ),
              onTap: () {
                Navigator.pop(context);
                _showRenameDialog(file);
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.symmetric(
                horizontal: 24,
                vertical: 4,
              ),
              leading: Container(
                padding: EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.green.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.download_rounded,
                  color: Colors.greenAccent,
                ),
              ),
              title: Text(
                'Download File',
                style: TextStyle(
                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                ),
              ),
              onTap: () {
                Navigator.pop(context);
                _downloadFile(file);
              },
            ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 24,
                vertical: 4,
              ),
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.amber.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.lock_open_rounded,
                  color: Colors.amber,
                ),
              ),
              title: Text(
                'Unhide File',
                style: TextStyle(
                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                ),
              ),
              subtitle: Text(
                'Move back to regular category',
                style: TextStyle(
                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Colors.black45),
                  fontSize: 12,
                ),
              ),
              onTap: () {
                Navigator.pop(context);
                _unhideFile(file);
              },
            ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 24,
                vertical: 4,
              ),
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.red.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.delete_outline_rounded,
                  color: Colors.redAccent,
                ),
              ),
              title: const Text(
                'Move to Trash',
                style: TextStyle(
                  color: Colors.redAccent,
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                ),
              ),
              onTap: () {
                Navigator.pop(context);
                _moveToTrash(file);
              },
            ),
            SizedBox(height: MediaQuery.of(context).padding.bottom + 16),
          ],
        ),
      ),
    );
  }

  Future<void> _unhideFile(FileModel file) async {
    final user = _authService.currentUser;
    if (user == null) return;
    try {
      await _firestoreService.setFileHidden(user.uid, file.id, false);
      if (mounted) {
        EnhancedDialog.showSuccessSnackbar(
          context,
          '"${file.name}" unhidden and restored to category',
        );
      }
    } catch (e) {
      if (mounted) {
        EnhancedDialog.showErrorSnackbar(context, 'Failed to unhide file: $e');
      }
    }
  }

  Future<void> _batchUnhide() async {
    final user = _authService.currentUser;
    if (user == null || _selectedFileIds.isEmpty) return;

    final count = _selectedFileIds.length;
    final ids = _selectedFileIds.toList();
    _clearSelection();

    try {
      await _firestoreService.batchSetFilesHidden(user.uid, ids, false);
      if (mounted) {
        EnhancedDialog.showSuccessSnackbar(
          context,
          '$count ${count == 1 ? "file" : "files"} restored to regular category',
        );
      }
    } catch (e) {
      if (mounted) {
        EnhancedDialog.showErrorSnackbar(context, 'Failed to unhide files: $e');
      }
    }
  }

  Future<void> _batchDelete() async {
    final user = _authService.currentUser;
    if (user == null || _selectedFileIds.isEmpty) return;

    final count = _selectedFileIds.length;
    final confirmed = await EnhancedDialog.showDeleteConfirmation(
      context: context,
      title: 'Move to Trash',
      message: 'Are you sure you want to move $count ${count == 1 ? "file" : "files"} to trash?',
      confirmText: 'Move to Trash',
    );
    if (confirmed != true) return;

    final ids = _selectedFileIds.toList();
    _clearSelection();

    try {
      await _firestoreService.batchSoftDeleteFiles(user.uid, ids);
      if (mounted) {
        EnhancedDialog.showSuccessSnackbar(
          context,
          '$count ${count == 1 ? "file" : "files"} moved to trash',
        );
      }
    } catch (e) {
      if (mounted) {
        EnhancedDialog.showErrorSnackbar(context, 'Failed to delete files: $e');
      }
    }
  }

  Future<void> _batchDownload() async {
    final user = _authService.currentUser;
    if (user == null || _selectedFileIds.isEmpty) return;

    final selectedFiles = _currentDisplayFiles
        .where((f) => _selectedFileIds.contains(f.id))
        .toList();
    if (selectedFiles.isEmpty) return;

    final count = selectedFiles.length;
    _clearSelection();

    EnhancedDialog.showSuccessSnackbar(
      context,
      'Starting download for $count ${count == 1 ? "file" : "files"}...',
    );

    int successCount = 0;
    for (final file in selectedFiles) {
      try {
        await DownloadService().downloadFile(file: file);
        successCount++;
      } catch (e) {
        debugPrint('Batch download error for ${file.name}: $e');
      }
    }

    if (mounted && successCount > 0) {
      EnhancedDialog.showSuccessSnackbar(
        context,
        '$successCount ${successCount == 1 ? "file" : "files"} downloaded successfully',
      );
    }
  }

  Future<void> _downloadFile(FileModel file) async {
    try {
      final message = await DownloadService().downloadFile(file: file);
      if (mounted) {
        EnhancedDialog.showSuccessSnackbar(context, message);
      }
    } catch (e) {
      if (mounted) {
        EnhancedDialog.showErrorSnackbar(context, 'Download failed: $e');
      }
    }
  }

  void _showRenameDialog(FileModel file) async {
    final newName = await EnhancedDialog.showRenameDialog(
      context: context,
      currentName: file.name,
      title: 'Rename Hidden File',
    );

    if (newName != null && newName != file.name) {
      final user = _authService.currentUser;
      if (user != null) {
        final updatedFile = FileModel(
          id: file.id,
          name: newName,
          path: file.path,
          type: file.type,
          dateAdded: file.dateAdded,
          size: file.size,
          downloadUrl: file.downloadUrl,
          categoryId: widget.category.id,
          isHidden: true,
        );
        await _firestoreService.updateFile(user.uid, updatedFile);
        if (mounted) {
          EnhancedDialog.showSuccessSnackbar(context, 'File renamed');
        }
      }
    }
  }

  void _moveToTrash(FileModel file) async {
    final confirmed = await EnhancedDialog.showDeleteConfirmation(
      context: context,
      title: 'Move to Trash?',
      message: 'Are you sure you want to move "${file.name}" to trash?',
      confirmText: 'Move to Trash',
    );
    if (confirmed != true) return;

    final user = _authService.currentUser;
    if (user != null) {
      try {
        await _firestoreService.softDeleteFile(user.uid, file.id);
        if (mounted) {
          EnhancedDialog.showSuccessSnackbar(
            context,
            '"${file.name}" moved to trash',
          );
        }
      } catch (e) {
        if (mounted) {
          EnhancedDialog.showErrorSnackbar(context, 'Error: $e');
        }
      }
    }
  }

  void _openFile(FileModel file, {List<FileModel> allFiles = const []}) {
    if (file.type == FileType.image) {
      final imageFiles = allFiles.where((f) => f.type == FileType.image).toList();
      final initialIndex = imageFiles.indexWhere((f) => f.id == file.id);
      Navigator.push(
        context,
        AppRouter.fade(
          ImageViewerScreen(
            file: file,
            allImages: imageFiles.isNotEmpty ? imageFiles : [file],
            initialIndex: initialIndex >= 0 ? initialIndex : 0,
          ),
        ),
      );
    } else if (file.type == FileType.video) {
      Navigator.push(
        context,
        AppRouter.fade(VideoPlayerScreen(file: file)),
      );
    } else if (file.type == FileType.music) {
      final musicFiles = allFiles.where((f) => f.type == FileType.music).toList();
      final initialIndex = musicFiles.indexWhere((f) => f.id == file.id);

      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => MusicPlayerScreen(
            file: file,
            playlist: musicFiles.isNotEmpty ? musicFiles : [file],
            initialIndex: initialIndex >= 0 ? initialIndex : 0,
          ),
        ),
      );
    } else {
      // Open document in-app
      Navigator.push(
        context,
        AppRouter.slide(
          DocumentViewerScreen(
            file: file,
            isHidden: true,
          ),
        ),
      );
    }
  }

  // Generate a thumbnail from the remote video URL (cached in memory)
  Future<td.Uint8List?> _getVideoThumbnail(FileModel file) async {
    if (_videoThumbnailCache.containsKey(file.id)) {
      return _videoThumbnailCache[file.id];
    }
    try {
      String? videoUrl = file.downloadUrl;
      if (videoUrl == null || videoUrl.isEmpty) {
        if (file.path.isNotEmpty) {
          videoUrl = await _r2Service.getPresignedUrl(file.path);
        }
      }
      if (videoUrl == null || videoUrl.isEmpty) return null;

      final bytes = await VideoThumbnail.thumbnailData(
        video: videoUrl,
        imageFormat: ImageFormat.JPEG,
        maxWidth: 200,
        quality: 60,
      );
      _videoThumbnailCache[file.id] = bytes;
      return bytes;
    } catch (e) {
      _videoThumbnailCache[file.id] = null;
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = _authService.currentUser;
    if (user == null) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: Center(
          child: Text('Please login', style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87))),
        ),
      );
    }

    return PopScope(
      canPop: !_isSelectionMode,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (_isSelectionMode) {
          _clearSelection();
        }
      },
      child: Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor, // Deep navy background
        appBar: _isSelectionMode
            ? AppBar(
                elevation: 0,
                backgroundColor: Theme.of(context).cardColor,
                leading: IconButton(
                  icon: Icon(
                    Icons.close_rounded,
                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                  ),
                  onPressed: _clearSelection,
                ),
                title: Text(
                  '${_selectedFileIds.length} Selected',
                  style: TextStyle(
                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                  ),
                ),
                actions: [
                  IconButton(
                    icon: Icon(
                      _selectedFileIds.length == _currentDisplayFiles.length && _currentDisplayFiles.isNotEmpty
                          ? Icons.deselect_rounded
                          : Icons.select_all_rounded,
                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                    ),
                    tooltip: 'Select All',
                    onPressed: () => _selectAll(_currentDisplayFiles),
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.lock_open_rounded,
                      color: Colors.amber,
                    ),
                    tooltip: 'Unhide Selected',
                    onPressed: _batchUnhide,
                  ),
                  IconButton(
                    icon: Icon(
                      Icons.download_rounded,
                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                    ),
                    tooltip: 'Download',
                    onPressed: _batchDownload,
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.delete_outline_rounded,
                      color: Colors.redAccent,
                    ),
                    tooltip: 'Move to Trash',
                    onPressed: _batchDelete,
                  ),
                  const SizedBox(width: 4),
                ],
              )
            : AppBar(
                elevation: 0,
                backgroundColor: Colors.transparent,
                leading: IconButton(
                  icon: Icon(Icons.arrow_back_ios_rounded, color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87)),
                  onPressed: () => Navigator.pop(context),
                ),
                actions: [
                  // Privacy Shield Blur Toggle
                  IconButton(
                    tooltip: _isPrivacyBlurEnabled ? 'Privacy Blur: Active' : 'Privacy Blur: Off',
                    icon: Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: (_isPrivacyBlurEnabled ? Colors.amber : Colors.grey).withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: (_isPrivacyBlurEnabled ? Colors.amber : Colors.grey).withValues(alpha: 0.3),
                        ),
                      ),
                      child: Icon(
                        _isPrivacyBlurEnabled ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                        color: _isPrivacyBlurEnabled
                            ? Colors.amber
                            : (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : Colors.black87),
                        size: 20,
                      ),
                    ),
                    onPressed: () {
                      setState(() {
                        _isPrivacyBlurEnabled = !_isPrivacyBlurEnabled;
                        if (!_isPrivacyBlurEnabled) _revealedFileIds.clear();
                      });
                      EnhancedDialog.showSuccessSnackbar(
                        context,
                        _isPrivacyBlurEnabled
                            ? 'Privacy Shield Active: Thumbnails are blurred'
                            : 'Privacy Shield Disabled',
                      );
                    },
                  ),
                  // Trash button — opens Hidden Folder Trash
                  IconButton(
                    tooltip: 'Trash',
                    icon: Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: Colors.red.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.red.withValues(alpha: 0.25)),
                      ),
                      child: const Icon(
                        Icons.delete_outline_rounded,
                        color: Colors.redAccent,
                        size: 20,
                      ),
                    ),
                    onPressed: () {
                      Navigator.push(
                        context,
                        AppRouter.fade(
                          TrashScreen(
                            categoryId: widget.category.id,
                            categoryName: 'Hidden Folder',
                            hiddenOnly: true,
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(width: 4),
                ],
                title: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [Colors.amber.shade400, Colors.amber.shade700],
                            ),
                            borderRadius: BorderRadius.circular(8),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.amber.withOpacity(0.3),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Icon(
                            Icons.vpn_key_rounded,
                            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                            size: 16,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          'Hidden Folder',
                          style: TextStyle(
                            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.category.title,
                      style: TextStyle(
                        fontSize: 13,
                        color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Colors.black45),
                        fontWeight: FontWeight.normal,
                      ),
                    ),
                  ],
                ),
              ),
        body: StreamBuilder<List<FileModel>>(
          stream: _firestoreService.getFiles(user.uid),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
              return const SkeletonFilesGrid(itemCount: 6);
            }

            if (snapshot.hasError) {
              return Center(
                child: Text(
                  'Error: ${snapshot.error}',
                  style: const TextStyle(color: Colors.red),
                ),
              );
            }

            final remoteFiles = snapshot.data ?? [];
            final filteredUploading = _uploadingFiles.where((upFile) {
              final alreadyExists = remoteFiles.any((remFile) => remFile.id == upFile.id);
              return !alreadyExists;
            }).toList();

            // Filter only hidden files for this category
            final allFiles = <FileModel>[
              ...filteredUploading,
              ...remoteFiles,
            ];
            final hiddenFiles = allFiles
                .where(
                  (file) =>
                      file.isHidden &&
                      !file.isDeleted &&
                      file.categoryId == widget.category.id,
                )
                .toList();

            hiddenFiles.sort((a, b) => b.dateAdded.compareTo(a.dateAdded));
            _currentDisplayFiles = hiddenFiles;

          if (hiddenFiles.isEmpty) {
            return Column(
              children: [
                _buildLuxuryVaultHeader(0),
                Expanded(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(28),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: RadialGradient(
                                colors: [
                                  Colors.amber.withOpacity(0.25),
                                  Colors.amber.withOpacity(0.04),
                                ],
                              ),
                              border: Border.all(color: Colors.amber.withOpacity(0.35), width: 2),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.amber.withOpacity(0.18),
                                  blurRadius: 28,
                                  spreadRadius: 2,
                                ),
                              ],
                            ),
                            child: Icon(
                              Icons.lock_clock_rounded,
                              size: 68,
                              color: Colors.amber.shade400,
                            ),
                          ),
                          const SizedBox(height: 24),
                          Text(
                            'Vault Storage Empty',
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                              color: Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Files deposited here are secured with PIN isolation and hidden from all public screens.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 14,
                              height: 1.4,
                              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : Colors.black54),
                            ),
                          ),
                          const SizedBox(height: 24),
                          ElevatedButton.icon(
                            onPressed: _showUploadOptions,
                            icon: const Icon(Icons.add_rounded, size: 20),
                            label: const Text('Add Files to Vault', style: TextStyle(fontWeight: FontWeight.bold)),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.amber.shade600,
                              foregroundColor: Colors.black87,
                              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                              elevation: 4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          }

          // Display files in a unified grid for images/videos, list for others
          final isMediaGrid = widget.category.type == CategoryType.image ||
              hiddenFiles.any((f) => f.type == FileType.image || f.type == FileType.video);

          return Column(
            children: [
              _buildLuxuryVaultHeader(hiddenFiles.length),
              Expanded(
                child: isMediaGrid
                    ? GridView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 80),
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          crossAxisSpacing: 8,
                          mainAxisSpacing: 8,
                        ),
                        itemCount: hiddenFiles.length,
                        itemBuilder: (context, index) {
                          final file = hiddenFiles[index];
                          final isUploading = file.localFile != null && file.downloadUrl == null;

                          if (isUploading) {
                            return Container(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(12),
                                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.05),
                                border: Border.all(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.1)),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  if (file.localFile != null)
                                    file.type == FileType.video
                                        ? Container(
                                            color: Colors.black,
                                            child: const Icon(Icons.videocam_rounded, color: Colors.white30, size: 36),
                                          )
                                        : Image.file(file.localFile!, fit: BoxFit.cover),
                                  Container(color: Colors.black.withOpacity(0.5)),
                                  const Center(
                                    child: SizedBox(
                                      width: 24,
                                      height: 24,
                                      child: CircularProgressIndicator(color: Colors.amber, strokeWidth: 2),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }

                          // ── Uploaded file tile ──
                          final isVideo = file.type == FileType.video;
                          final isSelected = _selectedFileIds.contains(file.id);
                          final isBlurred = _isPrivacyBlurEnabled && !_revealedFileIds.contains(file.id);

                          return GestureDetector(
                            onTap: () {
                              if (_isSelectionMode) {
                                _toggleSelection(file.id);
                              } else if (isBlurred) {
                                HapticFeedback.selectionClick();
                                setState(() {
                                  _revealedFileIds.add(file.id);
                                });
                              } else {
                                _openFile(file, allFiles: hiddenFiles);
                              }
                            },
                            onLongPress: () {
                              if (_isSelectionMode) {
                                _showFileOptions(file);
                              } else {
                                _toggleSelection(file.id);
                              }
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(12),
                                color: isSelected
                                    ? Colors.amber.withOpacity(0.18)
                                    : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.05),
                                border: Border.all(
                                  color: isSelected
                                      ? Colors.amber
                                      : isVideo
                                          ? Colors.amber.withOpacity(0.35)
                                          : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.1),
                                  width: isSelected ? 2.0 : (isVideo ? 1.2 : 1.0),
                                ),
                                boxShadow: isSelected
                                    ? [
                                        BoxShadow(
                                          color: Colors.amber.withOpacity(0.35),
                                          blurRadius: 8,
                                          spreadRadius: 1,
                                        )
                                      ]
                                    : isVideo
                                        ? [
                                            BoxShadow(
                                              color: Colors.amber.withOpacity(0.04),
                                              blurRadius: 8,
                                              spreadRadius: 1,
                                            )
                                          ]
                                        : null,
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  // Thumbnail
                                  if (file.type == FileType.image)
                                    Hero(
                                      tag: file.id,
                                      child: CachedNetworkImage(
                                        imageUrl: file.downloadUrl ?? file.path,
                                        cacheKey: file.path,
                                        fit: BoxFit.cover,
                                        memCacheWidth: 350,
                                        placeholder: (context, url) => const ShimmerImagePlaceholder(
                                          borderRadius: 0,
                                          icon: Icons.photo_outlined,
                                        ),
                                        errorWidget: (context, url, error) => const Icon(Icons.error_outline, color: Colors.red),
                                      ),
                                    )
                                  else if (isVideo)
                                    FutureBuilder<td.Uint8List?>(
                                      future: _getVideoThumbnail(file),
                                      builder: (ctx, snap) {
                                        if (snap.hasData && snap.data != null) {
                                          return Image.memory(snap.data!, fit: BoxFit.cover);
                                        }
                                        return const ShimmerVideoPlaceholder(borderRadius: 0);
                                      },
                                    )
                                  else
                                    Container(
                                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.05),
                                      child: Icon(Icons.insert_drive_file_rounded,
                                          color: Colors.amber.shade300, size: 36),
                                    ),

                                  // Subtle dark gradient for video
                                  if (isVideo)
                                    Container(
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          colors: [
                                            Colors.black.withOpacity(0.1),
                                            Colors.black.withOpacity(0.45),
                                          ],
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                        ),
                                      ),
                                    ),

                                  // Video play badge (glassmorphic & premium)
                                  if (isVideo)
                                    Center(
                                      child: ClipOval(
                                        child: BackdropFilter(
                                          filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
                                          child: Container(
                                            padding: const EdgeInsets.all(7),
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              color: Colors.black.withOpacity(0.4),
                                              border: Border.all(
                                                color: Colors.amber.withOpacity(0.6),
                                                width: 1.2,
                                              ),
                                            ),
                                            child: const Icon(
                                              Icons.play_arrow_rounded,
                                              color: Colors.amber,
                                              size: 20,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),

                                  // Video Capsule Tag (Top-Left)
                                  if (isVideo)
                                    Positioned(
                                      top: 6,
                                      left: 6,
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(6),
                                        child: BackdropFilter(
                                          filter: ImageFilter.blur(sigmaX: 3, sigmaY: 3),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: Colors.black.withOpacity(0.55),
                                              borderRadius: BorderRadius.circular(6),
                                              border: Border.all(
                                                color: Colors.amber.withOpacity(0.4),
                                                width: 0.8,
                                              ),
                                            ),
                                            child: const Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  Icons.videocam_rounded,
                                                  color: Colors.amber,
                                                  size: 8,
                                                ),
                                                SizedBox(width: 3),
                                                Text(
                                                  "VIDEO",
                                                  style: TextStyle(
                                                    color: Colors.amber,
                                                    fontSize: 7.5,
                                                    fontWeight: FontWeight.w800,
                                                    letterSpacing: 0.3,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),

                                  // Glassmorphic title overlay footer (bottom)
                                  if (isVideo)
                                    Positioned(
                                      bottom: 0,
                                      left: 0,
                                      right: 0,
                                      child: ClipRRect(
                                        child: BackdropFilter(
                                          filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                            decoration: BoxDecoration(
                                              color: Colors.black.withOpacity(0.45),
                                              border: Border(
                                                top: BorderSide(
                                                  color: Colors.white.withOpacity(0.08),
                                                  width: 0.75,
                                                ),
                                              ),
                                            ),
                                            child: Text(
                                              file.name,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 8.5,
                                                fontWeight: FontWeight.bold,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),

                                  // Multi-selection checkmark overlay
                                  if (isSelected)
                                    Positioned.fill(
                                      child: Container(
                                        color: Colors.amber.withOpacity(0.18),
                                      ),
                                    ),
                                  if (isSelected)
                                    Positioned(
                                      top: 6,
                                      right: 6,
                                      child: Container(
                                        padding: const EdgeInsets.all(3),
                                        decoration: const BoxDecoration(
                                          color: Colors.amber,
                                          shape: BoxShape.circle,
                                          boxShadow: [
                                            BoxShadow(color: Colors.black45, blurRadius: 4),
                                          ],
                                        ),
                                        child: const Icon(
                                          Icons.check_rounded,
                                          color: Colors.black87,
                                          size: 14,
                                        ),
                                      ),
                                    ),

                                  // Privacy Shield Blur Overlay
                                  if (isBlurred)
                                    Positioned.fill(
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(12),
                                        child: BackdropFilter(
                                          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                                          child: Container(
                                            color: Colors.black.withOpacity(0.55),
                                            alignment: Alignment.center,
                                            child: Column(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Container(
                                                  padding: const EdgeInsets.all(8),
                                                  decoration: BoxDecoration(
                                                    shape: BoxShape.circle,
                                                    color: Colors.amber.withOpacity(0.2),
                                                    border: Border.all(color: Colors.amber.withOpacity(0.6), width: 1.2),
                                                  ),
                                                  child: const Icon(
                                                    Icons.lock_rounded,
                                                    color: Colors.amber,
                                                    size: 18,
                                                  ),
                                                ),
                                                const SizedBox(height: 4),
                                                const Text(
                                                  'Tap to peek',
                                                  style: TextStyle(
                                                    color: Colors.amber,
                                                    fontSize: 9,
                                                    fontWeight: FontWeight.bold,
                                                    letterSpacing: 0.4,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          );
                        },
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 80),
                        itemCount: hiddenFiles.length,
                        itemBuilder: (context, index) {
                          final file = hiddenFiles[index];
                          final isUploading = file.localFile != null && file.downloadUrl == null;
                          final isSelected = _selectedFileIds.contains(file.id);
                          final isBlurred = _isPrivacyBlurEnabled && !_revealedFileIds.contains(file.id);

                          return Stack(
                            children: [
                              Container(
                                margin: const EdgeInsets.only(bottom: 12),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? Colors.amber.withOpacity(0.12)
                                      : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.04),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: isSelected
                                        ? Colors.amber.withOpacity(0.6)
                                        : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.08),
                                    width: isSelected ? 1.5 : 1.0,
                                  ),
                                ),
                                child: Material(
                                  color: Colors.transparent,
                                  borderRadius: BorderRadius.circular(16),
                                  child: InkWell(
                                    onTap: isUploading
                                        ? null
                                        : () {
                                            if (_isSelectionMode) {
                                              _toggleSelection(file.id);
                                            } else if (isBlurred) {
                                              HapticFeedback.selectionClick();
                                              setState(() {
                                                _revealedFileIds.add(file.id);
                                              });
                                            } else {
                                              _openFile(file, allFiles: hiddenFiles);
                                            }
                                          },
                                    onLongPress: isUploading
                                        ? null
                                        : () {
                                            if (_isSelectionMode) {
                                              _showFileOptions(file);
                                            } else {
                                              _toggleSelection(file.id);
                                            }
                                          },
                                    borderRadius: BorderRadius.circular(16),
                                    child: Padding(
                                      padding: const EdgeInsets.all(12),
                                      child: Row(
                                        children: [
                                          if (_isSelectionMode)
                                            Padding(
                                              padding: const EdgeInsets.only(right: 12),
                                              child: AnimatedContainer(
                                                duration: const Duration(milliseconds: 150),
                                                width: 22,
                                                height: 22,
                                                decoration: BoxDecoration(
                                                  shape: BoxShape.circle,
                                                  color: isSelected ? Colors.amber : Colors.transparent,
                                                  border: Border.all(
                                                    color: isSelected
                                                        ? Colors.amber
                                                        : (Theme.of(context).brightness == Brightness.dark
                                                            ? Colors.white38
                                                            : Colors.black38),
                                                    width: 2,
                                                  ),
                                                ),
                                                child: isSelected
                                                    ? const Icon(Icons.check_rounded, size: 14, color: Colors.black87)
                                                    : null,
                                              ),
                                            ),
                                          Container(
                                            padding: const EdgeInsets.all(12),
                                            decoration: BoxDecoration(
                                              gradient: LinearGradient(
                                                colors: [
                                                  Colors.amber.shade400,
                                                  Colors.amber.shade700,
                                                ],
                                              ),
                                              borderRadius: BorderRadius.circular(12),
                                              boxShadow: [
                                                BoxShadow(
                                                  color: Colors.amber.withOpacity(0.3),
                                                  blurRadius: 8,
                                                  offset: const Offset(0, 2),
                                                ),
                                              ],
                                            ),
                                            child: Icon(
                                              file.type == FileType.music
                                                  ? Icons.music_note_rounded
                                                  : file.type == FileType.video
                                                      ? Icons.videocam_rounded
                                                      : Icons.description_rounded,
                                              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                                              size: 24,
                                            ),
                                          ),
                                          const SizedBox(width: 16),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  file.name,
                                                  style: TextStyle(
                                                    fontWeight: FontWeight.bold,
                                                    fontSize: 16,
                                                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                                                  ),
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                                const SizedBox(height: 4),
                                                isUploading
                                                    ? Text(
                                                        'Uploading...',
                                                        style: TextStyle(
                                                          color: Colors.amber.shade600,
                                                          fontSize: 13,
                                                          fontWeight: FontWeight.w500,
                                                        ),
                                                      )
                                                    : Row(
                                                        children: [
                                                          Icon(
                                                            Icons.sd_storage_rounded,
                                                            size: 12,
                                                            color: Colors.amber.shade300,
                                                          ),
                                                          const SizedBox(width: 4),
                                                          Text(
                                                            file.size,
                                                            style: TextStyle(
                                                              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Colors.black45),
                                                              fontSize: 13,
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                              ],
                                            ),
                                          ),
                                          isUploading
                                              ? const Padding(
                                                  padding: EdgeInsets.symmetric(horizontal: 12.0),
                                                  child: SizedBox(
                                                    width: 18,
                                                    height: 18,
                                                    child: CircularProgressIndicator(
                                                      strokeWidth: 2,
                                                      color: Colors.amber,
                                                    ),
                                                  ),
                                                )
                                              : _isSelectionMode
                                                  ? const SizedBox.shrink()
                                                  : IconButton(
                                                      icon: Icon(
                                                        Icons.more_vert_rounded,
                                                        color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Colors.black45),
                                                      ),
                                                      onPressed: () => _showFileOptions(file),
                                                    ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),

                              // List Item Privacy Blur Overlay
                              if (isBlurred)
                                Positioned.fill(
                                  child: Container(
                                    margin: const EdgeInsets.only(bottom: 12),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(16),
                                      child: BackdropFilter(
                                        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                                        child: Container(
                                          decoration: BoxDecoration(
                                            color: Colors.black.withOpacity(0.55),
                                            borderRadius: BorderRadius.circular(16),
                                          ),
                                          alignment: Alignment.center,
                                          child: const Row(
                                            mainAxisAlignment: MainAxisAlignment.center,
                                            children: [
                                              Icon(Icons.lock_rounded, color: Colors.amber, size: 16),
                                              SizedBox(width: 8),
                                              Text(
                                                'Tap to peek file info',
                                                style: TextStyle(
                                                  color: Colors.amber,
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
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
          );
        },
      ),
      floatingActionButton: _isSelectionMode ? null : _buildSpeedDialFab(),
      ),
    );
  }

  Widget _buildLuxuryVaultHeader(int count) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [const Color(0xFF1E2638), const Color(0xFF111827)]
              : [const Color(0xFFF8FAFC), const Color(0xFFE2E8F0)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: Colors.amber.withValues(alpha: 0.3),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.08),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [Colors.amber.shade400, Colors.amber.shade700],
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.amber.withValues(alpha: 0.35),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: const Icon(Icons.shield_rounded, color: Colors.black87, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const Text(
                      'SECURE VAULT',
                      style: TextStyle(
                        color: Colors.amber,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.1,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                      decoration: BoxDecoration(
                        color: Colors.amber.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: Colors.amber.withValues(alpha: 0.35), width: 0.8),
                      ),
                      child: const Text(
                        'AES-256',
                        style: TextStyle(color: Colors.amber, fontSize: 8, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  '$count ${count == 1 ? "file" : "files"} locked in isolation',
                  style: TextStyle(
                    color: isDark ? Colors.white : Colors.black87,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          InkWell(
            onTap: () {
              setState(() {
                _isPrivacyBlurEnabled = !_isPrivacyBlurEnabled;
                if (!_isPrivacyBlurEnabled) _revealedFileIds.clear();
              });
              EnhancedDialog.showSuccessSnackbar(
                context,
                _isPrivacyBlurEnabled
                    ? 'Privacy Shield Active: Files are blurred'
                    : 'Privacy Shield Disabled',
              );
            },
            borderRadius: BorderRadius.circular(10),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: BoxDecoration(
                color: (_isPrivacyBlurEnabled ? Colors.amber : Colors.grey).withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: (_isPrivacyBlurEnabled ? Colors.amber : Colors.grey).withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _isPrivacyBlurEnabled ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                    color: _isPrivacyBlurEnabled ? Colors.amber : (isDark ? Colors.white70 : Colors.black54),
                    size: 16,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    _isPrivacyBlurEnabled ? 'Shield ON' : 'Shield OFF',
                    style: TextStyle(
                      color: _isPrivacyBlurEnabled ? Colors.amber : (isDark ? Colors.white70 : Colors.black54),
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSpeedDialFab() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (_isFabExpanded) ...[
          _buildSpeedDialItem(
            icon: Icons.document_scanner_rounded,
            label: 'Scan to PDF',
            color: Colors.teal,
            onTap: () {
              setState(() => _isFabExpanded = false);
              _scanDocument();
            },
          ),
          const SizedBox(height: 10),
          _buildSpeedDialItem(
            icon: Icons.photo_library_rounded,
            label: 'Photos & Videos',
            color: Colors.blueAccent,
            onTap: () {
              setState(() => _isFabExpanded = false);
              _pickAndUploadFile(FileType.image);
            },
          ),
          const SizedBox(height: 10),
          _buildSpeedDialItem(
            icon: Icons.upload_file_rounded,
            label: 'Upload Files',
            color: Colors.orangeAccent,
            onTap: () {
              setState(() => _isFabExpanded = false);
              _pickAndUploadFile(FileType.document);
            },
          ),
          const SizedBox(height: 14),
        ],
        FloatingActionButton.extended(
          heroTag: 'hidden_folder_fab',
          onPressed: () {
            setState(() {
              _isFabExpanded = !_isFabExpanded;
            });
          },
          backgroundColor: Colors.amber.shade600,
          foregroundColor: Colors.black87,
          elevation: 6,
          icon: AnimatedRotation(
            turns: _isFabExpanded ? 0.125 : 0.0,
            duration: const Duration(milliseconds: 200),
            child: const Icon(Icons.add_rounded, size: 24),
          ),
          label: Text(
            _isFabExpanded ? 'Close' : 'Add to Vault',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
          ),
        ),
      ],
    );
  }

  Widget _buildSpeedDialItem({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Material(
          color: Theme.of(context).cardColor,
          elevation: 4,
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Text(
              label,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 12,
                color: Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        FloatingActionButton.small(
          heroTag: 'hidden_dial_$label',
          onPressed: onTap,
          backgroundColor: color,
          foregroundColor: Colors.white,
          elevation: 4,
          child: Icon(icon, size: 20),
        ),
      ],
    );
  }
}
