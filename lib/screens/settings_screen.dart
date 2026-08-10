import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:personalcloud/services/auth_service.dart';
import 'package:personalcloud/services/lock_service.dart';
import 'package:personalcloud/services/upload_quality_service.dart';
import 'package:personalcloud/widgets/enhanced_dialogs.dart';
import 'package:personalcloud/screens/onboarding_screen.dart';
import 'package:personalcloud/services/firestore_service.dart';
import 'package:personalcloud/widgets/scale_tap.dart';
import 'package:personalcloud/main.dart';
import 'package:personalcloud/services/r2_service.dart';
import 'package:personalcloud/screens/purchase_storage_screen.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

class SettingsScreen extends StatefulWidget {
  final bool isTab;
  const SettingsScreen({super.key, this.isTab = false});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final AuthService _authService = AuthService();
  final FirestoreService _firestoreService = FirestoreService();
  final CloudflareR2Service _r2Service = CloudflareR2Service();
  
  bool _isUploadingProfile = false;

  Future<void> _updateProfilePicture() async {
    final picker = ImagePicker();
    final pickedFile = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 80,
    );

    if (pickedFile == null) return;

    setState(() {
      _isUploadingProfile = true;
    });

    final file = File(pickedFile.path);
    final user = _authService.currentUser;

    if (user == null) return;

