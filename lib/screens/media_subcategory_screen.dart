

import 'package:flutter/material.dart';
import 'package:personalcloud/models/category_model.dart';
import 'package:personalcloud/models/file_model.dart';
import 'package:personalcloud/services/auth_service.dart';
import 'package:personalcloud/services/firestore_service.dart';
import 'package:personalcloud/services/r2_service.dart';
import 'package:personalcloud/screens/category_detail_screen.dart';
import 'package:personalcloud/screens/category_forgot_password_screen.dart';
import 'package:personalcloud/widgets/enhanced_dialogs.dart';
import 'package:cached_network_image/cached_network_image.dart';

/// A model representing a subcategory tile shown on the landing page.
class _SubcategoryItem {
  final String key; // 'normal', 'important', or custom key
  final String title;
  final IconData icon;
  final Color color;
  final bool isBuiltIn; // built-in ones cannot be deleted

  const _SubcategoryItem({
    required this.key,
    required this.title,
    required this.icon,
    required this.color,
    this.isBuiltIn = false,
  });
}

class MediaSubcategoryScreen extends StatefulWidget {
  final CategoryModel category;
  /// All categories list so we can find the paired "Important" category
  final List<CategoryModel> allCategories;

  const MediaSubcategoryScreen({
    super.key,
    required this.category,
    required this.allCategories,
  });

  @override
  State<MediaSubcategoryScreen> createState() => _MediaSubcategoryScreenState();
}

class _MediaSubcategoryScreenState extends State<MediaSubcategoryScreen> {
  final FirestoreService _firestoreService = FirestoreService();
  final AuthService _authService = AuthService();
  final CloudflareR2Service _r2Service = CloudflareR2Service();

  /// Custom subcategory keys added by the user (stored in category.customSubcategories)
  List<String> _customSubcategories = [];

  @override
  void initState() {
    super.initState();
    _loadCustomSubcategories();
  }

  void _loadCustomSubcategories() {
    final custom = widget.category.customSubcategories ?? [];
    setState(() {
      _customSubcategories = List<String>.from(custom);
    });
  }

  CategoryModel? get _importantCategory {
    final title = widget.category.title.toLowerCase();
    if (title != 'images' && title != 'documents') return null;

    final isImage = widget.category.type == CategoryType.image;
    final keyword = isImage ? 'Important Images' : 'Important Documents';
    try {
      return widget.allCategories.firstWhere(
        (c) => c.title.toLowerCase() == keyword.toLowerCase() && c.type == widget.category.type,
      );
    } catch (_) {
      return null;
    }
  }

  List<_SubcategoryItem> get _subcategoryItems {
    final isImage = widget.category.type == CategoryType.image;
    final catName = widget.category.title;
    return [
      _SubcategoryItem(
        key: 'normal',
        title: 'Normal $catName',
        icon: isImage ? Icons.photo_library_rounded : Icons.folder_open_rounded,
        color: widget.category.color,
        isBuiltIn: true,
      ),
      _SubcategoryItem(
        key: 'important',
        title: 'Important $catName',
        icon: isImage ? Icons.star_rounded : Icons.folder_special_rounded,
        color: Colors.amber,
        isBuiltIn: true,
      ),
      ..._customSubcategories.map(
        (name) => _SubcategoryItem(
          key: 'custom_$name',
          title: name,
          icon: isImage ? Icons.photo_album_rounded : Icons.snippet_folder_rounded,
          color: Colors.deepPurpleAccent,
        ),
      ),
    ];
  }

  Future<void> _addCustomSubcategory() async {
    final name = await EnhancedDialog.showFileNameDialog(
      context: context,
      defaultName: '',
      title: 'New Subcategory',
      hint: 'Enter subcategory name',
    );

    if (name == null || name.trim().isEmpty) return;
    final trimmed = name.trim();

    // Avoid duplicates
    if (_customSubcategories.any(
      (s) => s.toLowerCase() == trimmed.toLowerCase(),
    )) {
      if (mounted) {
        EnhancedDialog.showErrorSnackbar(context, 'Subcategory already exists');
      }
      return;
    }

    final user = _authService.currentUser;
    if (user == null) return;

    final updatedList = [..._customSubcategories, trimmed];
    final updatedCategory = CategoryModel(
      id: widget.category.id,
      title: widget.category.title,
      iconName: widget.category.iconName,
      color: widget.category.color,
      subtitle: widget.category.subtitle,
      type: widget.category.type,
      password: widget.category.password,
      hasHiddenFolder: widget.category.hasHiddenFolder,
      hiddenFolderPassword: widget.category.hiddenFolderPassword,
      customSubcategories: updatedList,
    );

    try {
      await _firestoreService.updateCategory(user.uid, updatedCategory);
      setState(() {
        _customSubcategories = updatedList;
      });
      if (mounted) {
        EnhancedDialog.showSuccessSnackbar(context, 'Subcategory added');
      }
    } catch (e) {
      if (mounted) {
        EnhancedDialog.showErrorSnackbar(context, 'Error: $e');
      }
    }
  }

