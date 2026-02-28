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
import 'package:personalcloud/screens/trash_screen.dart';
import 'package:personalcloud/screens/image_viewer_screen.dart';
import 'package:personalcloud/screens/music_player_screen.dart';
import 'package:personalcloud/services/metadata_service.dart';
import 'package:path/path.dart' as path;
import 'package:url_launcher/url_launcher.dart';
import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:gal/gal.dart';
import 'package:personalcloud/screens/purchase_storage_screen.dart';

class CategoryDetailScreen extends StatefulWidget {
  final CategoryModel category;
  final bool isHiddenFolder;

  const CategoryDetailScreen({
    super.key,
    required this.category,
    this.isHiddenFolder = false,
  });

  @override
  State<CategoryDetailScreen> createState() => _CategoryDetailScreenState();
}

class _CategoryDetailScreenState extends State<CategoryDetailScreen> {
  final FirestoreService _firestoreService = FirestoreService();
  final AuthService _authService = AuthService();
  final CloudflareR2Service _r2Service = CloudflareR2Service();
  bool _isUploading = false;
  final List<FileModel> _uploadingFiles = [];
  String?
  _selectedSection; // null = viewing folders, value = viewing specific folder

  final Map<String, Map<String, dynamic>> _sections = {
    'government_id': {
      'title': 'Government IDs',
      'icon': Icons.assignment_ind_outlined,
      'color': Colors.blue,
    },
    'education': {
      'title': 'Education Certificates',
      'icon': Icons.school_outlined,
      'color': Colors.orange,
    },
    'other': {
      'title': 'Other Documents',
      'icon': Icons.folder_open_outlined,
      'color': Colors.grey,
    },
  };

  bool get _isImportantCategory =>
      widget.category.title.toLowerCase().contains('important');

  String _formatBytes(int bytes, int decimals) {
    if (bytes <= 0) return "0 B";
    if (bytes < 1024) return "$bytes B";
    if (bytes < 1048576) {
      return "${(bytes / 1024).toStringAsFixed(decimals)} KB";
    }
    if (bytes < 1073741824) {
      return "${(bytes / 1048576).toStringAsFixed(decimals)} MB";
    }
    return "${(bytes / 1073741824).toStringAsFixed(decimals)} GB";
  }

  bool _isImage(FileModel file) {
    if (file.type == FileType.image) return true;
    final ext = file.name.split('.').last.toLowerCase();
    return ['jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp', 'heic'].contains(ext);
  }

