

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
      return Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final isImage = widget.category.type == CategoryType.image;
    final accentColor = widget.category.color;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        toolbarHeight: 74,
        leadingWidth: 62,
        leading: Padding(
          padding: EdgeInsets.only(left: 16.0, top: 14.0, bottom: 14.0),
          child: GestureDetector(
            onTap: () => Navigator.pop(context),
            child: Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Theme.of(context).cardColor.withOpacity(0.5),
                border: Border.all(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.08)),
              ),
              child: Icon(Icons.arrow_back, color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87), size: 20),
            ),
          ),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.category.title,
              style: TextStyle(
                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                fontWeight: FontWeight.bold,
                fontSize: 20,
              ),
            ),
            SizedBox(height: 2),
            Text(
              widget.category.subtitle ?? 'All your photos, organized',
              style: TextStyle(
                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.4),
                fontSize: 12,
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: EdgeInsets.only(right: 16.0, top: 14.0, bottom: 14.0),
            child: GestureDetector(
              onTap: _addCustomSubcategory,
              child: Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Theme.of(context).cardColor.withOpacity(0.5),
                  border: Border.all(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.08)),
                ),
                child: Icon(Icons.add, color: Color(0xFF2196F3), size: 24),
              ),
            ),
          ),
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

              // "Subcategories" Section Title
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: Text(
                    'Subcategories',
                    style: TextStyle(
                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),

              // Subcategory list
              SliverPadding(
                padding: EdgeInsets.symmetric(horizontal: 16),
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
                        padding: EdgeInsets.only(bottom: 14),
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

              // Safety Footer
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 36, horizontal: 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.shield_outlined,
                            color: Color(0xFF10B981).withOpacity(0.55),
                            size: 14,
                          ),
                          SizedBox(width: 8),
                          Text(
                            'Your data is safe with CloudGuard',
                            style: TextStyle(
                              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.5),
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Your private and secure digital vault',
                        style: TextStyle(
                          color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.3),
                          fontSize: 10,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              SliverToBoxAdapter(child: SizedBox(height: 40)),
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
      margin: EdgeInsets.fromLTRB(16, 12, 16, 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Color(0xFF0B192E),
            Color(0xFF152945),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Color(0xFF2196F3).withOpacity(0.15)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Stack(
          children: [
            // Decorative overlapping photos on the right
            Positioned(
              right: -10,
              bottom: -15,
              child: Opacity(
                opacity: 0.12,
                child: Transform.rotate(
                  angle: 0.1,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 76,
                        height: 90,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Color(0xFF2196F3), width: 1.2),
                          color: Color(0xFF2196F3).withOpacity(0.05),
                        ),
                        child: Center(
                          child: Icon(Icons.image, color: Color(0xFF2196F3), size: 26),
                        ),
                      ),
                      SizedBox(width: 8),
                      Transform.rotate(
                        angle: -0.2,
                        child: Container(
                          width: 76,
                          height: 90,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Color(0xFF2196F3), width: 1.2),
                            color: Color(0xFF2196F3).withOpacity(0.05),
                          ),
                          child: Center(
                            child: Icon(Icons.image, color: Color(0xFF2196F3), size: 26),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            // Header Content
            Padding(
              padding: EdgeInsets.all(20.0),
              child: Row(
                children: [
                  Container(
                    padding: EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Color(0xFF2196F3).withOpacity(0.15),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.image, color: Color(0xFF2196F3), size: 28),
                  ),
                  SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          widget.category.title,
                          style: TextStyle(
                            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                            fontWeight: FontWeight.bold,
                            fontSize: 18,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: '${files.length} file${files.length == 1 ? '' : 's'}',
                                style: TextStyle(
                                  color: Color(0xFF2196F3),
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                              TextSpan(
                                text: ' • ${_subcategoryItems.length} subcategor${_subcategoryItems.length == 1 ? 'y' : 'ies'}',
                                style: TextStyle(
                                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.6),
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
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

  int _countFilesForSubcategory(String key, List<FileModel> all) {
    return _filterFilesForSubcategory(key, all).length;
  }

  List<FileModel> _previewFilesForSubcategory(String key, List<FileModel> all) {
    final filtered = _filterFilesForSubcategory(key, all);
    return filtered.take(3).toList();
  }

  List<FileModel> _filterFilesForSubcategory(
    String key,
    List<FileModel> all,
  ) {
    return all.where((f) {
      if (f.isDeleted || f.isHidden) return false;

      if (key == 'important') {
        // Files from the "Important" paired category OR starred files in this category
        return f.categoryId == _importantCategory?.id ||
            (f.categoryId == widget.category.id && f.isImportant);
      } else if (key == 'normal') {
        // All files in this exact category (starred files stay here too)
        return f.categoryId == widget.category.id;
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
        padding: EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor.withOpacity(0.6),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: item.color.withOpacity(0.12)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.2),
              blurRadius: 16,
              offset: Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Row 1: Header (Icon, Title, Subtitle, Chevron)
            Row(
              children: [
                // Icon
                Container(
                  padding: EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: item.color.withOpacity(0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(item.icon, color: item.color, size: 22),
                ),
                SizedBox(width: 14),
                // Title & Subtitle
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        style: TextStyle(
                          color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        '$fileCount ${isImage ? 'image' : 'file'}${fileCount == 1 ? '' : 's'}',
                        style: TextStyle(
                          color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.5),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                // Chevron Button
                Container(
                  padding: EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: item.color.withOpacity(0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.chevron_right_rounded,
                    color: item.color,
                    size: 18,
                  ),
                ),
              ],
            ),

            // Row 2: Preview Strip (only for image categories)
            if (isImage && previewFiles.isNotEmpty)
              _buildImagePreviewStrip(previewFiles, fileCount, item.color),
          ],
        ),
      ),
    );
  }

  Widget _buildImagePreviewStrip(List<FileModel> files, int totalCount, Color themeColor) {
    const displayLimit = 3;
    final showMore = totalCount > displayLimit;
    final itemsToShow = files.take(displayLimit).toList();

    return Padding(
      padding: EdgeInsets.only(top: 14.0),
      child: Row(
        children: [
          ...itemsToShow.asMap().entries.map((entry) {
            final idx = entry.key;
            final file = entry.value;
            return Expanded(
              child: Padding(
                padding: EdgeInsets.only(right: idx == itemsToShow.length - 1 && !showMore ? 0 : 8.0),
                child: AspectRatio(
                  aspectRatio: 1.25,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: _buildPreviewTile(file),
                  ),
                ),
              ),
            );
          }),
          if (showMore)
            Expanded(
              child: AspectRatio(
                aspectRatio: 1.25,
                child: Container(
                  decoration: BoxDecoration(
                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.04),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.08)),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '+${totalCount - displayLimit}',
                        style: TextStyle(
                          color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'more',
                        style: TextStyle(
                          color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.4),
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildPreviewTile(FileModel file) {
    if (file.localFile != null) {
      return Image.file(file.localFile!, fit: BoxFit.cover);
    }

    final String? syncUrl = (file.downloadUrl != null && file.downloadUrl!.isNotEmpty)
        ? file.downloadUrl
        : null;

    if (syncUrl != null) {
      return CachedNetworkImage(
        imageUrl: syncUrl,
        cacheKey: file.path.isNotEmpty ? file.path : syncUrl,
        fit: BoxFit.cover,
        placeholder: (context, url) => file.localFile != null
            ? Image.file(file.localFile!, fit: BoxFit.cover)
            : Container(
                color: Color(0xFF252540),
                child: Center(
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>((Theme.of(context).brightness == Brightness.dark ? Colors.white30 : Colors.black26)),
                    ),
                  ),
                ),
              ),
        errorWidget: (context, url, error) => Container(
          color: Color(0xFF252540),
          alignment: Alignment.center,
          child: Icon(
            Icons.broken_image_rounded,
            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white24 : Colors.black12),
            size: 24,
          ),
        ),
      );
    }

    if (file.path.isNotEmpty) {
      return FutureBuilder<String>(
        future: _r2Service.getPresignedUrl(file.path),
        builder: (ctx, snap) {
          if (snap.hasData) {
            return CachedNetworkImage(
              imageUrl: snap.data!,
              cacheKey: file.path,
              fit: BoxFit.cover,
              placeholder: (context, url) => file.localFile != null
                  ? Image.file(file.localFile!, fit: BoxFit.cover)
                  : Container(
                      color: Color(0xFF252540),
                      child: Center(
                        child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation<Color>((Theme.of(context).brightness == Brightness.dark ? Colors.white30 : Colors.black26)),
                          ),
                        ),
                      ),
                    ),
              errorWidget: (context, url, error) => Container(
                color: Color(0xFF252540),
                alignment: Alignment.center,
                child: Icon(
                  Icons.broken_image_rounded,
                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white24 : Colors.black12),
                  size: 24,
                ),
              ),
            );
          }
          return Container(color: Color(0xFF252540));
        },
      );
    }

    return Container(color: Color(0xFF252540));
  }
}
