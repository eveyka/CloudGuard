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
import 'package:personalcloud/screens/image_viewer_screen.dart';
import 'package:personalcloud/screens/music_player_screen.dart';
import 'package:path/path.dart' as path;
import 'package:url_launcher/url_launcher.dart';

class HiddenFolderScreen extends StatefulWidget {
  final CategoryModel category;

  const HiddenFolderScreen({
    super.key,
    required this.category,
  });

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
        final XFile? image = await picker.pickImage(source: ImageSource.gallery);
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

      // Upload to R2
      final uploadResult = await _r2Service.uploadFile(
        fileToUpload,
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
        size: _formatBytes(await fileToUpload.length()),
        downloadUrl: uploadResult.downloadUrl,
        categoryId: widget.category.id,
        isHidden: true, // Mark as hidden
      );

      // Save to Firestore
      await _firestoreService.addFile(user.uid, fileModel);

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
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit, color: Colors.blue),
              title: const Text('Rename'),
              onTap: () {
                Navigator.pop(context);
                _showRenameDialog(file);
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete, color: Colors.red),
              title: const Text('Delete Permanently'),
              onTap: () {
                Navigator.pop(context);
                _confirmDelete(file);
              },
            ),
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
        MaterialPageRoute(
          builder: (context) => ImageViewerScreen(
            file: file,
            allImages: [],
            initialIndex: 0,
          ),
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
        body: Center(child: Text('Please login')),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FC),
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_rounded, color: Colors.black87),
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
                  ),
                  child: const Icon(
                    Icons.vpn_key_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                const Text(
                  'Hidden Folder',
                  style: TextStyle(
                    color: Colors.black87,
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
                color: Colors.grey[600],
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
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }

          // Filter only hidden files for this category
          final allFiles = snapshot.data ?? [];
          final hiddenFiles = allFiles
              .where((file) =>
                  file.isHidden &&
                  !file.isDeleted &&
                  file.categoryId == widget.category.id)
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
                      gradient: LinearGradient(
                        colors: [Colors.amber.shade100, Colors.amber.shade200],
                      ),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.folder_special_rounded,
                      size: 80,
                      color: Colors.amber.shade700,
                    ),
                  ),
                  const SizedBox(height: 24),
                  const Text(
                    'No Hidden Files',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Upload files to keep them secure',
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.grey[600],
                    ),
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
                return GestureDetector(
                  onTap: () => _openFile(file),
                  onLongPress: () => _showFileOptions(file),
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      image: DecorationImage(
                        image: NetworkImage(file.downloadUrl ?? file.path),
                        fit: BoxFit.cover,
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
                return Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: ListTile(
                    onTap: () => _openFile(file),
                    onLongPress: () => _showFileOptions(file),
                    leading: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [Colors.amber.shade400, Colors.amber.shade700],
                        ),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        file.type == FileType.music
                            ? Icons.music_note_rounded
                            : Icons.description_rounded,
                        color: Colors.white,
                      ),
                    ),
                    title: Text(
                      file.name,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(file.size),
                  ),
                );
              },
            );
          }
        },
      ),
      floatingActionButton: _isUploading
          ? const CircularProgressIndicator()
          : FloatingActionButton.extended(
              onPressed: _pickAndUploadFile,
              backgroundColor: Colors.amber.shade600,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Upload'),
            ),
    );
  }
}