  Future<void> _pickAndUploadFile(
    BuildContext context, {
    String? section,
  }) async {
    File? file;
    String? fileName;
    int fileSize = 0;
    FileType fileType = FileType.document;
    String? tempId;

    try {
      if (widget.category.type == CategoryType.image) {
        final ImagePicker picker = ImagePicker();
        final XFile? image = await picker.pickImage(
          source: ImageSource.gallery,
        );
        if (image != null) {
          file = File(image.path);
          fileName = image.name;
          fileSize = await file.length();
          fileType = FileType.image;
        }
      } else if (widget.category.type == CategoryType.music) {
        // Music: allow common audio formats
        fp.FilePickerResult? result = await fp.FilePicker.platform.pickFiles(
          type: fp.FileType.custom,
          allowedExtensions: [
            'mp3',
            'wav',
            'flac',
            'm4a',
            'aac',
            'ogg',
            'wma',
            'opus',
          ],
        );

        if (result != null) {
          file = File(result.files.single.path!);
          fileName = result.files.single.name;
          fileSize = result.files.single.size;
          fileType = FileType.music;

          // Validate audio file extension
          final validExtensions = [
            'mp3',
            'wav',
            'flac',
            'm4a',
            'aac',
            'ogg',
            'wma',
            'opus',
          ];
          final extension = fileName!.toLowerCase().split('.').last;

          if (!validExtensions.contains(extension)) {
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'Only audio files (MP3, WAV, FLAC, M4A, AAC, OGG, WMA, OPUS) are allowed',
                  ),
                  backgroundColor: Colors.red,
                ),
              );
            }
            return;
          }
        }
      } else {
        // Document: allow any file
        fp.FilePickerResult? result = await fp.FilePicker.platform.pickFiles(
          type: fp.FileType.any,
        );

        if (result != null) {
          file = File(result.files.single.path!);
          fileName = result.files.single.name;
          fileSize = result.files.single.size;

          // Auto-detect image type from extension
          final ext = fileName.split('.').last.toLowerCase();
          if ([
            'jpg',
            'jpeg',
            'png',
            'gif',
            'webp',
            'bmp',
            'heic',
          ].contains(ext)) {
            fileType = FileType.image;
          } else {
            fileType = FileType.document;
          }
        }
      }

      if (file == null) return; // User canceled

      // Ask for custom name (Optional)
      final customName = await _showUploadNameDialog(
        context,
        fileName ?? 'File',
      );
      if (customName == null) return; // User canceled dialog

      // If user provided a name, append original extension if missing (optional enhancement, but keeping simple for now)
      // Or just use the custom name.
      // Let's keep the extension from the original fileName if the user didn't type it?
      // For simplicity, we just take the custom name.
      if (customName.trim().isNotEmpty) {
        fileName = customName.trim();
        // Ideally we preserve extension here, but user might want to rename extension too?
        // Let's check if new name has extension
        if (!fileName!.contains('.') && path.extension(file.path).isNotEmpty) {
          fileName = '$fileName${path.extension(file.path)}';
        }
      }

      // 0. Create optimistic file model
      tempId = DateTime.now().millisecondsSinceEpoch.toString();
      final tempFile = FileModel(
        id: tempId,
        name: fileName!,
        path: '', // Temporary path
        type: fileType,
        dateAdded: DateTime.now(),
        isImportant: _isImportantCategory,
        size: _formatBytes(fileSize, 2),
        downloadUrl: null, // No URL yet
        categoryId:
            widget.category.id, // Track which category this file belongs to
        section: section,
        localFile: file,
      );

      setState(() {
        _uploadingFiles.insert(0, tempFile);
        _isUploading = true;
      });

      final user = _authService.currentUser;
      if (user == null) return;

      // --- Storage Check ---
      final storageInfo = await _firestoreService.getUserStorageInfo(user.uid);
      final used = storageInfo['usedStorage']!;
      final max = storageInfo['maxStorage']!;

      if (used + fileSize > max) {
        if (context.mounted) {
          showDialog(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('Storage Limit Reached'),
              content: Text(
                'You are trying to upload ${_formatBytes(fileSize, 2)}, but you only have ${_formatBytes(max - used, 2)} free. Upgrade your storage to continue.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: () {
                    Navigator.pop(context);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const PurchaseStorageScreen(),
                      ),
                    );
                  },
                  child: const Text('Upgrade Storage'),
                ),
              ],
            ),
          );
        }
        return;
      }
      // ----------------------

      // 1. Upload to R2
      final uploadResult = await _r2Service.uploadFile(
        file,
        user.uid,
        widget.category.title,
      );

      // 2. Add metadata to Firestore
      final newFile = FileModel(
        id: '', // Firestore will generate
        name: fileName!,
        path: uploadResult.objectName, // Store R2 Object Name
        type: fileType,
        dateAdded: DateTime.now(),
        isImportant: _isImportantCategory,
        size: _formatBytes(fileSize, 2),
        downloadUrl: uploadResult.downloadUrl,
        categoryId:
            widget.category.id, // Track which category this file belongs to
        section: section,
      );

      await _firestoreService.addFile(user.uid, newFile);

      // 3. Update storage usage in Firestore
      await _firestoreService.updateUsedStorage(user.uid, fileSize);

      if (context.mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0xFF2E7D32), // Success Green
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.1),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(
                      color: Colors.white24,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.check,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'Upload Successful!',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                        fontSize: 15,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            behavior: SnackBarBehavior.floating,
            backgroundColor: Colors.transparent,
            elevation: 0,
            duration: const Duration(seconds: 3),
            margin: const EdgeInsets.all(20),
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Upload Failed: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
      print('Upload Error: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isUploading = false;
          if (tempId != null) {
            _uploadingFiles.removeWhere((f) => f.id == tempId);
          }
        });
      }
    }
  }

  Future<String?> _showUploadNameDialog(
    BuildContext context,
    String defaultName,
  ) async {
    return EnhancedDialog.showFileNameDialog(
      context: context,
      defaultName: defaultName,
      title: 'Enter File Name',
      hint: 'Enter custom name or keep default',
    );
  }

  void _showFileOptionsBottomSheet(BuildContext context, FileModel file) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return Container(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 20),
                decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.blue.withOpacity(0.1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.edit, color: Colors.blue),
                ),
                title: const Text(
                  'Rename File',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                onTap: () {
                  Navigator.pop(context);
                  _showRenameDialog(context, file);
                },
              ),
              const SizedBox(height: 8),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.green.withOpacity(0.1), // Green for download
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.download_rounded,
                    color: Colors.green,
                  ),
                ),
                title: const Text(
                  'Download File',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                onTap: () {
                  Navigator.pop(context);
                  _downloadFile(context, file);
                },
              ),
              const SizedBox(height: 8),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.red.withOpacity(0.1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.delete, color: Colors.red),
                ),
                title: const Text(
                  'Delete File',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                onTap: () {
                  Navigator.pop(context);
                  _confirmDelete(context, file);
                },
              ),
              const SizedBox(height: 16),
            ],
          ),
        );
      },
    );
  }

  Future<void> _downloadFile(BuildContext context, FileModel file) async {
    String? downloadUrl = file.downloadUrl;
    // Always try to get a fresh URL first
    try {
      if (file.path.isNotEmpty) {
        downloadUrl = await _r2Service.getPresignedUrl(file.path);
      }
    } catch (e) {
      print('Failed to get fresh URL: $e');
      // Fallback to stored URL if available
    }

    if (downloadUrl == null) {
      if (mounted) {
        EnhancedDialog.showErrorSnackbar(context, 'File URL not found');
      }
      return;
    }

    try {
      // 1. Check Permissions (Android < 10 needs storage permission)
      // Android 10+ (SDK 29+) doesn't need WRITE_EXTERNAL_STORAGE for scoped storage downloads
      if (Platform.isAndroid) {
        // Simple check: if not permanently denied
        var status = await Permission.storage.status;
        if (!status.isGranted) {
          // Only request if not strictly determined (Android 13+ might not even have this perm in manifest same way)
          // For modern Android, we might relying on MediaStore or intentional public dir writes.
          // Let's try requesting, but ignore errors on newer Android where it's always "denied" but not needed for some public dirs.
          await Permission.storage.request();
        }
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 16),
              Text('Downloading ${file.name}...'),
            ],
          ),
          duration: const Duration(days: 1), // Indefinite until dismissed
          behavior: SnackBarBehavior.floating,
        ),
      );

      // 2. Prepare Save Path
      Directory? directory;
      try {
        if (Platform.isAndroid) {
          // Try standard Download folder first
          directory = Directory('/storage/emulated/0/Download');
          // Create subfolder
          final subDir = Directory('${directory.path}/PersonalCloud');
          if (!await subDir.exists()) {
            try {
              await subDir.create(recursive: true);
              directory = subDir;
            } catch (e) {
              // Fallback if permission denied to create subfolder in Download
              // This can happen on Android 11+ without legacy storage for File API
              print('Could not create Download subfolder: $e');
              // Try App-specific external storage which is accessible
              directory = await getExternalStorageDirectory();
            }
          } else {
            directory = subDir;
          }
        } else {
          directory = await getApplicationDocumentsDirectory();
        }
      } catch (e) {
        // Ultimate fallback
        directory = await getApplicationDocumentsDirectory();
      }

      if (directory == null) {
        throw Exception('Could not determine save path');
      }

      final savePath = '${directory.path}/${file.name}';

      // 3. Download using Dio
      await Dio().download(downloadUrl, savePath);

      // 4. Save to Gallery if Image (Optional enhancement)
      if (_isImage(file)) {
        try {
          await Gal.putImage(savePath);
        } catch (e) {
          // Ignore gallery save error, file is still in Downloads
          print('Gallery save error: $e');
        }
      }

      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        EnhancedDialog.showSuccessSnackbar(
          context,
          'Saved to ${directory.path}',
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        EnhancedDialog.showErrorSnackbar(context, 'Download failed: $e');
      }
      print('Download Error: $e');
    }
  }

  void _showRenameDialog(BuildContext context, FileModel file) async {
    final newName = await EnhancedDialog.showRenameDialog(
      context: context,
      currentName: file.name,
      title: 'Rename File',
      hint: 'Enter new name',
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
          isImportant: file.isImportant,
          size: file.size,
          downloadUrl: file.downloadUrl,
        );
        await _firestoreService.updateFile(user.uid, updatedFile);
        if (context.mounted) {
          EnhancedDialog.showSuccessSnackbar(
            context,
            'File renamed successfully',
          );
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
      final user = _authService.currentUser;
      if (user != null) {
        await _firestoreService.softDeleteFile(user.uid, file.id!);
        if (context.mounted) {
          EnhancedDialog.showSuccessSnackbar(context, 'File moved to trash');
        }
      }
    }
  }

  void _showSetPasswordDialog(BuildContext context) async {
    final password = await EnhancedDialog.showSetPasswordDialog(
      context: context,
      currentPassword: widget.category.password,
    );

    if (password != null) {
      final user = _authService.currentUser;
      if (user == null) return;

      final updatedCategory = CategoryModel(
        id: widget.category.id,
        title: widget.category.title,
        icon: widget.category.icon,
        color: widget.category.color,
        subtitle: widget.category.subtitle,
        type: widget.category.type,
        password: password.isEmpty ? null : password,
      );

      try {
        await _firestoreService.updateCategory(user.uid, updatedCategory);
        if (context.mounted) {
          EnhancedDialog.showSuccessSnackbar(
            context,
            password.isEmpty ? 'PIN removed' : 'PIN set successfully',
          );
        }
      } catch (e) {
        if (context.mounted) {
          EnhancedDialog.showErrorSnackbar(context, 'Error: $e');
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = _authService.currentUser;
    if (user == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return PopScope(
      canPop: _selectedSection == null,
      onPopInvoked: (didPop) {
        if (didPop) return;
        setState(() {
          _selectedSection = null;
        });
      },
      child: Scaffold(
        backgroundColor: const Color(0xFFF7F8FC),
        appBar: AppBar(
          title: Text(
            _selectedSection != null
                ? _sections[_selectedSection]!['title']
                : widget.category.title,
            style: const TextStyle(
              color: Colors.black87,
              fontWeight: FontWeight.bold,
            ),
          ),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new, color: Colors.black87),
            onPressed: () {
              if (_selectedSection != null) {
                setState(() {
                  _selectedSection = null;
                });
              } else {
                Navigator.pop(context);
              }
            },
          ),
          actions: [
            Container(
              margin: const EdgeInsets.only(right: 8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.05),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: PopupMenuButton<String>(
                icon: Icon(
                  Icons.more_vert_rounded,
                  color: Colors.grey[700],
                  size: 24,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                elevation: 8,
                offset: const Offset(0, 50),
                color: Colors.white,
                onSelected: (value) {
                  if (value == 'set_password') {
                    _showSetPasswordDialog(context);
                  } else if (value == 'open_trash') {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => TrashScreen(
                          categoryId: widget.category.id,
                          categoryName: widget.category.title,
                          categoryType: widget.category.type,
                        ),
                      ),
                    );
                  }
                },
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: 'set_password',
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                Colors.purple.shade400,
                                Colors.purple.shade600,
                              ],
                            ),
                            borderRadius: BorderRadius.circular(10),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.purple.withOpacity(0.3),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.lock_outline_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Set Password',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.black87,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Protect this category',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey[600],
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.arrow_forward_ios_rounded,
                          size: 14,
                          color: Colors.grey[400],
                        ),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'open_trash',
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                Colors.red.shade400,
                                Colors.red.shade600,
                              ],
                            ),
                            borderRadius: BorderRadius.circular(10),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.red.withOpacity(0.3),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.delete_outline_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Trash',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.black87,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'View deleted files',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey[600],
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.arrow_forward_ios_rounded,
                          size: 14,
                          color: Colors.grey[400],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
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

            final allFiles = <FileModel>[
              ..._uploadingFiles,
              ...(snapshot.data ?? []),
            ];

            // Filtering Logic
            final displayFiles = allFiles.where((file) {
              // 0. Filter out deleted files
              if (file.isDeleted) return false;

              // 1. Exclude Hidden Files FIRST (Hidden files only show in HiddenFolderScreen)
              // This must be checked before categoryId to prevent hidden files from appearing
              if (file.isHidden) return false;

              // 2. Precise Category Match (Prioritize folder behavior)
              // This ensures files show up ONLY in the category they were uploaded to
              if (file.categoryId != null) {
                return file.categoryId == widget.category.id;
              }

              // --- Fallback for legacy files (No categoryId) ---

              // 3. Filter by Type
              if (widget.category.type == CategoryType.image &&
                  file.type != FileType.image) {
                return false;
              }
              if (widget.category.type == CategoryType.document &&
                  file.type != FileType.document) {
                return false;
              }
              if (widget.category.type == CategoryType.music &&
                  file.type != FileType.music) {
                return false;
              }

              // 4. Filter by "Important" status (Separation logic)
              if (_isImportantCategory) {
                // In Important Category: Show ONLY Important files
                if (!file.isImportant) return false;
              } else {
                // In Regular Category: Show ONLY Regular files (Exclude Important)
                // This ensures Important Images don't show in standard Images
                if (file.isImportant) return false;
              }

              return true;
            }).toList();

            // Special case for Important Documents (Folder View)
            if (_isImportantCategory &&
                widget.category.type == CategoryType.document) {
              if (_selectedSection == null) {
                return _buildFolderSelector(displayFiles);
              } else {
                // Filter files for the selected section
                final sectionFiles = displayFiles.where((f) {
                  if (_selectedSection == 'other') {
                    return f.section == null || f.section == 'other';
                  }
                  return f.section == _selectedSection;
                }).toList();
                return _buildSingleSectionView(sectionFiles, _selectedSection!);
              }
            }

            if (displayFiles.isEmpty) {
              return _buildEmptyState();
            }

            if (widget.category.type == CategoryType.image) {
              return _buildImageGrid(displayFiles);
            } else if (widget.category.type == CategoryType.music) {
              return _buildMusicList(displayFiles);
            } else {
              return _buildDocumentList(displayFiles);
            }
          },
        ),
        floatingActionButton:
            _isImportantCategory &&
                widget.category.type == CategoryType.document
            ? (_selectedSection == null
                  ? null
                  : _buildFab(context, section: _selectedSection))
            : _buildFab(context),
      ),
    );
  }

  Widget _buildFab(BuildContext context, {String? section}) {
    return FloatingActionButton.extended(
      onPressed: _isUploading
          ? null
          : () => _pickAndUploadFile(context, section: section),
      label: _isUploading
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                color: Colors.white,
                strokeWidth: 2,
              ),
            )
          : Text(
              'Upload ${widget.category.type == CategoryType.image
                  ? 'Image'
                  : widget.category.type == CategoryType.music
                  ? 'Music'
                  : 'File'}',
            ),
      icon: _isUploading ? null : const Icon(Icons.add),
      backgroundColor: widget.category.color,
    );
  }

  Widget _buildFolderSelector(List<FileModel> allFiles) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: _sections.entries.map((entry) {
        final key = entry.key;
        final data = entry.value;
        final count = allFiles.where((f) {
          if (key == 'other') return f.section == null || f.section == 'other';
          return f.section == key;
        }).length;

        return Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: InkWell(
            onTap: () {
              setState(() {
                _selectedSection = key;
              });
            },
            borderRadius: BorderRadius.circular(16),
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.grey.withOpacity(0.1)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.04),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: (data['color'] as Color).withOpacity(0.1),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      data['icon'] as IconData,
                      color: data['color'] as Color,
                      size: 32,
                    ),
                  ),
                  const SizedBox(width: 20),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          data['title'] as String,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            color: Colors.black87,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '$count items',
                          style: TextStyle(
                            color: Colors.grey[500],
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.arrow_forward_ios_rounded,
                    color: Colors.grey[300],
                    size: 18,
                  ),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildSingleSectionView(List<FileModel> files, String sectionKey) {
    if (files.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              _sections[sectionKey]!['icon'] as IconData,
              size: 80,
              color: Colors.grey[200],
            ),
            const SizedBox(height: 16),
            Text(
              'No documents in ${_sections[sectionKey]!['title']}',
              style: TextStyle(
                fontSize: 16,
                color: Colors.grey[400],
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Tap "Upload" to add files',
              style: TextStyle(fontSize: 14, color: Colors.grey[400]),
            ),
          ],
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: files.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final file = files[index];
        return Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: ListTile(
            contentPadding: const EdgeInsets.all(12),
            leading: _buildFileLeading(file),
            title: Text(
              file.name,
              style: const TextStyle(fontWeight: FontWeight.w600),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              '${file.size} • ${file.dateAdded.toString().split(' ')[0]}',
            ),
            trailing: IconButton(
              icon: const Icon(Icons.more_vert),
              onPressed: () => _showFileOptionsBottomSheet(context, file),
            ),
            onTap: () async {
              if (file.type == FileType.image) {
                // 1. Open Images in-app
                final allImages = files
                    .where((f) => f.type == FileType.image)
                    .toList();
                final initialIndex = allImages.indexOf(file);
                if (initialIndex != -1) {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ImageViewerScreen(
                        file: file,
                        allImages: allImages,
                        initialIndex: initialIndex,
                        isFromImportantCategory: _isImportantCategory,
                        isImageCategory:
                            widget.category.type == CategoryType.image,
                      ),
                    ),
                  );
                }
              } else if (file.downloadUrl != null) {
                // 2. Open Documents externally (PDFs etc) behavior
                if (await canLaunchUrl(Uri.parse(file.downloadUrl!))) {
                  await launchUrl(
                    Uri.parse(file.downloadUrl!),
                    mode: LaunchMode.externalApplication,
                  );
                } else {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Could not open file')),
                    );
                  }
                }
              }
            },
          ),
        );
      },
    );
  }

  Widget _buildFileLeading(FileModel file) {
    // If it's an image, show thumbnail
    if (_isImage(file) && (file.path.isNotEmpty || file.localFile != null)) {
      if (file.localFile != null) {
        return Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            color: Colors.grey[100],
            image: DecorationImage(
              image: FileImage(file.localFile!),
              fit: BoxFit.cover,
            ),
          ),
        );
      }

      return FutureBuilder<String>(
        future: _r2Service.getPresignedUrl(file.path),
        builder: (context, snapshot) {
          if (snapshot.hasData) {
            return Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                color: Colors.grey[100],
                image: DecorationImage(
                  image: NetworkImage(snapshot.data!),
                  fit: BoxFit.cover,
                ),
              ),
            );
          }
          return Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              color: Colors.grey[200],
            ),
            child: const Icon(Icons.image, size: 20, color: Colors.grey),
          );
        },
      );
    }

    // Otherwise show icon based on type/extension
    IconData icon;
    Color color;

    final lowerName = file.name.toLowerCase();
    if (lowerName.endsWith('.pdf')) {
      icon = Icons.picture_as_pdf;
      color = Colors.red;
    } else if (lowerName.endsWith('.doc') || lowerName.endsWith('.docx')) {
      icon = Icons.description;
      color = Colors.blue;
    } else if (lowerName.endsWith('.xls') || lowerName.endsWith('.xlsx')) {
      icon = Icons.table_chart;
      color = Colors.green;
    } else if (file.type == FileType.music) {
      icon = Icons.music_note;
      color = Colors.purple;
    } else {
      icon = Icons.insert_drive_file;
      color = Colors.grey;
    }

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, color: color, size: 24),
    );
  }

  Widget _buildEmptyState() {
    IconData icon;
    String text;
    String subText;
    Color iconColor;

    switch (widget.category.type) {
      case CategoryType.image:
        icon = widget.category.icon;
        text = 'No Images Saved Yet';
        subText = 'Tap + to upload a new image';
        break;
      case CategoryType.music:
        icon = widget.category.icon;
        text = 'No Music Saved Yet';
        subText = 'Tap + to add new music';
        break;
      default:
        icon = widget.category.icon;
        text = 'No Documents Saved Yet';
        subText = 'Tap + to upload a new document';
    }

    // Use category color if available, else standard grey
    iconColor = widget.category.color;

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            icon,
            size: 64,
            // Using withOpacity/withValues for the faded effect
            color: iconColor.withOpacity(0.5),
          ),
          const SizedBox(height: 16),
          Text(
            text,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w500,
              color: Colors.grey,
            ),
          ),
          const SizedBox(height: 8),
          Text(subText, style: const TextStyle(color: Colors.grey)),
        ],
      ),
    );
  }

  Widget _buildMusicList(List<FileModel> files) {
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: files.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final file = files[index];
        return Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: ListTile(
            contentPadding: const EdgeInsets.all(12),
            leading: file.downloadUrl != null
                ? FutureBuilder<String?>(
                    future: MetadataService().extractArtworkIterative(
                      file.downloadUrl!,
                      file.id,
                    ),
                    builder: (context, snapshot) {
                      if (snapshot.hasData && snapshot.data != null) {
                        return Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            image: DecorationImage(
                              image: FileImage(File(snapshot.data!)),
                              fit: BoxFit.cover,
                            ),
                          ),
                        );
                      }
                      return Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.purple.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.music_note,
                          color: Colors.purple,
                        ),
                      );
                    },
                  )
                : Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.purple.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.music_note, color: Colors.purple),
                  ),
            title: Text(
              file.name,
              style: const TextStyle(fontWeight: FontWeight.w600),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              '${file.size} • ${file.dateAdded.toString().split(' ')[0]}',
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (file.isImportant)
                  const Icon(Icons.star, color: Colors.amber),
                IconButton(
                  icon: const Icon(Icons.more_vert),
                  onPressed: () => _showFileOptionsBottomSheet(context, file),
                ),
              ],
            ),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => MusicPlayerScreen(
                    file: file,
                    playlist: files,
                    initialIndex: index,
                  ),
                ),
              );
            },
            onLongPress: () => _showFileOptionsBottomSheet(context, file),
          ),
        );
      },
    );
  }

  Widget _buildImageGrid(List<FileModel> files) {
    return GridView.builder(
      padding: const EdgeInsets.all(16),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 0.8,
      ),
      itemCount: files.length,
      itemBuilder: (context, index) {
        final file = files[index];
        return Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: GestureDetector(
            onLongPress: () => _showFileOptionsBottomSheet(context, file),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => ImageViewerScreen(
                    file: file,
                    allImages: files,
                    initialIndex: index,
                    isFromImportantCategory: _isImportantCategory,
                    isImageCategory: widget.category.type == CategoryType.image,
                  ),
                ),
              );
            },
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.grey[100],
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(16),
                      ),
                    ),
                    child: file.downloadUrl != null
                        ? ClipRRect(
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(16),
                            ),
                            child: Hero(
                              tag: file.id,
                              child: file.localFile != null
                                  ? Stack(
                                      fit: StackFit.expand,
                                      children: [
                                        Image.file(
                                          file.localFile!,
                                          fit: BoxFit.cover,
                                          width: double.infinity,
                                        ),
                                        Container(
                                          color: Colors.black.withOpacity(0.3),
                                          child: const Center(
                                            child: CircularProgressIndicator(
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                      ],
                                    )
                                  : FutureBuilder<String>(
                                      future: _r2Service.getPresignedUrl(
                                        file.path,
                                      ),
                                      builder: (context, snapshot) {
                                        if (snapshot.hasData) {
                                          return Image.network(
                                            snapshot.data!,
                                            fit: BoxFit.cover,
                                            width: double.infinity,
                                            loadingBuilder: (context, child, loadingProgress) {
                                              if (loadingProgress == null)
                                                return child;
                                              return Center(
                                                child: CircularProgressIndicator(
                                                  value:
                                                      loadingProgress
                                                              .expectedTotalBytes !=
                                                          null
                                                      ? loadingProgress
                                                                .cumulativeBytesLoaded /
                                                            loadingProgress
                                                                .expectedTotalBytes!
                                                      : null,
                                                ),
                                              );
                                            },
                                          );
                                        }
                                        return const Center(
                                          child: CircularProgressIndicator(),
                                        );
                                      },
                                    ),
                            ),
                          )
                        : Center(
                            child: Icon(
                              Icons.image,
                              size: 40,
                              color: Colors.grey[400],
                            ),
                          ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              file.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                            ),
                          ),
                          if (file.isImportant)
                            const Icon(
                              Icons.star,
                              size: 16,
                              color: Colors.amber,
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        file.size,
                        style: TextStyle(color: Colors.grey[500], fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildDocumentList(List<FileModel> files) {
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: files.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final file = files[index];
        return Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: ListTile(
            contentPadding: const EdgeInsets.all(12),
            leading: _buildFileLeading(file),
            title: Text(
              file.name,
              style: const TextStyle(fontWeight: FontWeight.w600),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              '${file.size} • ${file.dateAdded.toString().split(' ')[0]}',
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (file.isImportant)
                  const Icon(Icons.star, color: Colors.amber),
                IconButton(
                  icon: const Icon(Icons.more_vert),
                  onPressed: () => _showFileOptionsBottomSheet(context, file),
                ),
              ],
            ),
            onTap: () async {
              if (_isImage(file)) {
                // 1. Open Images in-app (Smart Detection)
                final allImages = files.where((f) => _isImage(f)).toList();
                final initialIndex = allImages.indexOf(file);
                if (initialIndex != -1) {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ImageViewerScreen(
                        file: file,
                        allImages: allImages,
                        initialIndex: initialIndex,
                        isFromImportantCategory: _isImportantCategory,
                        isImageCategory:
                            widget.category.type == CategoryType.image,
                      ),
                    ),
                  );
                }
              } else if (file.downloadUrl != null) {
                // 2. Open Documents externally
                if (await canLaunchUrl(Uri.parse(file.downloadUrl!))) {
                  await launchUrl(
                    Uri.parse(file.downloadUrl!),
                    mode: LaunchMode.externalApplication,
                  );
                }
              }
            },
            onLongPress: () => _showFileOptionsBottomSheet(context, file),
          ),
        );
      },
    );
  }
}
