import 'dart:io';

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
import '../services/video_thumbnail_service.dart';
import '../services/notification_service.dart';
import '../services/download_service.dart';
import 'package:video_thumbnail/video_thumbnail.dart';
import 'package:personalcloud/screens/trash_screen.dart';
import 'package:personalcloud/screens/image_viewer_screen.dart';
import 'package:personalcloud/screens/video_player_screen.dart';
import 'package:personalcloud/screens/document_viewer_screen.dart';
import 'package:personalcloud/screens/document_scanner_screen.dart';
import 'package:personalcloud/utils/app_router.dart';
import 'package:personalcloud/utils/format_helper.dart';
import 'package:personalcloud/screens/music_player_screen.dart';
import 'package:personalcloud/services/metadata_service.dart';
import 'package:path/path.dart' as path;
import 'package:personalcloud/screens/purchase_storage_screen.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:personalcloud/widgets/scale_tap.dart';

enum FileSortOption {
  dateNewest,
  dateOldest,
  sizeLargest,
  sizeSmallest,
  nameAZ,
  nameZA,
}

class CategoryDetailScreen extends StatefulWidget {
  final CategoryModel category;
  final bool isHiddenFolder;
  /// 'normal' → non-important files from this category
  /// 'important' → isImportant files from this category
  /// 'custom_XYZ' → files with section == 'XYZ' from this category
  /// null → all files (default legacy behaviour)
  final String? subcategoryFilter;
  final bool autoTriggerUpload;

  const CategoryDetailScreen({
    super.key,
    required this.category,
    this.isHiddenFolder = false,
    this.subcategoryFilter,
    this.autoTriggerUpload = false,
  });

  @override
  State<CategoryDetailScreen> createState() => _CategoryDetailScreenState();
}

class _CategoryDetailScreenState extends State<CategoryDetailScreen> {
  final FirestoreService _firestoreService = FirestoreService();
  final AuthService _authService = AuthService();
  final CloudflareR2Service _r2Service = CloudflareR2Service();
  final List<FileModel> _uploadingFiles = [];
  final Map<String, String> _urlCache = {};
  String? _selectedSection;
  late CategoryModel _localCategory;

  final Set<String> _selectedFileIds = {};
  bool get _isSelectionMode => _selectedFileIds.isNotEmpty;
  FileSortOption _sortOption = FileSortOption.dateNewest;
  List<FileModel> _currentDisplayFiles = [];
  bool _isFabExpanded = false;

