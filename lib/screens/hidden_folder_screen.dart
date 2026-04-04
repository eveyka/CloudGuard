import 'dart:io';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart' as fp;
import 'package:image_picker/image_picker.dart';
import 'package:personalcloud/models/category_model.dart';
import 'package:personalcloud/models/file_model.dart';
import 'package:personalcloud/widgets/enhanced_dialogs.dart';
import '../services/auth_service.dart';
import '../services/firestore_service.dart';
import '../services/r2_service.dart';
import '../services/upload_quality_service.dart';
import 'package:personalcloud/screens/image_viewer_screen.dart';
import 'package:personalcloud/screens/music_player_screen.dart';
import 'package:personalcloud/utils/app_router.dart';
import 'package:path/path.dart' as path;
import 'package:url_launcher/url_launcher.dart';
import 'package:cached_network_image/cached_network_image.dart';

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
  bool _isUploading = false;

  Future<void> _pickAndUploadFile() async {
    final user = _authService.currentUser;
    if (user == null) return;

    setState(() => _isUploading = true);

    try {
      File? fileToUpload;
      String? fileName;
      FileType fileType = FileType.document; // Default value

      // Pick file based on category type
      if (widget.category.type == CategoryType.image) {
        final ImagePicker picker = ImagePicker();
        final XFile? image = await picker.pickImage(
          source: ImageSource.gallery,
          // imageQuality is intentionally NOT set here.
          // Compression is handled by UploadQualityService.compressImageIfNeeded()
          // so the user's quality preference (Original / Medium / Low) is fully respected.
        );
        if (image != null) {
          fileToUpload = File(image.path);
          fileName = path.basename(image.path);
          fileType = FileType.image;
        }
      } else if (widget.category.type == CategoryType.music) {
        final result = await fp.FilePicker.platform.pickFiles(
          type: fp.FileType.audio,
        );
        if (result != null && result.files.single.path != null) {
          fileToUpload = File(result.files.single.path!);
          fileName = result.files.single.name;
          fileType = FileType.music;
        }
      } else {
        final result = await fp.FilePicker.platform.pickFiles(
          type: fp.FileType.custom,
          allowedExtensions: ['pdf', 'doc', 'docx', 'txt', 'jpg', 'png'],
        );
        if (result != null && result.files.single.path != null) {
          fileToUpload = File(result.files.single.path!);
          fileName = result.files.single.name;
          // Determine type based on extension
          final ext = path.extension(fileName).toLowerCase();
          if (['.jpg', '.jpeg', '.png', '.gif'].contains(ext)) {
            fileType = FileType.image;
          } else if (['.mp3', '.wav', '.m4a'].contains(ext)) {
            fileType = FileType.music;
          } else {
            fileType = FileType.document;
          }
        }
      }

      if (fileToUpload == null || fileName == null) {
        setState(() => _isUploading = false);
        return;
      }

      // Ask for custom name
      final customName = await EnhancedDialog.showFileNameDialog(
        context: context,
        defaultName: fileName,
        title: 'Hidden File Name',
        hint: 'Enter name for hidden file',
      );

      if (customName == null || !mounted) {
        setState(() => _isUploading = false);
        return;
      }

      // 1. Compress image if needed based on quality setting
      final fileToUploadFinal =
          await UploadQualityService.compressImageIfNeeded(
            fileToUpload,
            fileName,
          );
      final actualSize = await fileToUploadFinal.length();

      // 2. Upload to R2
      final uploadResult = await _r2Service.uploadFile(
        fileToUploadFinal,
        user.uid,
        customName.isNotEmpty ? customName : fileName,
      );

      // Create file model with isHidden = true
      final fileModel = FileModel(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        name: customName.isNotEmpty ? customName : fileName,
        path: uploadResult.downloadUrl,
        type: fileType,
        dateAdded: DateTime.now(),
        size: _formatBytes(actualSize),
        downloadUrl: uploadResult.downloadUrl,
        categoryId: widget.category.id,
        isHidden: true, // Mark as hidden
      );

      // Save to Firestore
      await _firestoreService.addFile(user.uid, fileModel);

      // Update storage usage in Firestore (using compressed size)
      await _firestoreService.updateUsedStorage(user.uid, actualSize);

      if (mounted) {
        EnhancedDialog.showSuccessSnackbar(
          context,
          'Hidden file uploaded successfully',
        );
      }
    } catch (e) {
      if (mounted) {
        EnhancedDialog.showErrorSnackbar(context, 'Upload failed: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _isUploading = false);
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
        decoration: const BoxDecoration(
          color: Color(0xFF1E1E2E), // Dark premium color
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 24),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          file.name,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${file.size}',
                          style: const TextStyle(
                            color: Colors.white54,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            const Divider(color: Colors.white10, height: 1),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 24,
                vertical: 4,
              ),
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.blue.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.edit_rounded, color: Colors.blueAccent),
              ),
              title: const Text(
                'Rename',
                style: TextStyle(
                  color: Colors.white,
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
                  Icons.delete_forever_rounded,
                  color: Colors.redAccent,
                ),
              ),
              title: const Text(
                'Delete Permanently',
                style: TextStyle(
                  color: Colors.redAccent,
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                ),
              ),
              onTap: () {
                Navigator.pop(context);
                _confirmDelete(file);
              },
            ),
            SizedBox(height: MediaQuery.of(context).padding.bottom + 16),
          ],
        ),
      ),
    );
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

  void _confirmDelete(FileModel file) async {
    final confirmed = await EnhancedDialog.showDeleteConfirmation(
      context: context,
      title: 'Delete Hidden File?',
      message:
          'This will permanently delete "${file.name}". This action cannot be undone.',
      confirmText: 'Delete',
    );

    if (confirmed == true) {
      final user = _authService.currentUser;
      if (user != null) {
        // Soft delete for hidden files (mark as deleted)
        await _firestoreService.softDeleteFile(user.uid, file.id);
        if (mounted) {
          EnhancedDialog.showSuccessSnackbar(context, 'File deleted');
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
    } else if (file.type == FileType.music) {
      final user = _authService.currentUser;
      if (user != null) {
        _firestoreService.getFiles(user.uid).first.then((allFiles) {
          final musicFiles = allFiles
              .where((f) => f.type == FileType.music && f.isHidden)
              .toList();
          final initialIndex = musicFiles.indexWhere((f) => f.id == file.id);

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

  @override
  Widget build(BuildContext context) {
    final user = _authService.currentUser;
    if (user == null) {
      return const Scaffold(
        backgroundColor: Color(0xFF0F0F1A),
        body: Center(
          child: Text('Please login', style: TextStyle(color: Colors.white)),
        ),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFF0F0F1A), // Deep navy background
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_rounded, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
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
                  child: const Icon(
                    Icons.vpn_key_rounded,
                    color: Colors.white,
                    size: 16,
                  ),
                ),
                const SizedBox(width: 10),
                const Text(
                  'Hidden Folder',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              widget.category.title,
              style: const TextStyle(
                fontSize: 13,
                color: Colors.white54,
                fontWeight: FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
      body: StreamBuilder<List<FileModel>>(
        stream: _firestoreService.getFiles(user.uid),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(color: Colors.amber),
            );
          }

          if (snapshot.hasError) {
            return Center(
              child: Text(
                'Error: ${snapshot.error}',
                style: const TextStyle(color: Colors.red),
              ),
            );
          }

          // Filter only hidden files for this category
          final allFiles = snapshot.data ?? [];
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
                    padding: const EdgeInsets.all(32),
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
                  const SizedBox(height: 24),
                  const Text(
                    'No Hidden Files',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Upload files to keep them secure',
                    style: TextStyle(fontSize: 15, color: Colors.white54),
                  ),
                ],
              ),
            );
          }

          // Display files based on category type
          if (widget.category.type == CategoryType.image) {
            return GridView.builder(
              padding: const EdgeInsets.all(16),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
              ),
              itemCount: hiddenFiles.length,
              itemBuilder: (context, index) {
                final file = hiddenFiles[index];
                final String imageUrl = file.downloadUrl ?? file.path;

                return GestureDetector(
                  onTap: () => _openFile(file),
                  onLongPress: () => _showFileOptions(file),
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      color: Colors.white.withOpacity(0.05),
                      border: Border.all(color: Colors.white.withOpacity(0.1)),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: imageUrl.isEmpty
                        ? const Center(
                            child: CircularProgressIndicator(
                              color: Colors.amber,
                              strokeWidth: 2,
                            ),
                          )
                        : Hero(
                            tag: file.id,
                            child: CachedNetworkImage(
                              imageUrl: imageUrl,
                              cacheKey: file.path,
                              fit: BoxFit.cover,
                              placeholder: (context, url) => Container(
                                color: Colors.white.withOpacity(0.05),
                                child: const Center(
                                  child: CircularProgressIndicator(
                                    color: Colors.amber,
                                    strokeWidth: 2,
                                  ),
                                ),
                              ),
                              errorWidget: (context, url, error) => const Icon(
                                Icons.error_outline,
                                color: Colors.red,
                              ),
                            ),
                          ),
                  ),
                );
              },
            );
          } else {
            // List view for documents and music
            return ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: hiddenFiles.length,
              itemBuilder: (context, index) {
                final file = hiddenFiles[index];
                return Stack(
                  children: [
                    Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.04),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: Colors.white.withOpacity(0.08),
                        ),
                      ),
                      child: Material(
                        color: Colors.transparent,
                        borderRadius: BorderRadius.circular(16),
                        child: InkWell(
                          onTap: () => _openFile(file),
                          onLongPress: () => _showFileOptions(file),
                          borderRadius: BorderRadius.circular(16),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              children: [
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
                                        : Icons.description_rounded,
                                    color: Colors.white,
                                    size: 24,
                                  ),
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        file.name,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 16,
                                          color: Colors.white,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const SizedBox(height: 4),
                                      Row(
                                        children: [
                                          Icon(
                                            Icons.sd_storage_rounded,
                                            size: 12,
                                            color: Colors.amber.shade300,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            file.size,
                                            style: const TextStyle(
                                              color: Colors.white54,
                                              fontSize: 13,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(
                                    Icons.more_vert_rounded,
                                    color: Colors.white54,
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
      floatingActionButton: _isUploading
          ? FloatingActionButton(
              onPressed: null,
              backgroundColor: Colors.amber.shade700,
              child: const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 2,
                ),
              ),
            )
          : FloatingActionButton.extended(
              onPressed: _pickAndUploadFile,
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