    try {
      final result = await _r2Service.uploadFile(
        file,
        user.uid,
        'profile',
      );

      await user.updatePhotoURL(result.downloadUrl);

      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .update({'photoURL': result.downloadUrl});

      if (mounted) {
        EnhancedDialog.showSuccessSnackbar(context, 'Profile picture updated successfully!');
      }
    } catch (e) {
      if (mounted) {
        EnhancedDialog.showErrorSnackbar(context, 'Failed to update profile picture: $e');
      }
    } finally {
      if (mounted) {
        setState(() {
          _isUploadingProfile = false;
        });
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

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final user = _authService.currentUser;

    if (user == null) {
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF020813) : const Color(0xFFF3F4F6),
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                child: Row(
                  children: [
                    if (!widget.isTab) ...[
                      GestureDetector(
                        onTap: () => Navigator.pop(context),
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          margin: const EdgeInsets.only(right: 16),
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xFF0C1020) : Colors.white,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: isDark ? Colors.white10 : Colors.black12,
                              width: 1.2,
                            ),
                          ),
                          child: Icon(
                            Icons.arrow_back_rounded,
                            color: isDark ? Colors.white : const Color(0xFF020813),
                            size: 20,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),

            SliverToBoxAdapter(
              child: StreamBuilder<DocumentSnapshot>(
                stream: FirebaseFirestore.instance
                    .collection('users')
                    .doc(user.uid)
                    .snapshots(),
                builder: (context, snapshot) {
                  String name = user.displayName ?? 'User';
                  String email = user.email ?? '';
                  String? photoURL = user.photoURL;
                  int maxStorage = 100 * 1024 * 1024;

                  if (snapshot.hasData && snapshot.data!.exists) {
                    final data = snapshot.data!.data() as Map<String, dynamic>?;
                    if (data != null) {
                      name = data['displayName'] ?? name;
                      email = data['email'] ?? email;
                      photoURL = data['photoURL'] ?? photoURL;
                      maxStorage = (data['maxStorage'] ?? maxStorage) as int;
                    }
                  }

                  final isPremium = maxStorage > 100 * 1024 * 1024;

                  return Padding(
                    padding: const EdgeInsets.all(20),
                    child: Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF0C1020) : Colors.white,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: isDark ? Colors.white.withOpacity(0.05) : Colors.black.withOpacity(0.05),
                          width: 1.2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(isDark ? 0.3 : 0.05),
                            blurRadius: 15,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          Stack(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(3),
                                decoration: const BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: LinearGradient(
                                    colors: [Color(0xFF007DFF), Color(0xFF8A00FF)],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                ),
                                child: CircleAvatar(
                                  radius: 40,
                                  backgroundColor: isDark ? const Color(0xFF020813) : Colors.white,
                                  backgroundImage: photoURL != null
                                      ? CachedNetworkImageProvider(photoURL)
                                      : null,
                                  child: photoURL == null
                                      ? Text(
                                          name.isNotEmpty ? name.substring(0, 1).toUpperCase() : 'U',
                                          style: const TextStyle(
                                            fontSize: 32,
                                            color: Color(0xFF007DFF),
                                            fontWeight: FontWeight.bold,
                                          ),
                                        )
                                      : null,
                                ),
                              ),
                              Positioned(
                                bottom: 0,
                                right: 0,
                                child: GestureDetector(
                                  onTap: _isUploadingProfile ? null : _updateProfilePicture,
                                  child: Container(
                                    padding: const EdgeInsets.all(6),
                                    decoration: const BoxDecoration(
                                      color: Color(0xFF007DFF),
                                      shape: BoxShape.circle,
                                    ),
                                    child: _isUploadingProfile
                                        ? const SizedBox(
                                            width: 12,
                                            height: 12,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: Colors.white,
                                            ),
                                          )
                                        : const Icon(
                                            Icons.camera_alt_rounded,
                                            color: Colors.white,
                                            size: 14,
                                          ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(width: 20),

                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        name,
                                        style: TextStyle(
                                          fontSize: 20,
                                          fontWeight: FontWeight.bold,
                                          color: isDark ? Colors.white : Colors.black87,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    if (isPremium) ...[
                                      const SizedBox(width: 6),
                                      const Icon(
                                        Icons.verified_rounded,
                                        color: Color(0xFF007DFF),
                                        size: 18,
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  email,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    color: isDark ? Colors.white60 : Colors.black54,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                if (isPremium) ...[
                                  const SizedBox(height: 10),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF8A00FF).withOpacity(0.12),
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(
                                        color: const Color(0xFF8A00FF).withOpacity(0.2),
                                      ),
                                    ),
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.workspace_premium_rounded,
                                          color: Color(0xFFB96FFF),
                                          size: 14,
                                        ),
                                        SizedBox(width: 4),
                                        Text(
                                          'Premium User',
                                          style: TextStyle(
                                            color: Color(0xFFB96FFF),
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),

            SliverToBoxAdapter(
              child: FutureBuilder<Map<String, int>>(
                future: _firestoreService.getUserStorageInfo(user.uid),
                builder: (context, snapshot) {
                  int usedBytes = 0;
                  int maxBytes = 1 * 1024 * 1024 * 1024;

                  if (snapshot.hasData) {
                    usedBytes = snapshot.data!['usedStorage']!;
                    maxBytes = snapshot.data!['maxStorage']!;
                  }

                  final double percentage = maxBytes > 0 ? (usedBytes / maxBytes) : 0.0;
                  final String percentageText = '${(percentage * 100).toStringAsFixed(1)}%';
                  final String usedStr = _formatBytes(usedBytes, 1);
                  final String maxStr = _formatBytes(maxBytes, 0);

                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF0C1020) : Colors.white,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: isDark ? Colors.white.withOpacity(0.05) : Colors.black.withOpacity(0.05),
                          width: 1.2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(isDark ? 0.3 : 0.05),
                            blurRadius: 15,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF007DFF).withOpacity(0.12),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.cloud_outlined,
                                  color: Color(0xFF007DFF),
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: 14),
                              Text(
                                'Storage Overview',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: isDark ? Colors.white : Colors.black87,
                                ),
                              ),
                              const Spacer(),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF007DFF).withOpacity(0.08),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: const Color(0xFF007DFF).withOpacity(0.15),
                                  ),
                                ),
                                child: Text(
                                  '$usedStr / $maxStr',
                                  style: const TextStyle(
                                    color: Color(0xFF007DFF),
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 20),

                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: LinearProgressIndicator(
                              value: percentage,
                              backgroundColor: isDark ? Colors.white10 : Colors.black.withOpacity(0.05),
                              valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF007DFF)),
                              minHeight: 8,
                            ),
                          ),
                          const SizedBox(height: 8),

                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                '0 GB',
                                style: TextStyle(
                                  color: isDark ? Colors.white30 : Colors.black38,
                                  fontSize: 11,
                                ),
                              ),
                              Text(
                                maxStr,
                                style: TextStyle(
                                  color: isDark ? Colors.white30 : Colors.black38,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 18),

                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: const Color(0xFF007DFF).withOpacity(0.05),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: const Color(0xFF007DFF).withOpacity(0.08),
                              ),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF007DFF).withOpacity(0.12),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.donut_large_rounded,
                                    color: Color(0xFF007DFF),
                                    size: 18,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      RichText(
                                        text: TextSpan(
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            color: isDark ? Colors.white70 : Colors.black87,
                                            fontFamily: 'Roboto',
                                          ),
                                          children: [
                                            const TextSpan(text: 'You are using '),
                                            TextSpan(
                                              text: percentageText,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.bold,
                                                color: Color(0xFF007DFF),
                                              ),
                                            ),
                                            const TextSpan(text: ' of your total storage'),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'Keep your files safe in CloudGuard.',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: isDark ? Colors.white38 : Colors.black38,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 18),

                          ScaleTap(
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const PurchaseStorageScreen(),
                                ),
                              );
                            },
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(16),
                                gradient: const LinearGradient(
                                  colors: [Color(0xFF5582FF), Color(0xFF8A00FF)],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                              ),
                              child: const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.arrow_upward_rounded,
                                    color: Colors.white,
                                    size: 18,
                                  ),
                                  SizedBox(width: 8),
                                  Text(
                                    'Upgrade Storage',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),

            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                child: Container(
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF0C1020) : Colors.white,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: isDark ? Colors.white.withOpacity(0.05) : Colors.black.withOpacity(0.05),
                      width: 1.2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(isDark ? 0.3 : 0.05),
                        blurRadius: 15,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      _buildMenuTile(
                        icon: Icons.settings_outlined,
                        iconBg: const Color(0xFF007DFF).withOpacity(0.12),
                        iconColor: const Color(0xFF007DFF),
                        title: 'Settings',
                        subtitle: 'Manage your preferences',
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => const GeneralSettingsScreen(),
                            ),
                          );
                        },
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: Divider(
                          height: 1,
                          thickness: 1,
                          color: isDark ? Colors.white.withOpacity(0.04) : Colors.black.withOpacity(0.04),
                        ),
                      ),
                      _buildMenuTile(
                        icon: Icons.help_outline_rounded,
                        iconBg: const Color(0xFF8A00FF).withOpacity(0.12),
                        iconColor: const Color(0xFF8A00FF),
                        title: 'Help & Support',
                        subtitle: 'Get help and contact support',
                        onTap: () {
                          _showHelpDialog(context);
                        },
                        isLast: true,
                      ),
                    ],
                  ),
                ),
              ),
            ),

            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Container(
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF0C1020) : Colors.white,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: isDark ? Colors.white.withOpacity(0.05) : Colors.black.withOpacity(0.05),
                      width: 1.2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(isDark ? 0.3 : 0.05),
                        blurRadius: 15,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: _buildMenuTile(
                    icon: Icons.logout_rounded,
                    iconBg: const Color(0xFFEF4444).withOpacity(0.12),
                    iconColor: const Color(0xFFEF4444),
                    title: 'Log Out',
                    subtitle: 'Sign out from your account',
                    onTap: () {
                      _showLogoutConfirmation();
                    },
                    isLast: true,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMenuTile({
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    bool isLast = false,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      leading: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: iconBg,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Icon(
          icon,
          color: iconColor,
          size: 22,
        ),
      ),
      title: Text(
        title,
        style: TextStyle(
          fontWeight: FontWeight.bold,
          fontSize: 15,
          color: isDark ? Colors.white : Colors.black87,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: TextStyle(
          fontSize: 12,
          color: isDark ? Colors.white60 : Colors.black54,
        ),
      ),
      trailing: Icon(
        Icons.chevron_right_rounded,
        color: isDark ? Colors.white30 : Colors.black26,
        size: 22,
      ),
      onTap: onTap,
    );
  }

  void _showHelpDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Theme.of(context).cardColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        title: const Text('Help & Support'),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Need assistance? Connect with our support team:'),
            SizedBox(height: 14),
            Row(
              children: [
                Icon(Icons.email_outlined, size: 16),
                SizedBox(width: 8),
                Text('support@cloudguard.com'),
              ],
            ),
            SizedBox(height: 8),
            Row(
              children: [
                Icon(Icons.help_outline, size: 16),
                SizedBox(width: 8),
                Text('Documentation: cloudguard.com/docs'),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _showLogoutConfirmation() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Theme.of(context).cardColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: isDark ? Colors.white10 : Colors.black12),
        ),
        title: Text(
          'Logout',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.white : Colors.black87,
          ),
        ),
        content: Text(
          'Are you sure you want to log out of CloudGuard?',
          style: TextStyle(
            color: isDark ? Colors.white70 : Colors.black54,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(
              'Cancel',
              style: TextStyle(color: isDark ? Colors.white60 : Colors.black54),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text(
              'Logout',
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await _authService.signOut();
    }
  }
}

class GeneralSettingsScreen extends StatefulWidget {
  final bool isTab;
  const GeneralSettingsScreen({super.key, this.isTab = false});

  @override
  State<GeneralSettingsScreen> createState() => _GeneralSettingsScreenState();
}

class _GeneralSettingsScreenState extends State<GeneralSettingsScreen> {
  final LockService _lockService = LockService();
  final AuthService _authService = AuthService();
  bool _isLockEnabled = false;
  LockType _lockType = LockType.system;
  UploadQuality _imageQuality = UploadQuality.medium;
  UploadQuality _videoQuality = UploadQuality.medium;
  bool _settingsLoaded = false;
  bool _hasPassword = true;
  bool _needsPassword = false;
  bool _needsSetup = false;
  String _cacheSizeStr = '0.0 MB';

  @override
  void initState() {
    super.initState();
    _loadSettings();
    _calculateCacheSize();
  }

  Future<void> _calculateCacheSize() async {
    try {
      final tempDir = await getTemporaryDirectory();
      double tempSize = _getDirectorySize(tempDir);
      setState(() {
        _cacheSizeStr = '${tempSize.toStringAsFixed(1)} MB';
      });
    } catch (_) {}
  }

  double _getDirectorySize(Directory directory) {
    double totalSize = 0;
    try {
      if (directory.existsSync()) {
        directory.listSync(recursive: true, followLinks: false).forEach((FileSystemEntity entity) {
          if (entity is File) {
            totalSize += entity.lengthSync();
          }
        });
      }
    } catch (_) {}
    return totalSize / (1024 * 1024); // MB
  }

  Future<void> _clearCache() async {
    try {
      final tempDir = await getTemporaryDirectory();
      if (tempDir.existsSync()) {
        tempDir.listSync().forEach((entity) {
          try {
            entity.deleteSync(recursive: true);
          } catch (_) {}
        });
      }
      EnhancedDialog.showSuccessSnackbar(context, 'Cache cleared successfully');
      _calculateCacheSize();
    } catch (e) {
      EnhancedDialog.showErrorSnackbar(context, 'Failed to clear cache');
    }
  }

  void _toggleDarkMode(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('is_dark_mode', value);
    MyApp.themeNotifier.value = value ? ThemeMode.dark : ThemeMode.light;
    setState(() {}); // Rebuild
  }

  Future<void> _loadSettings() async {
    await _lockService.init();
    final imgQuality = await UploadQualityService.getImageQuality();
    final vidQuality = await UploadQualityService.getVideoQuality();
    final hasPass = _authService.hasPasswordProvider();

    // Check if Firestore user document indicates they have set a password
    bool dbHasPass = false;
    bool hasUid = false;
    final user = _authService.currentUser;
    if (user != null) {
      try {
        final userData = await FirestoreService().getUserData(user.uid);
        dbHasPass = userData?['hasPassword'] == true;
        hasUid = userData != null &&
            userData.containsKey('uniqueId') &&
            (userData['uniqueId'] as String).isNotEmpty;
      } catch (_) {}
    }

    setState(() {
      _isLockEnabled = _lockService.isLockEnabled;
      _lockType = _lockService.lockType;
      _imageQuality = imgQuality;
      _videoQuality = vidQuality;
      _hasPassword = hasPass || dbHasPass;
      _needsPassword = !(hasPass || dbHasPass);
      _needsSetup = !hasUid || _needsPassword;
      _settingsLoaded = true;
    });
  }

  Future<void> _toggleLock(bool enabled) async {
    if (enabled) {
      if (_lockService.storedPin == null) {
        await _lockService.setLockType(LockType.system);
        await _lockService.setLockEnabled(true);
      } else {
        await _lockService.setLockEnabled(true);
      }
    } else {
      await _lockService.setLockEnabled(false);
    }
    await _loadSettings();
  }

  Future<void> _changeLockType(LockType? type) async {
    if (type == null) return;
    if (type == LockType.pin) {
      if (_lockService.storedPin == null) {
        final pin = await EnhancedDialog.showNumericPasswordDialog(
          context: context,
          title: 'Set App PIN',
          subtitle: 'Create a PIN for Personal Cloud',
          isCreating: true,
        );
        if (pin != null) {
          await _lockService.setPin(pin);
          await _lockService.setLockType(type);
        } else {
          setState(() => _lockType = LockType.system);
          return;
        }
      } else {
        await _lockService.setLockType(type);
      }
    } else {
      await _lockService.setLockType(type);
    }
    await _loadSettings();
  }

  Future<void> _changePin() async {
    if (_lockService.storedPin != null) {
      final oldPin = await EnhancedDialog.showNumericPasswordDialog(
        context: context,
        title: 'Enter Old PIN',
        subtitle: 'Please enter your current PIN',
        isCreating: false,
        correctPin: _lockService.storedPin,
      );
      if (oldPin == null) return;
      if (!_lockService.authenticateWithPin(oldPin)) {
        if (mounted) {
          EnhancedDialog.showErrorSnackbar(
            context,
            'The PIN you entered is incorrect.',
          );
        }
        return;
      }
    }
    if (!mounted) return;
    final newPin = await EnhancedDialog.showNumericPasswordDialog(
      context: context,
      title: 'Set New PIN',
      subtitle: 'Enter a new 4-digit PIN',
      isCreating: true,
    );
    if (newPin != null) {
      await _lockService.setPin(newPin);
      if (mounted) {
        EnhancedDialog.showSuccessSnackbar(context, 'PIN updated successfully');
      }
    }
  }

  Future<void> _setImageQuality(UploadQuality quality) async {
    setState(() => _imageQuality = quality);
    await UploadQualityService.setImageQuality(quality);
    if (mounted) {
      EnhancedDialog.showSuccessSnackbar(
        context,
        'Image upload quality set to ${quality.label}',
      );
    }
  }

  Future<void> _setVideoQuality(UploadQuality quality) async {
    setState(() => _videoQuality = quality);
    await UploadQualityService.setVideoQuality(quality);
    if (mounted) {
      EnhancedDialog.showSuccessSnackbar(
        context,
        'Video upload quality set to ${quality.label}',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final user = _authService.currentUser;
    final photoURL = user?.photoURL;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF020813) : const Color(0xFFF3F4F6),
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            // Premium custom header (instead of generic appBar)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
                child: Row(
                  children: [
                    if (!widget.isTab) ...[
                      GestureDetector(
                        onTap: () => Navigator.pop(context),
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          margin: const EdgeInsets.only(right: 16),
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xFF0C1020) : Colors.white,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: isDark ? Colors.white10 : Colors.black12,
                              width: 1.2,
                            ),
                          ),
                          child: Icon(
                            Icons.arrow_back_rounded,
                            color: isDark ? Colors.white : Colors.black87,
                            size: 20,
                          ),
                        ),
                      ),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Settings',
                            style: TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.white : Colors.black87,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Manage your account and preferences',
                            style: TextStyle(
                              fontSize: 13,
                              color: isDark ? Colors.white60 : Colors.black54,
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Profile Avatar with Cyber Blue Glow Outline
                    Container(
                      padding: const EdgeInsets.all(2),
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          colors: [Color(0xFF007DFF), Color(0xFF0055FF)],
                        ),
                      ),
                      child: CircleAvatar(
                        radius: 22,
                        backgroundColor: isDark ? const Color(0xFF020813) : Colors.white,
                        backgroundImage: photoURL != null
                            ? CachedNetworkImageProvider(photoURL)
                            : null,
                        child: photoURL == null
                            ? Text(
                                user?.displayName?.substring(0, 1).toUpperCase() ?? 'U',
                                style: const TextStyle(
                                  color: Color(0xFF007DFF),
                                  fontWeight: FontWeight.bold,
                                ),
                              )
                            : null,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            SliverToBoxAdapter(
              child: !_settingsLoaded
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(40),
                        child: CircularProgressIndicator(),
                      ),
                    )
                  : Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // ──────── ACCOUNT ────────
                          _sectionLabel(
                            'Account',
                            Icons.person_rounded,
                            const Color(0xFF10B981),
                          ),
                          const SizedBox(height: 12),
                          _buildAccountCard(),

                          const SizedBox(height: 28),

                          // ──────── UPLOAD QUALITY ────────
                          _sectionLabel(
                            'Upload Quality',
                            Icons.high_quality_rounded,
                            const Color(0xFF8A00FF),
                          ),
                          const SizedBox(height: 12),
                          _buildImageUploadQualityCard(),
                          const SizedBox(height: 16),
                          _buildVideoUploadQualityCard(),

                          const SizedBox(height: 28),

                          // ──────── SECURITY ────────
                          _sectionLabel(
                            'Security',
                            Icons.security_rounded,
                            const Color(0xFF007DFF),
                          ),
                          const SizedBox(height: 12),
                          _buildSecurityCard(),

                          const SizedBox(height: 28),

                          // ──────── MORE SETTINGS ────────
                          _sectionLabel(
                            'More Settings',
                            Icons.settings_rounded,
                            const Color(0xFF007DFF),
                          ),
                          const SizedBox(height: 12),
                          _buildMoreSettingsCard(),

                          const SizedBox(height: 28),

                          // ──────── ABOUT & GUIDE ────────
                          _sectionLabel(
                            'About & Guide',
                            Icons.info_rounded,
                            const Color(0xFFF59E0B),
                          ),
                          const SizedBox(height: 12),
                          _buildAboutCard(),

                          const SizedBox(height: 180),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionLabel(String title, IconData icon, Color color) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: color.withOpacity(0.12),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: color, size: 14),
        ),
        const SizedBox(width: 10),
        Text(
          title,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.white.withOpacity(0.9) : Colors.black87,
          ),
        ),
      ],
    );
  }

  Widget _buildSettingsTile({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    Widget? trailing,
    VoidCallback? onTap,
    bool isLast = false,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      children: [
        ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
          leading: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: iconColor.withOpacity(0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              icon,
              color: iconColor,
              size: 20,
            ),
          ),
          title: Text(
            title,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 15,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
          subtitle: Text(
            subtitle,
            style: TextStyle(
              fontSize: 12,
              color: isDark ? Colors.white60 : Colors.black54,
            ),
          ),
          trailing: trailing ?? Icon(
            Icons.chevron_right_rounded,
            color: isDark ? Colors.white30 : Colors.black26,
            size: 20,
          ),
          onTap: onTap,
        ),
        if (!isLast)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Divider(
              height: 1,
              thickness: 1,
              color: isDark ? Colors.white.withOpacity(0.04) : Colors.black.withOpacity(0.04),
            ),
          ),
      ],
    );
  }

  Widget _buildRadioTile<T>({
    required T value,
    required T groupValue,
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required ValueChanged<T?> onChanged,
    bool isLast = false,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      children: [
        ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
          leading: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: iconColor.withOpacity(0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: iconColor, size: 20),
          ),
          title: Text(
            title,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 15,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
          subtitle: Text(
            subtitle,
            style: TextStyle(
              fontSize: 12,
              color: isDark ? Colors.white60 : Colors.black54,
            ),
          ),
          trailing: Radio<T>(
            value: value,
            groupValue: groupValue,
            onChanged: onChanged,
            activeColor: const Color(0xFFF59E0B),
          ),
          onTap: () => onChanged(value),
        ),
        if (!isLast)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Divider(
              height: 1,
              thickness: 1,
              color: isDark ? Colors.white.withOpacity(0.04) : Colors.black.withOpacity(0.04),
            ),
          ),
      ],
    );
  }

  Widget _buildAccountCard() {
    final user = _authService.currentUser;
    final email = user?.email ?? 'Unknown Email';
    final isGoogleUser = user?.providerData.any((info) => info.providerId == 'google.com') ?? false;

    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: Theme.of(context).brightness == Brightness.dark ? Colors.white.withOpacity(0.05) : Colors.black.withOpacity(0.05),
          width: 1.2,
        ),
      ),
      child: Column(
        children: [
          _buildSettingsTile(
            icon: Icons.email_rounded,
            iconColor: const Color(0xFF10B981), // Emerald/Green
            title: 'Email Address',
            subtitle: email,
            trailing: const SizedBox.shrink(),
          ),
          if (isGoogleUser && _needsSetup)
            _buildSettingsTile(
              icon: Icons.link_rounded,
              iconColor: const Color(0xFF007DFF),
              title: 'Connect Email & Password',
              subtitle: 'Set up Unique ID and password for direct login',
              onTap: _showDirectLoginSetup,
              isLast: true,
            )
          else if (!_hasPassword)
            _buildSettingsTile(
              icon: Icons.password_rounded,
              iconColor: const Color(0xFFF59E0B), // Orange
              title: 'Set Backup Password',
              subtitle: 'Set a password to login with email',
              onTap: _showSetPasswordDialog,
              isLast: true,
            )
          else
            _buildSettingsTile(
              icon: Icons.lock_reset_rounded,
              iconColor: const Color(0xFFF59E0B), // Orange
              title: 'Change Password',
              subtitle: 'Update your account login password',
              onTap: _showChangePasswordDialog,
              isLast: true,
            ),
        ],
      ),
    );
  }

  Widget _buildQualityOption({
    required UploadQuality quality,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    
    final labels = {
      UploadQuality.original: 'Original',
      UploadQuality.medium: 'Medium',
      UploadQuality.low: 'Low',
    };
    
    final descriptions = {
      UploadQuality.original: 'No compression, full size',
      UploadQuality.medium: 'Balanced — smaller size, good quality',
      UploadQuality.low: 'Maximum compression, smallest size',
    };
    
    final icons = {
      UploadQuality.original: Icons.hd_rounded,
      UploadQuality.medium: Icons.sd_rounded,
      UploadQuality.low: Icons.compress_rounded,
    };
    
    final accentColor = const Color(0xFFF59E0B);
    final inactiveIconColor = isDark ? Colors.white38 : Colors.black38;
    
    return ScaleTap(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 20),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isSelected 
              ? accentColor.withOpacity(0.06) 
              : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected 
                ? accentColor 
                : (isDark ? Colors.white.withOpacity(0.05) : Colors.black.withOpacity(0.05)),
            width: isSelected ? 1.5 : 1.0,
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: isSelected 
                    ? accentColor.withOpacity(0.15) 
                    : (isDark ? Colors.white.withOpacity(0.05) : Colors.black.withOpacity(0.05)),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                icons[quality],
                color: isSelected ? accentColor : inactiveIconColor,
                size: 22,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    labels[quality]!,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    descriptions[quality]!,
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark ? Colors.white60 : Colors.black54,
                    ),
                  ),
                ],
              ),
            ),
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isSelected ? accentColor : Colors.transparent,
                border: Border.all(
                  color: isSelected ? accentColor : (isDark ? Colors.white24 : Colors.black26),
                  width: 2,
                ),
              ),
              child: isSelected
                  ? const Icon(
                      Icons.check,
                      color: Colors.white,
                      size: 14,
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoBanner(String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: const Color(0xFF8A00FF).withOpacity(0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: const Color(0xFF8A00FF).withOpacity(0.15),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(
              Icons.info_outline_rounded,
              color: Color(0xFFD6A4FF),
              size: 20,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                text,
                style: const TextStyle(
                  fontSize: 12,
                  color: Color(0xFFD6A4FF),
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildImageUploadQualityCard() {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: Theme.of(context).brightness == Brightness.dark ? Colors.white.withOpacity(0.05) : Colors.black.withOpacity(0.05),
          width: 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF8A00FF).withOpacity(0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.image_rounded,
                    color: Color(0xFF8A00FF),
                    size: 22,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Image Upload Quality',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                          color: Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Images will be compressed before uploading',
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).brightness == Brightness.dark ? Colors.white60 : Colors.black54,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 20),
            child: Divider(height: 20, thickness: 1, color: Colors.white10),
          ),
          ...UploadQuality.values.map((quality) => _buildQualityOption(
                quality: quality,
                isSelected: _imageQuality == quality,
                onTap: () => _setImageQuality(quality),
              )),
          const SizedBox(height: 10),
          _buildInfoBanner(
            _imageQuality == UploadQuality.original
                ? 'Images will be uploaded at full original quality without any compression.'
                : _imageQuality == UploadQuality.medium
                ? 'Images will be resized to max 1920px and compressed to 70% quality before uploading.'
                : 'Images will be resized to max 960px and compressed to 40% quality before uploading.',
          ),
        ],
      ),
    );
  }

  Widget _buildVideoUploadQualityCard() {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: Theme.of(context).brightness == Brightness.dark ? Colors.white.withOpacity(0.05) : Colors.black.withOpacity(0.05),
          width: 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF8A00FF).withOpacity(0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.video_library_rounded,
                    color: Color(0xFF8A00FF),
                    size: 22,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Video Upload Quality',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                          color: Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Videos will be compressed before uploading',
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).brightness == Brightness.dark ? Colors.white60 : Colors.black54,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 20),
            child: Divider(height: 20, thickness: 1, color: Colors.white10),
          ),
          ...UploadQuality.values.map((quality) => _buildQualityOption(
                quality: quality,
                isSelected: _videoQuality == quality,
                onTap: () => _setVideoQuality(quality),
              )),
          const SizedBox(height: 10),
          _buildInfoBanner(
            _videoQuality == UploadQuality.original
                ? 'Videos will be uploaded at full original quality without any compression.'
                : _videoQuality == UploadQuality.medium
                ? 'Videos will be compressed using Medium Quality H.264 compression before uploading.'
                : 'Videos will be compressed using Low Quality (higher compression) before uploading.',
          ),
        ],
      ),
    );
  }

  Widget _buildSecurityCard() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark ? Colors.white.withOpacity(0.05) : Colors.black.withOpacity(0.05),
          width: 1.2,
        ),
      ),
      child: Column(
        children: [
          _buildSettingsTile(
            icon: Icons.lock_outline_rounded,
            iconColor: Colors.blueAccent,
            title: 'App Lock',
            subtitle: 'Secure app with biometrics or PIN',
            trailing: Switch(
              value: _isLockEnabled,
              onChanged: _toggleLock,
              activeColor: const Color(0xFF8A00FF),
            ),
            isLast: !_isLockEnabled,
          ),
          if (_isLockEnabled) ...[
            _buildRadioTile<LockType>(
              value: LockType.system,
              groupValue: _lockType,
              icon: Icons.fingerprint_rounded,
              iconColor: Colors.tealAccent,
              title: 'System Default',
              subtitle: 'Fingerprint, Face ID or Device PIN',
              onChanged: (val) => _changeLockType(val),
            ),
            _buildRadioTile<LockType>(
              value: LockType.pin,
              groupValue: _lockType,
              icon: Icons.dialpad_rounded,
              iconColor: Colors.orangeAccent,
              title: 'Custom App PIN',
              subtitle: 'Use a separate PIN for this app',
              onChanged: (val) => _changeLockType(val),
              isLast: _lockType != LockType.pin,
            ),
            if (_lockType == LockType.pin)
              _buildSettingsTile(
                icon: Icons.password_rounded,
                iconColor: Colors.purpleAccent,
                title: 'Change PIN',
                subtitle: 'Update your app unlock PIN',
                onTap: _changePin,
                isLast: true,
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildMoreSettingsCard() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark ? Colors.white.withOpacity(0.05) : Colors.black.withOpacity(0.05),
          width: 1.2,
        ),
      ),
      child: Column(
        children: [
          _buildSettingsTile(
            icon: Icons.dark_mode_rounded,
            iconColor: const Color(0xFF8A00FF),
            title: 'Dark Mode',
            subtitle: 'Toggle dark interface themes',
            trailing: Switch(
              value: isDark,
              onChanged: _toggleDarkMode,
              activeColor: const Color(0xFF8A00FF),
            ),
          ),
          _buildSettingsTile(
            icon: Icons.delete_outline_rounded,
            iconColor: const Color(0xFF007DFF),
            title: 'Clear Cache',
            subtitle: 'Clear local temporary files',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _cacheSizeStr,
                  style: TextStyle(
                    fontSize: 13,
                    color: isDark ? Colors.white38 : Colors.black38,
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.chevron_right_rounded,
                  color: isDark ? Colors.white30 : Colors.black26,
                  size: 20,
                ),
              ],
            ),
            onTap: _clearCache,
          ),
          _buildSettingsTile(
            icon: Icons.logout_rounded,
            iconColor: const Color(0xFFEF4444),
            title: 'Logout',
            subtitle: 'Sign out of your account',
            onTap: _showLogoutConfirmation,
            isLast: true,
          ),
        ],
      ),
    );
  }

  Future<void> _showLogoutConfirmation() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Theme.of(context).cardColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: isDark ? Colors.white10 : Colors.black12),
        ),
        title: Text(
          'Logout',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.white : Colors.black87,
          ),
        ),
        content: Text(
          'Are you sure you want to log out of CloudGuard?',
          style: TextStyle(
            color: isDark ? Colors.white70 : Colors.black54,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(
              'Cancel',
              style: TextStyle(color: isDark ? Colors.white60 : Colors.black54),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text(
              'Logout',
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
    if (confirm == true) {
      await _authService.signOut();
    }
  }

  Future<void> _showDirectLoginSetup() async {
    final success = await EnhancedDialog.showSetupUniqueIdAndPasswordDialog(
      context: context,
      requirePassword: _needsPassword,
    );
    if (success == true) {
      EnhancedDialog.showSuccessSnackbar(
        context,
        'Direct login connected successfully!',
      );
      await _loadSettings();
    }
  }

  Future<void> _showSetPasswordDialog() async {
    final TextEditingController passwordController = TextEditingController();
    bool isLoading = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          backgroundColor: Theme.of(context).cardColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white12 : Colors.black12)),
          ),
          title: Text(
            'Set Password',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 18,
              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Add a password to your account so you can also log in using your email and password.',
                style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : Colors.black54)),
              ),
              SizedBox(height: 16),
              TextField(
                controller: passwordController,
                obscureText: true,
                style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87)),
                decoration: InputDecoration(
                  labelText: 'New Password',
                  labelStyle: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : Colors.black54)),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white24 : Colors.black12)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white12 : Colors.black12)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: Colors.blueAccent),
                  ),
                  prefixIcon: Icon(
                    Icons.lock_rounded,
                    color: Colors.blueAccent,
                  ),
                  fillColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.05),
                  filled: true,
                ),
              ),
            ],
          ),
          actions: [
            if (!isLoading)
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(
                  'Cancel',
                  style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : Colors.black54)),
                ),
              ),
            isLoading
                ? Padding(
                    padding: EdgeInsets.only(right: 16),
                    child: CircularProgressIndicator(),
                  )
                : ElevatedButton(
                    onPressed: () async {
                      if (passwordController.text.length < 6) {
                        EnhancedDialog.showErrorSnackbar(
                          context,
                          'Password must be at least 6 characters',
                        );
                        return;
                      }
                      setState(() => isLoading = true);
                      try {
                        await _authService.setPassword(passwordController.text);
                        if (!mounted) return;
                        Navigator.pop(context);
                        EnhancedDialog.showSuccessSnackbar(
                          context,
                          'Password set successfully',
                        );
                        await _loadSettings();
                      } catch (e) {
                        setState(() => isLoading = false);
                        if (!mounted) return;
                        if (e.toString().contains('requires-recent-login')) {
                          Navigator.pop(context);
                          EnhancedDialog.showErrorSnackbar(
                            context,
                            'Please re-authenticate to set a password. Log out and log back in.',
                          );
                        } else {
                          EnhancedDialog.showErrorSnackbar(
                            context,
                            'Failed to set password. Try logging out and back in.',
                          );
                        }
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.blue,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: Text(
                      'Save',
                      style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87)),
                    ),
                  ),
          ],
        ),
      ),
    );
  }

  Future<void> _showChangePasswordDialog() async {
    final TextEditingController currentPasswordController = TextEditingController();
    final TextEditingController newPasswordController = TextEditingController();
    final TextEditingController confirmPasswordController = TextEditingController();
    bool isLoading = false;
    bool obscureCurrent = true;
    bool obscureNew = true;
    bool obscureConfirm = true;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          backgroundColor: Theme.of(context).cardColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white12 : Colors.black12)),
          ),
          title: Text(
            'Change Password',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 18,
              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
            ),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Enter your current password to verify your identity and set a new password.',
                  style: TextStyle(
                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : Colors.black54),
                    fontSize: 13,
                  ),
                ),
                SizedBox(height: 16),
                TextField(
                  controller: currentPasswordController,
                  obscureText: obscureCurrent,
                  style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87)),
                  decoration: InputDecoration(
                    labelText: 'Current Password',
                    labelStyle: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : Colors.black54)),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white24 : Colors.black12)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white12 : Colors.black12)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: Colors.blueAccent),
                    ),
                    prefixIcon: Icon(
                      Icons.lock_open_rounded,
                      color: Colors.blueAccent,
                    ),
                    suffixIcon: IconButton(
                      icon: Icon(
                        obscureCurrent ? Icons.visibility_off : Icons.visibility,
                        color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Colors.black45),
                      ),
                      onPressed: () => setState(() => obscureCurrent = !obscureCurrent),
                    ),
                    fillColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.05),
                    filled: true,
                  ),
                ),
                SizedBox(height: 12),
                TextField(
                  controller: newPasswordController,
                  obscureText: obscureNew,
                  style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87)),
                  decoration: InputDecoration(
                    labelText: 'New Password',
                    labelStyle: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : Colors.black54)),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white24 : Colors.black12)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white12 : Colors.black12)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: Colors.blueAccent),
                    ),
                    prefixIcon: Icon(
                      Icons.lock_rounded,
                      color: Colors.blueAccent,
                    ),
                    suffixIcon: IconButton(
                      icon: Icon(
                        obscureNew ? Icons.visibility_off : Icons.visibility,
                        color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Colors.black45),
                      ),
                      onPressed: () => setState(() => obscureNew = !obscureNew),
                    ),
                    fillColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.05),
                    filled: true,
                  ),
                ),
                SizedBox(height: 12),
                TextField(
                  controller: confirmPasswordController,
                  obscureText: obscureConfirm,
                  style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87)),
                  decoration: InputDecoration(
                    labelText: 'Confirm New Password',
                    labelStyle: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : Colors.black54)),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white24 : Colors.black12)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white12 : Colors.black12)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: Colors.blueAccent),
                    ),
                    prefixIcon: Icon(
                      Icons.lock_rounded,
                      color: Colors.blueAccent,
                    ),
                    suffixIcon: IconButton(
                      icon: Icon(
                        obscureConfirm ? Icons.visibility_off : Icons.visibility,
                        color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Colors.black45),
                      ),
                      onPressed: () => setState(() => obscureConfirm = !obscureConfirm),
                    ),
                    fillColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.05),
                    filled: true,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            if (!isLoading)
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(
                  'Cancel',
                  style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : Colors.black54)),
                ),
              ),
            isLoading
                ? Padding(
                    padding: EdgeInsets.only(right: 16),
                    child: CircularProgressIndicator(),
                  )
                : ElevatedButton(
                    onPressed: () async {
                      final currentPass = currentPasswordController.text;
                      final newPass = newPasswordController.text;
                      final confirmPass = confirmPasswordController.text;

                      if (currentPass.isEmpty) {
                        EnhancedDialog.showErrorSnackbar(
                          context,
                          'Please enter your current password',
                        );
                        return;
                      }
                      if (newPass.length < 6) {
                        EnhancedDialog.showErrorSnackbar(
                          context,
                          'New password must be at least 6 characters',
                        );
                        return;
                      }
                      if (newPass != confirmPass) {
                        EnhancedDialog.showErrorSnackbar(
                          context,
                          'Passwords do not match',
                        );
                        return;
                      }

                      setState(() => isLoading = true);
                      try {
                        await _authService.reauthenticateWithEmail(currentPass);
                        await _authService.setPassword(newPass);

                        if (!mounted) return;
                        Navigator.pop(context);
                        EnhancedDialog.showSuccessSnackbar(
                          context,
                          'Password changed successfully',
                        );
                        await _loadSettings();
                      } catch (e) {
                        setState(() => isLoading = false);
                        if (!mounted) return;

                        String errorMsg = 'Failed to change password.';
                        if (e.toString().contains('wrong-password') || e.toString().contains('invalid-credential')) {
                          errorMsg = 'Incorrect current password.';
                        } else if (e.toString().contains('requires-recent-login')) {
                          errorMsg = 'Requires recent login. Please log out and back in.';
                        }
                        EnhancedDialog.showErrorSnackbar(context, errorMsg);
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.blue,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: Text(
                      'Save',
                      style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87)),
                    ),
                  ),
          ],
        ),
      ),
    );
  }

  // ──────────── ABOUT & GUIDE CARD ────────────
  Widget _buildAboutCard() {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: Theme.of(context).brightness == Brightness.dark ? Colors.white.withOpacity(0.05) : Colors.black.withOpacity(0.05),
          width: 1.2,
        ),
      ),
      child: Column(
        children: [
          _buildSettingsTile(
            icon: Icons.explore_rounded,
            iconColor: const Color(0xFFF59E0B), // Orange/Amber
            title: 'App Tour & Features',
            subtitle: 'Replay the welcome guide',
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => OnboardingScreen(
                    onComplete: () => Navigator.pop(context),
                  ),
                ),
              );
            },
          ),
          _buildSettingsTile(
            icon: Icons.visibility_off_rounded,
            iconColor: const Color(0xFFEC4899), // Pink
            title: 'Hidden Folder Guide',
            subtitle: 'Learn how to hide files securely',
            onTap: _showHiddenFolderGuide,
            isLast: true,
          ),
        ],
      ),
    );
  }

  void _showHiddenFolderGuide() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        padding: EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        decoration: BoxDecoration(
          color: Theme.of(context).scaffoldBackgroundColor,
          borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header Icon
            Center(
              child: Container(
                padding: EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.pink.withOpacity(0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.folder_special_rounded,
                  size: 48,
                  color: Colors.pinkAccent,
                ),
              ),
            ),
            SizedBox(height: 24),
            Text(
              'How to Use\nHidden Folders',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                height: 1.2,
              ),
            ),
            SizedBox(height: 32),

            // Steps
            _buildGuideStep(
              icon: Icons.touch_app_rounded,
              title: '1. Long-press any Category',
              description:
                  'Go to your home screen and simply long-press on any folder/category you have created.',
            ),
            SizedBox(height: 20),
            _buildGuideStep(
              icon: Icons.password_rounded,
              title: '2. Create a Secret PIN',
              description:
                  'You will be prompted to create a 4-6 digit secret PIN. Do not forget this PIN!',
            ),
            SizedBox(height: 20),
            _buildGuideStep(
              icon: Icons.visibility_off_rounded,
              title: '3. Hide Your Files',
              description:
                  'Once inside, any image or document you upload here will be completely invisible from the main app.',
            ),

            SizedBox(height: 40),
            ElevatedButton(
              onPressed: () => Navigator.pop(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.pinkAccent,
                padding: EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: Text(
                'Got it!',
                style: TextStyle(
                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            SizedBox(height: MediaQuery.of(context).padding.bottom),
          ],
        ),
      ),
    );
  }

  Widget _buildGuideStep({
    required IconData icon,
    required String title,
    required String description,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.05),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: Colors.pinkAccent, size: 24),
        ),
        SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
              SizedBox(height: 4),
              Text(
                description,
                style: TextStyle(
                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : Colors.black54),
                  fontSize: 14,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
