import 'dart:io';

import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart' as fp;
import 'package:image_picker/image_picker.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:personalcloud/models/category_model.dart';
import 'package:personalcloud/models/file_model.dart';
import 'package:personalcloud/widgets/enhanced_dialogs.dart';
import '../services/auth_service.dart';
import '../services/firestore_service.dart';
import '../services/r2_service.dart';
import '../services/upload_quality_service.dart';
import 'package:personalcloud/screens/trash_screen.dart';
import 'package:personalcloud/screens/image_viewer_screen.dart';
import 'package:personalcloud/utils/app_router.dart';
import 'package:personalcloud/screens/music_player_screen.dart';
import 'package:personalcloud/services/metadata_service.dart';
import 'package:path/path.dart' as path;
import 'package:url_launcher/url_launcher.dart';
import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:gal/gal.dart';
import 'package:personalcloud/screens/purchase_storage_screen.dart';
import 'package:cached_network_image/cached_network_image.dart';

class CategoryDetailScreen extends StatefulWidget {
  final CategoryModel category;
  final bool isHiddenFolder;
  /// 'normal' → non-important files from this category
  /// 'important' → isImportant files from this category
  /// 'custom_XYZ' → files with section == 'XYZ' from this category
  /// null → all files (default legacy behaviour)
  final String? subcategoryFilter;