  Future<void> _deleteCustomSubcategory(String name) async {
    final confirmed = await EnhancedDialog.showDeleteConfirmation(
      context: context,
      title: 'Delete Subcategory?',
      message: 'This will only delete the subcategory label. Files inside will still exist.',
      confirmText: 'Delete',
      cancelText: 'Cancel',
    );

    if (confirmed != true) return;

    final user = _authService.currentUser;
    if (user == null) return;

    final updatedList = _customSubcategories.where((s) => s != name).toList();
    final updatedCategory = CategoryModel(
      id: widget.category.id,
      title: widget.category.title,
      iconName: widget.category.iconName,
      color: widget.category.color,
      subtitle: widget.category.subtitle,
      type: widget.category.type,
      password: widget.category.password,
      hasHiddenFolder: widget.category.hasHiddenFolder,
      hiddenFolderPassword: widget.category.hiddenFolderPassword,
      customSubcategories: updatedList,
    );

    try {
      await _firestoreService.updateCategory(user.uid, updatedCategory);
      setState(() {
        _customSubcategories = updatedList;
      });
      if (mounted) {
        EnhancedDialog.showSuccessSnackbar(context, 'Subcategory removed');
      }
    } catch (e) {
      if (mounted) {
        EnhancedDialog.showErrorSnackbar(context, 'Error: $e');
      }
    }
  }