  void _toggleFileSelection(String id) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_selectedFileIds.contains(id)) {
        _selectedFileIds.remove(id);
      } else {
        _selectedFileIds.add(id);
      }
    });
  }

  void _selectAll(List<FileModel> files) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_selectedFileIds.length == files.length) {
        _selectedFileIds.clear();
      } else {
        _selectedFileIds.clear();
        _selectedFileIds.addAll(files.map((f) => f.id));
      }
    });
  }

  void _clearSelection() {
    setState(() {
      _selectedFileIds.clear();
    });
  }

  void _applySorting(List<FileModel> files) {
    switch (_sortOption) {
      case FileSortOption.dateNewest:
        files.sort((a, b) => b.dateAdded.compareTo(a.dateAdded));
        break;
      case FileSortOption.dateOldest:
        files.sort((a, b) => a.dateAdded.compareTo(b.dateAdded));
        break;
      case FileSortOption.sizeLargest:
        files.sort((a, b) => b.sizeBytes.compareTo(a.sizeBytes));
        break;
      case FileSortOption.sizeSmallest:
        files.sort((a, b) => a.sizeBytes.compareTo(b.sizeBytes));
        break;
      case FileSortOption.nameAZ:
        files.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
        break;
      case FileSortOption.nameZA:
        files.sort((a, b) => b.name.toLowerCase().compareTo(a.name.toLowerCase()));
        break;
    }
  }

  void _showSortBottomSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final primaryColor = Theme.of(context).colorScheme.primary;

        return Container(
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white24 : Colors.black26,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Icon(Icons.sort_rounded, color: primaryColor, size: 22),
                  const SizedBox(width: 10),
                  Text(
                    'Sort Files',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _sortTile('Date (Newest First)', FileSortOption.dateNewest, Icons.calendar_today_rounded),
              _sortTile('Date (Oldest First)', FileSortOption.dateOldest, Icons.history_rounded),
              _sortTile('Size (Largest First)', FileSortOption.sizeLargest, Icons.arrow_downward_rounded),
              _sortTile('Size (Smallest First)', FileSortOption.sizeSmallest, Icons.arrow_upward_rounded),
              _sortTile('Name (A to Z)', FileSortOption.nameAZ, Icons.sort_by_alpha_rounded),
              _sortTile('Name (Z to A)', FileSortOption.nameZA, Icons.text_rotate_vertical_rounded),
            ],
          ),
        );
      },
    );
  }

  Widget _sortTile(String title, FileSortOption option, IconData icon) {
    final isSelected = _sortOption == option;
    final primaryColor = Theme.of(context).colorScheme.primary;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      leading: Icon(
        icon,
        color: isSelected ? primaryColor : (isDark ? Colors.white60 : Colors.black54),
        size: 20,
      ),
      title: Text(
        title,
        style: TextStyle(
          fontSize: 15,
          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          color: isSelected ? primaryColor : (isDark ? Colors.white : Colors.black87),
        ),
      ),
      trailing: isSelected
          ? Icon(Icons.check_circle_rounded, color: primaryColor, size: 20)
          : null,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      onTap: () {
        Navigator.pop(context);
        setState(() {
          _sortOption = option;
        });
      },
    );
  }

  Future<void> _batchDelete(List<FileModel> files) async {
    final user = _authService.currentUser;
    if (user == null || _selectedFileIds.isEmpty) return;

    final selectedCount = _selectedFileIds.length;
    final bool? confirmed = await EnhancedDialog.showDeleteConfirmation(
      context: context,
      title: 'Move to Trash',
      message: 'Are you sure you want to move $selectedCount items to Trash?',
      confirmText: 'Move to Trash',
    );

    if (confirmed == true) {
      final idsToDelete = _selectedFileIds.toList();
      _clearSelection();
      try {
        await _firestoreService.batchSoftDeleteFiles(user.uid, idsToDelete);
        if (mounted) {
          EnhancedDialog.showSuccessSnackbar(
            context,
            '$selectedCount ${selectedCount == 1 ? "item" : "items"} moved to Trash',
          );
        }
      } catch (e) {
        if (mounted) {
          EnhancedDialog.showErrorSnackbar(context, 'Failed to delete items: $e');
        }
      }
    }
  }

  Future<void> _batchToggleFavorite(List<FileModel> files) async {
    final user = _authService.currentUser;
    if (user == null || _selectedFileIds.isEmpty) return;

    final selectedFiles = files.where((f) => _selectedFileIds.contains(f.id)).toList();
    if (selectedFiles.isEmpty) return;

    final allImportant = selectedFiles.every((f) => f.isImportant);
    final targetImportance = !allImportant;
    final ids = _selectedFileIds.toList();
    final count = ids.length;
    _clearSelection();

    try {
      await _firestoreService.batchToggleImportance(user.uid, ids, targetImportance);
      if (mounted) {
        EnhancedDialog.showSuccessSnackbar(
          context,
          targetImportance
              ? 'Marked $count items as Favorite'
              : 'Removed $count items from Favorites',
        );
      }
    } catch (e) {
      if (mounted) {
        EnhancedDialog.showErrorSnackbar(context, 'Error updating favorites: $e');
      }
    }
  }

  Future<void> _batchDownload(List<FileModel> files) async {
    final selectedFiles = files.where((f) => _selectedFileIds.contains(f.id)).toList();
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
        debugPrint('Error batch downloading ${file.name}: $e');
      }
    }

    if (mounted) {
      EnhancedDialog.showSuccessSnackbar(
        context,
        'Downloaded $successCount of $count files',
      );
    }
  }

  Future<void> _batchMoveToVault(List<FileModel> files) async {
    final user = _authService.currentUser;
    if (user == null || _selectedFileIds.isEmpty) return;

    final count = _selectedFileIds.length;
    final ids = _selectedFileIds.toList();
    _clearSelection();

    try {
      await _firestoreService.batchSetFilesHidden(user.uid, ids, true);
      if (mounted) {
        EnhancedDialog.showSuccessSnackbar(
          context,
          '$count ${count == 1 ? "file" : "files"} moved to Hidden Vault',
        );
      }
    } catch (e) {
      if (mounted) {
        EnhancedDialog.showErrorSnackbar(context, 'Failed to hide files: $e');
      }
    }
  }

  Future<String> _getCachedUrl(String path) {
    return _r2Service.getPresignedUrl(path);
  }

  @override
  void initState() {
    super.initState();
    _localCategory = widget.category;
    if (widget.autoTriggerUpload) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _pickAndUploadFile(context);
      });
    }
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
          ? 'Images'
          : widget.category.type == CategoryType.document
              ? 'Documents'
              : widget.category.type == CategoryType.video
                  ? 'Videos'
                  : widget.category.type == CategoryType.music
                      ? 'Music'
                      : widget.category.title;
    } else if (filter == 'important') {
      return widget.category.type == CategoryType.image
          ? 'Important Images'
          : widget.category.type == CategoryType.document
              ? 'Important Documents'
              : widget.category.type == CategoryType.video
                  ? 'Important Videos'
                  : widget.category.type == CategoryType.music
                      ? 'Important Music'
                      : 'Important ${widget.category.title}';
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

  bool _isVideo(FileModel file) {
    if (file.type == FileType.video) return true;
    final ext = file.name.split('.').last.toLowerCase();
    return ['mp4', 'mov', 'avi', 'mkv', 'webm', '3gp', 'm4v'].contains(ext);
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
      } else if (widget.category.type == CategoryType.video) {
        // Video: pick from gallery
        final ImagePicker picker = ImagePicker();
        final XFile? video = await picker.pickVideo(
          source: ImageSource.gallery,
        );
        if (video != null) {
          file = File(video.path);
          fileName = video.name;
          fileSize = await file.length();
          fileType = FileType.video;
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
              EnhancedDialog.showErrorSnackbar(
                context,
                'Only audio files (MP3, WAV, FLAC, M4A, AAC, OGG, WMA, OPUS) are allowed',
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

      if (!mounted) return;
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
      });

      final user = _authService.currentUser;
      if (user == null) return;

      // --- Storage Check ---
      final storageDetails = await _firestoreService.getUserStorageDetails(user.uid);
      final used = storageDetails.usedStorage;
      final max = storageDetails.maxStorage;

      if (used + fileSize > max) {
        if (mounted) {
          setState(() {
            _uploadingFiles.removeWhere((f) => f.id == tempId);
          });
        }
        if (context.mounted) {
          showDialog(
            context: context,
            builder: (context) => AlertDialog(
              title: Text(storageDetails.isExpired ? 'Plan Expired — Storage Full' : 'Storage Limit Reached'),
              content: Text(
                storageDetails.isExpired
                    ? 'Your storage plan has expired. Please renew your subscription to upload more files.'
                    : 'You are trying to upload ${_formatBytes(fileSize, 2)}, but you only have ${_formatBytes(max - used, 2)} free. Upgrade your storage to continue.',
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
                  child: Text(storageDetails.isExpired ? 'Renew Plan' : 'Upgrade Storage'),
                ),
              ],
            ),
          );
        }
        return;
      }
      // ----------------------

      // 1. Compress image/video if needed based on quality setting
      final notificationId = tempId.hashCode;
      File fileToUpload;
      if (fileType == FileType.video) {
        fileToUpload = await UploadQualityService.compressVideoIfNeeded(
          file,
          fileName,
          onProgress: (progress) {
            NotificationService().showProgressNotification(
              id: notificationId,
              title: 'Optimizing $fileName',
              body: '${progress.toInt()}%',
              progress: progress.toInt(),
              maxProgress: 100,
            );
          },
        );
      } else {
        fileToUpload = await UploadQualityService.compressImageIfNeeded(
          file,
          fileName,
        );
      }
      final actualSize = await fileToUpload.length();

      // Initialize upload progress notification
      await NotificationService().showProgressNotification(
        id: notificationId,
        title: 'Uploading $fileName',
        body: '0%',
        progress: 0,
        maxProgress: 100,
      );

      // 2. Upload to R2
      final uploadResult = await _r2Service.uploadFile(
        fileToUpload,
        user.uid,
        widget.category.title,
        onProgress: (sent, total) {
          if (total > 0) {
            final progress = (sent / total * 100).toInt();
            NotificationService().showProgressNotification(
              id: notificationId,
              title: 'Uploading $fileName',
              body: '$progress%',
              progress: progress,
              maxProgress: 100,
            );
          }
        },
      );

      // 3. Cache download URL immediately in memory
      _urlCache[uploadResult.objectName] = uploadResult.downloadUrl;

      // 4. Add metadata to Firestore with persistent tempId
      final newFile = FileModel(
        id: tempId,
        name: fileName,
        path: uploadResult.objectName, // Store R2 Object Name
        type: fileType,
        dateAdded: DateTime.now(),
        isImportant: uploadIsImportant,
        size: _formatBytes(actualSize, 2),
        downloadUrl: uploadResult.downloadUrl,
        categoryId: widget.category.id,
        section: uploadSection,
        localFile: fileToUpload,
      );

      // Seamlessly update in _uploadingFiles so the UI displays the correct uploaded state
      if (mounted) {
        setState(() {
          final idx = _uploadingFiles.indexWhere((f) => f.id == tempId);
          if (idx != -1) {
            _uploadingFiles[idx] = newFile;
          }
        });
      }

      await _firestoreService.addFile(user.uid, newFile, customId: tempId);

      // 5. Update storage usage in Firestore (use compressed size)
      await _firestoreService.updateUsedStorage(user.uid, actualSize);

      // Show completed upload notification
      await NotificationService().showFinishedNotification(
        id: notificationId,
        title: 'Upload Successful ✓',
        body: fileName,
        isSuccess: true,
      );

      if (context.mounted) {
        EnhancedDialog.showSuccessSnackbar(context, 'Upload Successful!');
      }

      // Allow Firestore stream to sync cleanly before clearing optimistic entry
      Future.delayed(const Duration(seconds: 2), () {
        if (mounted && tempId != null) {
          setState(() {
            _uploadingFiles.removeWhere((f) => f.id == tempId);
          });
        }
      });
    } catch (e) {
      if (tempId != null) {
        if (mounted) {
          setState(() {
            _uploadingFiles.removeWhere((f) => f.id == tempId);
          });
        }
        await NotificationService().showFinishedNotification(
          id: tempId.hashCode,
          title: 'Upload Failed ✗',
          body: fileName ?? 'File upload',
          isSuccess: false,
        );
      }
      if (context.mounted) {
        EnhancedDialog.showErrorSnackbar(context, 'Upload Failed: $e');
      }
      print('Upload Error: $e');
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
    } else if (['mp4', 'mov', 'avi', 'mkv', 'webm', '3gp', 'm4v'].contains(ext) ||
        file.type == FileType.video) {
      fileIcon = Icons.videocam_rounded;
      fileColor = Color(0xFF1976D2);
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
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetCtx) {
        return Container(
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            border: Border.all(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.08)),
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
                margin: EdgeInsets.only(bottom: 20),
                decoration: BoxDecoration(
                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white24 : Colors.black12),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),

              // File header card
              Container(
                padding: EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.06),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.08)),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: fileColor.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(fileIcon, color: fileColor, size: 26),
                    ),
                    SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            file.name,
                            style: TextStyle(
                              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          SizedBox(height: 3),
                          Text(
                            '${file.size} • ${file.dateAdded.toString().split(' ')[0]}',
                            style: TextStyle(
                              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Colors.black45),
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (file.isImportant)
                      Icon(
                        Icons.star_rounded,
                        color: Colors.amber,
                        size: 18,
                      ),
                  ],
                ),
              ),

              SizedBox(height: 16),

              // Action tiles
              if (file.type == FileType.document) ...[
                _optionTile(
                  icon: Icons.visibility_rounded,
                  label: 'View Document',
                  subtitle: 'Open in-app reader & print',
                  color: Colors.blueAccent,
                  onTap: () {
                    Navigator.pop(sheetCtx);
                    Navigator.push(
                      context,
                      AppRouter.slide(
                        DocumentViewerScreen(
                          file: file,
                          isFromImportantCategory: _isImportantCategory,
                        ),
                      ),
                    );
                  },
                ),
                SizedBox(height: 8),
              ],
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
                SizedBox(height: 8),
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
              const SizedBox(height: 8),
              _optionTile(
                icon: Icons.lock_rounded,
                label: 'Move to Hidden Vault',
                subtitle: 'Protect file with secret PIN lock',
                color: Colors.amber,
                onTap: () {
                  Navigator.pop(sheetCtx);
                  _moveToHiddenVault(context, file);
                },
              ),

              SizedBox(height: 16),

              if (widget.category.title.toLowerCase() != 'cards') ...[
                // Divider with label
                Row(
                  children: [
                    Expanded(child: Divider(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white12 : Colors.black12))),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: 12),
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
                    Expanded(child: Divider(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white12 : Colors.black12))),
                  ],
                ),

                SizedBox(height: 12),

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
          padding: EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            color: isDangerous
                ? Colors.red.withOpacity(0.08)
                : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.05),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isDangerous
                  ? Colors.red.withOpacity(0.2)
                  : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.07),
            ),
          ),
          child: Row(
            children: [
              Container(
                padding: EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color, size: 20),
              ),
              SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        color: isDangerous ? Colors.red.shade300 : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: (Theme.of(context).brightness == Brightness.dark ? Colors.white38 : Colors.black38),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.arrow_forward_ios_rounded,
                size: 13,
                color: isDangerous ? Colors.red.shade300 : (Theme.of(context).brightness == Brightness.dark ? Colors.white24 : Colors.black12),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _downloadFile(BuildContext context, FileModel file) async {
    try {
      final savedMessage = await DownloadService().downloadFile(file: file);
      if (context.mounted) {
        EnhancedDialog.showSuccessSnackbar(
          context,
          savedMessage,
        );
      }
    } catch (e) {
      if (context.mounted) {
        EnhancedDialog.showErrorSnackbar(context, 'Download failed: $e');
      }
      debugPrint('Download Error: $e');
    }
  }

  Future<void> _moveToHiddenVault(BuildContext context, FileModel file) async {
    final user = _authService.currentUser;
    if (user == null) return;
    try {
      await _firestoreService.setFileHidden(user.uid, file.id, true);
      if (context.mounted) {
        EnhancedDialog.showSuccessSnackbar(
          context,
          '"${file.name}" moved to Hidden Vault',
        );
      }
    } catch (e) {
      if (context.mounted) {
        EnhancedDialog.showErrorSnackbar(context, 'Failed to hide file: $e');
      }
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
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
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
                margin: EdgeInsets.only(bottom: 20),
                decoration: BoxDecoration(
                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white24 : Colors.black12),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),

              // Category name header
              Padding(
                padding: EdgeInsets.only(bottom: 16),
                child: Row(
                  children: [
                    Container(
                      padding: EdgeInsets.all(10),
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
                    SizedBox(width: 12),
                    Text(
                      widget.category.title,
                      style: TextStyle(
                        color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),

              Divider(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white10 : Colors.black12), height: 1),
              SizedBox(height: 12),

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
              SizedBox(height: 10),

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
      return Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return PopScope(
      canPop: _selectedSection == null && !_isSelectionMode,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (_isSelectionMode) {
          _clearSelection();
          return;
        }
        if (_selectedSection != null) {
          setState(() {
            _selectedSection = null;
          });
        }
      },
      child: Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(
          title: Text(
            _isSelectionMode
                ? '${_selectedFileIds.length} selected'
                : _selectedSection != null
                    ? _sections[_selectedSection]!['title']
                    : widget.subcategoryFilter != null
                        ? _subcategoryFilterTitle(widget.subcategoryFilter!)
                        : widget.category.title,
            style: TextStyle(
              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
              fontWeight: FontWeight.bold,
            ),
          ),
          leading: _isSelectionMode
              ? IconButton(
                  icon: Icon(
                    Icons.close_rounded,
                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                  ),
                  onPressed: _clearSelection,
                )
              : IconButton(
                  icon: Icon(Icons.arrow_back_ios_new, color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87)),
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
          actions: _isSelectionMode
              ? [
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
                    icon: Icon(
                      Icons.star_outline_rounded,
                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                    ),
                    tooltip: 'Favorite / Star',
                    onPressed: () => _batchToggleFavorite(_currentDisplayFiles),
                  ),
                  IconButton(
                    icon: Icon(
                      Icons.download_rounded,
                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                    ),
                    tooltip: 'Download',
                    onPressed: () => _batchDownload(_currentDisplayFiles),
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.lock_rounded,
                      color: Colors.amber,
                    ),
                    tooltip: 'Move to Vault',
                    onPressed: () => _batchMoveToVault(_currentDisplayFiles),
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.delete_outline_rounded,
                      color: Colors.redAccent,
                    ),
                    tooltip: 'Move to Trash',
                    onPressed: () => _batchDelete(_currentDisplayFiles),
                  ),
                ]
              : [
                  IconButton(
                    icon: Icon(
                      Icons.sort_rounded,
                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                      size: 24,
                    ),
                    tooltip: 'Sort Files',
                    onPressed: _showSortBottomSheet,
                  ),
                  IconButton(
                    icon: Icon(
                      Icons.more_vert_rounded,
                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                      size: 24,
                    ),
                    onPressed: () => _showCategoryOptionsSheet(context),
                  ),
                ],
        ),
        body: Stack(
          children: [
            StreamBuilder<List<FileModel>>(
              stream: _firestoreService.getFiles(user.uid),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
                  final isMediaGrid = widget.category.type == CategoryType.image ||
                      widget.category.type == CategoryType.video;
                  return isMediaGrid
                      ? const SkeletonFilesGrid(itemCount: 8)
                      : const SkeletonFilesList(itemCount: 8);
                }

                if (snapshot.hasError) {
                  return Center(child: Text('Error: ${snapshot.error}'));
                }

                final remoteFiles = snapshot.data ?? [];
                final filteredUploading = _uploadingFiles.where((upFile) {
                  final alreadyExists = remoteFiles.any((remFile) =>
                      remFile.id == upFile.id ||
                      (upFile.path.isNotEmpty && remFile.path == upFile.path));
                  return !alreadyExists;
                }).toList();

                final allFiles = <FileModel>[
                  ...filteredUploading,
                  ...remoteFiles,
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
                      if (file.categoryId == widget.category.id) return true;
                      final isTypeMatch = (widget.category.type == CategoryType.image && file.type == FileType.image) ||
                          (widget.category.type == CategoryType.document && file.type == FileType.document);
                      return isTypeMatch &&
                          (file.categoryId == null ||
                              file.categoryId!.isEmpty ||
                              file.categoryId!.toLowerCase() == widget.category.title.toLowerCase());
                    } else if (sf == 'important') {
                      // Important sub-view: same category, IS starred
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
                  // isImportant is a tag — files stay in their category regardless.
                  if (file.categoryId != null && file.categoryId!.isNotEmpty) {
                    if (_isImportantCategory) {
                      final matchesType = (widget.category.type == CategoryType.image && file.type == FileType.image) ||
                                          (widget.category.type == CategoryType.document && file.type == FileType.document) ||
                                          (widget.category.type == CategoryType.music && file.type == FileType.music) ||
                                          (widget.category.type == CategoryType.video && file.type == FileType.video);
                      return file.categoryId == widget.category.id || (matchesType && file.isImportant);
                    }
                    if (file.categoryId == widget.category.id) return true;
                    if (file.categoryId!.toLowerCase() == widget.category.title.toLowerCase()) return true;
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
                  if (widget.category.type == CategoryType.video &&
                      file.type != FileType.video) {
                    return false;
                  }

                  // 4. Legacy Important category: only show starred files.
                  //    All other categories: show all files regardless of star status.
                  if (_isImportantCategory) {
                    if (!file.isImportant) return false;
                  }

                  return true;
                }).toList();

                _applySorting(displayFiles);
                _currentDisplayFiles = displayFiles;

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
                    _currentDisplayFiles = sectionFiles;
                    return _buildSingleSectionView(sectionFiles, _selectedSection!);
                  }
                }

                if (displayFiles.isEmpty) {
                  return _buildEmptyState();
                }

                return Column(
                  children: [
                    _buildCategoryHeader(displayFiles),
                    Expanded(
                      child: widget.category.type == CategoryType.image
                          ? _buildImageGrid(displayFiles)
                          : widget.category.type == CategoryType.video
                              ? _buildVideoGrid(displayFiles)
                              : widget.category.type == CategoryType.music
                                  ? _buildMusicList(displayFiles)
                                  : _buildDocumentList(displayFiles),
                    ),
                  ],
                );
              },
            ),
            if (_isFabExpanded)
              Positioned.fill(
                child: GestureDetector(
                  onTap: () => setState(() => _isFabExpanded = false),
                  child: Container(
                    color: Colors.black.withValues(alpha: 0.45),
                  ),
                ),
              ),
          ],
        ),
        floatingActionButton: _isSelectionMode
            ? null
            : (_isImportantCategory &&
                    widget.category.type == CategoryType.document &&
                    widget.subcategoryFilter == null
                ? (_selectedSection == null
                      ? null
                      : _buildSpeedDialFab(context, section: _selectedSection))
                : _buildSpeedDialFab(
                    context,
                    section: widget.subcategoryFilter != null &&
                            widget.subcategoryFilter!.startsWith('custom_')
                        ? widget.subcategoryFilter!.substring(7)
                        : null,
                  )),
      ),
    );
  }

  Widget _buildCategoryHeader(List<FileModel> files) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final categoryColor = widget.category.color;

    int totalBytes = 0;
    for (final f in files) {
      totalBytes += f.sizeBytes;
    }
    final formattedSize = FormatHelper.formatBytes(totalBytes);

    final title = _selectedSection != null
        ? _sections[_selectedSection]!['title']
        : widget.subcategoryFilter != null
            ? _subcategoryFilterTitle(widget.subcategoryFilter!)
            : widget.category.title;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [categoryColor.withValues(alpha: 0.2), const Color(0xFF161F30)]
              : [categoryColor.withValues(alpha: 0.12), Colors.white],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: categoryColor.withValues(alpha: 0.28),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: categoryColor.withValues(alpha: isDark ? 0.12 : 0.06),
            blurRadius: 12,
            offset: const Offset(0, 3),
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
                colors: [
                  categoryColor,
                  categoryColor.withValues(alpha: 0.75),
                ],
              ),
              boxShadow: [
                BoxShadow(
                  color: categoryColor.withValues(alpha: 0.35),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Icon(
              widget.category.icon,
              color: Colors.white,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                      decoration: BoxDecoration(
                        color: categoryColor.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '${files.length} ${files.length == 1 ? "file" : "files"}',
                        style: TextStyle(
                          color: categoryColor,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (totalBytes > 0) ...[
                      const SizedBox(width: 8),
                      Text(
                        '•  $formattedSize',
                        style: TextStyle(
                          color: isDark ? Colors.white54 : Colors.black45,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSpeedDialFab(BuildContext context, {String? section}) {
    final categoryColor = widget.category.color;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (_isFabExpanded) ...[
          _buildSpeedDialOption(
            label: 'Scan with Camera',
            icon: Icons.document_scanner_rounded,
            color: Colors.teal,
            onTap: () {
              setState(() => _isFabExpanded = false);
              _scanDocumentToCategory();
            },
          ),
          const SizedBox(height: 10),
          _buildSpeedDialOption(
            label: 'Upload Media',
            icon: Icons.photo_library_rounded,
            color: Colors.blueAccent,
            onTap: () {
              setState(() => _isFabExpanded = false);
              _pickAndUploadFile(context, section: section);
            },
          ),
          const SizedBox(height: 10),
          _buildSpeedDialOption(
            label: 'Upload File / Doc',
            icon: Icons.upload_file_rounded,
            color: Colors.orangeAccent,
            onTap: () {
              setState(() => _isFabExpanded = false);
              _showDocumentUploadChooser(context, section: section);
            },
          ),
          const SizedBox(height: 14),
        ],
        FloatingActionButton.extended(
          heroTag: 'category_speed_fab',
          onPressed: () {
            setState(() {
              _isFabExpanded = !_isFabExpanded;
            });
          },
          backgroundColor: categoryColor,
          foregroundColor: ThemeData.estimateBrightnessForColor(categoryColor) == Brightness.dark
              ? Colors.white
              : const Color(0xFF1F1B00),
          elevation: 6,
          icon: AnimatedRotation(
            turns: _isFabExpanded ? 0.125 : 0.0,
            duration: const Duration(milliseconds: 200),
            child: const Icon(Icons.add_rounded, size: 24),
          ),
          label: Text(
            _isFabExpanded ? 'Close' : 'Add to ${widget.category.title}',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
          ),
        ),
      ],
    );
  }

  Widget _buildSpeedDialOption({
    required String label,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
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
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        FloatingActionButton.small(
          heroTag: 'cat_dial_$label',
          onPressed: onTap,
          backgroundColor: color,
          foregroundColor: Colors.white,
          elevation: 4,
          child: Icon(icon, size: 20),
        ),
      ],
    );
  }

  void _scanDocumentToCategory() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => DocumentScannerScreen(
          targetCategory: widget.category,
        ),
      ),
    );
  }

  String _getFileExtension(String name) {
    final ext = path.extension(name).replaceAll('.', '').toUpperCase();
    return ext.isEmpty ? 'FILE' : (ext.length > 4 ? ext.substring(0, 4) : ext);
  }

  Future<void> _toggleSingleFavorite(FileModel file) async {
    final user = _authService.currentUser;
    if (user == null) return;
    try {
      await _firestoreService.toggleFileImportance(user.uid, file.id, file.isImportant);
      if (mounted) {
        EnhancedDialog.showSuccessSnackbar(
          context,
          !file.isImportant
              ? '"${file.name}" added to favorites'
              : '"${file.name}" removed from favorites',
        );
      }
    } catch (e) {
      if (mounted) {
        EnhancedDialog.showErrorSnackbar(context, 'Error updating favorite: $e');
      }
    }
  }

  void _showDocumentUploadChooser(BuildContext context, {String? section}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: EdgeInsets.fromLTRB(24, 16, 24, MediaQuery.of(context).padding.bottom + 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? Colors.white24 : Colors.black26,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'Add Document',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 18,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
            const SizedBox(height: 16),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              leading: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.teal.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.document_scanner_rounded, color: Colors.teal, size: 24),
              ),
              title: Text(
                'Scan with Camera',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
              subtitle: Text(
                'Capture pages and compile into multi-page PDF',
                style: TextStyle(
                  fontSize: 12,
                  color: isDark ? Colors.white54 : Colors.black54,
                ),
              ),
              onTap: () {
                Navigator.pop(ctx);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => DocumentScannerScreen(
                      targetCategory: widget.category,
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 8),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              leading: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.blue.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.file_upload_outlined, color: Colors.blue, size: 24),
              ),
              title: Text(
                'Upload from Device',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
              subtitle: Text(
                'Pick PDF, DOC, PPT, Excel, or other files',
                style: TextStyle(
                  fontSize: 12,
                  color: isDark ? Colors.white54 : Colors.black54,
                ),
              ),
              onTap: () {
                Navigator.pop(ctx);
                _pickAndUploadFile(context, section: section);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFolderSelector(List<FileModel> allFiles) {
    return ListView(
      padding: EdgeInsets.all(20),
      children: _sections.entries.map((entry) {
        final key = entry.key;
        final data = entry.value;
        final count = allFiles.where((f) {
          if (key == 'other') return f.section == null || f.section == 'other';
          return f.section == key;
        }).length;

        return Padding(
          padding: EdgeInsets.only(bottom: 16),
          child: InkWell(
            onTap: () {
              setState(() {
                _selectedSection = key;
              });
            },
            borderRadius: BorderRadius.circular(20),
            child: Container(
              padding: EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Theme.of(context).cardColor.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.08)),
                boxShadow: [
                  BoxShadow(
                    color: (data['color'] as Color).withValues(alpha: 0.04),
                    blurRadius: 10,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    padding: EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: (data['color'] as Color).withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                      border: Border.all(color: (data['color'] as Color).withValues(alpha: 0.2)),
                    ),
                    child: Icon(
                      data['icon'] as IconData,
                      color: data['color'] as Color,
                      size: 32,
                    ),
                  ),
                  SizedBox(width: 20),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          data['title'] as String,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          FormatHelper.formatItemCount(count),
                          style: TextStyle(
                            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.5),
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.arrow_forward_ios_rounded,
                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.3),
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
              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.12),
            ),
            SizedBox(height: 16),
            Text(
              'No documents in ${_sections[sectionKey]!['title']}',
              style: TextStyle(
                fontSize: 16,
                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.5),
                fontWeight: FontWeight.w500,
              ),
            ),
            SizedBox(height: 8),
            Text(
              'Tap "Upload" to add files',
              style: TextStyle(fontSize: 14, color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.4)),
            ),
          ],
        ),
      );
    }
    return ListView.separated(
      padding: EdgeInsets.all(16),
      itemCount: files.length,
      separatorBuilder: (_, _) => SizedBox(height: 12),
      itemBuilder: (context, index) {
        final file = files[index];
        final isUploading = file.localFile != null && file.downloadUrl == null;
        final isSelected = _selectedFileIds.contains(file.id);

        return Container(
          key: ValueKey('sec_${file.id}'),
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isSelected
                  ? Theme.of(context).colorScheme.primary
                  : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.08),
              width: isSelected ? 1.5 : 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.2),
                blurRadius: 8,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: ListTile(
            contentPadding: EdgeInsets.all(12),
            leading: _buildFileLeading(file),
            title: Text(
              file.name,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: isUploading
                ? Text(
                    'Uploading...',
                    style: TextStyle(
                      color: widget.category.color,
                      fontWeight: FontWeight.w500,
                    ),
                  )
                : Text(
                    '${file.size} • ${file.dateAdded.toString().split(' ')[0]}',
                    style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.6)),
                  ),
            trailing: isUploading
                ? Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12.0),
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: widget.category.color,
                      ),
                    ),
                  )
                : _isSelectionMode
                    ? Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8.0),
                        child: Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isSelected
                                ? Theme.of(context).colorScheme.primary
                                : Colors.transparent,
                            border: Border.all(
                              color: isSelected
                                  ? Theme.of(context).colorScheme.primary
                                  : (Theme.of(context).brightness == Brightness.dark
                                      ? Colors.white38
                                      : Colors.black38),
                              width: 1.6,
                            ),
                          ),
                          child: isSelected
                              ? const Icon(Icons.check, size: 14, color: Colors.white)
                              : null,
                        ),
                      )
                    : IconButton(
                        icon: Icon(Icons.more_vert),
                        onPressed: () => _showFileOptionsBottomSheet(context, file),
                      ),
            onTap: isUploading
                ? null
                : () async {
                    if (_isSelectionMode) {
                      _toggleFileSelection(file.id);
                      return;
                    }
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
                    } else {
                      // Open Document in-app
                      Navigator.push(
                        context,
                        AppRouter.slide(
                          DocumentViewerScreen(
                            file: file,
                            isFromImportantCategory: _isImportantCategory,
                          ),
                        ),
                      );
                    }
                  },
            onLongPress: isUploading
                ? null
                : () {
                    _toggleFileSelection(file.id);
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
            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white10 : Colors.black12),
            image: DecorationImage(
              image: FileImage(file.localFile!),
              fit: BoxFit.cover,
            ),
          ),
        );
      }

      return FutureBuilder<String>(
        future: _getCachedUrl(file.path),
        builder: (context, snapshot) {
          if (snapshot.hasData) {
            return Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white10 : Colors.black12),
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
              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white12 : Colors.black12),
            ),
            child: Icon(Icons.image, size: 20, color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Colors.black45)),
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
    } else if (_isVideo(file)) {
      icon = Icons.videocam_rounded;
      color = Color(0xFF1976D2);
    } else {
      icon = Icons.insert_drive_file;
      color = Colors.grey;
    }

    return Container(
      padding: EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Icon(icon, color: color, size: 24),
    );
  }

  Widget _buildEmptyState() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    IconData icon;
    String text;
    String subText;
    final Color iconColor = widget.category.color;

    switch (widget.category.type) {
      case CategoryType.image:
        icon = Icons.photo_library_outlined;
        text = 'No Images Saved Yet';
        subText = 'Start preserving your memories in the secure vault';
        break;
      case CategoryType.video:
        icon = Icons.video_library_outlined;
        text = 'No Videos Saved Yet';
        subText = 'Store your precious moments and playback anytime';
        break;
      case CategoryType.music:
        icon = Icons.library_music_outlined;
        text = 'No Music Tracks Yet';
        subText = 'Build your offline collection and personal audio hub';
        break;
      default:
        icon = Icons.folder_open_rounded;
        text = 'No Documents Saved Yet';
        subText = 'Scan or upload confidential papers, PDFs, and notes';
    }

    final isDocument = widget.category.type == CategoryType.document;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(30),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    iconColor.withValues(alpha: 0.22),
                    iconColor.withValues(alpha: 0.03),
                  ],
                ),
                border: Border.all(
                  color: iconColor.withValues(alpha: 0.35),
                  width: 2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: iconColor.withValues(alpha: 0.15),
                    blurRadius: 28,
                    spreadRadius: 2,
                  ),
                ],
              ),
              child: Icon(
                icon,
                size: 64,
                color: iconColor,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              text,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              subText,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                height: 1.4,
                color: isDark ? Colors.white60 : Colors.black54,
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: () => isDocument
                  ? _showDocumentUploadChooser(context, section: _selectedSection)
                  : _pickAndUploadFile(context, section: _selectedSection),
              icon: Icon(isDocument ? Icons.document_scanner_rounded : Icons.add_rounded, size: 20),
              label: Text(
                isDocument ? 'Scan or Upload Document' : 'Upload First File',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: iconColor,
                foregroundColor: ThemeData.estimateBrightnessForColor(iconColor) == Brightness.dark
                    ? Colors.white
                    : const Color(0xFF1F1B00),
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
    );
  }

  Widget _buildMusicList(List<FileModel> files) {
    return ListView.separated(
      padding: EdgeInsets.all(16),
      itemCount: files.length,
      separatorBuilder: (_, _) => SizedBox(height: 12),
      itemBuilder: (context, index) {
        final file = files[index];
        final isUploading = file.localFile != null && file.downloadUrl == null;
        final isSelected = _selectedFileIds.contains(file.id);

        return Container(
          key: ValueKey('mus_${file.id}'),
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isSelected
                  ? Theme.of(context).colorScheme.primary
                  : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.08),
              width: isSelected ? 1.5 : 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.2),
                blurRadius: 8,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: ListTile(
            contentPadding: EdgeInsets.all(12),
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
                        padding: EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.purple.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.purple.withValues(alpha: 0.2)),
                        ),
                        child: Icon(
                          Icons.music_note,
                          color: Colors.purple,
                        ),
                      );
                    },
                  )
                : Container(
                    padding: EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.purple.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.purple.withValues(alpha: 0.2)),
                    ),
                    child: Icon(Icons.music_note, color: Colors.purple),
                  ),
            title: Text(
              file.name,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: isUploading
                ? Text(
                    'Uploading...',
                    style: TextStyle(
                      color: widget.category.color,
                      fontWeight: FontWeight.w500,
                    ),
                  )
                : Text(
                    '${file.size} • ${file.dateAdded.toString().split(' ')[0]}',
                    style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : Colors.black54)),
                  ),
            trailing: isUploading
                ? Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12.0),
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: widget.category.color,
                      ),
                    ),
                  )
                : _isSelectionMode
                    ? Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8.0),
                        child: Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isSelected
                                ? Theme.of(context).colorScheme.primary
                                : Colors.transparent,
                            border: Border.all(
                              color: isSelected
                                  ? Theme.of(context).colorScheme.primary
                                  : (Theme.of(context).brightness == Brightness.dark
                                      ? Colors.white38
                                      : Colors.black38),
                              width: 1.6,
                            ),
                          ),
                          child: isSelected
                              ? const Icon(Icons.check, size: 14, color: Colors.white)
                              : null,
                        ),
                      )
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: Icon(
                              file.isImportant ? Icons.star_rounded : Icons.star_outline_rounded,
                              color: file.isImportant ? Colors.amber : Colors.grey,
                            ),
                            tooltip: file.isImportant ? 'Starred' : 'Star',
                            onPressed: () {
                              HapticFeedback.selectionClick();
                              _toggleSingleFavorite(file);
                            },
                          ),
                          IconButton(
                            icon: const Icon(Icons.more_vert),
                            onPressed: () => _showFileOptionsBottomSheet(context, file),
                          ),
                        ],
                      ),
            onTap: isUploading
                ? null
                : () {
                    if (_isSelectionMode) {
                      _toggleFileSelection(file.id);
                    } else {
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
                    }
                  },
            onLongPress: isUploading
                ? null
                : () {
                    _toggleFileSelection(file.id);
                  },
          ),
        );
      },
    );
  }

  Widget _buildImageGrid(List<FileModel> files) {
    return GridView.builder(
      padding: EdgeInsets.fromLTRB(1, 1, 1, 100),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 2,
        mainAxisSpacing: 2,
        childAspectRatio: 1.0,
      ),
      itemCount: files.length,
      itemBuilder: (context, index) {
        final file = files[index];
        final isUploading = file.localFile != null && file.downloadUrl == null;

        // ── UPLOADING CARD ─────────────────────────────────────────────────
        if (isUploading) {
          return ClipRRect(
            key: ValueKey('card_up_${file.id}'),
            borderRadius: BorderRadius.circular(2),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.file(file.localFile!, fit: BoxFit.cover),
                Container(color: Colors.black.withValues(alpha: 0.45)),
                Center(
                  child: SizedBox(
                    width: 26,
                    height: 26,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: Color(0xFF2196F3),
                      backgroundColor: Colors.white24,
                    ),
                  ),
                ),
              ],
            ),
          );
        }

        // ── REAL IMAGE CARD ────────────────────────────────────────────────
        final Widget imageContent;
        final effectiveCacheKey = file.path.isNotEmpty ? file.path : file.id;

        if (_urlCache.containsKey(file.path) && _urlCache[file.path]!.isNotEmpty) {
          imageContent = CachedNetworkImage(
            key: ValueKey('cni_$effectiveCacheKey'),
            imageUrl: _urlCache[file.path]!,
            cacheKey: effectiveCacheKey,
            fit: BoxFit.cover,
            memCacheWidth: 350,
            fadeInDuration: const Duration(milliseconds: 150),
            placeholder: (_, _) => file.localFile != null
                ? Image.file(file.localFile!, fit: BoxFit.cover)
                : const ShimmerImagePlaceholder(borderRadius: 0, icon: Icons.photo_outlined),
            errorWidget: (_, _, _) {
              if (file.path.isNotEmpty) _urlCache.remove(file.path);
              return Container(
                color: Theme.of(context).cardColor,
                child: Icon(
                  Icons.broken_image_outlined,
                  color: (Theme.of(context).brightness == Brightness.dark
                      ? Colors.white24
                      : Colors.black12),
                  size: 22,
                ),
              );
            },
          );
        } else if (file.path.isNotEmpty && !file.path.startsWith('http')) {
          imageContent = FutureBuilder<String>(
            key: ValueKey('url_${file.path}'),
            future: _getCachedUrl(file.path),
            builder: (context, snapshot) {
              if (snapshot.hasData && snapshot.data!.isNotEmpty) {
                return CachedNetworkImage(
                  key: ValueKey('cni_${file.path}'),
                  imageUrl: snapshot.data!,
                  cacheKey: file.path,
                  fit: BoxFit.cover,
                  memCacheWidth: 350,
                  fadeInDuration: const Duration(milliseconds: 150),
                  placeholder: (_, _) => file.localFile != null
                      ? Image.file(file.localFile!, fit: BoxFit.cover)
                      : const ShimmerImagePlaceholder(borderRadius: 0, icon: Icons.photo_outlined),
                  errorWidget: (_, _, _) {
                    _urlCache.remove(file.path);
                    return Container(
                      color: Theme.of(context).cardColor,
                      child: Icon(
                        Icons.broken_image_outlined,
                        color: (Theme.of(context).brightness == Brightness.dark
                            ? Colors.white24
                            : Colors.black12),
                        size: 22,
                      ),
                    );
                  },
                );
              }
              return file.localFile != null
                  ? Image.file(file.localFile!, fit: BoxFit.cover)
                  : const ShimmerImagePlaceholder(borderRadius: 0, icon: Icons.photo_outlined);
            },
          );
        } else if (file.downloadUrl != null && file.downloadUrl!.isNotEmpty) {
          imageContent = CachedNetworkImage(
            key: ValueKey('cni_$effectiveCacheKey'),
            imageUrl: file.downloadUrl!,
            cacheKey: effectiveCacheKey,
            fit: BoxFit.cover,
            memCacheWidth: 350,
            fadeInDuration: const Duration(milliseconds: 150),
            placeholder: (_, _) => file.localFile != null
                ? Image.file(file.localFile!, fit: BoxFit.cover)
                : const ShimmerImagePlaceholder(borderRadius: 0, icon: Icons.photo_outlined),
            errorWidget: (_, _, _) => Container(
              color: Theme.of(context).cardColor,
              child: Icon(
                Icons.broken_image_outlined,
                color: (Theme.of(context).brightness == Brightness.dark
                    ? Colors.white24
                    : Colors.black12),
                size: 22,
              ),
            ),
          );
        } else if (file.localFile != null) {
          imageContent = Image.file(file.localFile!, fit: BoxFit.cover);
        } else {
          imageContent = Container(color: Theme.of(context).cardColor);
        }

        final isSelected = _selectedFileIds.contains(file.id);

        return GestureDetector(
          key: ValueKey('card_img_${file.id}'),
          onTap: () {
            if (_isSelectionMode) {
              _toggleFileSelection(file.id);
            } else {
              Navigator.push(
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
              );
            }
          },
          onLongPress: () {
            _toggleFileSelection(file.id);
          },
          child: ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: Stack(
              fit: StackFit.expand,
              children: [
                imageContent,

                // Selection tint overlay
                if (isSelected)
                  Container(
                    color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.35),
                  ),

                // Selection checkmark badge
                if (_isSelectionMode)
                  Positioned(
                    top: 6,
                    left: 6,
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isSelected
                            ? Theme.of(context).colorScheme.primary
                            : Colors.black45,
                        border: Border.all(
                          color: Colors.white,
                          width: 1.5,
                        ),
                      ),
                      child: isSelected
                          ? const Icon(
                              Icons.check,
                              size: 14,
                              color: Colors.white,
                            )
                          : null,
                    ),
                  ),

                // Format extension badge pill (top-left)
                if (!_isSelectionMode)
                  Positioned(
                    top: 5,
                    left: 5,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 4.5, vertical: 1.5),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        _getFileExtension(file.name),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 7.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ),
                  ),

                // Important star button with quick toggle (top-right)
                if (!_isSelectionMode)
                  Positioned(
                    top: 4,
                    right: 4,
                    child: GestureDetector(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        _toggleSingleFavorite(file);
                      },
                      child: Container(
                        padding: const EdgeInsets.all(3.5),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.6),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          file.isImportant ? Icons.star_rounded : Icons.star_outline_rounded,
                          color: file.isImportant ? Colors.amber : Colors.white70,
                          size: 13,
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
  }


  // ─── Video Grid ──────────────────────────────────────────────────────────

  Widget _buildVideoGrid(List<FileModel> files) {
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 14,
        childAspectRatio: 0.76, // Portrait Aspect Ratio
      ),
      itemCount: files.length,
      itemBuilder: (context, index) {
        final file = files[index];
        final isUploading = file.localFile != null && file.downloadUrl == null;
        if (isUploading) {
          return KeyedSubtree(
            key: ValueKey('grid_up_vid_${file.id}'),
            child: _buildVideoUploadingCard(file),
          );
        }
        return KeyedSubtree(
          key: ValueKey('grid_vid_${file.id}'),
          child: _buildVideoCard(file),
        );
      },
    );
  }

  Widget _buildVideoUploadingCard(FileModel file) {
    final localPath = file.localFile?.path;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    
    return Container(
      key: ValueKey('up_vid_${file.id}'),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.4),
          width: 1.5,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(17),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (localPath != null)
              FutureBuilder<String?>(
                future: VideoThumbnail.thumbnailFile(
                  video: localPath,
                  thumbnailPath: null,
                  imageFormat: ImageFormat.JPEG,
                  maxHeight: 200,
                  quality: 50,
                ),
                builder: (context, snapshot) {
                  if (snapshot.hasData && snapshot.data != null) {
                    return Image.file(
                      File(snapshot.data!),
                      fit: BoxFit.cover,
                    );
                  }
                  return Container(
                    color: Theme.of(context).cardColor,
                    child: Icon(
                      Icons.videocam_rounded,
                      color: isDark ? Colors.white24 : Colors.black26,
                      size: 40,
                    ),
                  );
                },
              )
            else
              Container(
                color: Theme.of(context).cardColor,
                child: Icon(
                  Icons.videocam_rounded,
                  color: isDark ? Colors.white24 : Colors.black26,
                  size: 40,
                ),
              ),
            Container(color: Colors.black.withValues(alpha: 0.5)),
            
            // Loading grid visual
            Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 32,
                    height: 32,
                    child: CircularProgressIndicator(
                      strokeWidth: 3,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    "UPLOADING...",
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.0,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVideoCard(FileModel file) {
    final isSelected = _selectedFileIds.contains(file.id);

    return Stack(
      children: [
        Positioned.fill(
          child: _VideoCard(
            key: ValueKey('vid_${file.id}'),
            file: file,
            getCachedUrl: _getCachedUrl,
            onTap: () {
              if (_isSelectionMode) {
                _toggleFileSelection(file.id);
              } else {
                Navigator.push(
                  context,
                  AppRouter.fade(
                    VideoPlayerScreen(file: file),
                  ),
                );
              }
            },
            onLongPress: () {
              _toggleFileSelection(file.id);
            },
            onOptionsTap: () {
              if (_isSelectionMode) {
                _toggleFileSelection(file.id);
              } else {
                _showFileOptionsBottomSheet(context, file);
              }
            },
            placeholder: _videoPlaceholder(),
          ),
        ),
        if (isSelected)
          Positioned.fill(
            child: IgnorePointer(
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.3),
                  border: Border.all(
                    color: Theme.of(context).colorScheme.primary,
                    width: 2,
                  ),
                ),
              ),
            ),
          ),
        if (_isSelectionMode)
          Positioned(
            top: 8,
            left: 8,
            child: GestureDetector(
              onTap: () => _toggleFileSelection(file.id),
              child: Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isSelected
                      ? Theme.of(context).colorScheme.primary
                      : Colors.black45,
                  border: Border.all(color: Colors.white, width: 1.5),
                ),
                child: isSelected
                    ? const Icon(Icons.check, size: 16, color: Colors.white)
                    : null,
              ),
            ),
          ),
        if (!_isSelectionMode) ...[
          Positioned(
            top: 8,
            left: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: Colors.white.withValues(alpha: 0.15), width: 0.8),
              ),
              child: Text(
                _getFileExtension(file.name),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 8,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.3,
                ),
              ),
            ),
          ),
          Positioned(
            top: 8,
            right: 8,
            child: GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                _toggleSingleFavorite(file);
              },
              child: Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.6),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  file.isImportant ? Icons.star_rounded : Icons.star_outline_rounded,
                  color: file.isImportant ? Colors.amber : Colors.white70,
                  size: 14,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  /// Dark placeholder shown while the thumbnail is loading or on failure.
  Widget _videoPlaceholder() {
    return const ShimmerVideoPlaceholder(borderRadius: 0);
  }


  Widget _buildDocumentList(List<FileModel> files) {
    return ListView.separated(
      padding: EdgeInsets.all(16),
      itemCount: files.length,
      separatorBuilder: (_, _) => SizedBox(height: 12),
      itemBuilder: (context, index) {
        final file = files[index];
        final isUploading = file.localFile != null && file.downloadUrl == null;
        final isSelected = _selectedFileIds.contains(file.id);

        return Container(
          key: ValueKey('doc_${file.id}'),
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isSelected
                  ? Theme.of(context).colorScheme.primary
                  : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.08),
              width: isSelected ? 1.5 : 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.2),
                blurRadius: 8,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: ListTile(
            contentPadding: EdgeInsets.all(12),
            leading: _buildFileLeading(file),
            title: Text(
              file.name,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: isUploading
                ? Text(
                    'Uploading...',
                    style: TextStyle(
                      color: widget.category.color,
                      fontWeight: FontWeight.w500,
                    ),
                  )
                : Text(
                    '${file.size} • ${file.dateAdded.toString().split(' ')[0]}',
                    style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.6)),
                  ),
            trailing: isUploading
                ? Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12.0),
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: widget.category.color,
                      ),
                    ),
                  )
                : _isSelectionMode
                    ? Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8.0),
                        child: Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isSelected
                                ? Theme.of(context).colorScheme.primary
                                : Colors.transparent,
                            border: Border.all(
                              color: isSelected
                                  ? Theme.of(context).colorScheme.primary
                                  : (Theme.of(context).brightness == Brightness.dark
                                      ? Colors.white38
                                      : Colors.black38),
                              width: 1.6,
                            ),
                          ),
                          child: isSelected
                              ? const Icon(Icons.check, size: 14, color: Colors.white)
                              : null,
                        ),
                      )
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: Icon(
                              file.isImportant ? Icons.star_rounded : Icons.star_outline_rounded,
                              color: file.isImportant ? Colors.amber : Colors.grey,
                            ),
                            tooltip: file.isImportant ? 'Starred' : 'Star',
                            onPressed: () {
                              HapticFeedback.selectionClick();
                              _toggleSingleFavorite(file);
                            },
                          ),
                          IconButton(
                            icon: Icon(Icons.more_vert),
                            onPressed: () => _showFileOptionsBottomSheet(context, file),
                          ),
                        ],
                      ),
            onTap: isUploading
                ? null
                : () async {
                    if (_isSelectionMode) {
                      _toggleFileSelection(file.id);
                      return;
                    }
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
                    } else {
                      // Open Document in-app
                      Navigator.push(
                        context,
                        AppRouter.slide(
                          DocumentViewerScreen(
                            file: file,
                            isFromImportantCategory: _isImportantCategory,
                          ),
                        ),
                      );
                    }
                  },
            onLongPress: isUploading
                ? null
                : () {
                    _toggleFileSelection(file.id);
                  },
          ),
        );
      },
    );
  }
}