  const CategoryDetailScreen({
    super.key,
    required this.category,
    this.isHiddenFolder = false,
    this.subcategoryFilter,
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
  String? _selectedSection;
  late CategoryModel _localCategory;

  @override
  void initState() {
    super.initState();
    _localCategory = widget.category;
  }

  /// URL cache: file.path → presigned URL. Prevents re-fetching on every rebuild.
  final Map<String, String> _urlCache = {};

  Future<String> _getCachedUrl(String filePath) async {
    if (_urlCache.containsKey(filePath)) return _urlCache[filePath]!;
    final url = await _r2Service.getPresignedUrl(filePath);
    _urlCache[filePath] = url;
    return url;
  }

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

  String _subcategoryFilterTitle(String filter) {
    if (filter == 'normal') {
      return widget.category.type == CategoryType.image
          ? 'Normal Images'
          : 'Normal Documents';
    } else if (filter == 'important') {
      return widget.category.type == CategoryType.image
          ? 'Important Images'
          : 'Important Documents';
    } else if (filter.startsWith('custom_')) {
      return filter.substring(7);
    }
    return widget.category.title;
  }

  /// Returns true if the file being uploaded should be marked as important,
  /// based on the active subcategoryFilter.
  bool _resolveIsImportant(String? passedSection) {
    if (widget.subcategoryFilter == 'important') return true;
    if (widget.subcategoryFilter == 'normal') return false;
    // Legacy: fall back to the category title check
    return _isImportantCategory;
  }

  /// Returns the Firestore 'section' value for the uploaded file.
  /// Custom subcategories encode their name as 'custom_<name>', but Firestore
  /// stores only the plain name.
  String? _resolveSection(String? passedSection) {
    final sf = widget.subcategoryFilter;
    if (sf != null && sf.startsWith('custom_')) {
      return sf.substring(7); // strip the 'custom_' prefix
    }
    return passedSection; // whatever was explicitly passed (document sections)
  }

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
          final extension = fileName.toLowerCase().split('.').last;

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
        if (!fileName.contains('.') && path.extension(file.path).isNotEmpty) {
          fileName = '$fileName${path.extension(file.path)}';
        }
      }

      // 0. Create optimistic file model
      // Derive isImportant and section from subcategoryFilter when present
      final bool uploadIsImportant = _resolveIsImportant(section);
      final String? uploadSection = _resolveSection(section);

      tempId = DateTime.now().millisecondsSinceEpoch.toString();
      final tempFile = FileModel(
        id: tempId,
        name: fileName!,
        path: '', // Temporary path
        type: fileType,
        dateAdded: DateTime.now(),
        isImportant: uploadIsImportant,
        size: _formatBytes(fileSize, 2),
        downloadUrl: null, // No URL yet
        categoryId:
            widget.category.id, // Track which category this file belongs to
        section: uploadSection,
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

      // 1. Compress image if needed based on quality setting
      final fileToUpload = await UploadQualityService.compressImageIfNeeded(
        file,
        fileName,
      );
      final actualSize = await fileToUpload.length();

      // 2. Upload to R2
      final uploadResult = await _r2Service.uploadFile(
        fileToUpload,
        user.uid,
        widget.category.title,
      );

      // 3. Add metadata to Firestore
      final newFile = FileModel(
        id: '', // Firestore will generate
        name: fileName,
        path: uploadResult.objectName, // Store R2 Object Name
        type: fileType,
        dateAdded: DateTime.now(),
        isImportant: uploadIsImportant,
        size: _formatBytes(actualSize, 2),
        downloadUrl: uploadResult.downloadUrl,
        categoryId: widget.category.id,
        section: uploadSection,
      );

      await _firestoreService.addFile(user.uid, newFile);

      // 4. Update storage usage in Firestore (use compressed size)
      await _firestoreService.updateUsedStorage(user.uid, actualSize);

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
                    color: Colors.white.withOpacity(0.1),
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
                    child: Icon(
                      Icons.check,
                      color: Theme.of(context).cardColor,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Upload Successful!',
                      style: TextStyle(
                        color: Theme.of(context).cardColor,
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
    // Determine file icon and color
    final ext = file.name.split('.').last.toLowerCase();
    IconData fileIcon;
    Color fileColor;
    if (['jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp', 'heic'].contains(ext)) {
      fileIcon = Icons.image_rounded;
      fileColor = Colors.blue;
    } else if (ext == 'pdf') {
      fileIcon = Icons.picture_as_pdf_rounded;
      fileColor = Colors.red;
    } else if (['mp3', 'wav', 'flac', 'm4a', 'aac'].contains(ext)) {
      fileIcon = Icons.music_note_rounded;
      fileColor = Colors.purple;
    } else if (['doc', 'docx'].contains(ext)) {
      fileIcon = Icons.description_rounded;
      fileColor = Colors.blue;
    } else {
      fileIcon = Icons.insert_drive_file_rounded;
      fileColor = Colors.grey;
    }

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetCtx) {
        return Container(
          decoration: BoxDecoration(
            color: const Color(0xFF1A1A2E),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border.all(color: Colors.white.withOpacity(0.08)),
          ),
          padding: EdgeInsets.fromLTRB(
            20,
            16,
            20,
            MediaQuery.of(context).padding.bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Handle
              Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 20),
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),

              // File header card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.06),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: Colors.white.withOpacity(0.08)),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: fileColor.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(fileIcon, color: fileColor, size: 26),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            file.name,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '${file.size} • ${file.dateAdded.toString().split(' ')[0]}',
                            style: const TextStyle(
                              color: Colors.white54,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (file.isImportant)
                      const Icon(
                        Icons.star_rounded,
                        color: Colors.amber,
                        size: 18,
                      ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // Action tiles
              if (widget.category.title.toLowerCase() != 'cards') ...[
                _optionTile(
                  icon: Icons.edit_rounded,
                  label: 'Rename File',
                  subtitle: 'Change the file name',
                  color: Colors.orangeAccent,
                  onTap: () {
                    Navigator.pop(sheetCtx);
                    _showRenameDialog(context, file);
                  },
                ),
                const SizedBox(height: 8),
              ],
              _optionTile(
                icon: Icons.download_rounded,
                label: 'Download File',
                subtitle: 'Save to local storage',
                color: Colors.greenAccent,
                onTap: () {
                  Navigator.pop(sheetCtx);
                  _downloadFile(context, file);
                },
              ),

              const SizedBox(height: 16),

              if (widget.category.title.toLowerCase() != 'cards') ...[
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
                  icon: Icons.delete_rounded,
                  label: 'Delete File',
                  subtitle: 'Move to Trash',
                  color: Colors.redAccent,
                  isDangerous: true,
                  onTap: () {
                    Navigator.pop(sheetCtx);
                    _confirmDelete(context, file);
                  },
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _optionTile({
    required IconData icon,
    required String label,
    required String subtitle,
    required Color color,
    required VoidCallback onTap,
    bool isDangerous = false,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            color: isDangerous
                ? Colors.red.withOpacity(0.08)
                : Colors.white.withOpacity(0.05),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isDangerous
                  ? Colors.red.withOpacity(0.2)
                  : Colors.white.withOpacity(0.07),
            ),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color, size: 20),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        color: isDangerous ? Colors.red.shade300 : Colors.white,
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: Colors.white38,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.arrow_forward_ios_rounded,
                size: 13,
                color: isDangerous ? Colors.red.shade300 : Colors.white24,
              ),
            ],
          ),
        ),
      ),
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
              SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Theme.of(context).cardColor,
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
        await _firestoreService.softDeleteFile(user.uid, file.id);
        if (context.mounted) {
          EnhancedDialog.showSuccessSnackbar(context, 'File moved to trash');
        }
      }
    }
  }

  void _showSetPasswordDialog(BuildContext context) async {
    final password = await EnhancedDialog.showSetPasswordDialog(
      context: context,
      currentPassword: _localCategory.password,
    );

    if (password != null) {
      final user = _authService.currentUser;
      if (user == null) return;

      final updatedCategory = CategoryModel(
        id: _localCategory.id,
        title: _localCategory.title,
        iconName: _localCategory.iconName,
        color: _localCategory.color,
        subtitle: _localCategory.subtitle,
        type: _localCategory.type,
        password: password.isEmpty ? null : password,
      );

      try {
        await _firestoreService.updateCategory(user.uid, updatedCategory);
        setState(() {
          _localCategory = updatedCategory;
        });
        if (context.mounted) {
          EnhancedDialog.showSuccessSnackbar(
            context,
            password.isEmpty ? 'PIN removed' : 'PIN updated successfully',
          );
        }
      } catch (e) {
        if (context.mounted) {
          EnhancedDialog.showErrorSnackbar(context, 'Error: $e');
        }
      }
    }
  }

  void _showCategoryOptionsSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetCtx) {
        return Container(
          decoration: const BoxDecoration(
            color: Color(0xFF1A1A2E),
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          padding: EdgeInsets.fromLTRB(
            20,
            16,
            20,
            MediaQuery.of(context).padding.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Handle
              Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 20),
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),

              // Category name header
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: widget.category.color.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        widget.category.icon,
                        color: widget.category.color,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      widget.category.title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),

              const Divider(color: Colors.white10, height: 1),
              const SizedBox(height: 12),

              // Set Password option
              _optionTile(
                icon:
                    _localCategory.password != null &&
                        _localCategory.password!.isNotEmpty
                    ? Icons.lock_reset_rounded
                    : Icons.lock_outline_rounded,
                label:
                    _localCategory.password != null &&
                        _localCategory.password!.isNotEmpty
                    ? 'Update Password'
                    : 'Set Password',
                subtitle:
                    _localCategory.password != null &&
                        _localCategory.password!.isNotEmpty
                    ? 'Change or remove your PIN'
                    : 'Protect this category with a PIN',
                color: Colors.purpleAccent,
                onTap: () {
                  Navigator.pop(sheetCtx);
                  _showSetPasswordDialog(context);
                },
              ),
              const SizedBox(height: 10),

              // Trash option
              _optionTile(
                icon: Icons.delete_outline_rounded,
                label: 'Trash',
                subtitle: 'View & restore deleted files',
                color: Colors.redAccent,
                isDangerous: false,
                onTap: () {
                  Navigator.pop(sheetCtx);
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
                },
              ),
            ],
          ),
        );
      },
    );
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
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(
          title: Text(
            _selectedSection != null
                ? _sections[_selectedSection]!['title']
                : widget.subcategoryFilter != null
                    ? _subcategoryFilterTitle(widget.subcategoryFilter!)
                    : widget.category.title,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new, color: Colors.white),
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
            IconButton(
              icon: const Icon(
                Icons.more_vert_rounded,
                color: Colors.white,
                size: 24,
              ),
              onPressed: () => _showCategoryOptionsSheet(context),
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
              if (file.isHidden) return false;

              // ── Subcategory-filter mode ──────────────────────────────────
              if (widget.subcategoryFilter != null) {
                final sf = widget.subcategoryFilter!;
                if (sf == 'normal') {
                  // Normal = same category, NOT important
                  return file.categoryId == widget.category.id && !file.isImportant;
                } else if (sf == 'important') {
                  // Important = same category, IS important (legacy: any important in this cat)
                  return file.categoryId == widget.category.id && file.isImportant;
                } else if (sf.startsWith('custom_')) {
                  final sectionName = sf.substring(7);
                  return file.categoryId == widget.category.id &&
                      file.section == sectionName;
                }
                return false;
              }
              // ────────────────────────────────────────────────────────────

              // 2. Precise Category Match (Prioritize folder behavior)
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
                if (!file.isImportant) return false;
              } else {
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
                widget.category.type == CategoryType.document &&
                widget.subcategoryFilter == null
            ? (_selectedSection == null
                  ? null
                  : _buildFab(context, section: _selectedSection))
            : _buildFab(
                context,
                section: widget.subcategoryFilter != null &&
                        widget.subcategoryFilter!.startsWith('custom_')
                    ? widget.subcategoryFilter!.substring(7)
                    : null,
              ),
      ),
    );
  }

  Widget _buildFab(BuildContext context, {String? section}) {
    final label = widget.category.type == CategoryType.image
        ? 'Upload Image'
        : widget.category.type == CategoryType.music
        ? 'Upload Music'
        : 'Upload File';

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 300),
      child: _isUploading
          ? Container(
              key: const ValueKey('uploading'),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              decoration: BoxDecoration(
                color: const Color(0xFF1E1E2E),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.white12),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.3),
                    blurRadius: 16,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: widget.category.color,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Uploading…',
                    style: TextStyle(
                      color: widget.category.color,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            )
          : FloatingActionButton.extended(
              key: const ValueKey('fab'),
              onPressed: () => _pickAndUploadFile(context, section: section),
              label: Text(
                label,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
              icon: const Icon(Icons.add_rounded, size: 22),
              backgroundColor: widget.category.color,
              foregroundColor: Colors.white,
              elevation: 6,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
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
                color: Theme.of(context).cardColor,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white54.withOpacity(0.1)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.white.withOpacity(0.04),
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
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '$count items',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.500),
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.arrow_forward_ios_rounded,
                    color: Colors.white30,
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
              color: Colors.white12,
            ),
            const SizedBox(height: 16),
            Text(
              'No documents in ${_sections[sectionKey]!['title']}',
              style: TextStyle(
                fontSize: 16,
                color: Colors.white54,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Tap "Upload" to add files',
              style: TextStyle(fontSize: 14, color: Colors.white54),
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
            color: const Color(0xFF1E1E2E),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white10),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.3),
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
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              '${file.size} • ${file.dateAdded.toString().split(' ')[0]}',
              style: const TextStyle(color: Colors.white60),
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
                    AppRouter.fade(
                      ImageViewerScreen(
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
            color: Colors.white10,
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
                color: Colors.white10,
                image: DecorationImage(
                  image: CachedNetworkImageProvider(
                    snapshot.data!,
                    cacheKey: file.path,
                  ),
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
              color: Colors.white12,
            ),
            child: const Icon(Icons.image, size: 20, color: Colors.white54),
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
              color: Colors.white54,
            ),
          ),
          const SizedBox(height: 8),
          Text(subText, style: const TextStyle(color: Colors.white54)),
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
            color: const Color(0xFF1E1E2E),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white10),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.3),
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
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              '${file.size} • ${file.dateAdded.toString().split(' ')[0]}',
              style: const TextStyle(color: Colors.white60),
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
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 100),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: 0.75,
      ),
      itemCount: files.length,
      itemBuilder: (context, index) {
        final file = files[index];
        // ── Uploading placeholder card ──
        final isUploading = file.localFile != null && file.downloadUrl == null;
        if (isUploading) {
          return _buildUploadingCard(file);
        }

        // ── Regular image card ──
        return _buildImageCard(file, files, index);
      },
    );
  }

  Widget _buildUploadingCard(FileModel file) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF1E1E2E),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white10),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.3),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(18),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.file(file.localFile!, fit: BoxFit.cover),
                  // Blurred overlay
                  Container(color: Colors.black.withOpacity(0.45)),
                  // Upload progress indicator
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: 36,
                        height: 36,
                        child: CircularProgressIndicator(
                          strokeWidth: 3,
                          color: Colors.white,
                          backgroundColor: Colors.white24,
                        ),
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'Uploading…',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  file.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 2),
                Container(
                  height: 3,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Colors.blue.shade400, Colors.blue.shade700],
                    ),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildImageCard(FileModel file, List<FileModel> files, int index) {
    return GestureDetector(
      onTap: () => Navigator.push(
        context,
        AppRouter.fade(
          ImageViewerScreen(
            file: file,
            allImages: files,
            initialIndex: index,
            isFromImportantCategory: _isImportantCategory,
            isImageCategory: widget.category.type == CategoryType.image,
          ),
        ),
      ),
      onLongPress: () => _showFileOptionsBottomSheet(context, file),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.grey.shade100,
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.06),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Image — always use a fresh presigned URL via file.path
              // (stored downloadUrl expires after 7 days, causing broken thumbnails for old images)
              Hero(
                tag: file.id,
                child: file.path.isNotEmpty
                    ? FutureBuilder<String>(
                        future: _getCachedUrl(file.path),
                        builder: (context, snapshot) {
                          if (snapshot.hasData) {
                            return CachedNetworkImage(
                              imageUrl: snapshot.data!,
                              cacheKey: file.path,
                              fit: BoxFit.cover,
                              placeholder: (_, __) => Container(
                                color: Colors.grey.shade200,
                                child: Center(
                                  child: Icon(
                                    Icons.image_outlined,
                                    color: Colors.grey.shade400,
                                    size: 32,
                                  ),
                                ),
                              ),
                              errorWidget: (_, __, ___) => Container(
                                color: Colors.grey.shade100,
                                child: const Icon(
                                  Icons.broken_image_outlined,
                                  color: Colors.grey,
                                  size: 32,
                                ),
                              ),
                            );
                          }
                          return Container(
                            color: Colors.grey.shade200,
                            child: Center(
                              child: SizedBox(
                                width: 24,
                                height: 24,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.grey.shade400,
                                ),
                              ),
                            ),
                          );
                        },
                      )
                    : file.downloadUrl != null && file.downloadUrl!.isNotEmpty
                    ? CachedNetworkImage(
                        imageUrl: file.downloadUrl!,
                        fit: BoxFit.cover,
                        placeholder: (_, __) => Container(
                          color: Colors.grey.shade200,
                          child: Center(
                            child: Icon(
                              Icons.image_outlined,
                              color: Colors.grey.shade400,
                              size: 32,
                            ),
                          ),
                        ),
                        errorWidget: (_, __, ___) => Container(
                          color: Colors.grey.shade100,
                          child: const Icon(
                            Icons.broken_image_outlined,
                            color: Colors.grey,
                            size: 32,
                          ),
                        ),
                      )
                    : Container(
                        color: Colors.grey.shade200,
                        child: Center(
                          child: Icon(
                            Icons.image_outlined,
                            color: Colors.grey.shade400,
                            size: 32,
                          ),
                        ),
                      ),
              ),

              // Gradient overlay at bottom
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: [
                        Colors.black.withOpacity(0.75),
                        Colors.transparent,
                      ],
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          file.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (file.isImportant)
                        const Icon(
                          Icons.star_rounded,
                          color: Colors.amber,
                          size: 14,
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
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
            color: const Color(0xFF1E1E2E),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white10),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.3),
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
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              '${file.size} • ${file.dateAdded.toString().split(' ')[0]}',
              style: const TextStyle(color: Colors.white60),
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
                    AppRouter.fade(
                      ImageViewerScreen(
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
