import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:personalcloud/widgets/enhanced_dialogs.dart';
import 'package:personalcloud/widgets/skeleton_loader.dart';
import 'package:personalcloud/models/category_model.dart';
import 'package:personalcloud/models/file_model.dart';
import 'package:personalcloud/services/auth_service.dart';
import 'package:personalcloud/services/firestore_service.dart';
import 'package:personalcloud/services/r2_service.dart';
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

  // ── Restore ──────────────────────────────────────────
  Future<void> _restoreFile(FileModel file) async {
    final user = _authService.currentUser;
    if (user == null) return;
    try {
      await _firestoreService.restoreFile(user.uid, file.id);
      if (mounted) {
        _showSnack(
          widget.hiddenOnly ? 'File restored to Hidden Folder ✓' : 'File restored ✓',
          isError: false,
        );
      }
    } catch (e) {
      if (mounted) _showSnack('Error restoring: $e', isError: true);
    }
  }

  // ── Permanent delete ──────────────────────────────────
  Future<void> _deletePermanently(FileModel file) async {
    final user = _authService.currentUser;
    if (user == null) return;

    final confirm = await _showPermanentDeleteDialog(file.name);
    if (confirm != true) return;

    if (!mounted) return;
    _showLoadingDialog('Deleting permanently…');

    try {
      if (file.path.isNotEmpty) await _r2Service.deleteFile(file.path);
      await _firestoreService.deleteFile(user.uid, file.id);
      final bytes = _parseSizeString(file.size);
      if (bytes > 0) {
        await _firestoreService.updateUsedStorage(user.uid, -bytes);
      }
      if (mounted) {
        Navigator.pop(context); // dismiss loading
        _showSnack('Deleted permanently', isError: false);
      }
    } catch (e) {
      if (mounted) {
        Navigator.pop(context);
        _showSnack('Error: $e', isError: true);
      }
    }
  }

  // ── Empty trash ───────────────────────────────────────
  Future<void> _emptyTrash(List<FileModel> files) async {
    final user = _authService.currentUser;
    if (user == null) return;

    final confirm = await showDialog<bool>(
      context: context,
      barrierColor: Colors.black87,
      builder: (_) => Dialog(
        backgroundColor: Colors.transparent,
        child: Container(
          constraints: BoxConstraints(maxWidth: 340),
          padding: EdgeInsets.all(28),
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.08)),
            boxShadow: [
              BoxShadow(
                color: Colors.red.withValues(alpha: 0.2),
                blurRadius: 30,
                offset: Offset(0, 16),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: EdgeInsets.all(16),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [Colors.red.shade400, Colors.red.shade700],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.red.withValues(alpha: 0.4),
                      blurRadius: 20,
                      offset: Offset(0, 8),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.delete_forever_rounded,
                  color: Colors.white,
                  size: 32,
                ),
              ),
              SizedBox(height: 20),
              Text(
                'Empty Trash?',
                style: TextStyle(
                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                  fontWeight: FontWeight.bold,
                  fontSize: 20,
                ),
              ),
              SizedBox(height: 10),
              Text(
                'All ${files.length} items will be permanently deleted. This cannot be undone.',
                style: TextStyle(
                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Colors.black45),
                  fontSize: 13,
                  height: 1.5,
                ),
                textAlign: TextAlign.center,
              ),
              SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () => Navigator.pop(context, false),
                      child: Container(
                        padding: EdgeInsets.symmetric(vertical: 14),
                        decoration: BoxDecoration(
                          color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.07),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.1),
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          'Cancel',
                          style: TextStyle(
                            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : Colors.black54),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    child: GestureDetector(
                      onTap: () => Navigator.pop(context, true),
                      child: Container(
                        padding: EdgeInsets.symmetric(vertical: 14),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [Colors.red.shade500, Colors.red.shade700],
                          ),
                          borderRadius: BorderRadius.circular(14),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.red.withValues(alpha: 0.4),
                              blurRadius: 10,
                              offset: Offset(0, 4),
                            ),
                          ],
                        ),
                        alignment: Alignment.center,
                        child: const Text(
                          'Empty Trash',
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
      ),
    );

    if (confirm != true || !mounted) return;

    _showLoadingDialog('Emptying Trash…');
    try {
      for (final file in files) {
        if (file.path.isNotEmpty) {
          try {
            await _r2Service.deleteFile(file.path);
          } catch (_) {}
        }
        await _firestoreService.deleteFile(user.uid, file.id);
        final bytes = _parseSizeString(file.size);
        if (bytes > 0) {
          await _firestoreService.updateUsedStorage(user.uid, -bytes);
        }
      }
      if (mounted) {
        Navigator.pop(context);
        _showSnack('Trash emptied ✓', isError: false);
      }
    } catch (e) {
      if (mounted) {
        Navigator.pop(context);
        _showSnack('Error: $e', isError: true);
      }
    }
  }

  Future<bool?> _showPermanentDeleteDialog(String fileName) {
    return showDialog<bool>(
      context: context,
      barrierColor: Colors.black87,
      builder: (_) => Dialog(
        backgroundColor: Colors.transparent,
        child: Container(
          constraints: BoxConstraints(maxWidth: 340),
          padding: EdgeInsets.all(28),
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.08)),
            boxShadow: [
              BoxShadow(
                color: Colors.red.withValues(alpha: 0.2),
                blurRadius: 30,
                offset: Offset(0, 16),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Icon
              Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    width: 80,
                    height: 80,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.red.withValues(alpha: 0.12),
                    ),
                  ),
                  Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        colors: [Colors.red.shade400, Colors.red.shade700],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.red.withValues(alpha: 0.45),
                          blurRadius: 18,
                          offset: Offset(0, 8),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.delete_forever_rounded,
                      color: Colors.white,
                      size: 28,
                    ),
                  ),
                ],
              ),
              SizedBox(height: 20),
              Text(
                'Delete Forever?',
                style: TextStyle(
                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                  fontWeight: FontWeight.bold,
                  fontSize: 20,
                ),
              ),
              SizedBox(height: 10),
              Text(
                '"$fileName" will be permanently removed from cloud storage. This action cannot be undone.',
                style: TextStyle(
                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Colors.black45),
                  fontSize: 13,
                  height: 1.5,
                ),
                textAlign: TextAlign.center,
              ),
              SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () => Navigator.pop(context, false),
                      child: Container(
                        padding: EdgeInsets.symmetric(vertical: 14),
                        decoration: BoxDecoration(
                          color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.07),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.1),
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          'Cancel',
                          style: TextStyle(
                            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : Colors.black54),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    child: GestureDetector(
                      onTap: () => Navigator.pop(context, true),
                      child: Container(
                        padding: EdgeInsets.symmetric(vertical: 14),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [Colors.red.shade500, Colors.red.shade700],
                          ),
                          borderRadius: BorderRadius.circular(14),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.red.withValues(alpha: 0.4),
                              blurRadius: 10,
                              offset: Offset(0, 4),
                            ),
                          ],
                        ),
                        alignment: Alignment.center,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(
                              Icons.delete_rounded,
                              color: Colors.white,
                              size: 16,
                            ),
                            SizedBox(width: 6),
                            const Text(
                              'Delete',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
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
              padding: EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.75),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white12 : Colors.black12)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(color: Colors.redAccent),
                  SizedBox(height: 16),
                  Text(
                    message,
                    style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87), fontSize: 14),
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

  // ── Build ────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final user = _authService.currentUser;
    if (user == null) {
      return Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return StreamBuilder<List<FileModel>>(
      stream: _firestoreService.getFiles(user.uid),
      builder: (context, snapshot) {
        final deletedFiles = (snapshot.data ?? []).where((file) {
          if (!file.isDeleted) return false;
          // Hidden-only trash: only show hidden files for this category
          if (widget.hiddenOnly) {
            return file.isHidden &&
                (widget.categoryId == null ||
                    file.categoryId == widget.categoryId);
          }
          // Normal category trash: only non-hidden files
          if (widget.categoryId != null &&
              file.categoryId == widget.categoryId) {
            return !file.isHidden;
          }
          if (file.categoryId == null && widget.categoryType != null) {
            return !file.isHidden &&
                file.type ==
                    _mapCategoryTypeToFileType(widget.categoryType!);
          }
          if (widget.categoryId == null && widget.categoryType == null) {
            return false;
          }
          return false;
        }).toList();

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
                  color: (Theme.of(context).brightness == Brightness.dark
                      ? Colors.white10
                      : Colors.black12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.arrow_back_ios_new_rounded,
                  color: (Theme.of(context).brightness == Brightness.dark
                      ? Colors.white
                      : Colors.black87),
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
                          : 'Trash'),
                  style: TextStyle(
                    color: (Theme.of(context).brightness == Brightness.dark
                        ? Colors.white
                        : Colors.black87),
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                  ),
                ),
                if (deletedFiles.isNotEmpty)
                  Text(
                    '${deletedFiles.length} item${deletedFiles.length == 1 ? '' : 's'}',
                    style: TextStyle(
                      color: (Theme.of(context).brightness == Brightness.dark
                          ? Colors.white54
                          : Colors.black45),
                      fontSize: 11,
                    ),
                  ),
              ],
            ),
            actions: [
              if (deletedFiles.isNotEmpty)
                GestureDetector(
                  onTap: () => _emptyTrash(deletedFiles),
                  child: Container(
                    margin: const EdgeInsets.only(
                      right: 16,
                      top: 10,
                      bottom: 10,
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [Colors.red.shade500, Colors.red.shade700],
                      ),
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.red.withValues(alpha: 0.35),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.delete_forever_rounded,
                          color: (Theme.of(context).brightness == Brightness.dark
                              ? Colors.white
                              : Colors.black87),
                          size: 16,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Empty',
                          style: TextStyle(
                            color: (Theme.of(context).brightness == Brightness.dark
                                ? Colors.white
                                : Colors.black87),
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          body: snapshot.connectionState == ConnectionState.waiting &&
                  !snapshot.hasData
              ? const SkeletonFilesList(itemCount: 6)
              : deletedFiles.isEmpty
                  ? _buildEmptyState().animate().fadeIn(duration: 400.ms).scale(begin: const Offset(0.9, 0.9), end: const Offset(1, 1))
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                      children: [
                        _buildSummaryCard(deletedFiles).animate().fadeIn(delay: 100.ms).slideY(begin: 0.1, end: 0),
                        const SizedBox(height: 12),
                        ...deletedFiles.asMap().entries.map(
                          (entry) => Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: _buildFileCard(entry.value)
                                .animate()
                                .fadeIn(delay: Duration(milliseconds: 40 * entry.key))
                                .slideX(begin: 0.08, end: 0),
                          ),
                        ),
                      ],
                    ),
        );
      },
    );
  }

  // ── Summary info card ──────────────────────────────────
  Widget _buildSummaryCard(List<FileModel> files) {
    final totalSize = files.fold<int>(
      0,
      (sum, f) => sum + _parseSizeString(f.size),
    );
    final sizeStr = totalSize > 1024 * 1024
        ? '${(totalSize / (1024 * 1024)).toStringAsFixed(1)} MB'
        : '${(totalSize / 1024).toStringAsFixed(1)} KB';

    return Container(
      margin: EdgeInsets.only(bottom: 16),
      padding: EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.red.shade900.withValues(alpha: 0.5),
            Colors.red.shade800.withValues(alpha: 0.2),
          ],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.red.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: [
          Container(
            padding: EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.red.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              Icons.delete_sweep_rounded,
              color: Colors.redAccent,
              size: 26,
            ),
          ),
          SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Items in Trash',
                  style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : Colors.black54), fontSize: 12),
                ),
                SizedBox(height: 4),
                Text(
                  '${files.length} files • $sizeStr',
                  style: TextStyle(
                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.orange.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.orange.withValues(alpha: 0.25)),
            ),
            child: Text(
              '30 days',
              style: TextStyle(color: Colors.orange, fontSize: 11),
            ),
          ),
        ],
      ),
    );
  }

  // ── File card ─────────────────────────────────────────
  Widget _buildFileCard(FileModel file) {
    final isImage = file.type == FileType.image;
    final deletedDate = file.deletedAt ?? file.dateAdded;
    final daysInTrash = DateTime.now().difference(deletedDate).inDays;
    final daysLeft = (30 - daysInTrash).clamp(0, 30);

    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.07)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.3),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: IntrinsicHeight(
        child: Row(
          children: [
            // Thumbnail / icon
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 0, 10),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  width: 68,
                  height: 68,
                  child: isImage && file.path.isNotEmpty
                      ? FutureBuilder<String>(
                          key: ValueKey(file.path),
                          future: _getCachedUrl(file.path),
                          builder: (_, snap) {
                            if (snap.hasData) {
                              return CachedNetworkImage(
                                imageUrl: snap.data!,
                                cacheKey: file.path,
                                fit: BoxFit.cover,
                                memCacheWidth: 200,
                                placeholder: (_, _) => const ShimmerImagePlaceholder(
                                  borderRadius: 0,
                                  icon: Icons.delete_outline_rounded,
                                ),
                                errorWidget: (_, _, _) =>
                                    _fileIconPlaceholder(file.type),
                              );
                            }
                            return const ShimmerImagePlaceholder(
                              borderRadius: 0,
                              icon: Icons.delete_outline_rounded,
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
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      file.name,
                      style: TextStyle(
                        color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                        decoration: TextDecoration.lineThrough,
                        decorationColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white30 : Colors.black26),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 5),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.data_usage_rounded,
                              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white38 : Colors.black38),
                              size: 12,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              file.size,
                              style: TextStyle(
                                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white38 : Colors.black38),
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.red.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: Colors.red.withOpacity(0.25)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.timer_outlined,
                                color: Colors.redAccent,
                                size: 10,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                '$daysLeft d left',
                                style: const TextStyle(
                                  color: Colors.redAccent,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            // Action buttons
            Column(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                // Restore
                GestureDetector(
                  onTap: () => _restoreFile(file),
                  child: Container(
                    margin: EdgeInsets.only(right: 12),
                    padding: EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: Colors.green.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: Colors.green.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Icon(
                      Icons.restore_rounded,
                      color: Colors.greenAccent,
                      size: 18,
                    ),
                  ),
                ),
                // Delete forever
                GestureDetector(
                  onTap: () => _deletePermanently(file),
                  child: Container(
                    margin: EdgeInsets.only(right: 12),
                    padding: EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: Colors.red.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: Colors.red.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Icon(
                      Icons.delete_forever_rounded,
                      color: Colors.redAccent,
                      size: 18,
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

  Widget _fileIconPlaceholder(FileType type) {
    final (icon, color) = switch (type) {
      FileType.image    => (Icons.image_rounded, Colors.blue),
      FileType.music    => (Icons.music_note_rounded, Colors.purple),
      FileType.video    => (Icons.videocam_rounded, Color(0xFF1976D2)),
      FileType.document => (Icons.description_rounded, Colors.orange),
    };

    return Container(
      color: color.withValues(alpha: 0.1),
      child: Center(
        child: Icon(icon, color: color.withValues(alpha: 0.6), size: 28),
      ),
    );
  }

  // ── Empty state ───────────────────────────────────────
  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.05),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.delete_outline_rounded,
              size: 64,
              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white24 : Colors.black12),
            ),
          ),
          SizedBox(height: 24),
          Text(
            'Trash is Empty',
            style: TextStyle(
              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
              fontWeight: FontWeight.bold,
              fontSize: 20,
            ),
          ),
          SizedBox(height: 10),
          Text(
            'Deleted files will appear here',
            style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white38 : Colors.black38), fontSize: 14),
          ),
          SizedBox(height: 8),
          Container(
            padding: EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: Colors.green.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.green.withValues(alpha: 0.2)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.check_circle_outline,
                  color: Colors.greenAccent,
                  size: 14,
                ),
                SizedBox(width: 6),
                Text(
                  'All files are safe',
                  style: TextStyle(color: Colors.greenAccent, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
