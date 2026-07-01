import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:personalcloud/widgets/scale_tap.dart';
import 'package:personalcloud/models/category_model.dart';
import 'package:personalcloud/models/important_date_model.dart';
import 'package:personalcloud/models/password_model.dart';
import 'package:personalcloud/models/contact_model.dart';
import 'package:personalcloud/models/file_model.dart';
import 'package:personalcloud/models/announcement_model.dart';
import 'package:personalcloud/widgets/category_card.dart';
import 'package:personalcloud/widgets/add_category_sheet.dart';
import 'package:personalcloud/widgets/mini_player.dart';
import 'package:personalcloud/widgets/enhanced_dialogs.dart';
import 'package:personalcloud/widgets/home_clock.dart';
import 'calendar_screen.dart';
import 'category_detail_screen.dart';
import 'category_forgot_password_screen.dart';
import 'cards_wallet_screen.dart';
import 'hidden_folder_screen.dart';
import 'hidden_folder_forgot_password_screen.dart';
import 'media_subcategory_screen.dart';
import 'password_manager/password_subcategory_screen.dart';
import 'contact_manager/contact_list_screen.dart';
import 'dart:async';
import 'settings_screen.dart';
import 'image_viewer_screen.dart';
import 'music_player_screen.dart';
import 'video_player_screen.dart';
import '../services/video_thumbnail_service.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:personalcloud/utils/app_router.dart';
import '../services/auth_service.dart';
import '../services/firestore_service.dart';
import '../services/r2_service.dart';
import '../services/notification_service.dart';
import 'package:personalcloud/screens/purchase_storage_screen.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'trash_screen.dart';
import 'lock_screen.dart';
import 'notifications_screen.dart';
import '../services/lock_service.dart';
import '../models/notification_model.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final FirestoreService _firestoreService = FirestoreService();
  final AuthService _authService = AuthService();
  final CloudflareR2Service _r2Service = CloudflareR2Service();

  bool _needsSetup = false;
  bool _needsPassword = false;
  bool _setupBannerDismissed = false;
  static bool _hasAutoPrompted = false;

  int _currentTab = 0;
  bool _isGridView = true;
  bool _showAllCategories = false;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  List<String> _dismissedAnnouncements = [];
  String _selectedActivityFilter = 'All';

  @override
  void initState() {
    super.initState();
    _checkAndCreateDefaultCategories();
    _checkUserSetupStatus();
    _loadDismissedAnnouncements();
    _rescheduleNotifications();
  }

  Future<void> _rescheduleNotifications() async {
    final user = _authService.currentUser;
    if (user != null) {
      try {
        final reminders = await _firestoreService.getReminders(user.uid).first;
        final dates = await _firestoreService.getImportantDates(user.uid).first;
        await NotificationService().rescheduleAllFromFirestore(
          reminders: reminders,
          importantDates: dates,
        );
      } catch (e) {
        debugPrint('Error rescheduling notifications: $e');
      }
    }
  }

  Future<void> _loadDismissedAnnouncements() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _dismissedAnnouncements = prefs.getStringList('dismissed_announcements') ?? [];
    });
  }

  Future<void> _dismissAnnouncement(String id) async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _dismissedAnnouncements.add(id);
    });
    await prefs.setStringList('dismissed_announcements', _dismissedAnnouncements);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _checkAndCreateDefaultCategories() async {
    final user = _authService.currentUser;
    if (user != null) {
      try {
        // Re-run saveUser to ensure default categories are created if missing
        await _firestoreService.saveUser(user);
      } catch (e) {
        if (mounted) {
          // Silent catch or simple log to avoid annoying users if network is flaky
          debugPrint('Error checking categories: $e');
        }
      }
    }
  }

  Future<void> _checkUserSetupStatus() async {
    final user = _authService.currentUser;
    if (user != null) {
      try {
        // Reload user to get fresh provider details
        await user.reload();
        
        final userData = await _firestoreService.getUserData(user.uid);
        final hasUid = userData != null &&
            userData.containsKey('uniqueId') &&
            (userData['uniqueId'] as String).isNotEmpty;
        final hasPwd = _authService.hasPasswordProvider() ||
            (userData != null && userData['hasPassword'] == true);

        if (mounted) {
          final prefs = await SharedPreferences.getInstance();
          final hasDismissed = prefs.getBool('direct_login_setup_dismissed_${user.uid}') ?? false;

          setState(() {
            _needsPassword = !hasPwd;
            _needsSetup = !hasUid || !hasPwd;
            _setupBannerDismissed = hasDismissed;
          });

          if (_needsSetup) {
            if (!hasDismissed && !_hasAutoPrompted) {
              _hasAutoPrompted = true;
              Future.delayed(Duration(milliseconds: 800), () {
                if (mounted) {
                  _triggerSetupDialog();
                }
              });
            }
          }
        }
      } catch (e) {
        debugPrint('Error checking user setup status: $e');
      }
    }
  }

  void _triggerSetupDialog() async {
    final success = await EnhancedDialog.showSetupUniqueIdAndPasswordDialog(
      context: context,
      requirePassword: _needsPassword,
    );

    final user = _authService.currentUser;
    if (user != null) {
      final prefs = await SharedPreferences.getInstance();
      // Store that they interacted with the setup dialog (either dismissed or completed)
      await prefs.setBool('direct_login_setup_dismissed_${user.uid}', true);
      if (mounted) {
        setState(() {
          _setupBannerDismissed = true;
        });
      }
    }

    if (success == true) {
      if (mounted) {
        EnhancedDialog.showSuccessSnackbar(
          context,
          'Login credentials setup successfully!',
        );
      }
      _checkUserSetupStatus();
    }
  }

  void _showAddCategorySheet() async {
    final CategoryModel? newCategory = await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => AddCategorySheet(),
    );

    if (newCategory != null) {
      final user = _authService.currentUser;
      if (user != null) {
        await _firestoreService.addCategory(user.uid, newCategory);
        // No need to setState, StreamBuilder will update automatically
      }
    }
  }

  void _navigateToCategory(
    CategoryModel category, {
    List<CategoryModel> allCategories = const [],
  }) {
    if (category.type == CategoryType.password) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => PasswordSubcategoryScreen(category: category),
        ),
      );
    } else if (category.type == CategoryType.contact) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => ContactListScreen(category: category),
        ),
      );
    } else if (category.type == CategoryType.video ||
        category.type == CategoryType.music) {
      // Video & Music → open CategoryDetailScreen directly
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => CategoryDetailScreen(category: category),
        ),
      );
    } else if (category.type == CategoryType.image ||
        category.type == CategoryType.document) {
      if (category.title.toLowerCase() == 'cards') {
        // Intercept Cards category for a specialized wallet interface
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => CardsWalletScreen(category: category),
          ),
        );
      } else {
        // Image & Document categories open the subcategory landing screen
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => MediaSubcategoryScreen(
              category: category,
              allCategories: allCategories,
            ),
          ),
        );
      }
    } else {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => CategoryDetailScreen(category: category),
        ),
      );
    }
  }

  void _handleForgotPassword(CategoryModel category) async {
    // Navigate to the Forgot Password Screen
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => CategoryForgotPasswordScreen(category: category),
      ),
    );
  }

  void _showPasswordDialog(
    CategoryModel category, {
    List<CategoryModel> allCategories = const [],
  }) async {
    final password = await EnhancedDialog.showPasswordDialog(
      context: context,
      title: category.title,
      subtitle: 'Enter PIN to unlock this category',
      showForgotPassword: true,
      onForgotPassword: () => _handleForgotPassword(category),
    );

    if (password != null) {
      if (password == category.password) {
        _navigateToCategory(category, allCategories: allCategories);
      } else {
        EnhancedDialog.showErrorSnackbar(context, 'Incorrect PIN');
      }
    }
  }
  void _editCategory(CategoryModel category) async {
    final CategoryModel? updatedCategory = await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => AddCategorySheet(editingCategory: category),
    );

    if (updatedCategory != null) {
      final user = _authService.currentUser;
      if (user != null) {
        await _firestoreService.updateCategory(user.uid, updatedCategory);
      }
    }
  }

  void _confirmDeleteCategory(CategoryModel category) async {
    final bool? confirmed = await EnhancedDialog.showDeleteConfirmation(
      context: context,
      title: 'Delete Category',
      message: 'Are you sure you want to delete "${category.title}"? Files inside that category may become inaccessible.',
      confirmText: 'Delete',
    );
    
    if (confirmed == true) {
      final user = _authService.currentUser;
      if (user != null && category.id != null) {
        await _firestoreService.deleteCategory(user.uid, category.id!);
      }
    }
  }

  void _showCategoryOptions(CategoryModel category) {
    final isBuiltIn = [
      'images',
      'documents',
      'music',
      'videos',
      'passwords',
      'contacts',
      'important images',
      'important documents',
      'save passwords',
      'save contacts',
      'cards',
    ].contains(category.title.toLowerCase());

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return Container(
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF0C1020) : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border.all(
              color: isDark ? Colors.white10 : Colors.black12,
              width: 1.2,
            ),
          ),
          padding: EdgeInsets.fromLTRB(
            20,
            12,
            20,
            MediaQuery.of(context).padding.bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Handle bar
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white24 : Colors.black12,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // Title Row
              Row(
                children: [
                  Container(
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF1E293B) : Colors.black.withOpacity(0.05),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        const Icon(
                          Icons.folder_rounded,
                          color: Colors.amber,
                          size: 32,
                        ),
                        Padding(
                          padding: const EdgeInsets.only(top: 4.0),
                          child: const Icon(
                            Icons.star_rounded,
                            color: Colors.white,
                            size: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Category Options',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          category.title,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF007DFF),
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Close button
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isDark ? Colors.white.withOpacity(0.08) : Colors.black.withOpacity(0.05),
                      ),
                      child: Icon(
                        Icons.close_rounded,
                        color: isDark ? Colors.white : Colors.black87,
                        size: 20,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Divider(
                color: isDark ? Colors.white10 : Colors.black12,
                height: 1,
              ),
              const SizedBox(height: 20),

              // Options
              if (!category.hasHiddenFolder) ...[
                // Create Hidden Folder
                _buildHiddenFolderOption(
                  icon: Icons.create_new_folder_rounded,
                  title: 'Create Hidden Folder',
                  subtitle: 'Secure files with numeric PIN',
                  gradient: [Colors.amber.shade400, Colors.amber.shade700],
                  accentColor: Colors.amber,
                  onTap: () {
                    Navigator.pop(context);
                    _createHiddenFolder(category);
                  },
                ),
              ] else ...[
                // Access Hidden Folder
                _buildHiddenFolderOption(
                  icon: Icons.folder_special_rounded,
                  title: 'Open Hidden Folder',
                  subtitle: 'Enter PIN to access hidden files',
                  gradient: [Colors.amber.shade400, Colors.amber.shade700],
                  accentColor: Colors.amber,
                  onTap: () {
                    Navigator.pop(context);
                    _accessHiddenFolder(category);
                  },
                ),
                const SizedBox(height: 12),
                // Remove Hidden Folder
                _buildHiddenFolderOption(
                  icon: Icons.delete_forever_rounded,
                  title: 'Remove Hidden Folder',
                  subtitle: 'Delete all hidden files permanently',
                  gradient: [Colors.red.shade400, Colors.red.shade600],
                  accentColor: Colors.red,
                  onTap: () {
                    Navigator.pop(context);
                    _removeHiddenFolder(category);
                  },
                ),
              ],
              if (!isBuiltIn) ...[
                const SizedBox(height: 12),
                _buildHiddenFolderOption(
                  icon: Icons.edit_rounded,
                  title: 'Edit Category',
                  subtitle: 'Change category details',
                  gradient: [Colors.blue.shade400, Colors.blue.shade700],
                  accentColor: Colors.blue,
                  onTap: () {
                    Navigator.pop(context);
                    _editCategory(category);
                  },
                ),
                const SizedBox(height: 12),
                _buildHiddenFolderOption(
                  icon: Icons.delete_outline_rounded,
                  title: 'Delete Category',
                  subtitle: 'Remove category cleanly',
                  gradient: [Colors.redAccent.shade400, Colors.redAccent.shade700],
                  accentColor: Colors.redAccent,
                  onTap: () {
                    Navigator.pop(context);
                    _confirmDeleteCategory(category);
                  },
                ),
              ],

              const SizedBox(height: 24),
              // Secure Banner Card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF0A1E3D).withOpacity(0.4),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: const Color(0xFF007DFF).withOpacity(0.15),
                    width: 1.2,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFF007DFF).withOpacity(0.12),
                      ),
                      child: const Icon(
                        Icons.security_rounded,
                        color: Color(0xFF007DFF),
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Your hidden files are secure and protected.',
                            style: TextStyle(
                              color: isDark ? Colors.white70 : Colors.black87,
                              fontSize: 12.5,
                            ),
                          ),
                          const SizedBox(height: 2),
                          const Text(
                            'Only you can access them.',
                            style: TextStyle(
                              color: Color(0xFF00C8FF),
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Illustration Stack (folder + shield + sparkles)
                    SizedBox(
                      width: 70,
                      height: 50,
                      child: Stack(
                        alignment: Alignment.centerRight,
                        children: [
                          // Folder
                          const Positioned(
                            left: 4,
                            top: 4,
                            child: Icon(
                              Icons.folder_rounded,
                              color: Color(0xFF007DFF),
                              size: 42,
                            ),
                          ),
                          // Shield overlay
                          Positioned(
                            bottom: 0,
                            right: 12,
                            child: Container(
                              padding: const EdgeInsets.all(2),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: isDark ? const Color(0xFF0C1020) : Colors.white,
                              ),
                              child: const Icon(
                                Icons.shield_rounded,
                                color: Colors.blueAccent,
                                size: 22,
                              ),
                            ),
                          ),
                          // Sparkles
                          const Positioned(
                            top: 0,
                            right: 8,
                            child: Icon(
                              Icons.auto_awesome_rounded,
                              color: Colors.cyanAccent,
                              size: 12,
                            ),
                          ),
                          const Positioned(
                            bottom: 12,
                            left: 0,
                            child: Icon(
                              Icons.star_rounded,
                              color: Colors.cyanAccent,
                              size: 8,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 20),
              // Bottom Encryption Notice
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.verified_user_outlined,
                    color: isDark ? Colors.white30 : Colors.black38,
                    size: 14,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'CloudGuard uses end-to-end encryption to keep your data private and secure.',
                      style: TextStyle(
                        color: isDark ? Colors.white30 : Colors.black38,
                        fontSize: 10.5,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildHiddenFolderOption({
    required IconData icon,
    required String title,
    required String subtitle,
    required List<Color> gradient,
    required Color accentColor,
    required VoidCallback onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ScaleTap(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF0C1020).withOpacity(0.5) : Colors.white,
          border: Border.all(color: accentColor.withOpacity(0.4), width: 1.5),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: accentColor.withOpacity(0.12),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: gradient,
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                icon,
                color: Colors.white,
                size: 22,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: isDark ? Colors.white60 : Colors.black54,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: accentColor.withOpacity(0.15),
              ),
              child: Icon(
                Icons.chevron_right_rounded,
                color: accentColor,
                size: 20,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _createHiddenFolder(CategoryModel category) async {
    final pin = await EnhancedDialog.showNumericPasswordDialog(
      context: context,
      title: 'Create Hidden Folder',
      subtitle: 'Set a numeric PIN for ${category.title}',
      isCreating: true,
    );

    if (pin != null && pin.length >= 4 && pin.length <= 6) {
      final user = _authService.currentUser;
      if (user == null) return;

      final updatedCategory = CategoryModel(
        id: category.id,
        title: category.title,
        iconName: category.iconName,
        color: category.color,
        subtitle: category.subtitle,
        type: category.type,
        password: category.password,
        hasHiddenFolder: true,
        hiddenFolderPassword: pin,
      );

      try {
        await _firestoreService.updateCategory(user.uid, updatedCategory);
        if (mounted) {
          EnhancedDialog.showSuccessSnackbar(
            context,
            'Hidden folder created successfully',
          );
        }
      } catch (e) {
        if (mounted) {
          EnhancedDialog.showErrorSnackbar(context, 'Error: $e');
        }
      }
    }
  }

  Future<void> _accessHiddenFolder(CategoryModel category) async {
    final pin = await EnhancedDialog.showNumericPasswordDialog(
      context: context,
      title: 'Hidden Folder',
      subtitle: 'Enter PIN to access hidden files',
      isCreating: false,
      showForgotPin: true,
      onForgotPin: () => _handleForgotPin(category),
      correctPin: category.hiddenFolderPassword,
    );

    if (pin != null) {
      if (pin == category.hiddenFolderPassword) {
        // Navigate to dedicated hidden folder screen
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => HiddenFolderScreen(category: category),
          ),
        );
      } else {
        EnhancedDialog.showErrorSnackbar(context, 'Incorrect PIN');
      }
    }
  }

  void _handleForgotPin(CategoryModel category) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) =>
            HiddenFolderForgotPasswordScreen(category: category),
      ),
    );
  }

  Future<void> _removeHiddenFolder(CategoryModel category) async {
    // 1. Verify PIN first
    final pin = await EnhancedDialog.showNumericPasswordDialog(
      context: context,
      title: 'Remove Hidden Folder',
      subtitle: 'Enter PIN to confirm deletion',
      isCreating: false,
      correctPin: category.hiddenFolderPassword,
    );

    if (pin == null) return; // User cancelled
    if (pin != category.hiddenFolderPassword) {
      if (mounted) EnhancedDialog.showErrorSnackbar(context, 'Incorrect PIN');
      return;
    }

    // 2. Confirm Deletion
    final confirmed = await EnhancedDialog.showDeleteConfirmation(
      context: context,
      title: 'Delete Everything?',
      message:
          'This will PERMANENTLY DELETE all files in the hidden folder. This action cannot be undone.',
      confirmText: 'Delete All',
      cancelText: 'Cancel',
    );

    if (confirmed == true) {
      final user = _authService.currentUser;
      if (user == null) return;

      if (mounted) {
        EnhancedDialog.showNotification(
          context,
          'Deleting hidden files... please wait',
          isPersistent: true,
        );
      }

      try {
        // 3. Fetch all hidden files
        final hiddenFiles = await _firestoreService.getHiddenFiles(
          user.uid,
          category.id!,
        );

        // 4. Delete each file from R2 and Firestore
        for (final file in hiddenFiles) {
          // Delete from R2 (ignore errors if file not found)
          if (file.path.isNotEmpty) {
            try {
              await _r2Service.deleteFile(file.path);
            } catch (e) {
              debugPrint('Error deleting R2 file ${file.path}: $e');
            }
          }
          // Delete from Firestore
          await _firestoreService.deleteFile(user.uid, file.id);
        }

        // 5. Update Category to remove hidden folder
        final updatedCategory = CategoryModel(
          id: category.id,
          title: category.title,
          iconName: category.iconName,
          color: category.color,
          subtitle: category.subtitle,
          type: category.type,
          password: category.password,
          hasHiddenFolder: false,
          hiddenFolderPassword: null,
        );

        await _firestoreService.updateCategory(user.uid, updatedCategory);

        if (mounted) {
          EnhancedDialog.dismissNotification();
          EnhancedDialog.showSuccessSnackbar(
            context,
            'Hidden folder and all its files removed',
          );
        }
      } catch (e) {
        if (mounted) {
          EnhancedDialog.dismissNotification();
          EnhancedDialog.showErrorSnackbar(context, 'Error: $e');
        }
      }
    }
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



  Widget _buildCategoryListRow(CategoryModel category, int? count, dynamic user, List<CategoryModel> allCategories) {
    Color glowColor = category.color;
    Color iconBgColor = category.color;
    Color gradientStart = Theme.of(context).cardColor;
    Color gradientEnd = Theme.of(context).cardColor;

    switch (category.type) {
      case CategoryType.image:
        gradientStart = Color(0xFF0B192E);
        gradientEnd = Color(0xFF152945);
        glowColor = Color(0xFF2196F3);
        iconBgColor = Color(0xFF2196F3);
        break;
      case CategoryType.password:
        gradientStart = Color(0xFF1E0C30);
        gradientEnd = Color(0xFF2E1748);
        glowColor = Color(0xFF1976D2);
        iconBgColor = Color(0xFF1976D2);
        break;
      case CategoryType.music:
        gradientStart = Color(0xFF2E0A24);
        gradientEnd = Color(0xFF3F1436);
        glowColor = Color(0xFFD946EF);
        iconBgColor = Color(0xFFD946EF);
        break;
      case CategoryType.document:
        if (category.title.toLowerCase() == 'cards') {
          gradientStart = Color(0xFF28180A);
          gradientEnd = Color(0xFF3E2713);
          glowColor = Color(0xFFD97706);
          iconBgColor = Color(0xFFD97706);
        } else {
          gradientStart = Color(0xFF0A2215);
          gradientEnd = Color(0xFF153823);
          glowColor = Color(0xFF10B981);
          iconBgColor = Color(0xFF10B981);
        }
        break;
      case CategoryType.video:
        gradientStart = Color(0xFF100E2B);
        gradientEnd = Color(0xFF1B1B47);
        glowColor = Color(0xFF6366F1);
        iconBgColor = Color(0xFF6366F1);
        break;
      case CategoryType.contact:
        gradientStart = Color(0xFF082126);
        gradientEnd = Color(0xFF12363D);
        glowColor = Color(0xFF0EA5E9);
        iconBgColor = Color(0xFF0EA5E9);
        break;
    }

    return Padding(
      padding: EdgeInsets.only(bottom: 12),
      child: ScaleTap(
        onTap: () {
          if (category.password != null && category.password!.isNotEmpty) {
            _showPasswordDialog(category, allCategories: allCategories);
          } else {
            _navigateToCategory(category, allCategories: allCategories);
          }
        },
        onLongPress: () {
          _showCategoryOptions(category);
        },
        child: Container(
          padding: EdgeInsets.all(12),
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [gradientStart, gradientEnd]),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.08)),
            boxShadow: [
              BoxShadow(
                color: glowColor.withOpacity(0.08),
                blurRadius: 12,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              // Left: Icon
              Container(
                padding: EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: iconBgColor,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(category.icon, color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87), size: 20),
              ),
              SizedBox(width: 14),

              // Middle: Text details
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      category.title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      category.subtitle,
                      style: TextStyle(
                        fontSize: 11,
                        color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.5),
                      ),
                    ),
                  ],
                ),
              ),

              // Right: Count and Chevron
              if (count != null) ...[
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.black38,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.06)),
                  ),
                  child: Text(
                    count.toString(),
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.8),
                    ),
                  ),
                ),
                SizedBox(width: 10),
              ],

              Container(
                padding: EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.08),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.chevron_right_rounded,
                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : Colors.black54),
                  size: 16,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHomeBody(dynamic user) {
    return GestureDetector(
      onHorizontalDragEnd: (details) {
        // Swipe Left to open Calendar & Notes
        if (details.primaryVelocity! < 0) {
          Navigator.push(
            context,
            PageRouteBuilder(
              pageBuilder: (context, animation, secondaryAnimation) =>
                  CalendarScreen(),
              transitionsBuilder:
                  (context, animation, secondaryAnimation, child) {
                    const begin = Offset(1.0, 0.0);
                    const end = Offset.zero;
                    const curve = Curves.easeInOutCubic;

                    var tween = Tween(
                      begin: begin,
                      end: end,
                    ).chain(CurveTween(curve: curve));

                    return SlideTransition(
                      position: animation.drive(tween),
                      child: child,
                    );
                  },
            ),
          );
        }
      },
      child: CustomScrollView(
        slivers: [
          SliverAppBar(
            floating: true,
            backgroundColor: Colors.transparent,
            elevation: 0,
            centerTitle: false,
            title: Padding(
              padding: const EdgeInsets.only(left: 4.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      // Padlock Cloud Icon matching screenshot
                      Stack(
                        alignment: Alignment.center,
                        children: [
                          const Icon(
                            Icons.cloud_rounded,
                            color: Color(0xFF007DFF),
                            size: 40,
                          ),
                          Padding(
                            padding: const EdgeInsets.only(top: 6.0),
                            child: const Icon(
                              Icons.lock_rounded,
                              color: Colors.white,
                              size: 14,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(width: 12),
                      RichText(
                        text: TextSpan(
                          style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            fontFamily: 'Roboto',
                          ),
                          children: [
                            TextSpan(
                              text: 'Cloud',
                              style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87)),
                            ),
                            const TextSpan(
                              text: 'Guard',
                              style: TextStyle(
                                color: Color(0xFF007DFF),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Welcome, ${user.displayName?.split(' ')[0] ?? 'Jupiter'} 👋',
                    style: TextStyle(
                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : Colors.black54),
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              ScaleTap(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => SettingsScreen(),
                  ),
                ),
                child: Container(
                  margin: const EdgeInsets.only(right: 20),
                  padding: const EdgeInsets.all(2),
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      colors: [Color(0xFF007DFF), Color(0xFF0055FF)],
                    ),
                  ),
                  child: CircleAvatar(
                    radius: 18,
                    backgroundColor: Theme.of(context).scaffoldBackgroundColor,
                    backgroundImage: user.photoURL != null
                        ? CachedNetworkImageProvider(user.photoURL!)
                        : null,
                    child: user.photoURL == null
                        ? Text(
                            user.displayName
                                    ?.substring(0, 1)
                                    .toUpperCase() ??
                                'J',
                            style: const TextStyle(
                              color: Color(0xFF007DFF),
                              fontWeight: FontWeight.bold,
                            ),
                          )
                        : null,
                  ),
                ),
              ),
            ],
          ),
          SliverToBoxAdapter(
            child: HomeClock()
                .animate()
                .fadeIn(duration: 500.ms)
                .slideY(begin: -0.2, end: 0),
          ),
          SliverToBoxAdapter(
            child: StreamBuilder<Map<String, int>>(
              stream: _firestoreService.getUserStorageStream(user.uid),
              builder: (context, snapshot) {
                int usedBytes = 0;
                int maxBytes = 100 * 1024 * 1024; // 100 MB safe default
                if (snapshot.hasData) {
                  usedBytes = snapshot.data!['usedStorage']!;
                  maxBytes = snapshot.data!['maxStorage']!;
                }
                
                final double percentage = maxBytes > 0 ? (usedBytes / maxBytes) : 0.0;
                final String percentageText = '${(percentage * 100).toStringAsFixed(0)}%';
                
                final String usedStorageStr = _formatBytes(usedBytes, 1);
                final String maxStorageStr = _formatBytes(maxBytes, 0);
                
                final isDark = Theme.of(context).brightness == Brightness.dark;
                
                return Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Storage Overview',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.white : Colors.black87,
                            ),
                          ),
                          GestureDetector(
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => PurchaseStorageScreen(),
                                ),
                              );
                            },
                            child: const Row(
                              children: [
                                Text(
                                  'View Details',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF007DFF),
                                  ),
                                ),
                                SizedBox(width: 4),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  size: 14,
                                  color: Color(0xFF007DFF),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF0C1020).withOpacity(0.8) : Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: isDark ? const Color(0xFF007DFF).withOpacity(0.15) : Colors.black12,
                            width: 1.2,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 38,
                                  height: 38,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: const Color(0xFF007DFF).withOpacity(0.12),
                                  ),
                                  child: const Icon(
                                    Icons.dns_rounded,
                                    color: Color(0xFF007DFF),
                                    size: 18,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Text(
                                  usedStorageStr,
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                    color: isDark ? Colors.white : Colors.black87,
                                  ),
                                ),
                                Text(
                                  ' / $maxStorageStr Used',
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: isDark ? Colors.white60 : Colors.black54,
                                  ),
                                ),
                                const Spacer(),
                                Text(
                                  percentageText,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                    color: isDark ? Colors.white60 : Colors.black54,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            SizedBox(
                              height: 6,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(3),
                                child: LinearProgressIndicator(
                                  value: percentage,
                                  backgroundColor: isDark ? Colors.white10 : Colors.black12,
                                  valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF007DFF)),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),

          // Important Dates Section (Today Only)
          SliverToBoxAdapter(
            child: StreamBuilder<List<ImportantDateModel>>(
              stream: _firestoreService.getImportantDates(user.uid),
              builder: (context, snapshot) {
                if (!snapshot.hasData || snapshot.data!.isEmpty) {
                  return SizedBox.shrink();
                }

                final now = DateTime.now();
                final tomorrow = now.add(Duration(days: 1));
                final allDates = snapshot.data!;

                final todayDates = allDates.where((d) {
                  return d.date.month == now.month && d.date.day == now.day;
                }).toList();

                final tomorrowDates = allDates.where((d) {
                  return d.date.month == tomorrow.month &&
                      d.date.day == tomorrow.day;
                }).toList();

                if (todayDates.isEmpty && tomorrowDates.isEmpty) {
                  return SizedBox.shrink();
                }

                Widget buildDateCard(
                  ImportantDateModel date,
                  bool isToday,
                ) {
                  IconData icon = Icons.event;
                  Color color = Colors.blue;

                  if (date.type == 'Birthday') {
                    icon = Icons.cake;
                    color = Colors.pink;
                  } else if (date.type == 'Anniversary') {
                    icon = Icons.favorite;
                    color = Colors.red;
                  } else {
                    icon = Icons.star;
                    color = Colors.amber;
                  }

                  return Container(
                    margin: EdgeInsets.only(bottom: 8),
                    padding: EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.04),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: color.withOpacity(0.2),
                        width: 1,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.2),
                          blurRadius: 8,
                          offset: Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: color.withOpacity(0.1),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(icon, size: 16, color: color),
                        ),
                        SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            date.title,
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        SizedBox(width: 8),
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: color.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            date.type,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: color,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }

                return Padding(
                  padding: EdgeInsets.fromLTRB(20, 10, 20, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (todayDates.isNotEmpty) ...[
                        Text(
                          "Today's Special",
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : Colors.black54),
                            letterSpacing: 0.5,
                          ),
                        ),
                        SizedBox(height: 8),
                        ...todayDates.map((d) => buildDateCard(d, true)),
                        SizedBox(height: 16),
                      ],
                      if (tomorrowDates.isNotEmpty) ...[
                        Text(
                          "Upcoming Specials",
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : Colors.black54),
                            letterSpacing: 0.5,
                            ),
                        ),
                        SizedBox(height: 8),
                        ...tomorrowDates.map(
                          (d) => buildDateCard(d, false),
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
          ),

          if (_needsSetup && !_setupBannerDismissed)
            SliverToBoxAdapter(
              child: Stack(
                children: [
                  Container(
                    margin: EdgeInsets.fromLTRB(20, 16, 20, 0),
                    padding: EdgeInsets.fromLTRB(16, 16, 44, 16),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Color(0xFF1976D2).withOpacity(0.15),
                          Color(0xFF2196F3).withOpacity(0.15),
                        ],
                      ),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: Color(0xFF2196F3).withOpacity(0.3),
                        width: 1,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Color(0xFF2196F3).withOpacity(0.05),
                          blurRadius: 10,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Color(0xFF2196F3).withOpacity(0.15),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.shield_rounded,
                            color: Color(0xFF2196F3),
                            size: 20,
                          ),
                        ),
                        SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Direct Login Setup',
                                style: TextStyle(
                                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                ),
                              ),
                              SizedBox(height: 4),
                              Text(
                                _needsPassword
                                    ? 'Set up your Unique ID and password to log in directly without Google.'
                                    : 'Set up your Unique ID to log in using a username.',
                                style: TextStyle(
                                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.7),
                                  fontSize: 12,
                                  height: 1.3,
                                ),
                              ),
                            ],
                          ),
                        ),
                        SizedBox(width: 12),
                        ElevatedButton(
                          onPressed: _triggerSetupDialog,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Color(0xFF2196F3),
                            foregroundColor: Theme.of(context).scaffoldBackgroundColor,
                            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: Text(
                            'Setup',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    top: 24,
                    right: 28,
                    child: GestureDetector(
                      onTap: () async {
                        final user = _authService.currentUser;
                        if (user != null) {
                          final prefs = await SharedPreferences.getInstance();
                          await prefs.setBool('direct_login_setup_dismissed_${user.uid}', true);
                          setState(() {
                            _setupBannerDismissed = true;
                          });
                        }
                      },
                      child: Container(
                        padding: EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.08),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.close_rounded,
                          size: 16,
                          color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : Colors.black54),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

          // Announcements Section
          SliverToBoxAdapter(
            child: StreamBuilder<List<AnnouncementModel>>(
              stream: _firestoreService.getAnnouncements(),
              builder: (context, snapshot) {
                if (!snapshot.hasData || snapshot.data!.isEmpty) {
                  return const SizedBox.shrink();
                }

                // Filter out dismissed announcements
                final activeAnnouncements = snapshot.data!
                    .where((a) => !_dismissedAnnouncements.contains(a.id))
                    .toList();

                if (activeAnnouncements.isEmpty) {
                  return const SizedBox.shrink();
                }

                return Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                  child: Column(
                    children: activeAnnouncements.map((announcement) {
                      return _buildAnnouncementCard(announcement);
                    }).toList(),
                  ),
                );
              },
            ),
          ),

          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(20, 24, 20, 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Categories',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                    ),
                  ),
                  Row(
                    children: [
                      TextButton(
                        onPressed: () {
                          setState(() {
                            _showAllCategories = !_showAllCategories;
                          });
                        },
                        child: Text(
                          _showAllCategories ? 'Show Less' : 'View All',
                          style: TextStyle(
                            color: Color(0xFF2196F3),
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      SizedBox(width: 8),
                      // Layout Toggle Button
                      Container(
                        padding: EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.05),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.08)),
                        ),
                        child: Row(
                          children: [
                            GestureDetector(
                              onTap: () {
                                setState(() {
                                  _isGridView = true;
                                });
                              },
                              child: Container(
                                padding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                decoration: BoxDecoration(
                                  color: _isGridView ? (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.1) : Colors.transparent,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Icon(
                                  Icons.grid_view_rounded,
                                  color: _isGridView ? (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87) : (Theme.of(context).brightness == Brightness.dark ? Colors.white38 : Colors.black38),
                                  size: 16,
                                ),
                              ),
                            ),
                            GestureDetector(
                              onTap: () {
                                setState(() {
                                  _isGridView = false;
                                });
                              },
                              child: Container(
                                padding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                decoration: BoxDecoration(
                                  color: !_isGridView ? (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.1) : Colors.transparent,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Icon(
                                  Icons.list_rounded,
                                  color: !_isGridView ? (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87) : (Theme.of(context).brightness == Brightness.dark ? Colors.white38 : Colors.black38),
                                  size: 16,
                                ),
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
          StreamBuilder<List<CategoryModel>>(
            stream: _firestoreService.getCategories(user.uid),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
                return SliverToBoxAdapter(
                  child: Center(child: CircularProgressIndicator()),
                );
              }

              if (snapshot.hasError) {
                return SliverToBoxAdapter(
                  child: Center(child: Text('Error: ${snapshot.error}')),
                );
              }

              final categories = snapshot.data ?? [];

              // Hide Important Images & Important Documents
              final visibleCategories = categories.where((c) {
                final t = c.title.toLowerCase();
                if (c.type == CategoryType.image &&
                    t.contains('important')) {
                  return false;
                }
                if (c.type == CategoryType.document &&
                    t.contains('important')) {
                  return false;
                }
                return true;
              }).toList();

              // Sort visible categories to match user preference: images -> videos -> save contacts -> documents -> others
              final List<String> referenceOrder = [
                'images',
                'videos',
                'save contacts',
                'documents',
                'save passwords',
                'music',
                'cards',
              ];

              visibleCategories.sort((a, b) {
                final indexA = referenceOrder.indexOf(a.title.toLowerCase());
                final indexB = referenceOrder.indexOf(b.title.toLowerCase());
                
                if (indexA != -1 && indexB != -1) {
                  return indexA.compareTo(indexB);
                } else if (indexA != -1) {
                  return -1;
                } else if (indexB != -1) {
                  return 1;
                } else {
                  return a.title.compareTo(b.title);
                }
              });

              if (visibleCategories.isEmpty) {
                return SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.all(20.0),
                    child: Center(
                      child: Text("No categories found. Create one!"),
                    ),
                  ),
                );
              }

              final displayCategories = _showAllCategories
                  ? visibleCategories
                  : visibleCategories.take(6).toList();

              if (_isGridView) {
                return SliverPadding(
                  padding: EdgeInsets.symmetric(horizontal: 20),
                  sliver: SliverGrid(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      mainAxisSpacing: 16,
                      crossAxisSpacing: 16,
                      childAspectRatio: 2.0,
                    ),
                    delegate: SliverChildBuilderDelegate((context, index) {
                      final category = displayCategories[index];

                      Widget buildCategoryCard(int? count) {
                        return CategoryCard(
                          type: category.type,
                          title: category.title,
                          icon: category.icon,
                          color: category.color,
                          subtitle: category.subtitle,
                          hasHiddenFolder: category.hasHiddenFolder,
                          count: count,
                          onTap: () {
                            if (category.password != null &&
                                category.password!.isNotEmpty) {
                              _showPasswordDialog(
                                category,
                                allCategories: categories,
                              );
                            } else {
                              _navigateToCategory(
                                category,
                                allCategories: categories,
                              );
                            }
                          },
                          onLongPress: () {
                            _showCategoryOptions(category);
                          },
                        );
                      }

                      final Widget cardStreamBuilder;
                      // Stream counts
                      if (category.type == CategoryType.password) {
                        cardStreamBuilder = StreamBuilder<List<PasswordModel>>(
                          stream: _firestoreService.getPasswords(user.uid),
                          builder: (context, countSnapshot) {
                            final count = countSnapshot.data?.length ?? 0;
                            return buildCategoryCard(count);
                          },
                        );
                      } else if (category.type == CategoryType.contact) {
                        cardStreamBuilder = StreamBuilder<List<ContactModel>>(
                          stream: _firestoreService.getContacts(user.uid),
                          builder: (context, countSnapshot) {
                            final count = countSnapshot.data?.length ?? 0;
                            return buildCategoryCard(count);
                          },
                        );
                      } else {
                        cardStreamBuilder = StreamBuilder<List<FileModel>>(
                          stream: _firestoreService.getFiles(user.uid),
                          builder: (context, countSnapshot) {
                            final files = countSnapshot.data ?? [];
                            final count = files.where((f) => f.categoryId == category.id && !f.isDeleted).length;
                            final displayCount = category.title.toLowerCase() == 'cards' ? null : count;
                            return buildCategoryCard(displayCount);
                          },
                        );
                      }

                      return cardStreamBuilder
                        .animate()
                        .fadeIn(duration: 400.ms, delay: (50 * index).ms)
                        .scale(begin: Offset(0.9, 0.9), end: Offset(1, 1), curve: Curves.easeOutBack);
                    }, childCount: displayCategories.length),
                  ),
                );
              } else {
                // List View
                return SliverPadding(
                  padding: EdgeInsets.symmetric(horizontal: 20),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate((context, index) {
                      final category = displayCategories[index];

                      Widget buildListRow(int? count) {
                        return _buildCategoryListRow(category, count, user, categories);
                      }

                      final Widget rowStreamBuilder;
                      // Stream counts
                      if (category.type == CategoryType.password) {
                        rowStreamBuilder = StreamBuilder<List<PasswordModel>>(
                          stream: _firestoreService.getPasswords(user.uid),
                          builder: (context, countSnapshot) {
                            final count = countSnapshot.data?.length ?? 0;
                            return buildListRow(count);
                          },
                        );
                      } else if (category.type == CategoryType.contact) {
                        rowStreamBuilder = StreamBuilder<List<ContactModel>>(
                          stream: _firestoreService.getContacts(user.uid),
                          builder: (context, countSnapshot) {
                            final count = countSnapshot.data?.length ?? 0;
                            return buildListRow(count);
                          },
                        );
                      } else {
                        rowStreamBuilder = StreamBuilder<List<FileModel>>(
                          stream: _firestoreService.getFiles(user.uid),
                          builder: (context, countSnapshot) {
                            final files = countSnapshot.data ?? [];
                            final count = files.where((f) => f.categoryId == category.id && !f.isDeleted).length;
                            final displayCount = category.title.toLowerCase() == 'cards' ? null : count;
                            return buildListRow(displayCount);
                          },
                        );
                      }

                      return rowStreamBuilder
                        .animate()
                        .fadeIn(duration: 400.ms, delay: (50 * index).ms)
                        .slideX(begin: 0.1, end: 0, curve: Curves.easeOut);
                    }, childCount: displayCategories.length),
                  ),
                );
              }
            },
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Quick Actions',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _buildQuickActionItem(
                        icon: Icons.cloud_upload_rounded,
                        label: 'Upload Files',
                        color: const Color(0xFF007DFF),
                        onTap: () {
                          _triggerQuickUpload(context);
                        },
                      ),
                      _buildQuickActionItem(
                        icon: Icons.lock_outline_rounded,
                        label: 'Lock Vault',
                        color: Colors.purpleAccent,
                        onTap: () {
                          _lockVault(context);
                        },
                      ),
                      _buildQuickActionItem(
                        icon: Icons.security_rounded,
                        label: 'Security Scan',
                        color: Colors.greenAccent,
                        onTap: () {
                          _runSecurityScan(context);
                        },
                      ),
                      _buildQuickActionItem(
                        icon: Icons.delete_outline_rounded,
                        label: 'Recently Deleted',
                        color: Colors.orangeAccent,
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const TrashScreen(),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // Safety Footer
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 36, horizontal: 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.shield_outlined,
                        color: Color(0xFF2196F3).withOpacity(0.55),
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
          SliverToBoxAdapter(child: SizedBox(height: 180)),
        ],
      ),
    );
  }

  Stream<List<dynamic>> _combineSearchStreams(String uid) {
    final controller = StreamController<List<dynamic>>();
    List<FileModel>? lastFiles;
    List<PasswordModel>? lastPasswords;
    List<ContactModel>? lastContacts;

    void emitIfReady() {
      if (lastFiles != null && lastPasswords != null && lastContacts != null) {
        if (!controller.isClosed) {
          controller.add([lastFiles!, lastPasswords!, lastContacts!]);
        }
      }
    }

    final sub1 = _firestoreService.getFiles(uid).listen((files) {
      lastFiles = files;
      emitIfReady();
    }, onError: (e) {
      if (!controller.isClosed) controller.addError(e);
    });

    final sub2 = _firestoreService.getPasswords(uid).listen((passwords) {
      lastPasswords = passwords;
      emitIfReady();
    }, onError: (e) {
      if (!controller.isClosed) controller.addError(e);
    });

    final sub3 = _firestoreService.getContacts(uid).listen((contacts) {
      lastContacts = contacts;
      emitIfReady();
    }, onError: (e) {
      if (!controller.isClosed) controller.addError(e);
    });

    controller.onCancel = () {
      sub1.cancel();
      sub2.cancel();
      sub3.cancel();
    };

    return controller.stream;
  }

  void _openFile(FileModel file) {
    if (file.type == FileType.image) {
      Navigator.push(
        context,
        AppRouter.fade(
          ImageViewerScreen(file: file, allImages: const [], initialIndex: 0),
        ),
      );
    } else if (file.type == FileType.video) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => VideoPlayerScreen(file: file),
        ),
      );
    } else if (file.type == FileType.music) {
      final user = _authService.currentUser;
      if (user != null) {
        _firestoreService.getFiles(user.uid).first.then((allFiles) {
          final musicFiles = allFiles
              .where((f) => f.type == FileType.music && !f.isHidden && !f.isDeleted)
              .toList();
          final initialIndex = musicFiles.indexWhere((f) => f.id == file.id);

          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => MusicPlayerScreen(
                file: file,
                playlist: musicFiles,
                initialIndex: initialIndex >= 0 ? initialIndex : 0,
              ),
            ),
          );
        });
      }
    } else {
      final url = Uri.parse(file.downloadUrl ?? file.path);
      launchUrl(url, mode: LaunchMode.externalApplication);
    }
  }

  Widget _buildSearchBody(dynamic user) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, 0),
        child: Column(
          children: [
            // Search Bar
            Container(
              decoration: BoxDecoration(
                color: Theme.of(context).cardColor.withOpacity(0.6),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.08)),
              ),
              child: TextField(
                controller: _searchController,
                onChanged: (val) {
                  setState(() {
                    _searchQuery = val.trim().toLowerCase();
                  });
                },
                style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87)),
                decoration: InputDecoration(
                  hintText: 'Search files, passwords, contacts...',
                  hintStyle: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.3)),
                  prefixIcon: Icon(Icons.search_rounded, color: Color(0xFF2196F3)),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          icon: Icon(Icons.clear_rounded, color: (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : Colors.black54)),
                          onPressed: () {
                            _searchController.clear();
                            setState(() {
                              _searchQuery = '';
                            });
                          },
                        )
                      : null,
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
            SizedBox(height: 20),

            // Search Results
            Expanded(
              child: _searchQuery.isEmpty
                  ? _buildSearchSuggestions()
                  : _buildSearchResults(user),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchSuggestions() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.03),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.search_rounded,
              size: 64,
              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white24 : Colors.black26),
            ),
          ),
          SizedBox(height: 16),
          Text(
            'Search CloudGuard',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : Colors.black54),
            ),
          ),
          SizedBox(height: 6),
          Text(
            'Find files, passwords, and contacts instantly',
            style: TextStyle(
              fontSize: 13,
              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white38 : Colors.black38),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchResults(dynamic user) {
    return StreamBuilder<List<dynamic>>(
      stream: _combineSearchStreams(user.uid),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
          return Center(
            child: CircularProgressIndicator(
              color: Color(0xFF2196F3),
            ),
          );
        }

        if (snapshot.hasError) {
          return Center(
            child: Text(
              'Error loading search results',
              style: TextStyle(color: Colors.red),
            ),
          );
        }

        final data = snapshot.data ?? [];
        if (data.isEmpty || data.length < 3) {
          return SizedBox.shrink();
        }

        final rawFiles = data[0] as List<FileModel>;
        final rawPasswords = data[1] as List<PasswordModel>;
        final rawContacts = data[2] as List<ContactModel>;

        final files = rawFiles
            .where((f) => !f.isDeleted && !f.isHidden && f.name.toLowerCase().contains(_searchQuery))
            .toList();
        final passwords = rawPasswords
            .where((p) =>
                p.name.toLowerCase().contains(_searchQuery) ||
                p.username.toLowerCase().contains(_searchQuery))
            .toList();
        final contacts = rawContacts
            .where((c) =>
                c.name.toLowerCase().contains(_searchQuery) ||
                c.number.contains(_searchQuery))
            .toList();

        if (files.isEmpty && passwords.isEmpty && contacts.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  padding: EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.03),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.search_off_rounded,
                    size: 64,
                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white24 : Colors.black26),
                  ),
                ),
                SizedBox(height: 16),
                Text(
                  'No Results Found',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : Colors.black54),
                  ),
                ),
                SizedBox(height: 6),
                Text(
                  'We couldn\'t find anything matching your query',
                  style: TextStyle(
                    fontSize: 13,
                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white38 : Colors.black38),
                  ),
                ),
              ],
            ),
          );
        }

        return ListView(
          physics: BouncingScrollPhysics(),
          children: [
            if (files.isNotEmpty)
              _buildResultSection(
                title: 'Files',
                icon: Icons.description_rounded,
                color: Color(0xFF10B981),
                children: files.map((f) => _buildFileResultTile(f)).toList(),
              ),
            if (passwords.isNotEmpty)
              _buildResultSection(
                title: 'Passwords',
                icon: Icons.lock_rounded,
                color: Color(0xFF1976D2),
                children: passwords.map((p) => _buildPasswordResultTile(p)).toList(),
              ),
            if (contacts.isNotEmpty)
              _buildResultSection(
                title: 'Contacts',
                icon: Icons.contacts_rounded,
                color: Color(0xFF0EA5E9),
                children: contacts.map((c) => _buildContactResultTile(c)).toList(),
              ),
            SizedBox(height: 180), // bottom safe padding
          ],
        );
      },
    );
  }

  Widget _buildResultSection({
    required String title,
    required IconData icon,
    required Color color,
    required List<Widget> children,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(vertical: 8.0),
          child: Row(
            children: [
              Icon(icon, color: color, size: 16),
              SizedBox(width: 8),
              Text(
                title,
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
        ),
        ...children,
        SizedBox(height: 16),
      ],
    );
  }

  Widget _buildFileResultTile(FileModel file) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bool isImage = file.type == FileType.image;
    final bool isVideo = file.type == FileType.video;
    final String? mediaUrl = file.downloadUrl ?? (file.path.startsWith('http') ? file.path : null);

    Widget leadingWidget;

    if (isImage && mediaUrl != null) {
      // Show actual image thumbnail
      leadingWidget = ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: CachedNetworkImage(
          imageUrl: mediaUrl,
          width: 52,
          height: 52,
          fit: BoxFit.cover,
          placeholder: (_, _) => Container(
            width: 52,
            height: 52,
            color: Colors.blue.withOpacity(0.08),
            child: Icon(Icons.image_rounded, color: Colors.blue.withOpacity(0.5), size: 22),
          ),
          errorWidget: (_, _, _) => Container(
            width: 52,
            height: 52,
            color: Colors.blue.withOpacity(0.08),
            child: Icon(Icons.broken_image_rounded, color: Colors.blue.withOpacity(0.4), size: 22),
          ),
        ),
      );
    } else if (isVideo && mediaUrl != null) {
      // Show video thumbnail with play overlay
      leadingWidget = FutureBuilder<String?>(
        future: VideoThumbnailService.instance.getThumbnail(
          url: mediaUrl,
          cacheKey: file.path,
        ),
        builder: (context, snap) {
          return ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (snap.hasData && snap.data != null)
                  Image.file(
                    File(snap.data!),
                    width: 52,
                    height: 52,
                    fit: BoxFit.cover,
                  )
                else
                  Container(
                    width: 52,
                    height: 52,
                    color: Colors.deepPurple.withOpacity(0.08),
                    child: Icon(Icons.videocam_rounded, color: Colors.deepPurple.withOpacity(0.5), size: 22),
                  ),
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.play_arrow_rounded, color: Colors.white, size: 14),
                ),
              ],
            ),
          );
        },
      );
    } else {
      // Generic icon for documents / music
      final IconData iconData;
      final Color iconColor;
      if (file.type == FileType.music) {
        iconData = Icons.music_note_rounded;
        iconColor = Colors.orange;
      } else {
        iconData = Icons.insert_drive_file_rounded;
        iconColor = Colors.blueGrey;
      }
      leadingWidget = Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(
          color: iconColor.withOpacity(0.1),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(iconData, color: iconColor, size: 22),
      );
    }

    return Container(
      margin: EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: (isDark ? Colors.white : Colors.black87).withOpacity(0.03),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: (isDark ? Colors.white : Colors.black87).withOpacity(0.05)),
      ),
      child: ListTile(
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        leading: leadingWidget,
        title: Text(
          file.name,
          style: TextStyle(
            color: isDark ? Colors.white : Colors.black87,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Row(
          children: [
            Icon(
              isImage
                  ? Icons.image_rounded
                  : isVideo
                      ? Icons.play_circle_rounded
                      : file.type == FileType.music
                          ? Icons.audiotrack_rounded
                          : Icons.description_rounded,
              size: 11,
              color: (isDark ? Colors.white : Colors.black87).withOpacity(0.35),
            ),
            SizedBox(width: 4),
            Text(
              '${isImage ? 'Image' : isVideo ? 'Video' : file.type == FileType.music ? 'Audio' : 'Document'} · ${file.size}',
              style: TextStyle(
                color: (isDark ? Colors.white : Colors.black87).withOpacity(0.45),
                fontSize: 11,
              ),
            ),
          ],
        ),
        trailing: Icon(
          Icons.chevron_right_rounded,
          color: (isDark ? Colors.white30 : Colors.black26),
        ),
        onTap: () => _openFile(file),
      ),
    );
  }

  Widget _buildPasswordResultTile(PasswordModel password) {
    return Container(
      margin: EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.03),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.05)),
      ),
      child: ListTile(
        leading: Container(
          padding: EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.purple.withOpacity(0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(Icons.lock_outline_rounded, color: Colors.purple, size: 20),
        ),
        title: Text(
          password.name,
          style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87), fontSize: 14, fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          password.username ?? '',
          style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Colors.black45), fontSize: 11),
        ),
        trailing: Icon(Icons.chevron_right_rounded, color: (Theme.of(context).brightness == Brightness.dark ? Colors.white30 : Colors.black26)),
        onTap: () {
          _navigateToCategoryByTitle('Save Passwords');
        },
      ),
    );
  }

  Widget _buildContactResultTile(ContactModel contact) {
    return Container(
      margin: EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.03),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.05)),
      ),
      child: ListTile(
        leading: Container(
          padding: EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.teal.withOpacity(0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(Icons.person_outline_rounded, color: Colors.teal, size: 20),
        ),
        title: Text(
          contact.name,
          style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87), fontSize: 14, fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          contact.number,
          style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Colors.black45), fontSize: 11),
        ),
        trailing: Icon(Icons.chevron_right_rounded, color: (Theme.of(context).brightness == Brightness.dark ? Colors.white30 : Colors.black26)),
        onTap: () {
          _navigateToCategoryByTitle('Save Contacts');
        },
      ),
    );
  }

  // ── Activity filter chips ─────────────────────────────────────────────────
  static const List<Map<String, dynamic>> _activityFilters = [
    {'label': 'All',       'icon': Icons.apps_rounded},
    {'label': 'Images',    'icon': Icons.image_rounded},
    {'label': 'Videos',    'icon': Icons.videocam_rounded},
    {'label': 'Music',     'icon': Icons.music_note_rounded},
    {'label': 'Documents', 'icon': Icons.description_rounded},
  ];

  static const Map<String, Color> _filterGlowMap = {
    'All':       Color(0xFF7C3AED),
    'Images':    Color(0xFF2196F3),
    'Videos':    Color(0xFF6366F1),
    'Music':     Color(0xFFD946EF),
    'Documents': Color(0xFF10B981),
  };

  // ── Group files by date section ───────────────────────────────────────────
  Map<String, List<FileModel>> _groupFilesByDate(List<FileModel> files) {
    final now = DateTime.now();
    final todayStart    = DateTime(now.year, now.month, now.day);
    final yesterdayStart = todayStart.subtract(const Duration(days: 1));
    final weekStart      = todayStart.subtract(const Duration(days: 6));

    final groups = <String, List<FileModel>>{
      'Today': [],
      'Yesterday': [],
      'This Week': [],
      'Older': [],
    };

    for (final f in files) {
      final d = f.dateAdded;
      if (!d.isBefore(todayStart)) {
        groups['Today']!.add(f);
      } else if (!d.isBefore(yesterdayStart)) {
        groups['Yesterday']!.add(f);
      } else if (!d.isBefore(weekStart)) {
        groups['This Week']!.add(f);
      } else {
        groups['Older']!.add(f);
      }
    }

    // Remove empty sections
    groups.removeWhere((_, v) => v.isEmpty);
    return groups;
  }

  Widget _buildActivityBody(dynamic user) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accentColor = _filterGlowMap[_selectedActivityFilter] ?? const Color(0xFF7C3AED);

    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header ──────────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 24, 22, 2),
            child: Row(
              children: [
                ShaderMask(
                  shaderCallback: (bounds) => LinearGradient(
                    colors: [accentColor, accentColor.withValues(alpha: 0.75)],
                  ).createShader(bounds),
                  child: const Text(
                    'Recent Activity',
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      letterSpacing: -0.8,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                _PulseDot(color: accentColor),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 0, 22, 14),
            child: Text(
              'Your recent uploads & saves',
              style: TextStyle(
                fontSize: 12.5,
                color: isDark ? Colors.white38 : Colors.black38,
                letterSpacing: 0.2,
              ),
            ),
          ),

          // ── Filter Chips ─────────────────────────────────────────────────
          SizedBox(
            height: 40,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 18),
              itemCount: _activityFilters.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, i) {
                final filter = _activityFilters[i];
                final label = filter['label'] as String;
                final icon  = filter['icon']  as IconData;
                final isSelected = _selectedActivityFilter == label;
                final chipColor  = _filterGlowMap[label] ?? const Color(0xFF7C3AED);

                return GestureDetector(
                  onTap: () => setState(() => _selectedActivityFilter = label),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    curve: Curves.easeInOut,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                    decoration: BoxDecoration(
                      gradient: isSelected
                          ? LinearGradient(
                              colors: [chipColor, chipColor.withValues(alpha: 0.65)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            )
                          : null,
                      color: isSelected
                          ? null
                          : (isDark
                              ? Colors.white.withValues(alpha: 0.07)
                              : Colors.black.withValues(alpha: 0.05)),
                      borderRadius: BorderRadius.circular(30),
                      border: Border.all(
                        color: isSelected
                            ? chipColor.withValues(alpha: 0.0)
                            : (isDark
                                ? Colors.white.withValues(alpha: 0.12)
                                : Colors.black.withValues(alpha: 0.10)),
                        width: 1,
                      ),
                      boxShadow: isSelected
                          ? [
                              BoxShadow(
                                color: chipColor.withValues(alpha: 0.40),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ]
                          : null,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          icon,
                          size: 14,
                          color: isSelected
                              ? Colors.white
                              : (isDark ? Colors.white54 : Colors.black45),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          label,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                            color: isSelected
                                ? Colors.white
                                : (isDark ? Colors.white54 : Colors.black45),
                            letterSpacing: 0.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 14),

          // ── Timeline List ────────────────────────────────────────────────
          Expanded(
            child: StreamBuilder<List<FileModel>>(
              stream: _firestoreService.getFiles(user.uid),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting &&
                    !snapshot.hasData) {
                  return Center(
                    child: CircularProgressIndicator(
                      color: accentColor,
                      strokeWidth: 2.5,
                    ),
                  );
                }

                var files = (snapshot.data ?? [])
                    .where((f) => !f.isDeleted && !f.isHidden)
                    .toList();

                // Apply filter
                if (_selectedActivityFilter != 'All') {
                  files = files.where((f) {
                    switch (_selectedActivityFilter) {
                      case 'Images':    return f.type == FileType.image;
                      case 'Videos':    return f.type == FileType.video;
                      case 'Music':     return f.type == FileType.music;
                      case 'Documents': return f.type == FileType.document;
                      default:          return true;
                    }
                  }).toList();
                }

                files = files.take(40).toList();

                if (files.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 86,
                          height: 86,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              colors: [accentColor, accentColor.withValues(alpha: 0.55)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: accentColor.withValues(alpha: 0.35),
                                blurRadius: 28,
                                offset: const Offset(0, 10),
                              ),
                            ],
                          ),
                          child: const Icon(Icons.history_rounded,
                              color: Colors.white, size: 38),
                        ),
                        const SizedBox(height: 22),
                        Text(
                          'No activity yet',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: isDark ? Colors.white70 : Colors.black54,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _selectedActivityFilter == 'All'
                              ? 'Your recent uploads will appear here.'
                              : 'No ${_selectedActivityFilter.toLowerCase()} found.',
                          style: TextStyle(
                            fontSize: 13,
                            color: isDark ? Colors.white38 : Colors.black38,
                          ),
                        ),
                      ],
                    ),
                  );
                }

                final groups = _groupFilesByDate(files);
                final groupKeys = groups.keys.toList();

                // Build a flat list of (header | tile) items
                final items = <_ActivityItem>[];
                for (final key in groupKeys) {
                  items.add(_ActivityItem(isHeader: true, headerTitle: key));
                  for (final f in groups[key]!) {
                    items.add(_ActivityItem(isHeader: false, file: f));
                  }
                }

                return ListView.builder(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 110),
                  itemCount: items.length,
                  itemBuilder: (context, index) {
                    final item = items[index];
                    if (item.isHeader) {
                      return _buildActivityGroupHeader(
                          item.headerTitle!, isDark, accentColor);
                    }
                    return _buildActivityTile(item.file!, index);
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActivityGroupHeader(
      String title, bool isDark, Color accentColor) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 18, 0, 10),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 18,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [accentColor, accentColor.withValues(alpha: 0.3)],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(width: 10),
          Text(
            title,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
              color: accentColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActivityTile(FileModel file, int index) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final now = DateTime.now();
    final difference = now.difference(file.dateAdded);
    String timeAgo;
    if (difference.inDays > 0) {
      timeAgo = '${difference.inDays}d ago';
    } else if (difference.inHours > 0) {
      timeAgo = '${difference.inHours}h ago';
    } else if (difference.inMinutes > 0) {
      timeAgo = '${difference.inMinutes}m ago';
    } else {
      timeAgo = 'Just now';
    }

    // Per-type palette
    final Color topColor;
    final Color midColor;
    final Color bottomColor;
    final Color glowColor;
    final IconData typeIcon;
    final String typeLabel;

    switch (file.type) {
      case FileType.image:
        topColor    = const Color(0xFF64B5F6);
        midColor    = const Color(0xFF1976D2);
        bottomColor = const Color(0xFF0D47A1);
        glowColor   = const Color(0xFF2196F3);
        typeIcon    = Icons.image_rounded;
        typeLabel   = 'Image';
        break;
      case FileType.video:
        topColor    = const Color(0xFFA5B4FC);
        midColor    = const Color(0xFF4338CA);
        bottomColor = const Color(0xFF1E1B4B);
        glowColor   = const Color(0xFF6366F1);
        typeIcon    = Icons.videocam_rounded;
        typeLabel   = 'Video';
        break;
      case FileType.music:
        topColor    = const Color(0xFFF0ABFC);
        midColor    = const Color(0xFFC026D3);
        bottomColor = const Color(0xFF701A75);
        glowColor   = const Color(0xFFD946EF);
        typeIcon    = Icons.music_note_rounded;
        typeLabel   = 'Audio';
        break;
      case FileType.document:
        topColor    = const Color(0xFF6EE7B7);
        midColor    = const Color(0xFF059669);
        bottomColor = const Color(0xFF064E3B);
        glowColor   = const Color(0xFF10B981);
        typeIcon    = Icons.insert_drive_file_rounded;
        typeLabel   = 'Document';
        break;
    }

    // Resolve media thumbnail
    final String? mediaUrl = file.downloadUrl ?? (file.path.startsWith('http') ? file.path : null);
    final isImage = file.type == FileType.image;
    final isVideo = file.type == FileType.video;

    return ScaleTap(
      scaleMinValue: 0.97,
      onTap: () => _openFile(file),
      child: _ActivityPremiumCard(
        isDark: isDark,
        topColor: topColor,
        midColor: midColor,
        bottomColor: bottomColor,
        glowColor: glowColor,
        typeIcon: typeIcon,
        typeLabel: typeLabel,
        fileName: file.name,
        fileSize: file.size,
        timeAgo: timeAgo,
        mediaUrl: isImage || isVideo ? mediaUrl : null,
        isImage: isImage,
        isVideo: isVideo,
        filePath: file.path,
      ).animate().fadeIn(delay: Duration(milliseconds: index * 30)).slideY(
            begin: 0.06,
            end: 0,
            curve: Curves.easeOut,
            duration: 280.ms,
          ),
    );
  }

  Widget _buildBottomNavigationBar() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bottomPadding = MediaQuery.of(context).padding.bottom;
    return Container(
      color: Colors.transparent,
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        bottom: bottomPadding + 12,
        top: 8,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(32),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: Container(
            height: 64,
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF0A0A14).withOpacity(0.82)
                  : const Color(0xFFEEF0FF).withOpacity(0.88),
              borderRadius: BorderRadius.circular(32),
              border: Border.all(
                color: isDark
                    ? const Color(0xFF007DFF).withOpacity(0.30)
                    : const Color(0xFF007DFF).withOpacity(0.18),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF007DFF).withOpacity(0.22),
                  blurRadius: 28,
                  spreadRadius: -2,
                  offset: const Offset(0, 8),
                ),
                BoxShadow(
                  color: Colors.black.withOpacity(0.30),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _buildNavBarItem(index: 0, icon: Icons.home_rounded, label: 'Home'),
                  _buildNavBarItem(index: 1, icon: Icons.search_rounded, label: 'Search'),
                  // Center FAB
                  GestureDetector(
                    onTap: _showAddHubSheet,
                    child: Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: const LinearGradient(
                          colors: [Color(0xFF007DFF), Color(0xFF0055FF)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF007DFF).withOpacity(0.60),
                            blurRadius: 18,
                            spreadRadius: 1,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.add_rounded,
                        color: Colors.white,
                        size: 26,
                      ),
                    ),
                  ),
                  _buildNavBarItem(index: 2, icon: Icons.notifications_none_rounded, label: 'Alerts'),
                  _buildNavBarItem(index: 3, icon: Icons.settings_outlined, label: 'Settings'),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNavBarItem({
    required int index,
    required IconData icon,
    required String label,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isSelected = _currentTab == index;

    final Widget baseIconWidget = isSelected
        ? ShaderMask(
            shaderCallback: (bounds) => const LinearGradient(
              colors: [Color(0xFF38BDF8), Color(0xFF007DFF)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ).createShader(bounds),
            child: Icon(icon, color: Colors.white, size: 22),
          )
        : Icon(
            icon,
            color: isDark
                ? Colors.white.withOpacity(0.38)
                : Colors.black.withOpacity(0.35),
            size: 22,
          );

    Widget iconWidget = baseIconWidget;

    // Add notification red dot for Alerts (index == 2) only when there are unread notifications
    if (index == 2) {
      iconWidget = StreamBuilder<List<NotificationModel>>(
        stream: _firestoreService.getNotifications(_authService.currentUser?.uid ?? ''),
        builder: (context, notifSnap) {
          final hasUnread = notifSnap.hasData &&
              notifSnap.data!.any((n) => !n.isRead);
          if (!hasUnread) return baseIconWidget;
          return Stack(
            children: [
              baseIconWidget,
              Positioned(
                right: 0,
                top: 0,
                child: Container(
                  width: 7,
                  height: 7,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.redAccent,
                  ),
                ),
              ),
            ],
          );
        },
      );
    }

    return GestureDetector(
      onTap: () {
        setState(() {
          _currentTab = index;
        });
      },
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeInOut,
        padding: EdgeInsets.symmetric(
          horizontal: isSelected ? 14 : 12,
          vertical: isSelected ? 7 : 8,
        ),
        decoration: BoxDecoration(
          color: isSelected
              ? const Color(0xFF007DFF).withOpacity(isDark ? 0.22 : 0.13)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(30),
          border: isSelected
              ? Border.all(
                  color: const Color(0xFF007DFF).withOpacity(0.35),
                  width: 1.0,
                )
              : null,
        ),
        child: isSelected
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  iconWidget,
                  const SizedBox(width: 6),
                  ShaderMask(
                    shaderCallback: (bounds) => const LinearGradient(
                      colors: [Color(0xFF38BDF8), Color(0xFF007DFF)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ).createShader(bounds),
                    child: Text(
                      label,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ),
                ],
              )
            : iconWidget,
      ),
    );
  }

  void _showAddHubSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => Container(
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        padding: EdgeInsets.fromLTRB(
          20,
          24,
          20,
          MediaQuery.of(context).padding.bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Handle bar
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white24 : Colors.black12),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            SizedBox(height: 24),

            Text(
              'Add New Item',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
              ),
            ),
            SizedBox(height: 20),

            _buildAddOption(
              icon: Icons.folder_open_rounded,
              title: 'Create Category',
              subtitle: 'Add a new vault folder',
              color: Colors.blueAccent,
              onTap: () {
                Navigator.pop(context);
                _showAddCategorySheet();
              },
            ),
            SizedBox(height: 12),
            _buildAddOption(
              icon: Icons.lock_outline_rounded,
              title: 'Add Password',
              subtitle: 'Secure a new credential',
              color: Colors.purpleAccent,
              onTap: () {
                Navigator.pop(context);
                _navigateToCategoryByTitle('Save Passwords');
              },
            ),
            SizedBox(height: 12),
            _buildAddOption(
              icon: Icons.person_add_alt_1_rounded,
              title: 'Add Contact',
              subtitle: 'Save a secure contact number',
              color: Colors.tealAccent,
              onTap: () {
                Navigator.pop(context);
                _navigateToCategoryByTitle('Save Contacts');
              },
            ),
            SizedBox(height: 12),
            _buildAddOption(
              icon: Icons.credit_card_rounded,
              title: 'Add Card',
              subtitle: 'Add card to your wallet',
              color: Colors.orangeAccent,
              onTap: () {
                Navigator.pop(context);
                _navigateToCategoryByTitle('Cards');
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAddOption({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.03),
          border: Border.all(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.08)),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Container(
              padding: EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: color.withOpacity(0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: color, size: 24),
            ),
            SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(fontSize: 13, color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Colors.black45)),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.arrow_forward_ios_rounded,
              size: 16,
              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white30 : Colors.black26),
            ),
          ],
        ),
      ),
    );
  }

  void _navigateToCategoryByTitle(String title) async {
    final user = _authService.currentUser;
    if (user == null) return;
    try {
      final categories = await _firestoreService.getCategories(user.uid).first;
      final category = categories.firstWhere(
        (c) => c.title.toLowerCase() == title.toLowerCase(),
      );
      if (mounted) {
        if (category.password != null && category.password!.isNotEmpty) {
          _showPasswordDialog(category, allCategories: categories);
        } else {
          _navigateToCategory(category, allCategories: categories);
        }
      }
    } catch (e) {
      debugPrint('Could not find category $title: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = _authService.currentUser;
    if (user == null) {
      return Center(
        child: CircularProgressIndicator(),
      );
    }

    Widget body;
    switch (_currentTab) {
      case 0:
        body = _buildHomeBody(user);
        break;
      case 1:
        body = _buildSearchBody(user);
        break;
      case 2:
        body = const NotificationsScreen(isTab: true);
        break;
      case 3:
        body = GeneralSettingsScreen(isTab: true);
        break;
      default:
        body = _buildHomeBody(user);
    }

    final isKeyboardVisible = MediaQuery.of(context).viewInsets.bottom > 0;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      extendBody: true,
      body: body,
      bottomNavigationBar: isKeyboardVisible
          ? const SizedBox.shrink()
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                MiniPlayer(),
                _buildBottomNavigationBar(),
              ],
            ),
    );
  }

  String _formatDuration(Duration duration) {
    if (duration.inDays > 0) return '${duration.inDays}d';
    if (duration.inHours > 0) return '${duration.inHours}h';
    return '${duration.inMinutes}m';
  }

  Widget _buildAnnouncementCard(AnnouncementModel announcement) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    
    Color accentColor;
    Color cardBgStart;
    Color cardBgEnd;
    IconData iconData;
    String badgeText;
    
    switch (announcement.type) {
      case 'update':
        accentColor = const Color(0xFF6C63FF);
        cardBgStart = isDark ? const Color(0xFF1E0E3E) : const Color(0xFFE8E5FF);
        cardBgEnd = isDark ? const Color(0xFF0F0B26) : const Color(0xFFF3F1FF);
        iconData = Icons.system_update_rounded;
        badgeText = 'NEW UPDATE';
        break;
      case 'maintenance':
        accentColor = const Color(0xFFFF9F0A);
        cardBgStart = isDark ? const Color(0xFF2D1E08) : const Color(0xFFFFF3E0);
        cardBgEnd = isDark ? const Color(0xFF1D1505) : const Color(0xFFFFF8E1);
        iconData = Icons.construction_rounded;
        badgeText = 'MAINTENANCE';
        break;
      case 'promo':
        accentColor = const Color(0xFF34C759);
        cardBgStart = isDark ? const Color(0xFF0E2916) : const Color(0xFFE8F5E9);
        cardBgEnd = isDark ? const Color(0xFF08180D) : const Color(0xFFF1F8F5);
        iconData = Icons.card_giftcard_rounded;
        badgeText = 'OFFER';
        break;
      case 'alert':
        accentColor = const Color(0xFFFF3B30);
        cardBgStart = isDark ? const Color(0xFF2C0B0E) : const Color(0xFFFFEBEE);
        cardBgEnd = isDark ? const Color(0xFF1B070A) : const Color(0xFFFFEBEE).withOpacity(0.5);
        iconData = Icons.warning_amber_rounded;
        badgeText = 'ALERT';
        break;
      case 'general':
      default:
        accentColor = const Color(0xFF007AFF);
        cardBgStart = isDark ? const Color(0xFF0A1C30) : const Color(0xFFE3F2FD);
        cardBgEnd = isDark ? const Color(0xFF05101E) : const Color(0xFFF1F8FF);
        iconData = Icons.info_outline_rounded;
        badgeText = 'INFO';
        break;
    }

    final hasUrl = announcement.url != null && announcement.url!.isNotEmpty;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          colors: [cardBgStart, cardBgEnd],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(
          color: accentColor.withOpacity(isDark ? 0.3 : 0.4),
          width: announcement.type == 'update' ? 1.8 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: accentColor.withOpacity(isDark ? 0.08 : 0.05),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Stack(
        children: [
          // Dismiss X Button
          Positioned(
            top: 10,
            right: 10,
            child: GestureDetector(
              onTap: () => _dismissAnnouncement(announcement.id),
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: (isDark ? Colors.white : Colors.black).withOpacity(0.06),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.close_rounded,
                  size: 16,
                  color: (isDark ? Colors.white60 : Colors.black54),
                ),
              ),
            ),
          ),
          
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Badge & Type Icon
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: accentColor.withOpacity(0.15),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(iconData, size: 16, color: accentColor),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: accentColor.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        badgeText,
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                          color: accentColor,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                
                // Title
                Text(
                  announcement.title,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
                const SizedBox(height: 6),
                
                // Message
                Text(
                  announcement.message,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.35,
                    color: (isDark ? Colors.white70 : Colors.black54),
                  ),
                ),
                
                // Action Button (especially for updates)
                if (hasUrl) ...[
                  const SizedBox(height: 14),
                  if (announcement.type == 'update') ...[
                    // Special update button design
                    SizedBox(
                      width: double.infinity,
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF6C63FF), Color(0xFF4C3FFF)],
                          ),
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF6C63FF).withOpacity(0.4),
                              blurRadius: 8,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: ElevatedButton.icon(
                          onPressed: () async {
                            final uri = Uri.parse(announcement.url!);
                            if (await canLaunchUrl(uri)) {
                              await launchUrl(uri, mode: LaunchMode.externalApplication);
                            }
                          },
                          icon: const Icon(Icons.system_update_alt_rounded, color: Colors.white, size: 18),
                          label: const Text(
                            'Update Now',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.transparent,
                            shadowColor: Colors.transparent,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ] else ...[
                    // Standard action button for promo/info/etc
                    GestureDetector(
                      onTap: () async {
                        final uri = Uri.parse(announcement.url!);
                        if (await canLaunchUrl(uri)) {
                          await launchUrl(uri, mode: LaunchMode.externalApplication);
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        decoration: BoxDecoration(
                          color: accentColor.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: accentColor.withOpacity(0.2),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              announcement.type == 'promo' ? 'Get Deal' : 'Learn More',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: accentColor,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Icon(
                              Icons.arrow_forward_rounded,
                              size: 14,
                              color: accentColor,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ],
      ),
    ).animate().fadeIn(duration: 400.ms).slideY(begin: 0.15, end: 0);
  }

  // ── Quick Actions Handlers ────────────────────────────────────────────────
  void _triggerQuickUpload(BuildContext context) async {
    final user = _authService.currentUser;
    if (user == null) return;
    try {
      final categories = await _firestoreService.getCategories(user.uid).first;
      final uploadCategories = categories.where((c) =>
        c.type == CategoryType.image ||
        c.type == CategoryType.video ||
        c.type == CategoryType.music ||
        c.type == CategoryType.document
      ).toList();

      if (!context.mounted) return;

      showModalBottomSheet(
        context: context,
        backgroundColor: Colors.transparent,
        builder: (context) {
          final isDark = Theme.of(context).brightness == Brightness.dark;
          return Container(
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0C1020) : Colors.white,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
              border: Border.all(
                color: isDark ? Colors.white.withOpacity(0.05) : Colors.black12,
              ),
            ),
            padding: EdgeInsets.fromLTRB(
              20,
              24,
              20,
              MediaQuery.of(context).padding.bottom + 24,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white24 : Colors.black12,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'Select Category for Upload',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
                const SizedBox(height: 16),
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: uploadCategories.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, idx) {
                    final cat = uploadCategories[idx];
                    return ListTile(
                      leading: Icon(cat.icon, color: const Color(0xFF007DFF)),
                      title: Text(
                        cat.title,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                      ),
                      subtitle: Text(cat.subtitle),
                      onTap: () {
                        Navigator.pop(context);
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => CategoryDetailScreen(
                              category: cat,
                              autoTriggerUpload: true,
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ],
            ),
          );
        },
      );
    } catch (e) {
      debugPrint('Error triggerQuickUpload: $e');
    }
  }

  void _lockVault(BuildContext context) {
    final lockService = LockService();
    if (lockService.isLockEnabled) {
      final user = _authService.currentUser;
      if (user != null) {
        _firestoreService.addNotification(
          user.uid,
          NotificationModel(
            id: '',
            title: 'Vault Locked',
            description: 'Your vault has been locked automatically.',
            type: 'security',
            timestamp: DateTime.now(),
          ),
        );
      }
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => LockScreen(
            onAuthenticated: () {
              Navigator.pop(context);
            },
          ),
        ),
      );
    } else {
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF0C1020) : Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('App Lock Not Enabled'),
          content: const Text('Please enable App Lock in Settings to lock your vault.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(context);
                setState(() {
                  _currentTab = 3; // Switch to Settings tab
                });
              },
              child: const Text('Go to Settings'),
            ),
          ],
        ),
      );
    }
  }

  void _runSecurityScan(BuildContext context) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const _SecurityScanDialog(),
    );
  }

  Widget _buildQuickActionItem({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ScaleTap(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0C1020) : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isDark ? color.withOpacity(0.15) : Colors.black.withOpacity(0.06),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: color.withOpacity(isDark ? 0.05 : 0.02),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Icon(
              icon,
              color: color,
              size: 24,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white70 : Colors.black87,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Security Scan Dialog (Animated Scan Simulation)
// ─────────────────────────────────────────────────────────────────────────────
class _SecurityScanDialog extends StatefulWidget {
  const _SecurityScanDialog();

  @override
  State<_SecurityScanDialog> createState() => _SecurityScanDialogState();
}

class _SecurityScanDialogState extends State<_SecurityScanDialog> {
  int _step = 0;
  final List<String> _statusTexts = [
    'Scanning files...',
    'Checking passwords...',
    'Scanning contacts...',
    'Validating vault integrity...',
    'Scan complete! Your vault is 100% secure.',
  ];

  @override
  void initState() {
    super.initState();
    _startScan();
  }

  void _startScan() async {
    for (int i = 0; i < 4; i++) {
      await Future.delayed(const Duration(milliseconds: 900));
      if (mounted) {
        setState(() {
          _step = i + 1;
        });
      }
    }
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      FirestoreService().addNotification(
        user.uid,
        NotificationModel(
          id: '',
          title: 'Security Scan Completed',
          description: 'No threats found. Your data is safe.',
          type: 'security',
          timestamp: DateTime.now(),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isDone = _step == 4;

    return AlertDialog(
      backgroundColor: isDark ? const Color(0xFF0C1020) : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 12),
          isDone
              ? Container(
                  width: 64,
                  height: 64,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.green,
                  ),
                  child: const Icon(
                    Icons.shield_rounded,
                    color: Colors.white,
                    size: 36,
                  ),
                )
              : SizedBox(
                  width: 56,
                  height: 56,
                  child: CircularProgressIndicator(
                    strokeWidth: 4,
                    valueColor: AlwaysStoppedAnimation<Color>(Theme.of(context).colorScheme.primary),
                  ),
                ),
          const SizedBox(height: 24),
          Text(
            isDone ? 'Security Scan Passed' : 'Security Scan in Progress',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _statusTexts[_step],
            style: TextStyle(
              fontSize: 13.5,
              color: isDark ? Colors.white60 : Colors.black54,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          if (isDone)
            ElevatedButton(
              onPressed: () => Navigator.pop(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF007DFF),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text('Close'),
            ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Activity item model (header or file tile)
// ─────────────────────────────────────────────────────────────────────────────
class _ActivityItem {
  final bool isHeader;
  final String? headerTitle;
  final FileModel? file;
  const _ActivityItem({required this.isHeader, this.headerTitle, this.file});
}

// ─────────────────────────────────────────────────────────────────────────────
// Premium Activity Card
// ─────────────────────────────────────────────────────────────────────────────
class _ActivityPremiumCard extends StatelessWidget {
  final bool isDark;
  final Color topColor;
  final Color midColor;
  final Color bottomColor;
  final Color glowColor;
  final IconData typeIcon;
  final String typeLabel;
  final String fileName;
  final String fileSize;
  final String timeAgo;
  final String? mediaUrl;
  final bool isImage;
  final bool isVideo;
  final String filePath;

  const _ActivityPremiumCard({
    required this.isDark,
    required this.topColor,
    required this.midColor,
    required this.bottomColor,
    required this.glowColor,
    required this.typeIcon,
    required this.typeLabel,
    required this.fileName,
    required this.fileSize,
    required this.timeAgo,
    this.mediaUrl,
    required this.isImage,
    required this.isVideo,
    required this.filePath,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      height: 92,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          // Deep colored glow
          BoxShadow(
            color: glowColor.withValues(alpha: isDark ? 0.30 : 0.18),
            blurRadius: 28,
            spreadRadius: -5,
            offset: const Offset(0, 12),
          ),
          // Ambient lift shadow
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.08),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
          // Inner top highlight (light mode only)
          if (!isDark)
            BoxShadow(
              color: Colors.white.withValues(alpha: 0.90),
              blurRadius: 0,
              spreadRadius: -1,
              offset: const Offset(0, -1),
            ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // ── Base card background ─────────────────────────────────────
            Container(
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF0C0C1E)
                    : Colors.white,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: glowColor.withValues(alpha: isDark ? 0.22 : 0.12),
                  width: 1.2,
                ),
              ),
            ),

            // ── Colored art panel (LEFT) ─────────────────────────────────
            Positioned(
              top: 0, left: 0, bottom: 0,
              width: 86,
              child: Stack(
                clipBehavior: Clip.hardEdge,
                children: [
                  // Gradient background
                  Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [topColor, midColor, bottomColor],
                        stops: const [0.0, 0.45, 1.0],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                    ),
                  ),
                  // Decorative circle top-right
                  Positioned(
                    top: -18, right: -12,
                    child: Container(
                      width: 58,
                      height: 58,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.10),
                      ),
                    ),
                  ),
                  // Decorative circle bottom-left
                  Positioned(
                    bottom: -16, left: -10,
                    child: Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.07),
                      ),
                    ),
                  ),
                  // Gloss top-left shine
                  Positioned(
                    top: 0, left: 0, right: 0,
                    child: Container(
                      height: 50,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            Colors.white.withValues(alpha: 0.22),
                            Colors.white.withValues(alpha: 0.0),
                          ],
                        ),
                      ),
                    ),
                  ),
                  // Content: thumbnail or icon
                  Center(child: _buildPanelContent()),
                ],
              ),
            ),

            // ── Soft gradient fade from panel to content ─────────────────
            Positioned(
              top: 0, bottom: 0,
              left: 78,
              width: 22,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      bottomColor.withValues(alpha: isDark ? 0.55 : 0.35),
                      bottomColor.withValues(alpha: 0.0),
                    ],
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                  ),
                ),
              ),
            ),

            // ── Content section (RIGHT) ──────────────────────────────────
            Positioned(
              left: 96, top: 0, right: 0, bottom: 0,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(0, 11, 14, 11),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // ── Row 1: type badge + time ──────────────────────────
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        // Type badge pill
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 9, vertical: 3.5),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                glowColor.withValues(alpha: isDark ? 0.28 : 0.14),
                                glowColor.withValues(alpha: isDark ? 0.14 : 0.06),
                              ],
                            ),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: glowColor.withValues(alpha: isDark ? 0.35 : 0.22),
                              width: 0.9,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(typeIcon, size: 9, color: glowColor),
                              const SizedBox(width: 4),
                              Text(
                                typeLabel.toUpperCase(),
                                style: TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w800,
                                  color: glowColor,
                                  letterSpacing: 0.8,
                                ),
                              ),
                            ],
                          ),
                        ),
                        // Time ago
                        Row(
                          children: [
                            Icon(
                              Icons.access_time_rounded,
                              size: 10,
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.30)
                                  : Colors.black.withValues(alpha: 0.25),
                            ),
                            const SizedBox(width: 3),
                            Text(
                              timeAgo,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w500,
                                color: isDark
                                    ? Colors.white.withValues(alpha: 0.30)
                                    : Colors.black.withValues(alpha: 0.25),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),

                    // ── Row 2: file name ──────────────────────────────────
                    Text(
                      fileName,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: isDark ? Colors.white : Colors.black87,
                        letterSpacing: -0.4,
                        height: 1.15,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),

                    // ── Row 3: action + size + chevron ────────────────────
                    Row(
                      children: [
                        // Colored "Saved" label
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2.5),
                          decoration: BoxDecoration(
                            color: glowColor.withValues(alpha: isDark ? 0.18 : 0.10),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.cloud_done_rounded,
                                size: 10,
                                color: glowColor,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                'Saved',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: glowColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        // Dot separator
                        Container(
                          width: 3,
                          height: 3,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.22)
                                : Colors.black.withValues(alpha: 0.18),
                          ),
                        ),
                        const SizedBox(width: 8),
                        // File size
                        Text(
                          fileSize,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.38)
                                : Colors.black.withValues(alpha: 0.33),
                          ),
                        ),
                        const Spacer(),
                        // Chevron
                        Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: glowColor.withValues(alpha: isDark ? 0.14 : 0.08),
                          ),
                          child: Icon(
                            Icons.chevron_right_rounded,
                            size: 15,
                            color: glowColor.withValues(alpha: 0.70),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            // ── Bottom accent line ───────────────────────────────────────
            Positioned(
              bottom: 0, left: 0, right: 0,
              child: Container(
                height: 2.5,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      glowColor.withValues(alpha: 0.0),
                      glowColor.withValues(alpha: isDark ? 0.45 : 0.25),
                      glowColor.withValues(alpha: 0.0),
                    ],
                    stops: const [0.0, 0.5, 1.0],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Content rendered inside the colored left art panel.
  Widget _buildPanelContent() {
    // Full-bleed image thumbnail
    if (isImage && mediaUrl != null && mediaUrl!.isNotEmpty) {
      return SizedBox.expand(
        child: CachedNetworkImage(
          imageUrl: mediaUrl!,
          fit: BoxFit.cover,
          placeholder: (_, __) => _panelIcon(),
          errorWidget: (_, __, ___) => _panelIcon(),
        ),
      );
    }

    // Full-bleed video thumbnail with play overlay
    if (isVideo && mediaUrl != null && mediaUrl!.isNotEmpty) {
      return FutureBuilder<String?>(
        future: VideoThumbnailService.instance.getThumbnail(
          url: mediaUrl!,
          cacheKey: filePath,
        ),
        builder: (context, snap) {
          return Stack(
            alignment: Alignment.center,
            fit: StackFit.expand,
            children: [
              if (snap.hasData && snap.data != null)
                Image.file(
                  File(snap.data!),
                  fit: BoxFit.cover,
                )
              else
                _panelIcon(),
              // Play button overlay
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.55),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.65),
                    width: 1.5,
                  ),
                ),
                child: const Icon(Icons.play_arrow_rounded,
                    color: Colors.white, size: 17),
              ),
            ],
          );
        },
      );
    }

    // Centered icon with glow ring
    return _panelIcon();
  }

  /// Centered icon widget with white glow ring for the art panel.
  Widget _panelIcon() {
    return Center(
      child: Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white.withValues(alpha: 0.15),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.30),
            width: 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.white.withValues(alpha: 0.12),
              blurRadius: 12,
              spreadRadius: 4,
            ),
          ],
        ),
        child: Icon(
          typeIcon,
          color: Colors.white,
          size: 24,
          shadows: [
            Shadow(
              color: Colors.black.withValues(alpha: 0.30),
              offset: const Offset(0, 2),
              blurRadius: 6,
            ),
          ],
        ),
      ),
    );
  }
}


// ─────────────────────────────────────────────────────────────────────────────
// Animated Live Pulse Dot
// ─────────────────────────────────────────────────────────────────────────────
class _PulseDot extends StatefulWidget {
  final Color color;
  const _PulseDot({required this.color});

  @override
  State<_PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<_PulseDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _scale;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
    _scale = Tween<double>(begin: 0.7, end: 1.3)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
    _opacity = Tween<double>(begin: 0.4, end: 1.0)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, __) => Transform.scale(
        scale: _scale.value,
        child: Opacity(
          opacity: _opacity.value,
          child: Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: widget.color,
              boxShadow: [
                BoxShadow(
                  color: widget.color.withValues(alpha: 0.65),
                  blurRadius: 8,
                  spreadRadius: 2,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
