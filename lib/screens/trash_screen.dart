import 'package:flutter/material.dart';
import 'package:personalcloud/models/category_model.dart';
import 'package:personalcloud/models/file_model.dart';
import 'package:personalcloud/services/auth_service.dart';
import 'package:personalcloud/services/firestore_service.dart';
import 'package:personalcloud/services/r2_service.dart';

class TrashScreen extends StatefulWidget {
  final String? categoryId;
  final String? categoryName;
  final CategoryType? categoryType;

  const TrashScreen({
    super.key,
    this.categoryId,
    this.categoryName,
    this.categoryType,
  });

  @override
  State<TrashScreen> createState() => _TrashScreenState();
}

class _TrashScreenState extends State<TrashScreen> {
  final FirestoreService _firestoreService = FirestoreService();
  final AuthService _authService = AuthService();
  final CloudflareR2Service _r2Service = CloudflareR2Service();

  Future<void> _restoreFile(FileModel file) async {
    final user = _authService.currentUser;
    if (user == null) return;

    try {
      // Restore by setting isDeleted to false
      await _firestoreService.restoreFile(user.uid, file.id);
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('File Restored')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error restoring file: $e')));
      }
    }
  }

  Future<void> _deletePermanently(FileModel file) async {
    final user = _authService.currentUser;
    if (user == null) return;

    // Show Confirmation Dialog
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Permanently?'),
        content: const Text(
          'This action cannot be undone. The file will be deleted from cloud storage forever.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Delete Forever'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    // Show Loading
    if (mounted) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const Center(child: CircularProgressIndicator()),
      );
    }

    try {
      // 1. Delete from R2 (using the stored object name in .path)
      if (file.path.isNotEmpty) {
        await _r2Service.deleteFile(file.path);
      }

      // 2. Delete from Firestore
      await _firestoreService.deleteFile(user.uid, file.id);

      // 3. Update storage usage (decrement)
      int bytes = _parseSizeString(file.size);
      if (bytes > 0) {
        await _firestoreService.updateUsedStorage(user.uid, -bytes);
      }

      if (mounted) {
        Navigator.pop(context); // Pop Loading
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('File Permanently Deleted')),
        );
      }
    } catch (e) {
      if (mounted) {
        Navigator.pop(context); // Pop Loading
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error deleting file: $e')));
      }
    }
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
      case CategoryType.document:
        return FileType.document;
      case CategoryType.password:
      case CategoryType.contact:
        // These types don't map to standard files, but returning document as fallback
        return FileType.document;
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = _authService.currentUser;
    if (user == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FC),
      appBar: AppBar(
        title: Text(
          widget.categoryName != null
              ? '${widget.categoryName} Trash'
              : 'Trash',
          style: const TextStyle(
            color: Colors.black87,
            fontWeight: FontWeight.bold,
          ),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, color: Colors.black87),
          onPressed: () => Navigator.pop(context),
        ),
        elevation: 0,
        backgroundColor: Colors.transparent,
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

          // Filter deleted files, optionally by category
          final deletedFiles = (snapshot.data ?? []).where((file) {
            if (!file.isDeleted) return false;

            // 1. If explicit category ID match, show it.
            if (widget.categoryId != null &&
                file.categoryId == widget.categoryId) {
              return true;
            }

            // 2. Legacy fallback: If file has NO category ID, filter by type
            if (file.categoryId == null && widget.categoryType != null) {
              return file.type ==
                  _mapCategoryTypeToFileType(widget.categoryType!);
            }

            // 3. If no specific category context (global trash?), show all (or none depending on strictness)
            // Currently TrashScreen is always opened with context.
            if (widget.categoryId == null && widget.categoryType == null) {
              // If specific rules aren't set, might show all, but user requested isolation
              return false;
            }

            return false;
          }).toList();

          if (deletedFiles.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.delete_outline,
                    size: 64,
                    color: Colors.red.withOpacity(0.5),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'No Items in Trash',
                    style: TextStyle(
                      fontSize: 18,
                      color: Colors.grey,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Items you delete will appear here',
                    style: TextStyle(color: Colors.grey),
                  ),
                ],
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: deletedFiles.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (context, index) {
              final file = deletedFiles[index];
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
                  leading: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.grey.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(_getFileIcon(file.type), color: Colors.grey),
                  ),
                  title: Text(
                    file.name,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      decoration: TextDecoration.lineThrough,
                      color: Colors.grey,
                    ),
                  ),
                  subtitle: Text(file.size),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Restore',
                        icon: const Icon(Icons.restore, color: Colors.green),
                        onPressed: () => _restoreFile(file),
                      ),
                      IconButton(
                        tooltip: 'Delete Forever',
                        icon: const Icon(
                          Icons.delete_forever,
                          color: Colors.red,
                        ),
                        onPressed: () => _deletePermanently(file),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  IconData _getFileIcon(FileType type) {
    switch (type) {
      case FileType.image:
        return Icons.image;
      case FileType.music:
        return Icons.music_note;
      case FileType.document:
        return Icons.description;
    }
  }
}
