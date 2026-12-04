import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../../models/category_model.dart';
import '../../models/password_model.dart';
import '../../services/auth_service.dart';
import '../../services/firestore_service.dart';
import '../../utils/app_theme.dart';
import '../../utils/format_helper.dart';
import '../../widgets/enhanced_dialogs.dart';
import 'password_list_screen.dart';

// ─── Built-in subcategories ───────────────────────────────────────────────────
class _BuiltInSubcat {
  final String name;
  final IconData icon;
  final Color color;
  const _BuiltInSubcat(this.name, this.icon, this.color);
}

const _builtIns = [
  _BuiltInSubcat('Email', Icons.email_rounded, Color(0xFF4285F4)),
  _BuiltInSubcat('Instagram', Icons.camera_alt_rounded, Color(0xFFE91E8C)),
  _BuiltInSubcat('Facebook', Icons.facebook_rounded, Color(0xFF1877F2)),
];

// ─── Screen ───────────────────────────────────────────────────────────────────
class PasswordSubcategoryScreen extends StatefulWidget {
  final CategoryModel category;

  const PasswordSubcategoryScreen({super.key, required this.category});

  @override
  State<PasswordSubcategoryScreen> createState() =>
      _PasswordSubcategoryScreenState();
}

class _PasswordSubcategoryScreenState
    extends State<PasswordSubcategoryScreen> {
  final FirestoreService _firestoreService = FirestoreService();
  final AuthService _authService = AuthService();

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

  Future<void> _addCustomSubcategory() async {
    final name = await EnhancedDialog.showFileNameDialog(
      context: context,
      defaultName: '',
      title: 'New Subcategory',
      hint: 'e.g., Gaming, Crypto…',
    );
    if (name == null || name.trim().isEmpty) return;
    final trimmed = name.trim();

    final allNames = [
      ..._builtIns.map((b) => b.name.toLowerCase()),
      ..._customSubcategories.map((c) => c.toLowerCase()),
    ];
    if (allNames.contains(trimmed.toLowerCase())) {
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
      setState(() => _customSubcategories = updatedList);
      if (mounted) EnhancedDialog.showSuccessSnackbar(context, 'Subcategory added');
    } catch (e) {
      if (mounted) EnhancedDialog.showErrorSnackbar(context, 'Error: $e');
    }
  }



  Future<void> _editCustomSubcategory(String oldName) async {
    final newName = await EnhancedDialog.showFileNameDialog(
      context: context,
      defaultName: oldName,
      title: 'Rename Subcategory',
      hint: 'Enter new name…',
    );
    if (newName == null || newName.trim().isEmpty) return;
    final trimmed = newName.trim();
    if (trimmed == oldName) return;

    final allNames = [
      ..._builtIns.map((b) => b.name.toLowerCase()),
      ..._customSubcategories
          .where((c) => c != oldName)
          .map((c) => c.toLowerCase()),
    ];
    if (allNames.contains(trimmed.toLowerCase())) {
      if (mounted) {
        EnhancedDialog.showErrorSnackbar(context, 'Subcategory already exists');
      }
      return;
    }

    final user = _authService.currentUser;
    if (user == null) return;

    final updatedList = _customSubcategories
        .map((c) => c == oldName ? trimmed : c)
        .toList();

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
      setState(() => _customSubcategories = updatedList);
      if (mounted) {
        EnhancedDialog.showSuccessSnackbar(context, 'Subcategory renamed');
      }
    } catch (e) {
      if (mounted) EnhancedDialog.showErrorSnackbar(context, 'Error: \$e');
    }
  }

  Future<void> _deleteCustomSubcategory(String name) async {
    final confirmed = await showGeneralDialog<bool>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss',
      barrierColor: Colors.black.withValues(alpha: 0.6),
      transitionDuration: Duration(milliseconds: 250),
      pageBuilder: (ctx, animation, _) => Center(
        child: Material(
          color: Colors.transparent,
          child: Container(
            margin: EdgeInsets.symmetric(horizontal: 32),
            padding: EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: Theme.of(context).cardColor,
              borderRadius: BorderRadius.circular(28),
              border: Border.all(
                color: Colors.redAccent.withValues(alpha: 0.3),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.redAccent.withValues(alpha: 0.2),
                  blurRadius: 40,
                  spreadRadius: -8,
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.redAccent.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.delete_forever_rounded,
                    color: Colors.redAccent,
                    size: 36,
                  ),
                ),
                SizedBox(height: 20),
                Text(
                  'Delete Subcategory?',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                  ),
                ),
                SizedBox(height: 10),
                Text(
                  'Delete "$name"? Passwords in this category will move to Other.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.55),
                    height: 1.5,
                  ),
                ),
                SizedBox(height: 28),
                Row(
                  children: [
                    Expanded(
                      child: TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.symmetric(vertical: 14),
                          backgroundColor:
                              (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.05),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14)),
                        ),
                        child: Text(
                          'Cancel',
                          style: TextStyle(
                            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.6),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(width: 14),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.redAccent,
                          foregroundColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                          padding: EdgeInsets.symmetric(vertical: 14),
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14)),
                        ),
                        child: Text(
                          'Delete',
                          style: TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
      transitionBuilder: (_, animation, _, child) => ScaleTransition(
        scale: CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutBack,
        ),
        child: child,
      ),
    );

    if (confirmed != true) return;

    final user = _authService.currentUser;
    if (user == null) return;

    final updatedList =
        _customSubcategories.where((c) => c != name).toList();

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
      setState(() => _customSubcategories = updatedList);
      if (mounted) {
        EnhancedDialog.showSuccessSnackbar(context, '"$name" deleted');
      }
    } catch (e) {
      if (mounted) EnhancedDialog.showErrorSnackbar(context, 'Error: \$e');
    }
  }

  void _openSubcategory(String subcategoryName) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PasswordListScreen(
          category: widget.category,
          subcategoryFilter: subcategoryName,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppThemeType>(
      valueListenable: AppTheme.themeNotifier,
      builder: (context, currentTheme, child) {
        final user = _authService.currentUser;
        if (user == null) {
          return Scaffold(
            backgroundColor: Theme.of(context).scaffoldBackgroundColor,
            body: Center(
              child: CircularProgressIndicator(
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
          );
        }

        final accentColor = Theme.of(context).colorScheme.primary;
        final secondaryColor = Theme.of(context).colorScheme.secondary;

        return Scaffold(
          backgroundColor: Theme.of(context).scaffoldBackgroundColor,
          body: Stack(
            children: [
              // Ambient glow top-right
              Positioned(
                top: -150,
                right: -150,
                child: Container(
                  width: 400,
                  height: 400,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        accentColor.withValues(alpha: 0.15),
                        Colors.transparent,
                      ],
                      stops: const [0.1, 0.8],
                    ),
                  ),
                ),
              ),
              // Ambient glow bottom-left
              Positioned(
                bottom: -100,
                left: -100,
                child: Container(
                  width: 350,
                  height: 350,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        secondaryColor.withValues(alpha: 0.08),
                        Colors.transparent,
                      ],
                      stops: const [0.1, 0.8],
                    ),
                  ),
                ),
              ),

              SafeArea(
                child: StreamBuilder<List<PasswordModel>>(
                  stream: _firestoreService.getPasswords(user.uid),
                  builder: (context, snapshot) {
                    final allPasswords = snapshot.data ?? [];

                    return CustomScrollView(
                      physics: const BouncingScrollPhysics(),
                      slivers: [
                        // App bar
                        SliverToBoxAdapter(
                          child: _buildAppBar(accentColor),
                        ),

                        // Header banner
                        SliverToBoxAdapter(
                          child: _buildHeader(accentColor, allPasswords),
                        ),

                        // Password Health Audit Card
                        if (allPasswords.isNotEmpty)
                          SliverToBoxAdapter(
                            child: _buildHealthAuditCard(allPasswords),
                          ),

                        // Section label
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                            child: Text(
                              'SUBCATEGORIES',
                              style: TextStyle(
                                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.4),
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.5,
                              ),
                            ),
                          ),
                        ),

                        // Built-in subcategory cards
                        SliverPadding(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          sliver: SliverList(
                            delegate: SliverChildBuilderDelegate(
                              (context, index) {
                                final sub = _builtIns[index];
                                final count = allPasswords
                                    .where((p) => p.subcategory == sub.name)
                                    .length;
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: _buildSubcategoryCard(
                                    name: sub.name,
                                    icon: sub.icon,
                                    color: sub.color,
                                    count: count,
                                    isBuiltIn: true,
                                    index: index,
                                  ),
                                );
                              },
                              childCount: _builtIns.length,
                            ),
                          ),
                        ),

                        // Custom subcategory cards
                        if (_customSubcategories.isNotEmpty) ...[
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                              child: Text(
                                'CUSTOM',
                                style: TextStyle(
                                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.4),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 1.5,
                                ),
                              ),
                            ),
                          ),
                          SliverPadding(
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            sliver: SliverList(
                              delegate: SliverChildBuilderDelegate(
                                (context, index) {
                                  final name = _customSubcategories[index];
                                  final count = allPasswords
                                      .where((p) => p.subcategory == name)
                                      .length;
                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 12),
                                    child: _buildSubcategoryCard(
                                      name: name,
                                      icon: Icons.folder_rounded,
                                      color: secondaryColor,
                                      count: count,
                                      isBuiltIn: false,
                                      index: _builtIns.length + index,
                                    ),
                                  );
                                },
                                childCount: _customSubcategories.length,
                              ),
                            ),
                          ),
                        ],

                        // "Other" catch-all at bottom
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(20, 4, 20, 120),
                          sliver: SliverToBoxAdapter(
                            child: _buildSubcategoryCard(
                              name: 'Other',
                              icon: Icons.more_horiz_rounded,
                              color: Colors.blueGrey,
                              count: allPasswords
                                  .where((p) {
                                    final allKnown = [
                                      ..._builtIns.map((b) => b.name),
                                      ..._customSubcategories,
                                    ];
                                    return !allKnown.contains(p.subcategory) ||
                                        p.subcategory.isEmpty;
                                  })
                                  .length,
                              isBuiltIn: true,
                              index: _builtIns.length + _customSubcategories.length,
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: _addCustomSubcategory,
            backgroundColor: accentColor,
            icon: Icon(
              Icons.create_new_folder_rounded,
              color: ThemeData.estimateBrightnessForColor(accentColor) == Brightness.dark
                  ? Colors.white
                  : const Color(0xFF1F1B00),
            ),
            label: Text(
              'Add Subcategory',
              style: TextStyle(
                color: ThemeData.estimateBrightnessForColor(accentColor) == Brightness.dark
                    ? Colors.white
                    : const Color(0xFF1F1B00),
                fontWeight: FontWeight.bold,
                letterSpacing: 0.5,
              ),
            ),
            elevation: 8,
          ).animate().scale(
            delay: const Duration(milliseconds: 300),
            curve: Curves.easeOutBack,
          ),
        );
      },
    );
  }

  Widget _buildAppBar(Color accentColor) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 16, 20, 8),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => Navigator.pop(context),
            child: Container(
              padding: EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.1)),
              ),
              child: Icon(
                Icons.arrow_back_ios_new_rounded,
                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                size: 20,
              ),
            ),
          ),
          SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.category.title,
                  style: TextStyle(
                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    letterSpacing: -0.5,
                  ),
                ),
                Text(
                  'Select a Category',
                  style: TextStyle(
                    color: accentColor,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1.2,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: EdgeInsets.all(12),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  accentColor.withValues(alpha: 0.2),
                  accentColor.withValues(alpha: 0.05),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16),
              border:
                  Border.all(color: accentColor.withValues(alpha: 0.2)),
            ),
            child: Icon(widget.category.icon, color: accentColor),
          ),
        ],
      ),
    ).animate().fadeIn().slideY(begin: -0.2, end: 0, curve: Curves.easeOutQuad);
  }

  Widget _buildHeader(Color accentColor, List<PasswordModel> allPasswords) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 8, 20, 20),
      child: Container(
        padding: EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              accentColor.withValues(alpha: 0.20),
              accentColor.withValues(alpha: 0.05),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: accentColor.withValues(alpha: 0.25)),
        ),
        child: Row(
          children: [
            Container(
              padding: EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.15),
                shape: BoxShape.circle,
                border: Border.all(color: accentColor.withValues(alpha: 0.3)),
              ),
              child: Icon(Icons.shield_rounded, color: accentColor, size: 28),
            ),
            SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Digital Vault',
                    style: TextStyle(
                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                      fontWeight: FontWeight.bold,
                      fontSize: 18,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    '${allPasswords.length} saved passwords · ${_builtIns.length + _customSubcategories.length + 1} categories',
                    style: TextStyle(
                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.55),
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ).animate().fadeIn(delay: 100.ms).slideY(begin: 0.1, end: 0);
  }

  Widget _buildSubcategoryCard({
    required String name,
    required IconData icon,
    required Color color,
    required int count,
    required bool isBuiltIn,
    required int index,
  }) {
    return GestureDetector(
      onTap: () => _openSubcategory(name),
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 20, vertical: 18),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: color.withValues(alpha: 0.15)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.3),
              blurRadius: 10,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            // Icon bubble
            Container(
              width: 52,
              height: 52,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    color.withValues(alpha: 0.3),
                    color.withValues(alpha: 0.1),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: color.withValues(alpha: 0.3)),
              ),
              child: Icon(icon, color: color, size: 24),
            ),
            SizedBox(width: 16),

            // Name + count
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: TextStyle(
                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                      fontWeight: FontWeight.bold,
                      fontSize: 17,
                      letterSpacing: -0.3,
                    ),
                  ),
                  SizedBox(height: 4),
                  Row(
                    children: [
                      Text(
                        '${FormatHelper.formatCompact(count)} password${count == 1 ? '' : 's'}',
                        style: TextStyle(
                          color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.45),
                          fontSize: 13,
                        ),
                      ),
                      if (!isBuiltIn) ...[
                        SizedBox(width: 8),
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.deepPurpleAccent
                                .withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            'Custom',
                            style: TextStyle(
                              color: Colors.deepPurpleAccent,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),

            // Right side: Edit+Delete (custom) OR Arrow (built-in)
            if (!isBuiltIn)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Edit button
                  GestureDetector(
                    onTap: () => _editCustomSubcategory(name),
                    child: Container(
                      padding: EdgeInsets.all(9),
                      margin: EdgeInsets.only(right: 8),
                      decoration: BoxDecoration(
                        color: Colors.orangeAccent.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: Colors.orangeAccent.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Icon(
                        Icons.edit_rounded,
                        size: 16,
                        color: Colors.orangeAccent,
                      ),
                    ),
                  ),
                  // Delete button
                  GestureDetector(
                    onTap: () => _deleteCustomSubcategory(name),
                    child: Container(
                      padding: EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: Colors.redAccent.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: Colors.redAccent.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Icon(
                        Icons.delete_rounded,
                        size: 16,
                        color: Colors.redAccent,
                      ),
                    ),
                  ),
                ],
              )
            else
              Container(
                padding: EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 13,
                  color: color,
                ),
              ),
          ],
        ),
      ),
    )
        .animate()
        .fadeIn(delay: Duration(milliseconds: 50 * index))
        .slideX(begin: 0.08, end: 0);
  }

  Widget _buildHealthAuditCard(List<PasswordModel> passwords) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final weakCount = passwords.where((p) => p.password.length < 8).length;
    final freq = <String, int>{};
    for (final p in passwords) {
      freq[p.password] = (freq[p.password] ?? 0) + 1;
    }
    final reusedCount = passwords.where((p) => (freq[p.password] ?? 0) > 1).length;
    final strongCount = (passwords.length - weakCount).clamp(0, passwords.length);
    final hasIssues = weakCount > 0 || reusedCount > 0;
    final statusColor = hasIssues ? Colors.amber : const Color(0xFF10B981);

    return Container(
      margin: const EdgeInsets.fromLTRB(20, 4, 20, 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: statusColor.withValues(alpha: isDark ? 0.12 : 0.08),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: statusColor.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              hasIssues ? Icons.shield_outlined : Icons.verified_user_rounded,
              color: statusColor,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  hasIssues ? 'Password Health Alert' : 'Password Health: Great',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '$strongCount strong · $weakCount weak · $reusedCount reused',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: (isDark ? Colors.white : Colors.black87).withValues(alpha: 0.65),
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