class _VideoCard extends StatefulWidget {
  final FileModel file;
  final Future<String> Function(String) getCachedUrl;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback onOptionsTap;
  final Widget placeholder;

  const _VideoCard({
    super.key,
    required this.file,
    required this.getCachedUrl,
    required this.onTap,
    required this.onLongPress,
    required this.onOptionsTap,
    required this.placeholder,
  });

  @override
  State<_VideoCard> createState() => _VideoCardState();
}

class _VideoCardState extends State<_VideoCard> {
  Future<String?>? _thumbnailFuture;

  @override
  void initState() {
    super.initState();
    _initializeThumbnail();
  }

  void _initializeThumbnail() {
    if (widget.file.path.isNotEmpty) {
      _thumbnailFuture = widget.getCachedUrl(widget.file.path).then((url) {
        return VideoThumbnailService.instance.getThumbnail(
          url: url,
          cacheKey: widget.file.path,
        );
      }).catchError((e) {
        print('Error in _VideoCard thumbnail initialization: $e');
        return null;
      });
    }
  }

  @override
  void didUpdateWidget(covariant _VideoCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.file.path != widget.file.path) {
      _initializeThumbnail();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ext = widget.file.name.split('.').last.toUpperCase();

    return ScaleTap(
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      child: Container(
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.06)
                : Colors.black.withValues(alpha: 0.06),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.05),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(17),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── 1. Video Thumbnail in Portrait Aspect ──
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // Thumbnail
                    _thumbnailFuture != null
                        ? FutureBuilder<String?>(
                            future: _thumbnailFuture,
                            builder: (context, thumbSnap) {
                              if (thumbSnap.hasData && thumbSnap.data != null) {
                                return Image.file(
                                  File(thumbSnap.data!),
                                  fit: BoxFit.cover,
                                  errorBuilder: (context, error, stackTrace) => widget.placeholder,
                                );
                              }
                              return widget.placeholder;
                            },
                          )
                        : widget.placeholder,

                    // Soft Gradient Tint Layer
                    Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Colors.black.withValues(alpha: 0.3),
                            Colors.transparent,
                            Colors.black.withValues(alpha: 0.4),
                          ],
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                        ),
                      ),
                    ),

                    // Top-Left Format Pill
                    Positioned(
                      top: 8,
                      left: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.15),
                            width: 0.8,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.videocam_rounded,
                              color: Colors.white,
                              size: 10,
                            ),
                            const SizedBox(width: 3),
                            Text(
                              ext.isNotEmpty ? ext : 'VID',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    // Top-Right: 3-Dot Menu Button
                    Positioned(
                      top: 6,
                      right: 6,
                      child: GestureDetector(
                        onTap: widget.onOptionsTap,
                        behavior: HitTestBehavior.opaque,
                        child: Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.black.withValues(alpha: 0.55),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.2),
                              width: 0.8,
                            ),
                          ),
                          child: const Icon(
                            Icons.more_vert_rounded,
                            color: Colors.white,
                            size: 16,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // ── 2. Bottom Details Footer ──
              Container(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                color: Theme.of(context).cardColor,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      widget.file.name,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          widget.file.size,
                          style: TextStyle(
                            fontSize: 10,
                            color: isDark ? Colors.white54 : Colors.black54,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        if (widget.file.isImportant)
                          const Icon(
                            Icons.star_rounded,
                            color: Colors.amber,
                            size: 13,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
