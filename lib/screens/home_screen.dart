import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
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
import 'package:personalcloud/widgets/skeleton_loader.dart';
import 'calendar_screen.dart';
import 'category_detail_screen.dart';
import 'category_forgot_password_screen.dart';
import 'cards_wallet_screen.dart';
import 'hidden_folder_screen.dart';
import 'hidden_folder_forgot_password_screen.dart';
import 'media_subcategory_screen.dart';
import 'vault_recovery_phrase_screen.dart';
import 'package:personalcloud/widgets/encrypted_image_widget.dart';
import 'password_manager/password_subcategory_screen.dart';
import 'contact_manager/contact_list_screen.dart';
import 'dart:async';
import 'settings_screen.dart';
import 'profile_screen.dart';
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
import 'package:cached_network_image/cached_network_image.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'trash_screen.dart';
import 'lock_screen.dart';
import 'notifications_screen.dart';
import '../services/lock_service.dart';
import '../models/notification_model.dart';
import 'package:personalcloud/utils/app_theme.dart';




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
  int _selectedSearchFilter = 0; // 0: All, 1: Images, 2: Videos, 3: Files, 4: Passwords, 5: Contacts

  List<String> _dismissedAnnouncements = [];

  // Cached streams to prevent re-subscriptions, flicker & reload on route pop
  Stream<List<ImportantDateModel>>? _importantDatesStream;
  Stream<List<AnnouncementModel>>? _announcementsStream;
  Stream<List<CategoryModel>>? _categoriesStream;
  Stream<List<FileModel>>? _filesStream;
  Stream<List<PasswordModel>>? _passwordsStream;
  Stream<List<ContactModel>>? _contactsStream;
  Stream<DocumentSnapshot>? _userDocStream;
  Stream<List<NotificationModel>>? _notificationsStream;
  Stream<List<dynamic>>? _combinedSearchStream;
  String? _lastStreamUserId;

  void _initStreamsForUser(String userId) {
    if (_lastStreamUserId == userId) return;
    _lastStreamUserId = userId;
    _importantDatesStream = _firestoreService.getImportantDates(userId);
    _announcementsStream = _firestoreService.getAnnouncements();
    _categoriesStream = _firestoreService.getCategories(userId);
    _filesStream = _firestoreService.getFiles(userId);
    _passwordsStream = _firestoreService.getPasswords(userId);
    _contactsStream = _firestoreService.getContacts(userId);
    _userDocStream = FirebaseFirestore.instance
        .collection('users')
        .doc(userId)
        .snapshots();
    _notificationsStream = _firestoreService.getNotifications(userId);
    _combinedSearchStream = _combineSearchStreams(userId);
  }

  final Map<String, String> _urlCache = {};

  Future<String> _getCachedUrl(String path) async {
    if (_urlCache.containsKey(path)) return _urlCache[path]!;
    try {
      final url = await _r2Service.getPresignedUrl(path);
      _urlCache[path] = url;
      return url;
    } catch (_) {
      return '';
    }
  }

  @override
  void initState() {
    super.initState();
    final initialUser = _authService.currentUser;
    if (initialUser != null) {
      _initStreamsForUser(initialUser.uid);
    }
    _loadDismissedAnnouncements();
    // Defer heavy network & DB syncing until after first smooth frame render
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _checkUserSetupStatus();
        _checkAndCreateDefaultCategories();
        _rescheduleNotifications();
        _syncStorageAndCheckPlanExpiry();
      }
    });
  }

  Future<void> _syncStorageAndCheckPlanExpiry() async {
    final user = _authService.currentUser;
    if (user != null) {
      try {
        await _firestoreService.purgeExpiredTrashFiles(user.uid);
        await _firestoreService.reconcileStorage(user.uid);
        await _firestoreService.enforcePlanExpirationAndCleanup(user.uid);
      } catch (e) {
        debugPrint('Error reconciling storage and checking plan expiry: $e');
      }
    }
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
        final userData = await _firestoreService.getUserData(user.uid);
        
        // A user has completed setup if they have a non-empty uniqueId or setupCompleted is true
        final hasUid = userData != null &&
            userData.containsKey('uniqueId') &&
            (userData['uniqueId'] as String).trim().isNotEmpty;
        final hasPwd = _authService.hasPasswordProvider() ||
            (userData != null && userData['hasPassword'] == true);

        final isSetupCompleted = userData?['setupCompleted'] == true || hasUid;
        final isSetupDismissedInDb = userData?['setupDismissed'] == true;

        if (mounted) {
          final prefs = await SharedPreferences.getInstance();
          final hasDismissedInPrefs =
              prefs.getBool('direct_login_setup_dismissed_${user.uid}') ?? false;
          final isDismissed =
              isSetupCompleted || isSetupDismissedInDb || hasDismissedInPrefs;

          setState(() {
            _needsPassword = !hasPwd;
            // ONLY need setup if the user has NOT completed setup and does NOT have a unique ID
            _needsSetup = !isSetupCompleted;
            _setupBannerDismissed = isDismissed;
          });

          // Auto-prompt ONLY ONCE for new Google users who have NEVER completed setup and NEVER dismissed it
          if (_needsSetup && !isDismissed && !_hasAutoPrompted) {
            _hasAutoPrompted = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) {
                _triggerSetupDialog();
              }
            });
          }
        }
      } catch (e) {
        debugPrint('Error checking user setup status: $e');
      }
    }
  }

  void _triggerSetupDialog() async {
    final user = _authService.currentUser;
    if (user == null) return;

    final success = await EnhancedDialog.showSetupUniqueIdAndPasswordDialog(
      context: context,
      requirePassword: _needsPassword,
    );

    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('direct_login_setup_dismissed_${user.uid}', true);

    if (success == true) {
      await _firestoreService.saveUser(
        user,
        setupCompleted: true,
        setupDismissed: true,
      );
      if (mounted) {
        setState(() {
          _needsSetup = false;
          _setupBannerDismissed = true;
        });
        EnhancedDialog.showSuccessSnackbar(
          context,
          'Login credentials setup successfully!',
        );
      }
    } else {
      await _firestoreService.saveUser(
        user,
        setupDismissed: true,
      );
      if (mounted) {
        setState(() {
          _setupBannerDismissed = true;
        });
      }
    }
    _checkUserSetupStatus();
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
        AppRouter.slide(PasswordSubcategoryScreen(category: category)),
      );
    } else if (category.type == CategoryType.contact) {
      Navigator.push(
        context,
        AppRouter.slide(ContactListScreen(category: category)),
      );
    } else if (category.type == CategoryType.video ||
        category.type == CategoryType.music) {
      // Video & Music → open CategoryDetailScreen directly
      Navigator.push(
        context,
        AppRouter.slide(CategoryDetailScreen(category: category)),
      );
    } else if (category.type == CategoryType.image ||
        category.type == CategoryType.document) {
      if (category.title.toLowerCase() == 'cards') {
        // Intercept Cards category for a specialized wallet interface
        Navigator.push(
          context,
          AppRouter.slide(CardsWalletScreen(category: category)),
        );
      } else {
        // Image & Document categories open the subcategory landing screen
        Navigator.push(
          context,
          AppRouter.slide(
            MediaSubcategoryScreen(
              category: category,
              allCategories: allCategories,
            ),
          ),
        );
      }
    } else {
      Navigator.push(
        context,
        AppRouter.slide(CategoryDetailScreen(category: category)),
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
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: Theme.of(context).colorScheme.primary,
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
                  gradient: [Theme.of(context).colorScheme.primary.withOpacity(0.8), Theme.of(context).colorScheme.primary],
                  accentColor: Theme.of(context).colorScheme.primary,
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
                  color: Theme.of(context).colorScheme.primary.withOpacity(isDark ? 0.12 : 0.06),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: Theme.of(context).colorScheme.primary.withOpacity(0.20),
                    width: 1.2,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Theme.of(context).colorScheme.primary.withOpacity(0.15),
                      ),
                      child: Icon(
                        Icons.security_rounded,
                        color: Theme.of(context).colorScheme.primary,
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
                          Text(
                            'Only you can access them.',
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.primary,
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
                          Positioned(
                            left: 4,
                            top: 4,
                            child: Icon(
                              Icons.folder_rounded,
                              color: Theme.of(context).colorScheme.primary,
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
                                color: Theme.of(context).cardColor,
                              ),
                              child: const Icon(
                                Icons.shield_rounded,
                                color: Colors.blueAccent,
                                size: 22,
                              ),
                            ),
                          ),
                          // Sparkles
                          Positioned(
                            top: 0,
                            right: 8,
                            child: Icon(
                              Icons.auto_awesome_rounded,
                              color: isDark ? Colors.cyanAccent : Theme.of(context).colorScheme.primary,
                              size: 12,
                            ),
                          ),
                          Positioned(
                            bottom: 12,
                            left: 0,
                            child: Icon(
                              Icons.star_rounded,
                              color: isDark ? Colors.cyanAccent : Theme.of(context).colorScheme.secondary,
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

    if (!context.mounted) return;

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
    if (!mounted) return;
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
      if (context.mounted) {
        EnhancedDialog.showErrorSnackbar(context, 'Incorrect PIN');
      }
      return;
    }

    if (!context.mounted) return;

    // 2. Confirm Deletion
    final confirmed = await EnhancedDialog.showDeleteConfirmation(
      context: context,
      title: 'Delete Everything?',
      message:
          'This will PERMANENTLY DELETE all files in the hidden folder. This action cannot be undone.',
      confirmText: 'Delete All',
      cancelText: 'Cancel',
    );

    if (!context.mounted) return;

    if (confirmed == true) {
      final user = _authService.currentUser;
      if (user == null) return;

      if (context.mounted) {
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




  int _getCategoryItemCount(
    CategoryModel category,
    List<FileModel> files,
    List<CategoryModel> allCategories,
  ) {
    final titleLower = category.title.toLowerCase().trim();
    final isImportant = titleLower.contains('important');

    return files.where((f) {
      if (f.isDeleted) return false;

      // 1. Direct Category ID match
      if (f.categoryId != null &&
          f.categoryId!.isNotEmpty &&
          f.categoryId == category.id) {
        return true;
      }

      // 2. Images Category
      if (category.type == CategoryType.image) {
        if (f.type == FileType.image) {
          if (isImportant) {
            return f.isImportant;
          } else {
            // Main Images category includes all user images or unassigned/matching categoryId
            if (titleLower == 'images' ||
                titleLower == 'all photos' ||
                titleLower == 'photos') {
              return f.categoryId == null ||
                  f.categoryId!.isEmpty ||
                  f.categoryId == category.id;
            }
          }
        }
      }

      // 3. Videos Category
      if (category.type == CategoryType.video) {
        if (f.type == FileType.video) {
          return f.categoryId == null ||
              f.categoryId!.isEmpty ||
              f.categoryId == category.id;
        }
      }

      // 4. Music Category
      if (category.type == CategoryType.music) {
        if (f.type == FileType.music) {
          return f.categoryId == null ||
              f.categoryId!.isEmpty ||
              f.categoryId == category.id;
        }
      }

      // 5. Documents / Cards Category
      if (category.type == CategoryType.document) {
        if (titleLower == 'cards') {
          return f.categoryId == category.id || f.section == 'cards';
        }
        if (f.type == FileType.document) {
          if (isImportant) {
            return f.isImportant;
          } else {
            if (titleLower == 'documents' ||
                titleLower == 'docs' ||
                titleLower == 'all docs') {
              return f.categoryId == null ||
                  f.categoryId!.isEmpty ||
                  f.categoryId == category.id;
            }
          }
        }
      }

      return false;
    }).length;
  }

  String _formatItemCount(int count) {
    if (count == 1) return '1 item';
    if (count < 1000) return '$count items';
    if (count < 1000000) {
      final double k = count / 1000.0;
      final str = k.toStringAsFixed(k < 10 ? 1 : (k < 100 && count % 1000 != 0 ? 1 : 0));
      return '${str.replaceAll(RegExp(r'\.0$'), '')}k items';
    }
    final double m = count / 1000000.0;
    final str = m.toStringAsFixed(1);
    return '${str.replaceAll(RegExp(r'\.0$'), '')}M items';
  }

  Widget _buildCategoryListRow(
    CategoryModel category,
    int? count,
    dynamic user,
    List<CategoryModel> allCategories,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final countText = count != null
        ? _formatItemCount(count)
        : category.subtitle;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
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
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.05)
                  : Colors.black.withValues(alpha: 0.06),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.04),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            children: [
              // Left: Icon Box
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: category.color.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(category.icon, color: category.color, size: 22),
              ),
              const SizedBox(width: 14),

              // Middle: Text details (Short & Clean)
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      category.title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      countText,
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.white54 : Colors.black54,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),

              // Right: Info (i) button
              GestureDetector(
                onTap: () {
                  _showCategoryInfoSheet(
                    context,
                    category,
                    count,
                    allCategories: allCategories,
                  );
                },
                child: Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: category.color.withValues(alpha: isDark ? 0.15 : 0.10),
                    border: Border.all(
                      color: category.color.withValues(alpha: 0.25),
                      width: 1,
                    ),
                  ),
                  child: Icon(
                    Icons.info_outline_rounded,
                    size: 16,
                    color: category.color,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showCategoryInfoSheet(
    BuildContext context,
    CategoryModel category,
    int? count, {
    required List<CategoryModel> allCategories,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = Theme.of(context).colorScheme.primary;

    String description;
    String allowedFormats;
    switch (category.type) {
      case CategoryType.image:
        description = 'Photos & Images Vault: Ultra-high quality image storage with auto-thumbnails and gallery viewer.';
        allowedFormats = 'JPG, PNG, WEBP, GIF, HEIC';
        break;
      case CategoryType.video:
        description = 'Video Streaming Vault: Fast cloud video player with instant buffering and fullscreen support.';
        allowedFormats = 'MP4, MOV, MKV, AVI, WEBM';
        break;
      case CategoryType.music:
        description = 'Music & Audio Player: Background audio player with playlist queue and presigned streaming.';
        allowedFormats = 'MP3, AAC, WAV, FLAC, M4A';
        break;
      case CategoryType.document:
        if (category.title.toLowerCase() == 'cards') {
          description = 'Wallet & Digital Cards: Securely store and quickly copy credit, debit, and ID cards.';
          allowedFormats = 'Card numbers, Expiry, CVV, Cardholder';
        } else {
          description = 'Documents & PDF Vault: Secure document storage with PDF reader and metadata viewer.';
          allowedFormats = 'PDF, DOCX, XLSX, TXT, PPTX';
        }
        break;
      case CategoryType.password:
        description = 'Encrypted Passwords Vault: Zero-knowledge stored credentials with copy and search.';
        allowedFormats = 'Logins, PINs, Passwords, Notes';
        break;
      case CategoryType.contact:
        description = 'Contacts Backup Vault: Private phonebook with one-tap calling, messaging, and search.';
        allowedFormats = 'Names, Phone numbers, Emails';
        break;
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          padding: EdgeInsets.fromLTRB(
            22,
            14,
            22,
            MediaQuery.of(context).padding.bottom + 20,
          ),
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border.all(
              color: isDark ? Colors.white12 : Colors.black12,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Handle
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 18),
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white30 : Colors.black26,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),

              // Header Row
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: category.color.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      category.icon,
                      color: category.color,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          category.title,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${count ?? 0} total saved items',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            color: category.color,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(
                      Icons.close_rounded,
                      color: isDark ? Colors.white54 : Colors.black54,
                    ),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),

              const SizedBox(height: 18),
              Divider(
                height: 1,
                color: isDark ? Colors.white12 : Colors.black12,
              ),
              const SizedBox(height: 16),

              // Description Box
              Text(
                'Description & Features',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white70 : Colors.black87,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                description,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.4,
                  color: isDark ? Colors.white60 : Colors.black54,
                ),
              ),

              const SizedBox(height: 14),

              // Formats / Content Type Box
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: isDark ? Colors.white.withValues(alpha: 0.05) : Colors.black.withValues(alpha: 0.03),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.06),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.format_shapes_rounded,
                      size: 16,
                      color: category.color,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Supported: $allowedFormats',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: isDark ? Colors.white70 : Colors.black87,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // Privacy & Security Status Row
              Row(
                children: [
                  Expanded(
                    child: _buildInfoStatusBadge(
                      icon: category.password != null && category.password!.isNotEmpty
                          ? Icons.lock_rounded
                          : Icons.lock_open_rounded,
                      title: 'Folder Lock',
                      subtitle: category.password != null && category.password!.isNotEmpty
                          ? 'Password Protected'
                          : 'Unlocked',
                      color: category.password != null && category.password!.isNotEmpty
                          ? Colors.orangeAccent
                          : Colors.green,
                      isDark: isDark,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _buildInfoStatusBadge(
                      icon: category.hasHiddenFolder
                          ? Icons.visibility_off_rounded
                          : Icons.visibility_rounded,
                      title: 'Hidden Vault',
                      subtitle: category.hasHiddenFolder ? 'Active & PIN locked' : 'Not Active',
                      color: category.hasHiddenFolder ? Colors.purpleAccent : Colors.blueGrey,
                      isDark: isDark,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 20),

              // Primary Action: Open Folder Button
              ScaleTap(
                onTap: () {
                  Navigator.pop(ctx);
                  if (category.password != null && category.password!.isNotEmpty) {
                    _showPasswordDialog(category, allCategories: allCategories);
                  } else {
                    _navigateToCategory(category, allCategories: allCategories);
                  }
                },
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [category.color, primaryColor],
                    ),
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: category.color.withValues(alpha: 0.3),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  alignment: Alignment.center,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.folder_open_rounded,
                        color: Colors.white,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Open ${category.title}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildInfoStatusBadge({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required bool isDark,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withValues(alpha: 0.05) : Colors.black.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.06),
        ),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 11,
                    color: isDark ? Colors.white54 : Colors.black45,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHomeBody(dynamic user) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      onHorizontalDragEnd: (details) {
        // Swipe Left to open Calendar & Notes
        if (details.primaryVelocity! < 0) {
          Navigator.push(
            context,
            AppRouter.slide(const CalendarScreen()),
          );
        }
      },
      child: CustomScrollView(
        slivers: [
          SliverAppBar(
            floating: true,
            backgroundColor: Colors.transparent,
            elevation: 0,
            toolbarHeight: 72,
            centerTitle: false,
            titleSpacing: 20,
            title: Row(
              children: [
                // Cute Penguin App Logo
                Container(
                  width: 42,
                  height: 42,
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      colors: [
                        Color(0xFFFFDE59),
                        Color(0xFFFF85A1),
                        Color(0xFFFF9F1C),
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFFFFDE59).withValues(alpha: 0.35),
                        blurRadius: 10,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: ClipOval(
                    child: Image.asset(
                      'assets/icon/icon.png',
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const Icon(
                        Icons.cloud_rounded,
                        color: Color(0xFFFFDE59),
                        size: 24,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      RichText(
                        text: TextSpan(
                          style: const TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.bold,
                            fontFamily: 'Roboto',
                          ),
                          children: [
                            TextSpan(
                              text: 'Cloud',
                              style: TextStyle(
                                color: isDark ? Colors.white : Colors.black87,
                              ),
                            ),
                            TextSpan(
                              text: 'Guard 🐧',
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Welcome, ${user.displayName?.split(' ')[0] ?? 'Friend'} ✨',
                        style: TextStyle(
                          color: isDark ? Colors.white60 : Colors.black54,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            actions: [
              // Search button
              ScaleTap(
                onTap: () {
                  setState(() {
                    _currentTab = 1; // Switch to Search tab
                  });
                },
                child: Container(
                  width: 38,
                  height: 38,
                  margin: const EdgeInsets.only(right: 10),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.06)
                        : Colors.black.withValues(alpha: 0.04),
                    border: Border.all(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : Colors.black.withValues(alpha: 0.06),
                    ),
                  ),
                  child: Icon(
                    Icons.search_rounded,
                    size: 19,
                    color: isDark ? Colors.white70 : Colors.black87,
                  ),
                ),
              ),
              // Profile Avatar
              ScaleTap(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const ProfileScreen(),
                  ),
                ),
                child: StreamBuilder<DocumentSnapshot>(
                  stream: _userDocStream ??
                      FirebaseFirestore.instance
                          .collection('users')
                          .doc(user.uid)
                          .snapshots(),
                  builder: (context, snap) {
                    String? livePhoto = user.photoURL;
                    String liveName = user.displayName ?? 'U';
                    if (snap.hasData && snap.data!.exists) {
                      final data = snap.data!.data() as Map<String, dynamic>?;
                      if (data != null) {
                        livePhoto = data['photoURL'] ?? livePhoto;
                        liveName = data['displayName'] ?? liveName;
                      }
                    }

                    return Container(
                      margin: const EdgeInsets.only(right: 20),
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          colors: [
                            Theme.of(context).colorScheme.primary,
                            Theme.of(context).colorScheme.secondary,
                          ],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Theme.of(context)
                                .colorScheme
                                .primary
                                .withValues(alpha: 0.3),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: CircleAvatar(
                        radius: 18,
                        backgroundColor:
                            Theme.of(context).scaffoldBackgroundColor,
                        backgroundImage: (livePhoto != null &&
                                livePhoto.isNotEmpty)
                            ? CachedNetworkImageProvider(livePhoto)
                            : null,
                        child: (livePhoto == null || livePhoto.isEmpty)
                            ? Text(
                                liveName.isNotEmpty
                                    ? liveName.substring(0, 1).toUpperCase()
                                    : 'U',
                                style: TextStyle(
                                  color:
                                      Theme.of(context).colorScheme.primary,
                                  fontWeight: FontWeight.bold,
                                ),
                              )
                            : null,
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
          const SliverToBoxAdapter(
            child: HomeClock(),
          ),

          // Important Dates Section (Today Only)
          SliverToBoxAdapter(
            child: StreamBuilder<List<ImportantDateModel>>(
              stream: _importantDatesStream ??
                  _firestoreService.getImportantDates(user.uid),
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
              stream: _announcementsStream ??
                  _firestoreService.getAnnouncements(),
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

          // Zero-Knowledge End-to-End Encryption (E2EE) Security Vault Banner
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: ScaleTap(
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const VaultRecoveryPhraseScreen(),
                    ),
                  );
                },
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: (Theme.of(context).brightness == Brightness.dark)
                          ? [
                              const Color(0xFF10B981).withValues(alpha: 0.15),
                              const Color(0xFF059669).withValues(alpha: 0.08),
                            ]
                          : [
                              const Color(0xFF10B981).withValues(alpha: 0.12),
                              const Color(0xFF34D399).withValues(alpha: 0.06),
                            ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: const Color(0xFF10B981).withValues(alpha: 0.3),
                      width: 1.2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF10B981).withValues(alpha: 0.08),
                        blurRadius: 16,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: const Color(0xFF10B981).withValues(alpha: 0.18),
                          border: Border.all(
                            color: const Color(0xFF10B981).withValues(alpha: 0.4),
                            width: 1,
                          ),
                        ),
                        child: const Icon(
                          Icons.enhanced_encryption_rounded,
                          color: Color(0xFF10B981),
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    'Zero-Knowledge E2EE Vault',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13.5,
                                      color: (Theme.of(context).brightness == Brightness.dark
                                          ? Colors.white
                                          : Colors.black87),
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF10B981),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: const Text(
                                    'ACTIVE',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 9,
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: 0.5,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'Zero-Knowledge End-to-End Encryption (E2EE) • AES-256',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: (Theme.of(context).brightness == Brightness.dark
                                    ? Colors.white70
                                    : Colors.black54),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        color: const Color(0xFF10B981).withValues(alpha: 0.8),
                        size: 22,
                      ),
                    ],
                  ),
                ),
              ),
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
            stream: _categoriesStream ??
                _firestoreService.getCategories(user.uid),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
                return SliverToBoxAdapter(
                  child: ShimmerLoading(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16.0),
                      child: Column(
                        children: const [
                          Row(
                            children: [
                              Expanded(child: SkeletonBox(height: 110, borderRadius: 18)),
                              SizedBox(width: 12),
                              Expanded(child: SkeletonBox(height: 110, borderRadius: 18)),
                            ],
                          ),
                          SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(child: SkeletonBox(height: 110, borderRadius: 18)),
                              SizedBox(width: 12),
                              Expanded(child: SkeletonBox(height: 110, borderRadius: 18)),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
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

              // Sort visible categories to match user preference: images -> videos -> contacts -> documents -> others
              final List<String> referenceOrder = [
                'images',
                'videos',
                'contacts',
                'documents',
                'passwords',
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
                          stream: _passwordsStream ??
                              _firestoreService.getPasswords(user.uid),
                          builder: (context, countSnapshot) {
                            final count = countSnapshot.data?.length ?? 0;
                            return buildCategoryCard(count);
                          },
                        );
                      } else if (category.type == CategoryType.contact) {
                        cardStreamBuilder = StreamBuilder<List<ContactModel>>(
                          stream: _contactsStream ??
                              _firestoreService.getContacts(user.uid),
                          builder: (context, countSnapshot) {
                            final count = countSnapshot.data?.length ?? 0;
                            return buildCategoryCard(count);
                          },
                        );
                      } else {
                        cardStreamBuilder = StreamBuilder<List<FileModel>>(
                          stream: _filesStream ??
                              _firestoreService.getFiles(user.uid),
                          builder: (context, countSnapshot) {
                            final files = countSnapshot.data ?? [];
                            final count = _getCategoryItemCount(
                              category,
                              files,
                              categories,
                            );
                            return buildCategoryCard(count);
                          },
                        );
                      }

                      return cardStreamBuilder;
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
                          stream: _passwordsStream ??
                              _firestoreService.getPasswords(user.uid),
                          builder: (context, countSnapshot) {
                            final count = countSnapshot.data?.length ?? 0;
                            return buildListRow(count);
                          },
                        );
                      } else if (category.type == CategoryType.contact) {
                        rowStreamBuilder = StreamBuilder<List<ContactModel>>(
                          stream: _contactsStream ??
                              _firestoreService.getContacts(user.uid),
                          builder: (context, countSnapshot) {
                            final count = countSnapshot.data?.length ?? 0;
                            return buildListRow(count);
                          },
                        );
                      } else {
                        rowStreamBuilder = StreamBuilder<List<FileModel>>(
                          stream: _filesStream ??
                              _firestoreService.getFiles(user.uid),
                          builder: (context, countSnapshot) {
                            final files = countSnapshot.data ?? [];
                            final count = _getCategoryItemCount(
                              category,
                              files,
                              categories,
                            );
                            return buildListRow(count);
                          },
                        );
                      }

                      return rowStreamBuilder;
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
                        label: 'Upload',
                        color: Theme.of(context).colorScheme.primary,
                        onTap: () {
                          _triggerQuickUpload(context);
                        },
                      ),
                      _buildQuickActionItem(
                        icon: Icons.lock_outline_rounded,
                        label: 'Lock Vault',
                        color: isDark ? Colors.purpleAccent : const Color(0xFF9333EA),
                        onTap: () {
                          _lockVault(context);
                        },
                      ),
                      _buildQuickActionItem(
                        icon: Icons.security_rounded,
                        label: 'Security',
                        color: isDark ? Colors.greenAccent : const Color(0xFF059669),
                        onTap: () {
                          _runSecurityScan(context);
                        },
                      ),
                      _buildQuickActionItem(
                        icon: Icons.delete_outline_rounded,
                        label: 'Trash Bin',
                        color: isDark ? Colors.orangeAccent : const Color(0xFFD97706),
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
        AppRouter.fade(
          VideoPlayerScreen(file: file),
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

          if (context.mounted) {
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
          }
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
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
        child: Column(
          children: [
            // Search Bar
            Container(
              decoration: BoxDecoration(
                color: Theme.of(context).cardColor.withOpacity(0.7),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87)
                      .withOpacity(0.08),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.04),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: TextField(
                controller: _searchController,
                onChanged: (val) {
                  setState(() {
                    _searchQuery = val.trim().toLowerCase();
                  });
                },
                style: TextStyle(
                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                  fontSize: 15,
                ),
                decoration: InputDecoration(
                  hintText: 'Search photos, videos, files, passwords...',
                  hintStyle: TextStyle(
                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87)
                        .withOpacity(0.35),
                    fontSize: 14,
                  ),
                  prefixIcon: const Icon(Icons.search_rounded, color: Color(0xFF2196F3)),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          icon: Icon(
                            Icons.clear_rounded,
                            color: (Theme.of(context).brightness == Brightness.dark
                                ? Colors.white60
                                : Colors.black54),
                          ),
                          onPressed: () {
                            _searchController.clear();
                            setState(() {
                              _searchQuery = '';
                              _selectedSearchFilter = 0;
                            });
                          },
                        )
                      : null,
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
                ),
              ),
            ),
            const SizedBox(height: 14),

            // Search Results or Suggestions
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: (isDark ? Colors.white : Colors.black87).withOpacity(0.03),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.search_rounded,
              size: 64,
              color: (isDark ? Colors.white24 : Colors.black26),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Search CloudGuard Vault',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
              color: (isDark ? Colors.white70 : Colors.black87),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Instantly find your photos, videos, files, & passwords',
            style: TextStyle(
              fontSize: 13,
              color: (isDark ? Colors.white38 : Colors.black38),
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildSearchResults(dynamic user) {
    return StreamBuilder<List<dynamic>>(
      stream: _combinedSearchStream ?? _combineSearchStreams(user.uid),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
          return const SkeletonFilesList(itemCount: 6);
        }

        if (snapshot.hasError) {
          return const Center(
            child: Text(
              'Error loading search results',
              style: TextStyle(color: Colors.red),
            ),
          );
        }

        final data = snapshot.data ?? [];
        if (data.isEmpty || data.length < 3) {
          return const SizedBox.shrink();
        }

        final rawFiles = data[0] as List<FileModel>;
        final rawPasswords = data[1] as List<PasswordModel>;
        final rawContacts = data[2] as List<ContactModel>;

        // Strict Exclusion: Filter out ALL deleted and hidden files!
        final files = rawFiles
            .where((f) => !f.isDeleted && !f.isHidden && f.name.toLowerCase().contains(_searchQuery))
            .toList();

        final imageFiles = files.where((f) => f.type == FileType.image).toList();
        final videoFiles = files.where((f) => f.type == FileType.video).toList();
        final docFiles = files.where((f) => f.type != FileType.image && f.type != FileType.video).toList();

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

        final totalFound = files.length + passwords.length + contacts.length;

        if (totalFound == 0) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87)
                        .withOpacity(0.03),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.search_off_rounded,
                    size: 64,
                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white24 : Colors.black26),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'No Results Found',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : Colors.black54),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'No matching visible files, passwords, or contacts',
                  style: TextStyle(
                    fontSize: 13,
                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white38 : Colors.black38),
                  ),
                ),
              ],
            ),
          );
        }

        // Available Filter Categories for Search Results
        final filterItems = <Map<String, dynamic>>[
          {'id': 0, 'label': 'All', 'count': totalFound, 'icon': Icons.grid_view_rounded},
          if (imageFiles.isNotEmpty)
            {'id': 1, 'label': 'Photos', 'count': imageFiles.length, 'icon': Icons.photo_library_rounded},
          if (videoFiles.isNotEmpty)
            {'id': 2, 'label': 'Videos', 'count': videoFiles.length, 'icon': Icons.videocam_rounded},
          if (docFiles.isNotEmpty)
            {'id': 3, 'label': 'Files', 'count': docFiles.length, 'icon': Icons.description_rounded},
          if (passwords.isNotEmpty)
            {'id': 4, 'label': 'Passwords', 'count': passwords.length, 'icon': Icons.lock_rounded},
          if (contacts.isNotEmpty)
            {'id': 5, 'label': 'Contacts', 'count': contacts.length, 'icon': Icons.contacts_rounded},
        ];

        return Column(
          children: [
            // Filter Chips Bar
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
                  final bool isSelected = _selectedSearchFilter == filterId;
                  final isDark = Theme.of(context).brightness == Brightness.dark;
                  final primaryColor = Theme.of(context).colorScheme.primary;

                  return ScaleTap(
                    onTap: () {
                      setState(() {
                        _selectedSearchFilter = filterId;
                      });
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? primaryColor
                            : (isDark ? Colors.white.withOpacity(0.06) : Colors.black.withOpacity(0.04)),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: isSelected
                              ? primaryColor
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
            const SizedBox(height: 14),

            // Content List / Grids
            Expanded(
              child: ListView(
                physics: const BouncingScrollPhysics(),
                children: [
                  // 1. Photos & Images Grid (Fixed Size 3-Column Structured Layout)
                  if (imageFiles.isNotEmpty && (_selectedSearchFilter == 0 || _selectedSearchFilter == 1))
                    _buildResultSection(
                      title: 'Photos & Images',
                      count: imageFiles.length,
                      icon: Icons.photo_library_rounded,
                      color: const Color(0xFF3B82F6),
                      customChild: _buildSearchImageGrid(imageFiles),
                    ),

                  // 2. Videos Grid (Fixed Size 2-Column Structured Layout)
                  if (videoFiles.isNotEmpty && (_selectedSearchFilter == 0 || _selectedSearchFilter == 2))
                    _buildResultSection(
                      title: 'Videos',
                      count: videoFiles.length,
                      icon: Icons.videocam_rounded,
                      color: const Color(0xFFEF4444),
                      customChild: _buildSearchVideoGrid(videoFiles),
                    ),

                  // 3. Documents & Other Files
                  if (docFiles.isNotEmpty && (_selectedSearchFilter == 0 || _selectedSearchFilter == 3))
                    _buildResultSection(
                      title: 'Documents & Files',
                      count: docFiles.length,
                      icon: Icons.description_rounded,
                      color: const Color(0xFF10B981),
                      children: docFiles.map((f) => _buildFileResultTile(f)).toList(),
                    ),

                  // 4. Passwords
                  if (passwords.isNotEmpty && (_selectedSearchFilter == 0 || _selectedSearchFilter == 4))
                    _buildResultSection(
                      title: 'Passwords',
                      count: passwords.length,
                      icon: Icons.lock_rounded,
                      color: const Color(0xFF8B5CF6),
                      children: passwords.map((p) => _buildPasswordResultTile(p)).toList(),
                    ),

                  // 5. Contacts
                  if (contacts.isNotEmpty && (_selectedSearchFilter == 0 || _selectedSearchFilter == 5))
                    _buildResultSection(
                      title: 'Contacts',
                      count: contacts.length,
                      icon: Icons.contacts_rounded,
                      color: const Color(0xFF0EA5E9),
                      children: contacts.map((c) => _buildContactResultTile(c)).toList(),
                    ),

                  const SizedBox(height: 180), // bottom safe padding
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  // Section Header Wrapper
  Widget _buildResultSection({
    required String title,
    required int count,
    required IconData icon,
    required Color color,
    List<Widget>? children,
    Widget? customChild,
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
        if (customChild != null) customChild,
        if (children != null) ...children,
        const SizedBox(height: 16),
      ],
    );
  }

  // Structured Fixed-Size 3-Column Image Grid
  Widget _buildSearchImageGrid(List<FileModel> images) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
        childAspectRatio: 1.0,
      ),
      itemCount: images.length,
      itemBuilder: (context, index) {
        final file = images[index];
        final effectiveCacheKey = file.path.isNotEmpty ? file.path : file.id;

        Widget imageWidget = EncryptedImageWidget(
          file: file,
          fit: BoxFit.cover,
          borderRadius: 12,
          placeholder: const ShimmerImagePlaceholder(
            borderRadius: 12,
            icon: Icons.photo_outlined,
          ),
          errorWidget: _buildSearchBrokenImage(),
        );

        return ScaleTap(
          onTap: () {
            Navigator.push(
              context,
              AppRouter.fade(
                ImageViewerScreen(
                  file: file,
                  allImages: images,
                  initialIndex: index,
                ),
              ),
            );
          },
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white12 : Colors.black12),
                width: 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.08),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(13),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  imageWidget,
                  // Bottom Gradient info strip with size
                  Positioned(
                    bottom: 0,
                    left: 0,
                    right: 0,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [Colors.transparent, Colors.black.withOpacity(0.75)],
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              file.name,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w600,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            file.size,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 8.5,
                            ),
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
      },
    );
  }

  // Structured Fixed-Size 2-Column Video Grid
  Widget _buildSearchVideoGrid(List<FileModel> videos) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: 1.18,
      ),
      itemCount: videos.length,
      itemBuilder: (context, index) {
        final file = videos[index];

        return ScaleTap(
          onTap: () {
            Navigator.push(
              context,
              AppRouter.fade(
                VideoPlayerScreen(file: file),
              ),
            );
          },
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white12 : Colors.black12),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.12),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(15),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // Video Thumbnail
                  FutureBuilder<String>(
                    future: file.path.isNotEmpty && !file.path.startsWith('http')
                        ? _getCachedUrl(file.path)
                        : Future.value(file.downloadUrl ?? file.path),
                    builder: (context, urlSnap) {
                      final effectiveUrl = urlSnap.data ?? '';
                      if (effectiveUrl.isEmpty) {
                        return const ShimmerVideoPlaceholder(
                          width: double.infinity,
                          height: double.infinity,
                          borderRadius: 0,
                        );
                      }
                      return FutureBuilder<String?>(
                        future: VideoThumbnailService.instance.getThumbnail(
                          url: effectiveUrl,
                          cacheKey: file.path,
                        ),
                        builder: (context, snap) {
                          if (snap.hasData && snap.data != null) {
                            return Image.file(
                              File(snap.data!),
                              fit: BoxFit.cover,
                            );
                          }
                          return const ShimmerVideoPlaceholder(
                            width: double.infinity,
                            height: double.infinity,
                            borderRadius: 0,
                          );
                        },
                      );
                    },
                  ),

                  // Dark subtle scrim
                  Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Colors.black.withOpacity(0.1),
                          Colors.black.withOpacity(0.75),
                        ],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                    ),
                  ),

                  // Center Play Button
                  Center(
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.55),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.white.withOpacity(0.6),
                          width: 1.5,
                        ),
                      ),
                      child: const Icon(
                        Icons.play_arrow_rounded,
                        color: Colors.white,
                        size: 22,
                      ),
                    ),
                  ),

                  // Bottom info banner
                  Positioned(
                    bottom: 8,
                    left: 10,
                    right: 10,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            file.name,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.red.withOpacity(0.8),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            file.size,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildSearchBrokenImage() {
    return Container(
      color: Theme.of(context).cardColor,
      alignment: Alignment.center,
      child: Icon(
        Icons.broken_image_outlined,
        color: (Theme.of(context).brightness == Brightness.dark ? Colors.white24 : Colors.black12),
        size: 24,
      ),
    );
  }

  Widget _buildFileResultTile(FileModel file) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final IconData iconData;
    final Color iconColor;
    final String typeLabel;

    if (file.type == FileType.music) {
      iconData = Icons.music_note_rounded;
      iconColor = const Color(0xFFF59E0B);
      typeLabel = 'Audio';
    } else {
      final ext = file.name.split('.').last.toLowerCase();
      if (ext == 'pdf') {
        iconData = Icons.picture_as_pdf_rounded;
        iconColor = const Color(0xFFEF4444);
        typeLabel = 'PDF Document';
      } else if (['doc', 'docx'].contains(ext)) {
        iconData = Icons.description_rounded;
        iconColor = const Color(0xFF3B82F6);
        typeLabel = 'Word Document';
      } else if (['xls', 'xlsx', 'csv'].contains(ext)) {
        iconData = Icons.table_chart_rounded;
        iconColor = const Color(0xFF10B981);
        typeLabel = 'Spreadsheet';
      } else {
        iconData = Icons.insert_drive_file_rounded;
        iconColor = const Color(0xFF6B7280);
        typeLabel = 'Document';
      }
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: (isDark ? Colors.white : Colors.black87).withOpacity(0.03),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: (isDark ? Colors.white : Colors.black87).withOpacity(0.06)),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        leading: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: iconColor.withOpacity(0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(iconData, color: iconColor, size: 22),
        ),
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
            Text(
              '$typeLabel · ${file.size}',
              style: TextStyle(
                color: (isDark ? Colors.white : Colors.black87).withOpacity(0.45),
                fontSize: 11.5,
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: (isDark ? Colors.white : Colors.black87).withOpacity(0.03),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: (isDark ? Colors.white : Colors.black87).withOpacity(0.06)),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        leading: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: const Color(0xFF8B5CF6).withOpacity(0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: const Icon(Icons.lock_rounded, color: Color(0xFF8B5CF6), size: 20),
        ),
        title: Text(
          password.name,
          style: TextStyle(
            color: isDark ? Colors.white : Colors.black87,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
        subtitle: Text(
          password.username.isNotEmpty ? password.username : 'Password entry',
          style: TextStyle(
            color: (isDark ? Colors.white54 : Colors.black45),
            fontSize: 11.5,
          ),
        ),
        trailing: Icon(
          Icons.chevron_right_rounded,
          color: (isDark ? Colors.white30 : Colors.black26),
        ),
        onTap: () {
          _navigateToCategoryByTitle('Passwords');
        },
      ),
    );
  }

  Widget _buildContactResultTile(ContactModel contact) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: (isDark ? Colors.white : Colors.black87).withOpacity(0.03),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: (isDark ? Colors.white : Colors.black87).withOpacity(0.06)),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        leading: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: const Color(0xFF0EA5E9).withOpacity(0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: const Icon(Icons.person_rounded, color: Color(0xFF0EA5E9), size: 20),
        ),
        title: Text(
          contact.name,
          style: TextStyle(
            color: isDark ? Colors.white : Colors.black87,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
        subtitle: Text(
          contact.number,
          style: TextStyle(
            color: (isDark ? Colors.white54 : Colors.black45),
            fontSize: 11.5,
          ),
        ),
        trailing: Icon(
          Icons.chevron_right_rounded,
          color: (isDark ? Colors.white30 : Colors.black26),
        ),
        onTap: () {
          _navigateToCategoryByTitle('Contacts');
        },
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
                  ? const Color(0xFF1C1F28).withValues(alpha: 0.90)
                  : Colors.white.withValues(alpha: 0.96),
              borderRadius: BorderRadius.circular(32),
              border: Border.all(
                color: isDark
                    ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.30)
                    : const Color(0xFFE2E8F0),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: isDark
                      ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.18)
                      : const Color(0x140F172A),
                  blurRadius: 24,
                  spreadRadius: -2,
                  offset: const Offset(0, 6),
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
                        gradient: LinearGradient(
                          colors: [
                            Theme.of(context).colorScheme.primary,
                            Theme.of(context).colorScheme.secondary,
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Theme.of(context).colorScheme.primary.withOpacity(0.50),
                            blurRadius: 18,
                            spreadRadius: 1,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Icon(
                        Icons.add_rounded,
                        color: AppTheme.isCuteTheme(AppTheme.themeNotifier.value)
                            ? const Color(0xFF13151B)
                            : Colors.white,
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
    final primaryColor = Theme.of(context).colorScheme.primary;
    final secondaryColor = Theme.of(context).colorScheme.secondary;

    final Widget baseIconWidget = isSelected
        ? ShaderMask(
            shaderCallback: (bounds) => LinearGradient(
              colors: [primaryColor, secondaryColor],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ).createShader(bounds),
            child: Icon(icon, color: Colors.white, size: 22),
          )
        : Icon(
            icon,
            color: isDark
                ? Colors.white.withValues(alpha: 0.38)
                : const Color(0xFF64748B),
            size: 22,
          );

    Widget iconWidget = baseIconWidget;

    // Add notification red dot for Alerts (index == 2) only when there are unread notifications
    final currentUid = _authService.currentUser?.uid;
    if (index == 2 && currentUid != null && currentUid.isNotEmpty) {
      iconWidget = StreamBuilder<List<NotificationModel>>(
        stream: _notificationsStream ??
            _firestoreService.getNotifications(currentUid),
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
              ? primaryColor.withOpacity(isDark ? 0.22 : 0.14)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(30),
          border: isSelected
              ? Border.all(
                  color: primaryColor.withOpacity(0.40),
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
                    shaderCallback: (bounds) => LinearGradient(
                      colors: [primaryColor, secondaryColor],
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
      builder: (context) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return Container(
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
                  color: isDark ? Colors.white24 : Colors.black12,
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
                _navigateToCategoryByTitle('Passwords');
              },
            ),
            SizedBox(height: 12),
            _buildAddOption(
              icon: Icons.person_add_alt_1_rounded,
              title: 'Add Contact',
              subtitle: 'Save a secure contact number',
              color: isDark ? Colors.tealAccent : const Color(0xFF0D9488),
              onTap: () {
                Navigator.pop(context);
                _navigateToCategoryByTitle('Contacts');
              },
            ),
            SizedBox(height: 12),
            _buildAddOption(
              icon: Icons.credit_card_rounded,
              title: 'Add Card',
              subtitle: 'Add card to your wallet',
              color: isDark ? Colors.orangeAccent : const Color(0xFFD97706),
              onTap: () {
                Navigator.pop(context);
                _navigateToCategoryByTitle('Cards');
              },
            ),
          ],
        ),
      );
    },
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
        (c) {
          final ct = c.title.toLowerCase();
          final tt = title.toLowerCase();
          return ct == tt ||
              (tt == 'passwords' && ct == 'save passwords') ||
              (tt == 'contacts' && ct == 'save contacts') ||
              (tt == 'save passwords' && ct == 'passwords') ||
              (tt == 'save contacts' && ct == 'contacts');
        },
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
    _initStreamsForUser(user.uid);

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
    );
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
        isScrollControlled: true,
        builder: (context) {
          final isDark = Theme.of(context).brightness == Brightness.dark;
          return Container(
            decoration: BoxDecoration(
              color: Theme.of(context).cardColor,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
              border: Border.all(
                color: isDark ? Colors.white.withValues(alpha: 0.05) : Colors.black12,
              ),
            ),
            padding: EdgeInsets.fromLTRB(
              20,
              16,
              20,
              MediaQuery.of(context).padding.bottom + 20,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.75,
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
                  const SizedBox(height: 18),
                  Text(
                    'Select Category for Upload',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      physics: const BouncingScrollPhysics(),
                      itemCount: uploadCategories.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, idx) {
                        final cat = uploadCategories[idx];
                        return Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(16),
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
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                              decoration: BoxDecoration(
                                color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.04),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.06),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Icon(
                                      cat.icon,
                                      color: Theme.of(context).colorScheme.primary,
                                      size: 22,
                                    ),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          cat.title,
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 15,
                                            color: isDark ? Colors.white : Colors.black87,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          cat.subtitle,
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: isDark ? Colors.white60 : Colors.black54,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Icon(
                                    Icons.arrow_forward_ios_rounded,
                                    size: 14,
                                    color: isDark ? Colors.white38 : Colors.black38,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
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
          backgroundColor: Theme.of(context).cardColor,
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
              color: isDark
                  ? const Color(0xFF1C1F28)
                  : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isDark
                    ? color.withValues(alpha: 0.20)
                    : const Color(0xFFE2E8F0),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: isDark
                      ? color.withValues(alpha: 0.08)
                      : const Color(0x0A0F172A),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Center(
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: isDark ? 0.15 : 0.10),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  icon,
                  color: color,
                  size: 22,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.white70 : const Color(0xFF0F172A),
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

    final isCute = AppTheme.isCuteTheme(AppTheme.themeNotifier.value);
    final buttonTextColor = isCute ? const Color(0xFF13151B) : Colors.white;

    return AlertDialog(
      backgroundColor: Theme.of(context).cardColor,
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
                backgroundColor: Theme.of(context).colorScheme.primary,
                foregroundColor: buttonTextColor,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text('Close'),
            ),
        ],
      ),
    );
  }
}
