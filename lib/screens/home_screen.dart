import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:personalcloud/widgets/scale_tap.dart'; // Also adding ScaleTap import while I am here
import 'package:intl/intl.dart';
import 'package:personalcloud/models/category_model.dart';
import 'package:personalcloud/models/file_model.dart';

import 'package:personalcloud/models/important_date_model.dart';
import 'package:personalcloud/widgets/category_card.dart';
import 'package:personalcloud/widgets/add_category_sheet.dart';
import 'package:personalcloud/widgets/mini_player.dart';
import 'package:personalcloud/widgets/enhanced_dialogs.dart';
import 'calendar_screen.dart';
import 'category_detail_screen.dart';
import 'category_forgot_password_screen.dart';
import 'hidden_folder_screen.dart';
import 'hidden_folder_forgot_password_screen.dart';
import 'settings_screen.dart';
import '../services/auth_service.dart';
import '../services/firestore_service.dart';
import '../services/r2_service.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final FirestoreService _firestoreService = FirestoreService();
  final AuthService _authService = AuthService();
  final CloudflareR2Service _r2Service = CloudflareR2Service();

  @override
  void initState() {
    super.initState();
    _checkAndCreateDefaultCategories();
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
          print('Error checking categories: $e');
        }
      }
    }
  }

  void _showAddCategorySheet() async {
    final CategoryModel? newCategory = await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => const AddCategorySheet(),
    );

    if (newCategory != null) {
      final user = _authService.currentUser;
      if (user != null) {
        await _firestoreService.addCategory(user.uid, newCategory);
        // No need to setState, StreamBuilder will update automatically
      }
    }
  }

  void _navigateToCategory(CategoryModel category) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => CategoryDetailScreen(category: category),
      ),
    );
  }

  void _handleForgotPassword(CategoryModel category) async {
    // Close the password dialog first
    Navigator.pop(context);

    // Navigate to the Forgot Password Screen
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => CategoryForgotPasswordScreen(category: category),
      ),
    );
  }

  void _showPasswordDialog(CategoryModel category) async {
    final password = await EnhancedDialog.showPasswordDialog(
      context: context,
      title: category.title,
      subtitle: 'Enter PIN to unlock this category',
      showForgotPassword: true,
      onForgotPassword: () => _handleForgotPassword(category),
    );

    if (password != null) {
      if (password == category.password) {
        _navigateToCategory(category);
      } else {
        EnhancedDialog.showErrorSnackbar(context, 'Incorrect PIN');
      }
    }
  }

  void _showHiddenFolderOptions(CategoryModel category) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Handle bar
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey[300],
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 24),

            // Title
            Text(
              'Hidden Folder Options',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Colors.grey[800],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              category.title,
              style: TextStyle(fontSize: 14, color: Colors.grey[600]),
            ),
            const SizedBox(height: 24),

            // Options
            if (!category.hasHiddenFolder) ...[
              // Create Hidden Folder
              _buildHiddenFolderOption(
                icon: Icons.create_new_folder_rounded,
                title: 'Create Hidden Folder',
                subtitle: 'Secure files with numeric PIN',
                gradient: [Colors.amber.shade400, Colors.amber.shade700],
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
                onTap: () {
                  Navigator.pop(context);
                  _removeHiddenFolder(category);
                },
              ),
            ],
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Widget _buildHiddenFolderOption({
    required IconData icon,
    required String title,
    required String subtitle,
    required List<Color> gradient,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          border: Border.all(color: Colors.grey.shade200),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: gradient),
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: gradient[0].withOpacity(0.3),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Icon(icon, color: Colors.white, size: 24),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(fontSize: 13, color: Colors.grey[600]),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.arrow_forward_ios_rounded,
              size: 16,
              color: Colors.grey[400],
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
        icon: category.icon,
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
    Navigator.pop(context); // Close the PIN dialog first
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
        // Show loading snackbar because this might take time
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Deleting hidden files... please wait'),
            duration: Duration(
              minutes: 1,
            ), // Long duration, we'll hide it later
            backgroundColor: Colors.blue,
          ),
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
              print('Error deleting R2 file ${file.path}: $e');
            }
          }
          // Delete from Firestore
          await _firestoreService.deleteFile(user.uid, file.id);
        }

        // 5. Update Category to remove hidden folder
        final updatedCategory = CategoryModel(
          id: category.id,
          title: category.title,
          icon: category.icon,
          color: category.color,
          subtitle: category.subtitle,
          type: category.type,
          password: category.password,
          hasHiddenFolder: false,
          hiddenFolderPassword: null,
        );

        await _firestoreService.updateCategory(user.uid, updatedCategory);

        if (mounted) {
          ScaffoldMessenger.of(context).hideCurrentSnackBar();
          EnhancedDialog.showSuccessSnackbar(
            context,
            'Hidden folder and all its files removed',
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).hideCurrentSnackBar();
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

  void _showProfileSheet(BuildContext context, dynamic user) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) {
        return Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Grip handle
              Center(
                child: Container(
                  margin: const EdgeInsets.only(top: 12, bottom: 20),
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey[300],
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),

              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  children: [
                    // Profile Info
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.blueAccent.withOpacity(0.5),
                              width: 2,
                            ),
                          ),
                          child: CircleAvatar(
                            radius: 30,
                            backgroundColor: Colors.blueAccent.withOpacity(0.1),
                            backgroundImage: user.photoURL != null
                                ? NetworkImage(user.photoURL!)
                                : null,
                            child: user.photoURL == null
                                ? Text(
                                    user.displayName
                                            ?.substring(0, 1)
                                            .toUpperCase() ??
                                        'U',
                                    style: const TextStyle(
                                      fontSize: 24,
                                      color: Colors.blueAccent,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  )
                                : null,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                user.displayName ?? 'User',
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.black87,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                user.email ?? '',
                                style: TextStyle(
                                  fontSize: 14,
                                  color: Colors.grey[600],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 32),

                    // Storage Usage Card
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF7F8FC),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: StreamBuilder<List<FileModel>>(
                        stream: _firestoreService.getFiles(user.uid),
                        builder: (context, snapshot) {
                          int totalBytes = 0;
                          int fileCount = 0;

                          if (snapshot.hasData) {
                            final files = snapshot.data!;
                            fileCount = files.length;
                            for (var file in files) {
                              // We need to store exact bytes for total calculation ideally,
                              // but `size` in FileModel is a formatted string (bad design choice previously made).
                              // However, for now we can't easily reverse it accurately.
                              // Wait, FileModel ONLY has formatted size string?
                              // Let's check FileModel. Yes: "final String size".
                              // This makes accurate calc impossible without refactoring FileModel or storing raw bytes.
                              //
                              // Workaround: We will just count items for now or try to parse the string roughly.
                              // "10.2 MB".
                              // Let's rely on file count for precision and "Approx Usage" if parsing.

                              final parts = file.size.split(' ');
                              if (parts.length == 2) {
                                double val = double.tryParse(parts[0]) ?? 0;
                                String unit = parts[1].toUpperCase();
                                int multiplier = 1;
                                if (unit == 'KB') multiplier = 1024;
                                if (unit == 'MB') multiplier = 1024 * 1024;
                                if (unit == 'GB')
                                  multiplier = 1024 * 1024 * 1024;
                                totalBytes += (val * multiplier).toInt();
                              }
                            }
                          }

                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.all(8),
                                        decoration: BoxDecoration(
                                          color: Colors.blue.withOpacity(0.1),
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(
                                          Icons.cloud_outlined,
                                          color: Colors.blue,
                                          size: 20,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      const Text(
                                        'Storage Used',
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w600,
                                          color: Colors.black87,
                                        ),
                                      ),
                                    ],
                                  ),
                                  Text(
                                    _formatBytes(totalBytes, 2),
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.blue,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 16),
                              LinearProgressIndicator(
                                value:
                                    totalBytes /
                                    (10 *
                                        1024 *
                                        1024 *
                                        1024), // Assuming 10GB limit example
                                backgroundColor: Colors.blue.withOpacity(0.1),
                                valueColor: const AlwaysStoppedAnimation<Color>(
                                  Colors.blue,
                                ),
                                borderRadius: BorderRadius.circular(10),
                                minHeight: 8,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                '$fileCount files stored',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: Colors.grey[500],
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),

                    const SizedBox(height: 24),

                    // Options
                    _buildProfileOption(
                      icon: Icons.settings_outlined,
                      title: 'Settings',
                      onTap: () {
                        Navigator.pop(context);
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => const SettingsScreen(),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 16),
                    _buildProfileOption(
                      icon: Icons.logout_rounded,
                      title: 'Log Out',
                      color: Colors.redAccent,
                      onTap: () async {
                        Navigator.pop(context); // Close sheet
                        await AuthService().signOut();
                      },
                    ),
                    const SizedBox(height: 48),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildProfileOption({
    required IconData icon,
    required String title,
    required VoidCallback onTap,
    Color color = Colors.black87,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        decoration: BoxDecoration(
          border: Border.all(color: Colors.grey[200]!),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 24),
            const SizedBox(width: 16),
            Text(
              title,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
            const Spacer(),
            Icon(
              Icons.arrow_forward_ios_rounded,
              size: 16,
              color: Colors.grey[300],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = _authService.currentUser;
    if (user == null) {
      return const Center(
        child: CircularProgressIndicator(),
      ); // Should not happen if correctly routed
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FC),
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverAppBar(
              floating: true,
              backgroundColor: Colors.transparent,
              elevation: 0,
              centerTitle: false,
              title: Padding(
                padding: const EdgeInsets.only(left: 8.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Personal Cloud',
                      style: TextStyle(
                        color: Colors.black87,
                        fontWeight: FontWeight.bold,
                        fontSize: 26,
                      ),
                    ),
                    if (user?.displayName != null)
                      Text(
                        'Welcome, ${user!.displayName!.split(' ')[0]}',
                        style: TextStyle(
                          color: Colors.grey[600],
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                  ],
                ),
              ),
              actions: [
                ScaleTap(
                  onTap: () =>
                      user != null ? _showProfileSheet(context, user) : null,
                  child: Container(
                    margin: const EdgeInsets.only(right: 20),
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Colors.blueAccent.withOpacity(0.5),
                        width: 2,
                      ),
                    ),
                    child: CircleAvatar(
                      radius: 18,
                      backgroundColor: Colors.blueAccent.withOpacity(0.1),
                      backgroundImage: user?.photoURL != null
                          ? NetworkImage(user!.photoURL!)
                          : null,
                      child: user?.photoURL == null
                          ? Text(
                              user?.displayName
                                      ?.substring(0, 1)
                                      .toUpperCase() ??
                                  'U',
                              style: const TextStyle(
                                color: Colors.blueAccent,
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
              child: StreamBuilder(
                stream: Stream.periodic(const Duration(seconds: 1)),
                builder: (context, snapshot) {
                  final now = DateTime.now();
                  final dateStr = DateFormat('EEEE, d MMMM').format(now);
                  final timeStr = DateFormat('hh:mm a').format(now);

                  return Padding(
                    padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                    child: GestureDetector(
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => const CalendarScreen(),
                          ),
                        );
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.02),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.calendar_today_outlined,
                                  size: 16,
                                  color: Colors.blueAccent.withOpacity(0.7),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  dateStr,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.grey[700],
                                  ),
                                ),
                              ],
                            ),
                            Row(
                              children: [
                                Icon(
                                  Icons.access_time_rounded,
                                  size: 16,
                                  color: Colors.orange.withOpacity(0.7),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  timeStr,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.grey[700],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ).animate().fadeIn(duration: 500.ms).slideY(begin: -0.2, end: 0),
            ),

            // Important Dates Section (Today Only)
            SliverToBoxAdapter(
              child: StreamBuilder<List<ImportantDateModel>>(
                stream: _firestoreService.getImportantDates(user.uid),
                builder: (context, snapshot) {
                  if (!snapshot.hasData || snapshot.data!.isEmpty) {
                    return const SizedBox.shrink();
                  }

                  final now = DateTime.now();
                  final tomorrow = now.add(const Duration(days: 1));
                  final allDates = snapshot.data!;

                  final todayDates = allDates.where((d) {
                    return d.date.month == now.month && d.date.day == now.day;
                  }).toList();

                  final tomorrowDates = allDates.where((d) {
                    return d.date.month == tomorrow.month &&
                        d.date.day == tomorrow.day;
                  }).toList();

                  if (todayDates.isEmpty && tomorrowDates.isEmpty) {
                    return const SizedBox.shrink();
                  }

                  // Local helper for building date cards
                  Widget buildDateCard(ImportantDateModel date, bool isToday) {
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
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: color.withOpacity(0.2),
                          width: 1,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: color.withOpacity(0.05),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: color.withOpacity(0.1),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(icon, size: 16, color: color),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              date.title,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                                color: Colors.black87,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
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
                    padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (todayDates.isNotEmpty) ...[
                          const Text(
                            "Today's Special",
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: Colors.grey,
                              letterSpacing: 0.5,
                            ),
                          ),
                          const SizedBox(height: 8),
                          ...todayDates.map((d) => buildDateCard(d, true)),
                          const SizedBox(height: 16),
                        ],
                        if (tomorrowDates.isNotEmpty) ...[
                          const Text(
                            "Upcoming Specials",
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: Colors.grey,
                              letterSpacing: 0.5,
                            ),
                          ),
                          const SizedBox(height: 8),
                          ...tomorrowDates.map((d) => buildDateCard(d, false)),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ),

            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Categories',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: Colors.grey[800],
                      ),
                    ),
                    ScaleTap(
                      onTap: _showAddCategorySheet,
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.05),
                              blurRadius: 5,
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.add,
                          color: Color(0xFF6C63FF),
                          size: 20,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            StreamBuilder<List<CategoryModel>>(
              stream: _firestoreService.getCategories(user.uid),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const SliverToBoxAdapter(
                    child: Center(child: CircularProgressIndicator()),
                  );
                }

                if (snapshot.hasError) {
                  return SliverToBoxAdapter(
                    child: Center(child: Text('Error: ${snapshot.error}')),
                  );
                }

                final categories = snapshot.data ?? [];

                if (categories.isEmpty) {
                  return const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.all(20.0),
                      child: Center(
                        child: Text("No categories found. Create one!"),
                      ),
                    ),
                  );
                }

                return SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate((context, index) {
                      final category = categories[index];

                      return CategoryCard(
                            title: category.title,
                            icon: category.icon,
                            color: category.color,
                            subtitle: category.subtitle,
                            hasHiddenFolder: category.hasHiddenFolder,
                            onTap: () {
                              if (category.password != null &&
                                  category.password!.isNotEmpty) {
                                _showPasswordDialog(category);
                              } else {
                                _navigateToCategory(category);
                              }
                            },
                            onLongPress: () {
                              _showHiddenFolderOptions(category);
                            },
                          )
                          .animate()
                          .fadeIn(duration: 400.ms, delay: (100 * index).ms)
                          .slideX(begin: 0.1, end: 0);
                    }, childCount: categories.length),
                  ),
                );
              },
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 100)),
          ],
        ),
      ),
      bottomNavigationBar: const MiniPlayer(),
    );
  }

  String _formatDuration(Duration duration) {
    if (duration.inDays > 0) return '${duration.inDays}d';
    if (duration.inHours > 0) return '${duration.inHours}h';
    return '${duration.inMinutes}m';
  }
}
