import 'dart:io';
import 'dart:ui';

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
import '../services/video_thumbnail_service.dart';
import '../services/notification_service.dart';
import 'package:video_thumbnail/video_thumbnail.dart';
import 'package:personalcloud/screens/trash_screen.dart';
import 'package:personalcloud/screens/image_viewer_screen.dart';
import 'package:personalcloud/screens/video_player_screen.dart';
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
  String? _selectedSection;
  late CategoryModel _localCategory;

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
      final storageInfo = await _firestoreService.getUserStorageInfo(user.uid);
      final used = storageInfo['usedStorage']!;
      final max = storageInfo['maxStorage']!;

      if (used + fileSize > max) {
        if (context.mounted) {
          showDialog(
            context: context,
            builder: (context) => AlertDialog(
              title: Text('Storage Limit Reached'),
              content: Text(
                'You are trying to upload ${_formatBytes(fileSize, 2)}, but you only have ${_formatBytes(max - used, 2)} free. Upgrade your storage to continue.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: () {
                    Navigator.pop(context);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => PurchaseStorageScreen(),
                      ),
                    );
                  },
                  child: Text('Upgrade Storage'),
                ),
              ],
            ),
          );
        }
        return;
      }
      // ----------------------

      // 1. Compress image/video if needed based on quality setting
      File fileToUpload;
      if (fileType == FileType.video) {
        fileToUpload = await UploadQualityService.compressVideoIfNeeded(
          file,
          fileName,
        );
      } else {
        fileToUpload = await UploadQualityService.compressImageIfNeeded(
          file,
          fileName,
        );
      }
      final actualSize = await fileToUpload.length();
      final notificationId = tempId.hashCode;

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

      await _firestoreService.addFile(user.uid, newFile, customId: tempId);

      // 4. Update storage usage in Firestore (use compressed size)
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
    } catch (e) {
      if (tempId != null) {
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
    } finally {
      if (mounted) {
        setState(() {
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
      if (context.mounted) {
        EnhancedDialog.showErrorSnackbar(context, 'File URL not found');
      }
      return;
    }

    try {
      // 1. Check Permissions (Android < 10 needs storage permission, Android 13+ needs photos/videos for gallery)
      if (Platform.isAndroid) {
        PermissionStatus status = PermissionStatus.denied;
        if (_isImage(file) || _isVideo(file)) {
          try {
            status = await Permission.photos.request();
          } catch (_) {}
        }
        if (!status.isGranted) {
          try {
            await Permission.storage.request();
          } catch (_) {}
        }
      } else {
        if (_isImage(file) || _isVideo(file)) {
          try {
            await Permission.photos.request();
          } catch (_) {}
        }
      }

      if (!mounted) return;
      final notificationId = file.id.hashCode;
      await NotificationService().showProgressNotification(
        id: notificationId,
        title: 'Downloading ${file.name}',
        body: '0%',
        progress: 0,
        maxProgress: 100,
      );

      if (!mounted) return;
      EnhancedDialog.showNotification(
        context,
        'Downloading ${file.name}...',
        isPersistent: true,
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

      // 3. Download using Dio with progress tracking
      await Dio().download(
        downloadUrl,
        savePath,
        onReceiveProgress: (received, total) {
          if (total > 0) {
            final progress = (received / total * 100).toInt();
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

      // 4. Save to Gallery if Image or Video
      if (_isImage(file)) {
        try {
          await Gal.putImage(savePath);
        } catch (e) {
          print('Gallery save error (Image): $e');
        }
      } else if (_isVideo(file)) {
        try {
          await Gal.putVideo(savePath);
        } catch (e) {
          print('Gallery save error (Video): $e');
        }
      }

      await NotificationService().showFinishedNotification(
        id: notificationId,
        title: 'Download Successful ✓',
        body: file.name,
        isSuccess: true,
      );

      if (context.mounted) {
        EnhancedDialog.dismissNotification();
        EnhancedDialog.showSuccessSnackbar(
          context,
          'Saved to ${directory.path}',
        );
      }
    } catch (e) {
      await NotificationService().showFinishedNotification(
        id: file.id.hashCode,
        title: 'Download Failed ✗',
        body: file.name,
        isSuccess: false,
      );
      if (context.mounted) {
        EnhancedDialog.dismissNotification();
        EnhancedDialog.showErrorSnackbar(context, 'Download failed: $e');
      }
      debugPrint('Download Error: $e');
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
      canPop: _selectedSection == null,
      onPopInvokedWithResult: (didPop, result) {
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
            style: TextStyle(
              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
              fontWeight: FontWeight.bold,
            ),
          ),
          leading: IconButton(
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
          actions: [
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
        body: StreamBuilder<List<FileModel>>(
          stream: _firestoreService.getFiles(user.uid),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
              return Center(child: CircularProgressIndicator());
            }

            if (snapshot.hasError) {
              return Center(child: Text('Error: ${snapshot.error}'));
            }

            final remoteFiles = snapshot.data ?? [];
            final filteredUploading = _uploadingFiles.where((upFile) {
              final alreadyExists = remoteFiles.any((remFile) => remFile.id == upFile.id);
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
                  // Show ALL files in this category — isImportant is now a
                  // non-destructive tag (like a favourite). Starred images stay
                  // here AND also appear in the Important view.
                  return file.categoryId == widget.category.id;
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
              if (file.categoryId != null) {
                if (_isImportantCategory) {
                  final matchesType = (widget.category.type == CategoryType.image && file.type == FileType.image) ||
                                      (widget.category.type == CategoryType.document && file.type == FileType.document) ||
                                      (widget.category.type == CategoryType.music && file.type == FileType.music) ||
                                      (widget.category.type == CategoryType.video && file.type == FileType.video);
                  return file.categoryId == widget.category.id || (matchesType && file.isImportant);
                }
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
            } else if (widget.category.type == CategoryType.video) {
              return _buildVideoGrid(displayFiles);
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
        : widget.category.type == CategoryType.video
        ? 'Upload Video'
        : 'Upload File';

    return FloatingActionButton.extended(
      key: ValueKey('fab'),
      onPressed: () => _pickAndUploadFile(context, section: section),
      label: Text(
        label,
        style: TextStyle(
          fontWeight: FontWeight.bold,
          fontSize: 15,
        ),
      ),
      icon: Icon(Icons.add_rounded, size: 22),
      backgroundColor: widget.category.color,
      foregroundColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
      elevation: 6,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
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
                          '$count items',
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
        return Container(
          key: ValueKey('sec_${file.id}'),
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.08)),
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
                : IconButton(
                    icon: Icon(Icons.more_vert),
                    onPressed: () => _showFileOptionsBottomSheet(context, file),
                  ),
            onTap: isUploading
                ? null
                : () async {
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
                          EnhancedDialog.showErrorSnackbar(context, 'Could not open file');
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
            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white10 : Colors.black12),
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
      case CategoryType.video:
        icon = widget.category.icon;
        text = 'No Videos Saved Yet';
        subText = 'Tap + to upload a video';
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

    iconColor = widget.category.color;

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            icon,
            size: 64,
            color: iconColor.withValues(alpha: 0.4),
          ),
          SizedBox(height: 16),
          Text(
            text,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w500,
              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.5),
            ),
          ),
          SizedBox(height: 8),
          Text(subText, style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.4))),
        ],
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
        return Container(
          key: ValueKey('mus_${file.id}'),
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.08)),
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
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (file.isImportant)
                        Icon(Icons.star, color: Colors.amber),
                      IconButton(
                        icon: Icon(Icons.more_vert),
                        onPressed: () => _showFileOptionsBottomSheet(context, file),
                      ),
                    ],
                  ),
            onTap: isUploading
                ? null
                : () {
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
            onLongPress: isUploading ? null : () => _showFileOptionsBottomSheet(context, file),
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
        // Use downloadUrl directly (already stored in Firestore) — avoids any
        // async FutureBuilder gap that allowed stale widget state to leak through.
        final String imageUrl =
            (file.downloadUrl != null && file.downloadUrl!.isNotEmpty)
                ? file.downloadUrl!
                : (_urlCache[file.path] ?? '');

        return GestureDetector(
          key: ValueKey('card_img_${file.id}'),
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
          child: ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Image
                if (imageUrl.isNotEmpty)
                  CachedNetworkImage(
                    imageUrl: imageUrl,
                    cacheKey: file.path.isNotEmpty ? file.path : imageUrl,
                    fit: BoxFit.cover,
                    fadeInDuration: Duration(milliseconds: 200),
                    placeholder: (_, _) => file.localFile != null
                        ? Image.file(file.localFile!, fit: BoxFit.cover)
                        : Container(color: Color(0xFF12121F)),
                    errorWidget: (_, _, _) => Container(
                      color: Color(0xFF12121F),
                      child: Icon(
                        Icons.broken_image_outlined,
                        color: (Theme.of(context).brightness ==
                                Brightness.dark
                            ? Colors.white24
                            : Colors.black12),
                        size: 22,
                      ),
                    ),
                  )
                else if (file.path.isNotEmpty)
                  // Legacy file — fetch presigned URL asynchronously
                  FutureBuilder<String>(
                    key: ValueKey('url_${file.path}'),
                    future: _getCachedUrl(file.path),
                    builder: (context, snapshot) {
                      if (snapshot.hasData) {
                        return CachedNetworkImage(
                          imageUrl: snapshot.data!,
                          cacheKey: file.path,
                          fit: BoxFit.cover,
                          fadeInDuration: Duration(milliseconds: 200),
                          placeholder: (_, _) => file.localFile != null
                              ? Image.file(file.localFile!, fit: BoxFit.cover)
                              : Container(color: Color(0xFF12121F)),
                          errorWidget: (_, _, _) => Container(
                            color: Color(0xFF12121F),
                            child: Icon(Icons.broken_image_outlined,
                                color: Colors.white24, size: 22),
                          ),
                        );
                      }
                      return Container(
                        color: Color(0xFF12121F),
                        child: Center(
                          child: SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 1.5,
                              color: Color(0xFF2196F3),
                            ),
                          ),
                        ),
                      );
                    },
                  )
                else
                  Container(color: Color(0xFF12121F)),

                // Important star badge
                if (file.isImportant)
                  Positioned(
                    top: 5,
                    right: 5,
                    child: Container(
                      padding: EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Icon(
                        Icons.star_rounded,
                        color: Colors.amber,
                        size: 11,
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


  Widget _buildUploadingCard(FileModel file) {
    return ClipRRect(
      key: ValueKey('up_${file.id}'),
      borderRadius: BorderRadius.circular(2),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.file(file.localFile!, fit: BoxFit.cover, key: ValueKey('img_file_${file.id}')),
          Container(color: Colors.black.withValues(alpha: 0.5)),
          Center(
            child: SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: Color(0xFF2196F3),
                backgroundColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white24 : Colors.black12),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildImageCard(FileModel file, List<FileModel> files, int index) {
    // ── Resolve display URL synchronously ─────────────────────────────────
    // Priority: downloadUrl (stored in Firestore) > _urlCache > async fetch
    // Using downloadUrl directly avoids the FutureBuilder async gap during
    // which Flutter reuses the previous slot's CachedNetworkImage state,
    // causing the wrong image to appear (e.g. C shown in D's slot).
    final String? syncUrl =
        (file.downloadUrl != null && file.downloadUrl!.isNotEmpty)
            ? file.downloadUrl
            : _urlCache[file.path];

    final Widget imageWidget;
    if (syncUrl != null) {
      // Synchronous path — no spinner, no state leak between cards.
      imageWidget = CachedNetworkImage(
        key: ValueKey('cni_${file.path.isNotEmpty ? file.path : file.id}'),
        imageUrl: syncUrl,
        cacheKey: file.path.isNotEmpty ? file.path : syncUrl,
        fit: BoxFit.cover,
        fadeInDuration: Duration(milliseconds: 200),
        placeholder: (_, _) => file.localFile != null
            ? Image.file(file.localFile!, fit: BoxFit.cover)
            : Container(color: Color(0xFF12121F)),
        errorWidget: (_, _, _) {
          // URL may have expired — bust cache and let next rebuild refetch.
          if (file.path.isNotEmpty) _urlCache.remove(file.path);
          return Container(
            color: Color(0xFF12121F),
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
    } else if (file.path.isNotEmpty) {
      // Legacy file without downloadUrl — async presigned URL (one-time).
      imageWidget = FutureBuilder<String>(
        key: ValueKey('url_${file.path}'),
        future: _getCachedUrl(file.path),
        builder: (context, snapshot) {
          if (snapshot.hasData) {
            return CachedNetworkImage(
              key: ValueKey('cni_${file.path}'),
              imageUrl: snapshot.data!,
              cacheKey: file.path,
              fit: BoxFit.cover,
              fadeInDuration: Duration(milliseconds: 200),
              placeholder: (_, _) => file.localFile != null
                  ? Image.file(file.localFile!, fit: BoxFit.cover)
                  : Container(color: Color(0xFF12121F)),
              errorWidget: (_, _, _) => Container(
                color: Color(0xFF12121F),
                child: Icon(
                  Icons.broken_image_outlined,
                  color: (Theme.of(context).brightness == Brightness.dark
                      ? Colors.white24
                      : Colors.black12),
                  size: 22,
                ),
              ),
            );
          }
          return Container(
            color: Color(0xFF12121F),
            child: Center(
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 1.5,
                  color: Color(0xFF2196F3),
                ),
              ),
            ),
          );
        },
      );
    } else {
      imageWidget = Container(color: Color(0xFF12121F));
    }

    return GestureDetector(
      key: ValueKey('img_${file.id}'),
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
      child: ClipRRect(
        borderRadius: BorderRadius.circular(2),
        child: Stack(
          fit: StackFit.expand,
          children: [
            imageWidget,
            // Important star badge
            if (file.isImportant)
              Positioned(
                top: 5,
                right: 5,
                child: Container(
                  padding: EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Icon(
                    Icons.star_rounded,
                    color: Colors.amber,
                    size: 11,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ─── Video Grid ──────────────────────────────────────────────────────────

  Widget _buildVideoGrid(List<FileModel> files) {
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 1.2,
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
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFF00E5FF).withOpacity(0.3),
          width: 1.5,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(15),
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
                    color: const Color(0xFF0F172A),
                    child: const Icon(
                      Icons.videocam_rounded,
                      color: Colors.white24,
                      size: 40,
                    ),
                  );
                },
              )
            else
              Container(
                color: const Color(0xFF0F172A),
                child: const Icon(
                  Icons.videocam_rounded,
                  color: Colors.white24,
                  size: 40,
                ),
              ),
            Container(color: Colors.black.withOpacity(0.5)),
            
            // Cybernetic loading grid visual
            Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const SizedBox(
                    width: 32,
                    height: 32,
                    child: CircularProgressIndicator(
                      strokeWidth: 3,
                      color: Color(0xFF00E5FF),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    "UPLOADING...",
                    style: TextStyle(
                      color: const Color(0xFF00E5FF).withOpacity(0.9),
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
    return _VideoCard(
      key: ValueKey('vid_${file.id}'),
      file: file,
      getCachedUrl: _getCachedUrl,
      onTap: () => Navigator.push(
        context,
        AppRouter.fade(
          VideoPlayerScreen(file: file),
        ),
      ),
      onLongPress: () => _showFileOptionsBottomSheet(context, file),
      placeholder: _videoPlaceholder(),
    );
  }

  /// Dark placeholder shown while the thumbnail is loading or on failure.
  Widget _videoPlaceholder() {
    return Container(
      color: Color(0xFF12121F),
      child: Icon(
        Icons.videocam_rounded,
        color: (Theme.of(context).brightness == Brightness.dark ? Colors.white10 : Colors.black12),
        size: 42,
      ),
    );
  }


  Widget _buildDocumentList(List<FileModel> files) {
    return ListView.separated(
      padding: EdgeInsets.all(16),
      itemCount: files.length,
      separatorBuilder: (_, _) => SizedBox(height: 12),
      itemBuilder: (context, index) {
        final file = files[index];
        final isUploading = file.localFile != null && file.downloadUrl == null;
        return Container(
          key: ValueKey('doc_${file.id}'),
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.08)),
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
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (file.isImportant)
                        Icon(Icons.star, color: Colors.amber),
                      IconButton(
                        icon: Icon(Icons.more_vert),
                        onPressed: () => _showFileOptionsBottomSheet(context, file),
                      ),
                    ],
                  ),
            onTap: isUploading
                ? null
                : () async {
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
            onLongPress: isUploading ? null : () => _showFileOptionsBottomSheet(context, file),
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
  final Widget placeholder;

  const _VideoCard({
    super.key,
    required this.file,
    required this.getCachedUrl,
    required this.onTap,
    required this.onLongPress,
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
    
    return GestureDetector(
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: LinearGradient(
            colors: [
              const Color(0xFF00E5FF).withOpacity(0.35),
              const Color(0xFF2196F3).withOpacity(0.15),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          border: Border.all(
            color: const Color(0xFF00E5FF).withOpacity(0.25),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF00E5FF).withOpacity(0.06),
              blurRadius: 10,
              spreadRadius: 1,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(15),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // ── 1. Thumbnail / Image layer ──
              _thumbnailFuture != null
                  ? FutureBuilder<String?>(
                      future: _thumbnailFuture,
                      builder: (context, thumbSnap) {
                        if (thumbSnap.connectionState == ConnectionState.waiting) {
                          return widget.placeholder;
                        }
                        if (thumbSnap.hasData && thumbSnap.data != null) {
                          return Image.file(
                            File(thumbSnap.data!),
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stack) => widget.placeholder,
                          );
                        }
                        return widget.placeholder;
                      },
                    )
                  : widget.placeholder,

              // ── 2. Subtle Widescreen Gradient Tint Layer ──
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

              // ── 3. Cybernetic Floating Play Button Overlay ──
              Center(
                child: ClipOval(
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.black.withOpacity(0.4),
                        border: Border.all(
                          color: const Color(0xFF00E5FF).withOpacity(0.7),
                          width: 1.5,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF00E5FF).withOpacity(0.2),
                            blurRadius: 12,
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.play_arrow_rounded,
                        color: Color(0xFF00E5FF),
                        size: 28,
                      ),
                    ),
                  ),
                ),
              ),

              // ── 4. Cyber Format Capsule (Top-Left) ──
              Positioned(
                top: 8,
                left: 8,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.55),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: const Color(0xFF00E5FF).withOpacity(0.4),
                          width: 0.8,
                        ),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.videocam_rounded,
                            color: Color(0xFF00E5FF),
                            size: 10,
                          ),
                          SizedBox(width: 4),
                          Text(
                            "MP4",
                            style: TextStyle(
                              color: Color(0xFF00E5FF),
                              fontSize: 8.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              // ── 5. Glassmorphic Actionable Footer ──
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: ClipRRect(
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.45),
                        border: Border(
                          top: BorderSide(
                            color: Colors.white.withOpacity(0.08),
                            width: 0.75,
                          ),
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.file.name,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10.5,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.2,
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
                                  color: Colors.white.withOpacity(0.45),
                                  fontSize: 8.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Icon(
                                Icons.bolt_rounded,
                                color: const Color(0xFF00E5FF).withOpacity(0.6),
                                size: 10,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              // ── 6. Glass-Encased Star Badge (Top-Right) ──
              if (widget.file.isImportant)
                Positioned(
                  top: 8,
                  right: 8,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.55),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.amber.withOpacity(0.4),
                            width: 0.8,
                          ),
                        ),
                        child: const Icon(
                          Icons.star_rounded,
                          color: Colors.amber,
                          size: 11,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
