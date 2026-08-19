import 'dart:io';
import 'dart:typed_data' as td;
import 'dart:ui';
import 'package:flutter/material.dart';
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
import 'package:personalcloud/screens/trash_screen.dart';
import 'package:personalcloud/utils/app_router.dart';
import 'package:path/path.dart' as path;
import 'package:url_launcher/url_launcher.dart';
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
                SizedBox(width: 12),
                _uploadTypeBtn(
                  icon: Icons.videocam_rounded,
                  label: 'Video',
                  color: Color(0xFF1976D2),
                  onTap: () { Navigator.pop(ctx); _pickAndUploadFile(FileType.video); },
                ),
                SizedBox(width: 12),
                _uploadTypeBtn(
                  icon: Icons.music_note_rounded,
                  label: 'Music',
                  color: Colors.purple,
                  onTap: () { Navigator.pop(ctx); _pickAndUploadFile(FileType.music); },
                ),
                SizedBox(width: 12),
                _uploadTypeBtn(
                  icon: Icons.description_rounded,
                  label: 'Doc',
                  color: Colors.orange,
                  onTap: () { Navigator.pop(ctx); _pickAndUploadFile(FileType.document); },
                ),
              ],
            ),
          ],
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
          type: fp.FileType.custom,
          allowedExtensions: ['pdf', 'doc', 'docx', 'txt'],
        );
        if (result != null && result.files.single.path != null) {
          fileToUpload = File(result.files.single.path!);
          fileName = result.files.single.name;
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
      if (uploadType == FileType.image) {
        fileToUploadFinal = await UploadQualityService.compressImageIfNeeded(fileToUpload, fileName);
      } else if (uploadType == FileType.video) {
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
              contentPadding: EdgeInsets.symmetric(
                horizontal: 24,
                vertical: 4,
              ),
              leading: Container(
                padding: EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.red.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.delete_outline_rounded,
                  color: Colors.redAccent,
                ),
              ),
              title: Text(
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
          categoryId: file.categoryId,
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


  void _openFile(FileModel file) {
    if (file.type == FileType.image) {
      Navigator.push(
        context,
        AppRouter.fade(
          ImageViewerScreen(file: file, allImages: const [], initialIndex: 0),
        ),
      );
    } else if (file.type == FileType.video) {
      Navigator.push(
        context,
        AppRouter.fade(VideoPlayerScreen(file: file)),
      );
    } else if (file.type == FileType.music) {
      final user = _authService.currentUser;
      if (user != null) {
        _firestoreService.getFiles(user.uid).first.then((allFiles) {
          final musicFiles = allFiles
              .where((f) => f.type == FileType.music && f.isHidden)
              .toList();
          final initialIndex = musicFiles.indexWhere((f) => f.id == file.id);

          if (!mounted) return;
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => MusicPlayerScreen(
                file: file,
                playlist: musicFiles,
                initialIndex: initialIndex >= 0 ? initialIndex : 0,
              ),
            ),
          );
        });
      }
    } else {
      // Open document
      final url = Uri.parse(file.downloadUrl ?? file.path);
      launchUrl(url, mode: LaunchMode.externalApplication);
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

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor, // Deep navy background
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.transparent,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_rounded, color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87)),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          // Trash button — opens Hidden Folder Trash
          IconButton(
            tooltip: 'Trash',
            icon: Container(
              padding: EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: Colors.red.withOpacity(0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.red.withOpacity(0.25)),
              ),
              child: Icon(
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
          SizedBox(width: 4),
        ],
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Colors.amber.shade400, Colors.amber.shade700],
                    ),
                    borderRadius: BorderRadius.circular(8),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.amber.withOpacity(0.3),
                        blurRadius: 8,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Icon(
                    Icons.vpn_key_rounded,
                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                    size: 16,
                  ),
                ),
                SizedBox(width: 10),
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
            SizedBox(height: 2),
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
                style: TextStyle(color: Colors.red),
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

          if (hiddenFiles.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: EdgeInsets.all(32),
                    decoration: BoxDecoration(
                      color: Colors.amber.withOpacity(0.1),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.amber.withOpacity(0.2)),
                    ),
                    child: Icon(
                      Icons.folder_special_rounded,
                      size: 80,
                      color: Colors.amber.shade600,
                    ),
                  ),
                  SizedBox(height: 24),
                  Text(
                    'No Hidden Files',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                    ),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'Upload files to keep them secure',
                    style: TextStyle(fontSize: 15, color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Colors.black45)),
                  ),
                ],
              ),
            );
          }

          // Display files in a unified grid for images/videos, list for others
          if (widget.category.type == CategoryType.image ||
              hiddenFiles.any((f) => f.type == FileType.image || f.type == FileType.video)) {
            return GridView.builder(
              padding: EdgeInsets.all(16),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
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
                                  child: Icon(Icons.videocam_rounded, color: Colors.white30, size: 36),
                                )
                              : Image.file(file.localFile!, fit: BoxFit.cover),
                        Container(color: Colors.black.withOpacity(0.5)),
                        Center(
                          child: SizedBox(
                            width: 24, height: 24,
                            child: CircularProgressIndicator(color: Colors.amber, strokeWidth: 2),
                          ),
                        ),
                      ],
                    ),
                  );
                }

                // ── Uploaded file tile ──
                final isVideo = file.type == FileType.video;
                
                return GestureDetector(
                  onTap: () => _openFile(file),
                  onLongPress: () => _showFileOptions(file),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.05),
                      border: Border.all(
                        color: isVideo 
                            ? Colors.amber.withOpacity(0.35) 
                            : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.1),
                        width: isVideo ? 1.2 : 1.0,
                      ),
                      boxShadow: isVideo ? [
                        BoxShadow(
                          color: Colors.amber.withOpacity(0.04),
                          blurRadius: 8,
                          spreadRadius: 1,
                        )
                      ] : null,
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
                              errorWidget: (context, url, error) => Icon(Icons.error_outline, color: Colors.red),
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
                      ],
                    ),
                  ),
                );
              },
            );
          } else {
            // List view for documents and music
            return ListView.builder(
              padding: EdgeInsets.all(16),
              itemCount: hiddenFiles.length,
              itemBuilder: (context, index) {
                final file = hiddenFiles[index];
                final isUploading = file.localFile != null && file.downloadUrl == null;
                return Stack(
                  children: [
                    Container(
                      margin: EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.04),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.08),
                        ),
                      ),
                      child: Material(
                        color: Colors.transparent,
                        borderRadius: BorderRadius.circular(16),
                        child: InkWell(
                          onTap: isUploading ? null : () => _openFile(file),
                          onLongPress: isUploading ? null : () => _showFileOptions(file),
                          borderRadius: BorderRadius.circular(16),
                          child: Padding(
                            padding: EdgeInsets.all(12),
                            child: Row(
                              children: [
                                Container(
                                  padding: EdgeInsets.all(12),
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
                                        offset: Offset(0, 2),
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
                                SizedBox(width: 16),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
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
                                      SizedBox(height: 4),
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
                                                SizedBox(width: 4),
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
                                    ? Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: 12.0),
                                        child: SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.amber,
                                          ),
                                        ),
                                      )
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
                  ],
                );
              },
            );
          }
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showUploadOptions,
        backgroundColor: Colors.amber.shade600,
        elevation: 4,
        icon: const Icon(Icons.add_rounded, color: Colors.white),
        label: const Text(
          'Upload',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}
