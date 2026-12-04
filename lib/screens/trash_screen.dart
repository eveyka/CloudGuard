import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:personalcloud/widgets/enhanced_dialogs.dart';
import 'package:personalcloud/widgets/skeleton_loader.dart';
import 'package:personalcloud/widgets/scale_tap.dart';
import 'package:personalcloud/models/category_model.dart';
import 'package:personalcloud/models/file_model.dart';
import 'package:personalcloud/services/auth_service.dart';
import 'package:personalcloud/services/firestore_service.dart';
import 'package:personalcloud/services/r2_service.dart';
import 'package:personalcloud/services/video_thumbnail_service.dart';
import 'package:cached_network_image/cached_network_image.dart';

class TrashScreen extends StatefulWidget {
  final String? categoryId;
  final String? categoryName;
  final CategoryType? categoryType;
  // When true, only shows deleted hidden files for the given category
  final bool hiddenOnly;

  const TrashScreen({
    super.key,
    this.categoryId,
    this.categoryName,
    this.categoryType,
    this.hiddenOnly = false,
  });

  @override
  State<TrashScreen> createState() => _TrashScreenState();
}

class _TrashScreenState extends State<TrashScreen>
    with SingleTickerProviderStateMixin {
  final FirestoreService _firestoreService = FirestoreService();
  final AuthService _authService = AuthService();
  final CloudflareR2Service _r2Service = CloudflareR2Service();

  final Map<String, String> _urlCache = {};
  int _selectedFilter = 0; // 0: All, 1: Photos, 2: Videos, 3: Documents, 4: Audio

  @override
  void initState() {
    super.initState();
    _purgeExpired();
  }

  void _purgeExpired() async {
    final user = _authService.currentUser;
    if (user != null) {
      await _firestoreService.purgeExpiredTrashFiles(user.uid);
    }
  }

  Future<String> _getCachedUrl(String path) async {
    if (_urlCache.containsKey(path)) return _urlCache[path]!;
    final url = await _r2Service.getPresignedUrl(path);
    _urlCache[path] = url;
    return url;
  }

  // ── Restore Single File ───────────────────────────────
  Future<void> _restoreFile(FileModel file) async {
    final user = _authService.currentUser;
    if (user == null) return;
    try {
      await _firestoreService.restoreFile(user.uid, file.id);
      if (mounted) {
        _showSnack(
          widget.hiddenOnly ? 'File restored to Hidden Folder' : 'File restored successfully',
          isError: false,
        );
      }
    } catch (e) {
      if (mounted) _showSnack('Error restoring: $e', isError: true);
    }
  }

  // ── Restore All Files ─────────────────────────────────
  Future<void> _restoreAllFiles(List<FileModel> files) async {
    final user = _authService.currentUser;
    if (user == null || files.isEmpty) return;

    final confirm = await showDialog<bool>(
      context: context,
      barrierColor: Colors.black87,
      builder: (_) => _buildRestoreAllDialog(files.length),
    );

    if (confirm != true || !mounted) return;

    _showLoadingDialog('Restoring files…');
    try {
      for (final file in files) {
        await _firestoreService.restoreFile(user.uid, file.id);
      }
      if (mounted) {
        Navigator.pop(context); // Dismiss loading dialog
        _showSnack('All ${files.length} files restored successfully', isError: false);
      }
    } catch (e) {
      if (mounted) {
        Navigator.pop(context);
        _showSnack('Error restoring files: $e', isError: true);
      }
    }
  }

  // ── Permanent Delete Single File (R2 + Firestore) ─────
  Future<void> _deletePermanently(FileModel file) async {
    final user = _authService.currentUser;
    if (user == null) return;

    final confirm = await _showPermanentDeleteDialog(file);
    if (confirm != true) return;

    if (!mounted) return;
    _showLoadingDialog('Permanently deleting from cloud…');

    try {
      // 1. Delete physical object from Cloudflare R2 bucket
      if (file.path.isNotEmpty) {
        try {
          await _r2Service.deleteFile(file.path);
        } catch (r2Err) {
          debugPrint('R2 deletion warning: $r2Err');
        }
      }

      // 2. Delete database record from Firestore
      await _firestoreService.deleteFile(user.uid, file.id);

      // 3. Decrement storage usage
      final bytes = _parseSizeString(file.size);
      if (bytes > 0) {
        await _firestoreService.updateUsedStorage(user.uid, -bytes);
      }

      if (mounted) {
        Navigator.pop(context); // Dismiss loading
        _showSnack('File permanently deleted from cloud storage', isError: false);
      }
    } catch (e) {
      if (mounted) {
        Navigator.pop(context);
        _showSnack('Error deleting: $e', isError: true);
      }
    }
  }

  // ── Empty Entire Trash (R2 + Firestore) ───────────────
  Future<void> _emptyTrash(List<FileModel> files) async {
    final user = _authService.currentUser;
    if (user == null || files.isEmpty) return;

    final confirm = await showDialog<bool>(
      context: context,
      barrierColor: Colors.black87,
      builder: (_) => _buildEmptyTrashDialog(files.length),
    );

    if (confirm != true || !mounted) return;

    _showLoadingDialog('Permanently erasing all files from cloud…');
    try {
      int totalFreedBytes = 0;
      for (final file in files) {
        // 1. Delete from R2
        if (file.path.isNotEmpty) {
          try {
            await _r2Service.deleteFile(file.path);
          } catch (_) {}
        }
        // 2. Delete from Firestore
        await _firestoreService.deleteFile(user.uid, file.id);
        totalFreedBytes += _parseSizeString(file.size);
      }

      // 3. Update storage quota
      if (totalFreedBytes > 0) {
        await _firestoreService.updateUsedStorage(user.uid, -totalFreedBytes);
      }

      if (mounted) {
        Navigator.pop(context);
        _showSnack('Trash emptied permanently. Storage space recovered.', isError: false);
      }
    } catch (e) {
      if (mounted) {
        Navigator.pop(context);
        _showSnack('Error emptying trash: $e', isError: true);
      }
    }
  }

  // ── Warning Dialog: Permanent Single File Delete ───────
  Future<bool?> _showPermanentDeleteDialog(FileModel file) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return showDialog<bool>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.65),
      builder: (_) => Dialog(
        backgroundColor: Colors.transparent,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 350),
          padding: const EdgeInsets.fromLTRB(22, 24, 22, 20),
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: (isDark ? Colors.white : Colors.black87).withValues(alpha: 0.08),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.4 : 0.12),
                blurRadius: 32,
                offset: const Offset(0, 14),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Red Warning Icon
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.red.withValues(alpha: 0.1),
                  border: Border.all(
                    color: Colors.red.withValues(alpha: 0.22),
                    width: 1.5,
                  ),
                ),
                child: Center(
                  child: Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Colors.red.shade400, Colors.red.shade600],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.red.withValues(alpha: 0.35),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.delete_forever_rounded,
                      color: Colors.white,
                      size: 24,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),

              // Title
              Text(
                'Permanently Delete File?',
                style: TextStyle(
                  color: isDark ? Colors.white : Colors.black87,
                  fontWeight: FontWeight.bold,
                  fontSize: 20,
                  letterSpacing: -0.2,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 10),

              // File name chip
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: isDark ? Colors.white.withValues(alpha: 0.06) : Colors.black.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  file.name,
                  style: TextStyle(
                    color: isDark ? Colors.white70 : Colors.black87,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: 14),

              // Warning Box
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.red.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.red.withValues(alpha: 0.22)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.warning_amber_rounded, color: Colors.redAccent, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Warning: No Recovery Possible',
                            style: TextStyle(
                              color: Colors.redAccent,
                              fontWeight: FontWeight.bold,
                              fontSize: 12.5,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'This file will be permanently deleted from secure cloud storage. Once deleted, it cannot be recovered.',
                            style: TextStyle(
                              color: isDark ? Colors.white70 : Colors.black87,
                              fontSize: 11.5,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),

              // Action buttons
              Row(
                children: [
                  Expanded(
                    child: ScaleTap(
                      onTap: () => Navigator.pop(context, false),
                      child: Container(
                        height: 46,
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.06)
                              : Colors.black.withValues(alpha: 0.05),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isDark ? Colors.white12 : Colors.black12,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          'Cancel',
                          style: TextStyle(
                            color: isDark ? Colors.white70 : Colors.black87,
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ScaleTap(
                      onTap: () => Navigator.pop(context, true),
                      child: Container(
                        height: 46,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Colors.red.shade500, Colors.red.shade700],
                          ),
                          borderRadius: BorderRadius.circular(14),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.red.withValues(alpha: 0.35),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        alignment: Alignment.center,
                        child: const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.delete_forever_rounded,
                              color: Colors.white,
                              size: 16,
                            ),
                            SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                'Delete Forever',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Warning Dialog: Empty Trash ───────────────────────
  Widget _buildEmptyTrashDialog(int count) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Dialog(
      backgroundColor: Colors.transparent,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 350),
        padding: const EdgeInsets.fromLTRB(22, 24, 22, 20),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: (isDark ? Colors.white : Colors.black87).withValues(alpha: 0.08),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.4 : 0.12),
              blurRadius: 32,
              offset: const Offset(0, 14),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.red.withValues(alpha: 0.1),
                border: Border.all(
                  color: Colors.red.withValues(alpha: 0.22),
                  width: 1.5,
                ),
              ),
              child: Center(
                child: Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Colors.red.shade400, Colors.red.shade600],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.red.withValues(alpha: 0.35),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.delete_sweep_rounded,
                    color: Colors.white,
                    size: 24,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'Empty Trash Bin?',
              style: TextStyle(
                color: isDark ? Colors.white : Colors.black87,
                fontWeight: FontWeight.bold,
                fontSize: 20,
                letterSpacing: -0.2,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'All $count items will be permanently erased.',
              style: TextStyle(
                color: isDark ? Colors.white60 : Colors.black54,
                fontSize: 13.5,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.red.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.red.withValues(alpha: 0.22)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.warning_amber_rounded, color: Colors.redAccent, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Irreversible Action',
                          style: TextStyle(
                            color: Colors.redAccent,
                            fontWeight: FontWeight.bold,
                            fontSize: 12.5,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'These files will be permanently purged from secure cloud storage. No backup or recovery will be possible.',
                          style: TextStyle(
                            color: isDark ? Colors.white70 : Colors.black87,
                            fontSize: 11.5,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: ScaleTap(
                    onTap: () => Navigator.pop(context, false),
                    child: Container(
                      height: 46,
                      decoration: BoxDecoration(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.06)
                            : Colors.black.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isDark ? Colors.white12 : Colors.black12,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        'Cancel',
                        style: TextStyle(
                          color: isDark ? Colors.white70 : Colors.black87,
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ScaleTap(
                    onTap: () => Navigator.pop(context, true),
                    child: Container(
                      height: 46,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Colors.red.shade500, Colors.red.shade700],
                        ),
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.red.withValues(alpha: 0.35),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.delete_sweep_rounded,
                            color: Colors.white,
                            size: 16,
                          ),
                          SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              'Empty Trash',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }


  // ── Warning Dialog: Restore All ───────────────────────
  Widget _buildRestoreAllDialog(int count) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Dialog(
      backgroundColor: Colors.transparent,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 360),
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: isDark ? Colors.white12 : Colors.black12,
            width: 1.2,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.green.withOpacity(0.12),
                border: Border.all(color: Colors.green.withOpacity(0.25)),
              ),
              child: const Icon(
                Icons.restore_page_rounded,
                color: Colors.green,
                size: 32,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'Restore All Files?',
              style: TextStyle(
                color: isDark ? Colors.white : Colors.black87,
                fontWeight: FontWeight.bold,
                fontSize: 19,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'All $count items will be restored back to their original vault folders.',
              style: TextStyle(
                color: isDark ? Colors.white70 : Colors.black87,
                fontSize: 13,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: ScaleTap(
                    onTap: () => Navigator.pop(context, false),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      decoration: BoxDecoration(
                        color: isDark ? Colors.white.withOpacity(0.06) : Colors.black.withOpacity(0.05),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: isDark ? Colors.white12 : Colors.black12),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        'Cancel',
                        style: TextStyle(
                          color: isDark ? Colors.white70 : Colors.black87,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ScaleTap(
                    onTap: () => Navigator.pop(context, true),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF10B981), Color(0xFF059669)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      alignment: Alignment.center,
                      child: const Text(
                        'Restore All',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showLoadingDialog(String message) {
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
                color: Colors.black.withOpacity(0.8),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white12 : Colors.black12),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(color: Colors.redAccent),
                  const SizedBox(height: 16),
                  Text(
                    message,
                    style: const TextStyle(color: Colors.white, fontSize: 13.5),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _showSnack(String msg, {required bool isError}) {
    if (!mounted) return;
    EnhancedDialog.showNotification(context, msg, isError: isError);
  }

  int _parseSizeString(String sizeStr) {
    final parts = sizeStr.split(' ');
    if (parts.length == 2) {
      double val = double.tryParse(parts[0]) ?? 0;
      String unit = parts[1].toUpperCase();
      int multiplier = 1;
      if (unit == 'KB') multiplier = 1024;
      if (unit == 'MB') multiplier = 1024 * 1024;
      if (unit == 'GB') multiplier = 1024 * 1024 * 1024;
      return (val * multiplier).toInt();
    }
    return 0;
  }

  FileType _mapCategoryTypeToFileType(CategoryType type) {
    switch (type) {
      case CategoryType.image:
        return FileType.image;
      case CategoryType.music:
        return FileType.music;
      case CategoryType.video:
        return FileType.video;
      case CategoryType.document:
      case CategoryType.password:
      case CategoryType.contact:
        return FileType.document;
    }
  }

  // ── Build Screen ──────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final user = _authService.currentUser;
    if (user == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;

    return StreamBuilder<List<FileModel>>(
      stream: _firestoreService.getFiles(user.uid),
      builder: (context, snapshot) {
        // Universal Filter: Supports both category-specific trash and Global Home Screen trash
        final deletedFiles = (snapshot.data ?? []).where((file) {
          if (!file.isDeleted) return false;

          // 1. Hidden-only trash: only show hidden files
          if (widget.hiddenOnly) {
            return file.isHidden &&
                (widget.categoryId == null || file.categoryId == widget.categoryId);
          }

          // 2. Specific Category Trash by categoryId
          if (widget.categoryId != null) {
            return !file.isHidden && file.categoryId == widget.categoryId;
          }

          // 3. Specific Category Trash by CategoryType
          if (widget.categoryType != null) {
            return !file.isHidden && file.type == _mapCategoryTypeToFileType(widget.categoryType!);
          }

          // 4. Global Home Screen Trash: Show ALL deleted files across all categories!
          return !file.isHidden;
        }).toList();

        // Categorized Groups
        final imageFiles = deletedFiles.where((f) => f.type == FileType.image).toList();
        final videoFiles = deletedFiles.where((f) => f.type == FileType.video).toList();
        final docFiles = deletedFiles.where((f) => f.type == FileType.document).toList();
        final musicFiles = deletedFiles.where((f) => f.type == FileType.music).toList();

        // Filter chips list
        final filterItems = <Map<String, dynamic>>[
          {'id': 0, 'label': 'All', 'count': deletedFiles.length, 'icon': Icons.delete_sweep_rounded},
          if (imageFiles.isNotEmpty)
            {'id': 1, 'label': 'Photos', 'count': imageFiles.length, 'icon': Icons.photo_library_rounded},
          if (videoFiles.isNotEmpty)
            {'id': 2, 'label': 'Videos', 'count': videoFiles.length, 'icon': Icons.videocam_rounded},
          if (docFiles.isNotEmpty)
            {'id': 3, 'label': 'Documents', 'count': docFiles.length, 'icon': Icons.description_rounded},
          if (musicFiles.isNotEmpty)
            {'id': 4, 'label': 'Audio', 'count': musicFiles.length, 'icon': Icons.music_note_rounded},
        ];

        return Scaffold(
          backgroundColor: Theme.of(context).scaffoldBackgroundColor,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            elevation: 0,
            surfaceTintColor: Colors.transparent,
            leading: GestureDetector(
              onTap: () => Navigator.pop(context),
              child: Container(
                margin: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: isDark ? Colors.white10 : Colors.black12,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.arrow_back_ios_new_rounded,
                  color: isDark ? Colors.white : Colors.black87,
                  size: 18,
                ),
              ),
            ),
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.hiddenOnly
                      ? '🔐 Hidden Trash'
                      : (widget.categoryName != null
                          ? '${widget.categoryName} Trash'
                          : 'Trash Bin'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: isDark ? Colors.white : Colors.black87,
                    fontWeight: FontWeight.bold,
                    fontSize: 19,
                  ),
                ),
                Text(
                  deletedFiles.isEmpty
                      ? 'Auto-deletes after 30 days'
                      : '${deletedFiles.length} ${deletedFiles.length == 1 ? 'item' : 'items'} · Auto-deletes in 30 days',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: isDark ? Colors.white54 : Colors.black45,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          body: snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData
              ? const SkeletonFilesList(itemCount: 6)
              : deletedFiles.isEmpty
                  ? _buildEmptyState()
                      .animate()
                      .fadeIn(duration: 350.ms)
                      .scale(begin: const Offset(0.95, 0.95), end: const Offset(1, 1))
                  : ListView(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
                      children: [
                        // Summary Banner
                        _buildSummaryCard(deletedFiles),
                        const SizedBox(height: 12),

                        // Structured Bulk Action Bar (Restore All / Empty Trash)
                        Row(
                          children: [
                            Expanded(
                              child: ScaleTap(
                                onTap: () => _restoreAllFiles(deletedFiles),
                                child: Container(
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF10B981).withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: const Color(0xFF10B981).withValues(alpha: 0.35),
                                    ),
                                  ),
                                  child: const Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(Icons.restore_rounded, color: Color(0xFF10B981), size: 18),
                                      SizedBox(width: 6),
                                      Text(
                                        'Restore All',
                                        style: TextStyle(
                                          color: Color(0xFF10B981),
                                          fontWeight: FontWeight.bold,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: ScaleTap(
                                onTap: () => _emptyTrash(deletedFiles),
                                child: Container(
                                  height: 44,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [Colors.red.shade500, Colors.red.shade700],
                                    ),
                                    borderRadius: BorderRadius.circular(14),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.red.withValues(alpha: 0.28),
                                        blurRadius: 10,
                                        offset: const Offset(0, 4),
                                      ),
                                    ],
                                  ),
                                  child: const Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(Icons.delete_forever_rounded, color: Colors.white, size: 18),
                                      SizedBox(width: 6),
                                      Text(
                                        'Empty Trash',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),

                        // Category Filter Chips
                        if (filterItems.length > 2) ...[
                          SizedBox(
                            height: 36,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              physics: const BouncingScrollPhysics(),
                              itemCount: filterItems.length,
                              separatorBuilder: (_, __) => const SizedBox(width: 8),
                              itemBuilder: (context, idx) {
                                final item = filterItems[idx];
                                final int filterId = item['id'] as int;
                                final bool isSelected = _selectedFilter == filterId;

                                return ScaleTap(
                                  onTap: () {
                                    setState(() {
                                      _selectedFilter = filterId;
                                    });
                                  },
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 200),
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: isSelected
                                          ? const Color(0xFFEF4444)
                                          : (isDark ? Colors.white.withOpacity(0.06) : Colors.black.withOpacity(0.04)),
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(
                                        color: isSelected
                                            ? const Color(0xFFEF4444)
                                            : (isDark ? Colors.white12 : Colors.black12),
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          item['icon'] as IconData,
                                          size: 14,
                                          color: isSelected
                                              ? Colors.white
                                              : (isDark ? Colors.white70 : Colors.black87),
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          '${item['label']} (${item['count']})',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                            color: isSelected
                                              ? Colors.white
                                              : (isDark ? Colors.white70 : Colors.black87),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],

                        // Category Sections
                        // 1. Photos
                        if (imageFiles.isNotEmpty && (_selectedFilter == 0 || _selectedFilter == 1))
                          _buildCategoryGroup(
                            title: 'Photos & Images',
                            count: imageFiles.length,
                            icon: Icons.photo_library_rounded,
                            color: const Color(0xFF3B82F6),
                            files: imageFiles,
                          ),

                        // 2. Videos
                        if (videoFiles.isNotEmpty && (_selectedFilter == 0 || _selectedFilter == 2))
                          _buildCategoryGroup(
                            title: 'Videos',
                            count: videoFiles.length,
                            icon: Icons.videocam_rounded,
                            color: const Color(0xFFEF4444),
                            files: videoFiles,
                          ),

                        // 3. Documents
                        if (docFiles.isNotEmpty && (_selectedFilter == 0 || _selectedFilter == 3))
                          _buildCategoryGroup(
                            title: 'Documents & Files',
                            count: docFiles.length,
                            icon: Icons.description_rounded,
                            color: const Color(0xFF10B981),
                            files: docFiles,
                          ),

                        // 4. Audio
                        if (musicFiles.isNotEmpty && (_selectedFilter == 0 || _selectedFilter == 4))
                          _buildCategoryGroup(
                            title: 'Audio & Music',
                            count: musicFiles.length,
                            icon: Icons.music_note_rounded,
                            color: const Color(0xFFF59E0B),
                            files: musicFiles,
                          ),
                      ],
                    ),
        );
      },
    );
  }

  // ── Category Group Section ────────────────────────────
  Widget _buildCategoryGroup({
    required String title,
    required int count,
    required IconData icon,
    required Color color,
    required List<FileModel> files,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8.0),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, color: color, size: 15),
              ),
              const SizedBox(width: 8),
              Text(
                title,
                style: TextStyle(
                  color: isDark ? Colors.white : Colors.black87,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  letterSpacing: 0.3,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    color: color,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
        ...files.map((f) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _buildFileCard(f),
            )),
        const SizedBox(height: 12),
      ],
    );
  }

  // ── Summary Info Card ─────────────────────────────────
  Widget _buildSummaryCard(List<FileModel> files) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final totalSize = files.fold<int>(
      0,
      (sum, f) => sum + _parseSizeString(f.size),
    );
    final sizeStr = totalSize > 1024 * 1024
        ? '${(totalSize / (1024 * 1024)).toStringAsFixed(1)} MB'
        : '${(totalSize / 1024).toStringAsFixed(1)} KB';

    final urgentCount = files.where((f) {
      final dDate = f.deletedAt ?? f.dateAdded;
      final dInTrash = DateTime.now().difference(dDate).inDays;
      return (30 - dInTrash) <= 3;
    }).length;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.red.shade900.withValues(alpha: isDark ? 0.35 : 0.14),
            Colors.red.shade800.withValues(alpha: isDark ? 0.14 : 0.05),
          ],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.red.withValues(alpha: 0.22)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.red.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.delete_sweep_rounded,
                  color: Colors.redAccent,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Trash Storage',
                      style: TextStyle(
                        color: isDark ? Colors.white60 : Colors.black54,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${files.length} ${files.length == 1 ? 'item' : 'items'} · $sizeStr',
                      style: TextStyle(
                        color: isDark ? Colors.white : Colors.black87,
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.orange.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.orange.withValues(alpha: 0.32)),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.timer_outlined, color: Colors.orange, size: 13),
                    SizedBox(width: 4),
                    Text(
                      '30-Day Purge',
                      style: TextStyle(
                        color: Colors.orange,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (urgentCount > 0) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.redAccent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.warning_amber_rounded, size: 14, color: Color(0xFFF87171)),
                  const SizedBox(width: 6),
                  Text(
                    '$urgentCount ${urgentCount == 1 ? "item" : "items"} expiring in ≤ 3 days',
                    style: const TextStyle(
                      color: Color(0xFFF87171),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ── File Card with Restore & Permanent Delete Actions ──
  Widget _buildFileCard(FileModel file) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isImage = file.type == FileType.image;
    final isVideo = file.type == FileType.video;
    final deletedDate = file.deletedAt ?? file.dateAdded;
    final daysInTrash = DateTime.now().difference(deletedDate).inDays;
    final daysLeft = (30 - daysInTrash).clamp(0, 30);
    final lifecycleProgress = (daysLeft / 30.0).clamp(0.0, 1.0);

    final (urgencyColor, urgencyBg, urgencyBorder, urgencyIcon, urgencyLabel) = () {
      if (daysLeft <= 0) {
        return (
          const Color(0xFFEF4444),
          const Color(0xFFEF4444).withValues(alpha: 0.16),
          const Color(0xFFEF4444).withValues(alpha: 0.40),
          Icons.warning_rounded,
          'Expires Today',
        );
      } else if (daysLeft <= 3) {
        return (
          const Color(0xFFF43F5E),
          const Color(0xFFF43F5E).withValues(alpha: 0.15),
          const Color(0xFFF43F5E).withValues(alpha: 0.35),
          Icons.warning_amber_rounded,
          '$daysLeft ${daysLeft == 1 ? "day" : "days"} left!',
        );
      } else if (daysLeft <= 7) {
        return (
          const Color(0xFFF59E0B),
          const Color(0xFFF59E0B).withValues(alpha: 0.14),
          const Color(0xFFF59E0B).withValues(alpha: 0.30),
          Icons.hourglass_bottom_rounded,
          '$daysLeft days left',
        );
      } else {
        return (
          const Color(0xFF0D9488),
          const Color(0xFF0D9488).withValues(alpha: 0.12),
          const Color(0xFF0D9488).withValues(alpha: 0.28),
          Icons.access_time_rounded,
          '$daysLeft days left',
        );
      }
    }();

    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: (isDark ? Colors.white : Colors.black87).withOpacity(0.07),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: IntrinsicHeight(
        child: Row(
          children: [
            // Thumbnail / Icon
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 10, 0, 10),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  width: 60,
                  height: 60,
                  child: isImage
                      ? (file.localFile != null
                          ? Image.file(file.localFile!, fit: BoxFit.cover)
                          : FutureBuilder<String>(
                              key: ValueKey(file.path),
                              future: file.path.isNotEmpty && !file.path.startsWith('http')
                                  ? _getCachedUrl(file.path)
                                  : Future.value(file.downloadUrl ?? file.path),
                              builder: (_, snap) {
                                if (snap.hasData && snap.data!.isNotEmpty) {
                                  return CachedNetworkImage(
                                    imageUrl: snap.data!,
                                    cacheKey: file.path.isNotEmpty ? file.path : file.id,
                                    fit: BoxFit.cover,
                                    memCacheWidth: 200,
                                    placeholder: (_, __) => const ShimmerImagePlaceholder(
                                      borderRadius: 0,
                                      icon: Icons.delete_outline_rounded,
                                    ),
                                    errorWidget: (_, __, ___) => _fileIconPlaceholder(file.type),
                                  );
                                }
                                return const ShimmerImagePlaceholder(
                                  borderRadius: 0,
                                  icon: Icons.delete_outline_rounded,
                                );
                              },
                            ))
                      : isVideo
                          ? FutureBuilder<String>(
                              future: file.path.isNotEmpty && !file.path.startsWith('http')
                                  ? _getCachedUrl(file.path)
                                  : Future.value(file.downloadUrl ?? file.path),
                              builder: (_, urlSnap) {
                                final effectiveUrl = urlSnap.data ?? '';
                                if (effectiveUrl.isEmpty) {
                                  return _fileIconPlaceholder(file.type);
                                }
                                return FutureBuilder<String?>(
                                  future: VideoThumbnailService.instance.getThumbnail(
                                    url: effectiveUrl,
                                    cacheKey: file.path,
                                  ),
                                  builder: (_, snap) {
                                    if (snap.hasData && snap.data != null) {
                                      return Stack(
                                        alignment: Alignment.center,
                                        children: [
                                          Image.file(File(snap.data!), fit: BoxFit.cover, width: 60, height: 60),
                                          Container(
                                            width: 22,
                                            height: 22,
                                            decoration: const BoxDecoration(
                                              color: Colors.black54,
                                              shape: BoxShape.circle,
                                            ),
                                            child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 14),
                                          ),
                                        ],
                                      );
                                    }
                                    return _fileIconPlaceholder(file.type);
                                  },
                                );
                              },
                            )
                          : _fileIconPlaceholder(file.type),
                ),
              ),
            ),

            // Details
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      file.name,
                      style: TextStyle(
                        color: isDark ? Colors.white : Colors.black87,
                        fontWeight: FontWeight.w600,
                        fontSize: 13.5,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        Text(
                          file.size,
                          style: TextStyle(
                            color: isDark ? Colors.white54 : Colors.black45,
                            fontSize: 11,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                          decoration: BoxDecoration(
                            color: urgencyBg,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: urgencyBorder),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                urgencyIcon,
                                color: urgencyColor,
                                size: 10.5,
                              ),
                              const SizedBox(width: 3.5),
                              Text(
                                urgencyLabel,
                                style: TextStyle(
                                  color: urgencyColor,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 0.2,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(2),
                      child: SizedBox(
                        height: 2.5,
                        child: LinearProgressIndicator(
                          value: lifecycleProgress,
                          backgroundColor: isDark ? Colors.white12 : Colors.black12,
                          valueColor: AlwaysStoppedAnimation<Color>(urgencyColor),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Actions: Restore & Permanent Delete
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Restore Button
                  ScaleTap(
                    onTap: () => _restoreFile(file),
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981).withOpacity(0.12),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: const Color(0xFF10B981).withOpacity(0.25),
                        ),
                      ),
                      child: const Icon(
                        Icons.restore_rounded,
                        color: Color(0xFF10B981),
                        size: 18,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),

                  // Permanent Delete Button
                  ScaleTap(
                    onTap: () => _deletePermanently(file),
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.red.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: Colors.red.withOpacity(0.25),
                        ),
                      ),
                      child: const Icon(
                        Icons.delete_forever_rounded,
                        color: Colors.redAccent,
                        size: 18,
                      ),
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

  Widget _fileIconPlaceholder(FileType type) {
    final (icon, color) = switch (type) {
      FileType.image    => (Icons.image_rounded, const Color(0xFF3B82F6)),
      FileType.music    => (Icons.music_note_rounded, const Color(0xFFF59E0B)),
      FileType.video    => (Icons.videocam_rounded, const Color(0xFFEF4444)),
      FileType.document => (Icons.description_rounded, const Color(0xFF10B981)),
    };

    return Container(
      color: color.withOpacity(0.12),
      child: Center(
        child: Icon(icon, color: color, size: 26),
      ),
    );
  }

  // ── Empty State ───────────────────────────────────────
  Widget _buildEmptyState() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: (isDark ? Colors.white : Colors.black87).withOpacity(0.04),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.delete_outline_rounded,
              size: 64,
              color: (isDark ? Colors.white24 : Colors.black12),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Trash is Empty',
            style: TextStyle(
              color: isDark ? Colors.white : Colors.black87,
              fontWeight: FontWeight.bold,
              fontSize: 20,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'No deleted files found in your vault',
            style: TextStyle(
              color: isDark ? Colors.white38 : Colors.black38,
              fontSize: 13.5,
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: const Color(0xFF10B981).withOpacity(0.1),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFF10B981).withOpacity(0.2)),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.check_circle_outline_rounded,
                  color: Color(0xFF10B981),
                  size: 15,
                ),
                SizedBox(width: 6),
                Text(
                  'All files are safe & secure',
                  style: TextStyle(
                    color: Color(0xFF10B981),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