  void _openSubcategory(_SubcategoryItem item) {
    if (item.key == 'important') {
      // Navigate to the "Important" paired category
      final importantCat = _importantCategory;
      if (importantCat != null) {
        _handleImportantCategoryTap(importantCat);
      } else {
        // Fallback: open current category filtered to important
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => CategoryDetailScreen(
              category: widget.category,
              subcategoryFilter: 'important',
            ),
          ),
        );
      }
    } else {
      final subcategoryFilter = item.key == 'normal'
          ? 'normal'
          : item.key; // 'custom_XYZ'
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => CategoryDetailScreen(
            category: widget.category,
            subcategoryFilter: subcategoryFilter,
          ),
        ),
      );
    }
  }

  void _handleImportantCategoryTap(CategoryModel importantCat) {
    if (importantCat.password != null && importantCat.password!.isNotEmpty) {
      _showPasswordDialog(importantCat);
    } else {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => CategoryDetailScreen(category: importantCat),
        ),
      );
    }
  }

  void _showPasswordDialog(CategoryModel category) async {
    final password = await EnhancedDialog.showPasswordDialog(
      context: context,
      title: category.title,
      subtitle: 'Enter PIN to unlock this category',
      showForgotPassword: true,
      onForgotPassword: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => CategoryForgotPasswordScreen(category: category),
          ),
        );
      },
    );

    if (password != null) {
      if (password == category.password) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => CategoryDetailScreen(category: category),
          ),
        );
      } else {
        if (mounted) EnhancedDialog.showErrorSnackbar(context, 'Incorrect PIN');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = _authService.currentUser;
    if (user == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final isImage = widget.category.type == CategoryType.image;
    final accentColor = widget.category.color;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          widget.category.title,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          // Add subcategory button
          IconButton(
            icon: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: accentColor.withOpacity(0.15),
                shape: BoxShape.circle,
                border: Border.all(color: accentColor.withOpacity(0.4)),
              ),
              child: Icon(Icons.add_rounded, color: accentColor, size: 20),
            ),
            onPressed: _addCustomSubcategory,
            tooltip: 'Add Subcategory',
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: StreamBuilder<List<FileModel>>(
        stream: _firestoreService.getFiles(user.uid),
        builder: (context, snapshot) {
          final allFiles = snapshot.data ?? [];

          // Filter to only files in this category (non-deleted, non-hidden)
          final categoryFiles = allFiles.where((f) {
            if (f.isDeleted || f.isHidden) return false;
            return f.categoryId == widget.category.id ||
                f.categoryId == _importantCategory?.id;
          }).toList();

          return CustomScrollView(
            slivers: [
              // Header banner
              SliverToBoxAdapter(
                child: _buildHeader(categoryFiles, accentColor, isImage),
              ),

              // Subcategory grid
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final item = _subcategoryItems[index];
                      final count = _countFilesForSubcategory(
                        item.key,
                        allFiles,
                      );
                      final bool isLocked = item.key == 'important' &&
                          _importantCategory != null &&
                          _importantCategory!.password != null &&
                          _importantCategory!.password!.isNotEmpty;

                      final preview = isLocked
                          ? <FileModel>[] // Hide previews if locked
                          : _previewFilesForSubcategory(
                              item.key,
                              allFiles,
                            );
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: _buildSubcategoryCard(
                          item: item,
                          fileCount: count,
                          previewFiles: preview,
                          allFiles: allFiles,
                        ),
                      );
                    },
                    childCount: _subcategoryItems.length,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildHeader(
    List<FileModel> files,
    Color accentColor,
    bool isImage,
  ) {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            accentColor.withOpacity(0.3),
            accentColor.withOpacity(0.06),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: accentColor.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: accentColor.withOpacity(0.2),
              shape: BoxShape.circle,
            ),
            child: Icon(widget.category.icon, color: accentColor, size: 28),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.category.title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${files.length} files • ${_subcategoryItems.length} subcategories',
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.6),
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  int _countFilesForSubcategory(String key, List<FileModel> all) {
    return _filterFilesForSubcategory(key, all).length;
  }

  List<FileModel> _previewFilesForSubcategory(String key, List<FileModel> all) {
    final filtered = _filterFilesForSubcategory(key, all);
    return filtered.take(4).toList();
  }

  List<FileModel> _filterFilesForSubcategory(
    String key,
    List<FileModel> all,
  ) {
    return all.where((f) {
      if (f.isDeleted || f.isHidden) return false;

      if (key == 'important') {
        // Files from the "Important" paired category
        return f.categoryId == _importantCategory?.id;
      } else if (key == 'normal') {
        // All non-important files in this exact category
        return f.categoryId == widget.category.id && !f.isImportant;
      } else if (key.startsWith('custom_')) {
        final customName = key.substring(7); // remove 'custom_'
        return f.categoryId == widget.category.id &&
            f.section == customName;
      }
      return false;
    }).toList();
  }

  Widget _buildSubcategoryCard({
    required _SubcategoryItem item,
    required int fileCount,
    required List<FileModel> previewFiles,
    required List<FileModel> allFiles,
  }) {
    final isImage = widget.category.type == CategoryType.image;

    return GestureDetector(
      onTap: () => _openSubcategory(item),
      onLongPress: item.isBuiltIn
          ? null
          : () => _deleteCustomSubcategory(item.title),
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF1E1E2E),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: item.color.withOpacity(0.2)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.3),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Preview strip (only for image categories)
            if (isImage && previewFiles.isNotEmpty)
              _buildImagePreviewStrip(previewFiles),

            // Content row
            Padding(
              padding: EdgeInsets.all(isImage && previewFiles.isNotEmpty ? 14 : 18),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: item.color.withOpacity(0.15),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(item.icon, color: item.color, size: 24),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.title,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            Text(
                              '$fileCount ${isImage ? 'image' : 'file'}${fileCount == 1 ? '' : 's'}',
                              style: TextStyle(
                                color: Colors.white.withOpacity(0.5),
                                fontSize: 13,
                              ),
                            ),
                            if (!item.isBuiltIn) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.deepPurpleAccent.withOpacity(0.15),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: const Text(
                                  'Custom',
                                  style: TextStyle(
                                    color: Colors.deepPurpleAccent,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  // Arrow or delete hint
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.arrow_forward_ios_rounded,
                        size: 15,
                        color: item.color.withOpacity(0.5),
                      ),
                      if (!item.isBuiltIn) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Hold to del',
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.25),
                            fontSize: 9,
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
      ),
    );
  }

  Widget _buildImagePreviewStrip(List<FileModel> files) {
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      child: SizedBox(
        height: 120,
        child: Row(
          children: files.asMap().entries.map((entry) {
            final file = entry.value;
            return Expanded(
              child: _buildPreviewTile(file, isLast: entry.key == files.length - 1),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildPreviewTile(FileModel file, {bool isLast = false}) {
    Widget image;
    if (file.localFile != null) {
      image = Image.file(file.localFile!, fit: BoxFit.cover);
    } else if (file.path.isNotEmpty) {
      image = FutureBuilder<String>(
        future: _r2Service.getPresignedUrl(file.path),
        builder: (ctx, snap) {
          if (snap.hasData) {
            return CachedNetworkImage(
              imageUrl: snap.data!,
              cacheKey: file.path,
              fit: BoxFit.cover,
            );
          }
          return Container(color: const Color(0xFF252540));
        },
      );
    } else {
      image = Container(color: const Color(0xFF252540));
    }

    return Container(
      decoration: BoxDecoration(
        border: Border(
          right: isLast
              ? BorderSide.none
              : const BorderSide(color: Color(0xFF1E1E2E), width: 2),
        ),
      ),
      child: image,
    );
  }
}
