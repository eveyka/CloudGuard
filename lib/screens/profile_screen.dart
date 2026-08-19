import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';
import 'package:cached_network_image/cached_network_image.dart';

import 'package:personalcloud/services/auth_service.dart';
import 'package:personalcloud/services/firestore_service.dart';
import 'package:personalcloud/services/r2_service.dart';
import 'package:personalcloud/models/file_model.dart';
import 'package:personalcloud/models/user_storage_model.dart';
import 'package:personalcloud/widgets/enhanced_dialogs.dart';
import 'package:personalcloud/widgets/scale_tap.dart';
import 'package:personalcloud/screens/storage_overview_screen.dart';
import 'package:personalcloud/screens/purchase_storage_screen.dart';
import 'package:personalcloud/screens/settings_screen.dart';
import 'package:personalcloud/screens/theme_appearance_screen.dart';
import 'package:personalcloud/screens/trash_screen.dart';
import 'package:personalcloud/screens/login_screen.dart';
import 'package:personalcloud/screens/change_password_screen.dart';
import 'package:personalcloud/screens/forgot_password_screen.dart';
import 'package:personalcloud/screens/vault_recovery_phrase_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final AuthService _authService = AuthService();
  final FirestoreService _firestoreService = FirestoreService();
  final CloudflareR2Service _r2Service = CloudflareR2Service();
  final ImagePicker _picker = ImagePicker();

  bool _isUploadingProfile = false;
  bool _hasPassword = true;

  @override
  void initState() {
    super.initState();
    _checkPasswordStatus();
  }

  Future<void> _checkPasswordStatus() async {
    final user = _authService.currentUser;
    if (user == null) return;

    final hasPass = _authService.hasPasswordProvider();
    bool dbHasPass = false;

    try {
      final userData = await _firestoreService.getUserData(user.uid);
      if (userData != null && userData.containsKey('hasPassword')) {
        dbHasPass = userData['hasPassword'] == true;
      }
    } catch (_) {}

    if (mounted) {
      setState(() {
        _hasPassword = hasPass || dbHasPass;
      });
    }
  }

  // ─── Profile Photo Upload ───────────────────────────────────────────────────
  Future<void> _updateProfilePicture() async {
    final user = _authService.currentUser;
    if (user == null) return;

    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return Container(
          decoration: BoxDecoration(
            color: Theme.of(ctx).cardColor,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 20),
                decoration: BoxDecoration(
                  color: isDark ? Colors.white24 : Colors.black12,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Text(
                'Choose Profile Photo',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _photoSourceTile(
                    icon: Icons.photo_library_rounded,
                    label: 'Gallery',
                    color: Theme.of(ctx).colorScheme.primary,
                    onTap: () => Navigator.pop(ctx, ImageSource.gallery),
                  ),
                  _photoSourceTile(
                    icon: Icons.camera_alt_rounded,
                    label: 'Camera',
                    color: Theme.of(ctx).colorScheme.secondary,
                    onTap: () => Navigator.pop(ctx, ImageSource.camera),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );

    if (source == null) return;

    final pickedFile = await _picker.pickImage(
      source: source,
      imageQuality: 75,
      maxWidth: 800,
    );

    if (pickedFile == null) return;

    setState(() => _isUploadingProfile = true);

    try {
      final file = File(pickedFile.path);
      final result = await _r2Service.uploadFile(
        file,
        user.uid,
        'profile',
      );

      await user.updatePhotoURL(result.downloadUrl);

      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .set({'photoURL': result.downloadUrl}, SetOptions(merge: true));

      if (mounted) {
        EnhancedDialog.showSuccessSnackbar(
          context,
          'Profile picture updated successfully! ✨',
        );
      }
    } catch (e) {
      if (mounted) {
        EnhancedDialog.showErrorSnackbar(
          context,
          'Failed to update profile photo: $e',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isUploadingProfile = false);
      }
    }
  }

  Widget _photoSourceTile({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              shape: BoxShape.circle,
              border: Border.all(color: color.withValues(alpha: 0.3)),
            ),
            child: Icon(icon, color: color, size: 28),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white70 : Colors.black87,
            ),
          ),
        ],
      ),
    );
  }

  // ─── Edit Display Name ─────────────────────────────────────────────────────
  Future<void> _showEditNameDialog(String currentName) async {
    final user = _authService.currentUser;
    if (user == null) return;

    final controller = TextEditingController(text: currentName);

    await showDialog(
      context: context,
      builder: (dialogCtx) {
        final isDark = Theme.of(dialogCtx).brightness == Brightness.dark;
        return AlertDialog(
          backgroundColor: Theme.of(dialogCtx).cardColor,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: Text(
            'Edit Name ✏️',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 18,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
          content: TextField(
            controller: controller,
            autofocus: true,
            style: TextStyle(color: isDark ? Colors.white : Colors.black87),
            decoration: InputDecoration(
              hintText: 'Enter your name',
              prefixIcon: Icon(
                Icons.person_rounded,
                color: Theme.of(dialogCtx).colorScheme.primary,
              ),
              filled: true,
              fillColor: isDark
                  ? Colors.white.withValues(alpha: 0.05)
                  : Colors.black.withValues(alpha: 0.04),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: Text(
                'Cancel',
                style: TextStyle(
                  color: isDark ? Colors.white54 : Colors.black54,
                ),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Theme.of(dialogCtx).colorScheme.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () async {
                final newName = controller.text.trim();
                if (newName.isEmpty) return;

                Navigator.pop(dialogCtx);

                try {
                  await user.updateDisplayName(newName);
                  await FirebaseFirestore.instance
                      .collection('users')
                      .doc(user.uid)
                      .set({'displayName': newName}, SetOptions(merge: true));

                  if (mounted) {
                    EnhancedDialog.showSuccessSnackbar(
                      context,
                      'Name updated successfully! ✨',
                    );
                  }
                } catch (e) {
                  if (mounted) {
                    EnhancedDialog.showErrorSnackbar(
                      context,
                      'Failed to update name: $e',
                    );
                  }
                }
              },
              child: const Text('Save'),
            ),
          ],
        );
      },
    );
  }

  // ─── Forgot / Reset Password ───────────────────────────────────────────────
  Future<void> _sendPasswordResetEmail(String email) async {
    if (email.isEmpty) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const ForgotPasswordScreen()),
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return AlertDialog(
          backgroundColor: Theme.of(ctx).cardColor,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: Text(
            'Reset Password Link 📧',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
          content: Text(
            'Send password reset link to your registered email:\n\n$email',
            style: TextStyle(
              fontSize: 13.5,
              color: isDark ? Colors.white70 : Colors.black87,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Theme.of(ctx).colorScheme.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Send Link'),
            ),
          ],
        );
      },
    );

    if (confirmed != true) return;

    try {
      await _authService.sendPasswordResetEmail(email);
      if (mounted) {
        await _showResetSuccessDialog(email);
      }
    } catch (e) {
      if (mounted) {
        EnhancedDialog.showErrorSnackbar(
          context,
          'Failed to send reset email: $e',
        );
      }
    }
  }

  Future<void> _showResetSuccessDialog(String email) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(ctx).cardColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        contentPadding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF10B981).withOpacity(0.12),
                border: Border.all(
                  color: const Color(0xFF10B981).withOpacity(0.3),
                  width: 1.5,
                ),
              ),
              child: const Icon(
                Icons.mark_email_read_rounded,
                color: Color(0xFF10B981),
                size: 34,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'Reset Link Sent! 📬',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black87,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 10),
            Text(
              'We have sent a password reset link to:',
              style: TextStyle(
                fontSize: 13,
                color: isDark ? Colors.white60 : Colors.black54,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: isDark ? Colors.white.withOpacity(0.06) : Colors.black.withOpacity(0.05),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                email,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.amber.withOpacity(0.1),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.amber.withOpacity(0.25)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    color: Colors.amber,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Check Spam / Junk Folder',
                          style: TextStyle(
                            color: Colors.amber,
                            fontWeight: FontWeight.bold,
                            fontSize: 12.5,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'If you do not see the reset email in your inbox within a few moments, please check your Spam or Junk folder.',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: isDark ? Colors.white70 : Colors.black87,
                            height: 1.35,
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
        actions: [
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF10B981),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: () => Navigator.pop(ctx),
              child: const Text(
                'Got It',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─── Sign Out ──────────────────────────────────────────────────────────────
  Future<void> _confirmSignOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return AlertDialog(
          backgroundColor: Theme.of(ctx).cardColor,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: Text(
            'Log Out 👋',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
          content: Text(
            'Are you sure you want to log out of CloudGuard?',
            style: TextStyle(
              fontSize: 13.5,
              color: isDark ? Colors.white70 : Colors.black87,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.redAccent,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Log Out'),
            ),
          ],
        );
      },
    );

    if (confirmed != true) return;

    try {
      await _authService.signOut();
      if (mounted) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const LoginScreen()),
          (route) => false,
        );
      }
    } catch (e) {
      if (mounted) {
        EnhancedDialog.showErrorSnackbar(context, 'Failed to log out: $e');
      }
    }
  }

  int _parseBytes(String sizeStr) {
    if (sizeStr.isEmpty) return 0;
    final clean = sizeStr.trim().toUpperCase();
    final regex = RegExp(r'([\d.]+)\s*([A-Z]+)');
    final match = regex.firstMatch(clean);
    if (match == null) return int.tryParse(clean) ?? 0;
    final val = double.tryParse(match.group(1) ?? '0') ?? 0;
    final unit = match.group(2) ?? 'B';
    if (unit.startsWith('GB')) return (val * 1024 * 1024 * 1024).round();
    if (unit.startsWith('MB')) return (val * 1024 * 1024).round();
    if (unit.startsWith('KB')) return (val * 1024).round();
    return val.round();
  }

  String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  @override
  Widget build(BuildContext context) {
    final user = _authService.currentUser;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = Theme.of(context).colorScheme.primary;

    if (user == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('My Profile')),
        body: const Center(child: Text('Please log in')),
      );
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        leading: Padding(
          padding: const EdgeInsets.only(left: 12.0),
          child: Center(
            child: ScaleTap(
              onTap: () => Navigator.pop(context),
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : Colors.black.withValues(alpha: 0.05),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isDark ? Colors.white12 : Colors.black12,
                  ),
                ),
                child: Icon(
                  Icons.arrow_back_ios_new_rounded,
                  color: isDark ? Colors.white : Colors.black87,
                  size: 18,
                ),
              ),
            ),
          ),
        ),
        title: Column(
          children: [
            Text(
              'My Profile',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.2,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
            const SizedBox(height: 2),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.shield_rounded,
                  size: 12,
                  color: primaryColor,
                ),
                const SizedBox(width: 4),
                Text(
                  'CloudGuard Account',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: isDark ? Colors.white60 : Colors.black54,
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          ScaleTap(
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ThemeAppearanceScreen()),
            ),
            child: Container(
              width: 40,
              height: 40,
              margin: const EdgeInsets.only(right: 8),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.black.withValues(alpha: 0.05),
                shape: BoxShape.circle,
                border: Border.all(
                  color: isDark ? Colors.white12 : Colors.black12,
                ),
              ),
              child: Icon(
                Icons.palette_outlined,
                color: isDark ? Colors.white70 : Colors.black87,
                size: 20,
              ),
            ),
          ),
          ScaleTap(
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            ),
            child: Container(
              width: 40,
              height: 40,
              margin: const EdgeInsets.only(right: 14),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.black.withValues(alpha: 0.05),
                shape: BoxShape.circle,
                border: Border.all(
                  color: isDark ? Colors.white12 : Colors.black12,
                ),
              ),
              child: Icon(
                Icons.settings_outlined,
                color: isDark ? Colors.white70 : Colors.black87,
                size: 20,
              ),
            ),
          ),
        ],
      ),
      body: StreamBuilder<DocumentSnapshot>(
        stream: FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .snapshots(),
        builder: (context, userSnap) {
          String name = user.displayName ?? 'CloudGuard User';
          String email = user.email ?? 'No email';
          String? photoURL = user.photoURL;
          String uniqueId = '';
          bool isPremium = false;
          bool isExpired = false;

          if (userSnap.hasData && userSnap.data!.exists) {
            final data = userSnap.data!.data() as Map<String, dynamic>?;
            if (data != null) {
              name = data['displayName'] ?? name;
              email = data['email'] ?? email;
              photoURL = data['photoURL'] ?? photoURL;
              uniqueId = data['uniqueId'] ?? '';
              isPremium = data['isPremium'] == true;
              isExpired = data['isExpired'] == true;
            }
          }

          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 40),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ── 1. User Hero Card ──
                _buildHeroProfileCard(
                  name: name,
                  email: email,
                  photoURL: photoURL,
                  uniqueId: uniqueId,
                  isPremium: isPremium,
                  isExpired: isExpired,
                  primaryColor: primaryColor,
                  isDark: isDark,
                ).animate().fadeIn(delay: 50.ms).slideY(begin: 0.08, end: 0),

                const SizedBox(height: 20),

                // ── 2. Storage Analysis Card ──
                _buildStorageAnalysisCard(
                  userId: user.uid,
                  primaryColor: primaryColor,
                  isDark: isDark,
                ).animate().fadeIn(delay: 100.ms).slideY(begin: 0.08, end: 0),

                const SizedBox(height: 20),

                // ── 3. Account Management & Security ──
                _buildSectionHeader('Account Management & Security 🔒', isDark)
                    .animate()
                    .fadeIn(delay: 130.ms),
                const SizedBox(height: 10),
                _buildSecurityCard(email, isDark, primaryColor)
                    .animate()
                    .fadeIn(delay: 160.ms)
                    .slideY(begin: 0.08, end: 0),

                const SizedBox(height: 20),

                // ── 4. Quick Shortcuts & Vault ──
                _buildSectionHeader('Quick Shortcuts & Appearance ⚡', isDark)
                    .animate()
                    .fadeIn(delay: 190.ms),
                const SizedBox(height: 10),
                _buildShortcutsCard(isDark, primaryColor)
                    .animate()
                    .fadeIn(delay: 220.ms)
                    .slideY(begin: 0.08, end: 0),

                const SizedBox(height: 24),

                // ── 5. Logout Button ──
                ScaleTap(
                  onTap: _confirmSignOut,
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    decoration: BoxDecoration(
                      color: Colors.redAccent.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: Colors.redAccent.withValues(alpha: 0.25),
                      ),
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.logout_rounded,
                          color: Colors.redAccent,
                          size: 20,
                        ),
                        SizedBox(width: 10),
                        Text(
                          'Log Out Account',
                          style: TextStyle(
                            color: Colors.redAccent,
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ).animate().fadeIn(delay: 250.ms).slideY(begin: 0.08, end: 0),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildSectionHeader(String title, bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(left: 4.0),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.bold,
          color: isDark ? Colors.white70 : Colors.black87,
          letterSpacing: 0.3,
        ),
      ),
    );
  }

  // ─── Hero Profile Card ─────────────────────────────────────────────────────
  Widget _buildHeroProfileCard({
    required String name,
    required String email,
    required String? photoURL,
    required String uniqueId,
    required bool isPremium,
    required bool isExpired,
    required Color primaryColor,
    required bool isDark,
  }) {
    final secondaryColor = Theme.of(context).colorScheme.secondary;

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(
          color: primaryColor.withValues(alpha: isDark ? 0.22 : 0.15),
          width: 1.4,
        ),
        boxShadow: [
          BoxShadow(
            color: primaryColor.withValues(alpha: isDark ? 0.08 : 0.05),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.04),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Stack(
        children: [
          // Background ambient gradient glow blobs
          Positioned(
            top: -40,
            right: -40,
            child: Container(
              width: 150,
              height: 150,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    primaryColor.withValues(alpha: isDark ? 0.20 : 0.12),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            bottom: -30,
            left: -30,
            child: Container(
              width: 130,
              height: 130,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    secondaryColor.withValues(alpha: isDark ? 0.16 : 0.10),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),

          Padding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
            child: Column(
              children: [
                // ── Top Header Actions: Pro Ribbon + Share / Edit ──
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // Status Badge Pill
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: isExpired
                              ? [
                                  Colors.redAccent.withValues(alpha: 0.2),
                                  Colors.deepOrange.withValues(alpha: 0.15),
                                ]
                              : (isPremium
                                  ? [
                                      primaryColor.withValues(alpha: 0.25),
                                      secondaryColor.withValues(alpha: 0.20),
                                    ]
                                  : [
                                      const Color(0xFF10B981)
                                          .withValues(alpha: 0.2),
                                      const Color(0xFF059669)
                                          .withValues(alpha: 0.15),
                                    ]),
                        ),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isExpired
                              ? Colors.redAccent.withValues(alpha: 0.5)
                              : (isPremium
                                  ? primaryColor.withValues(alpha: 0.5)
                                  : const Color(0xFF10B981)
                                      .withValues(alpha: 0.5)),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isExpired
                                ? Icons.warning_amber_rounded
                                : (isPremium
                                    ? Icons.workspace_premium_rounded
                                    : Icons.shield_outlined),
                            size: 13,
                            color: isExpired
                                ? Colors.redAccent
                                : (isPremium
                                    ? primaryColor
                                    : const Color(0xFF10B981)),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            isExpired
                                ? 'EXPIRED'
                                : (isPremium ? 'PRO VAULT' : 'FREE TIER'),
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.6,
                              color: isExpired
                                  ? Colors.redAccent
                                  : (isPremium
                                      ? primaryColor
                                      : const Color(0xFF10B981)),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Quick ID Copy / Share Tag
                    if (uniqueId.isNotEmpty)
                      ScaleTap(
                        onTap: () {
                          Clipboard.setData(ClipboardData(text: uniqueId));
                          HapticFeedback.lightImpact();
                          EnhancedDialog.showSuccessSnackbar(
                            context,
                            'Cloud ID @$uniqueId copied! 📋',
                          );
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.08)
                                : Colors.black.withValues(alpha: 0.05),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: isDark ? Colors.white12 : Colors.black12,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '@$uniqueId',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: isDark ? Colors.white70 : Colors.black87,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Icon(
                                Icons.copy_rounded,
                                size: 11,
                                color: primaryColor,
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),

                const SizedBox(height: 16),

                // ── Center Avatar with Glowing Multi-Stop Ring ──
                Stack(
                  alignment: Alignment.center,
                  children: [
                    // Outer Soft Glow Ring
                    Container(
                      width: 106,
                      height: 106,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: isExpired
                                ? Colors.redAccent.withValues(alpha: 0.35)
                                : primaryColor.withValues(alpha: 0.35),
                            blurRadius: 18,
                            spreadRadius: 2,
                          ),
                        ],
                      ),
                    ),

                    // Outer Gradient Border Ring
                    Container(
                      padding: const EdgeInsets.all(3.5),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          colors: isExpired
                              ? [Colors.redAccent, Colors.deepOrange]
                              : [
                                  primaryColor,
                                  secondaryColor,
                                  const Color(0xFFFF85A1),
                                ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                      ),
                      child: ScaleTap(
                        onTap: _isUploadingProfile ? null : _updateProfilePicture,
                        child: CircleAvatar(
                          radius: 46,
                          backgroundColor:
                              Theme.of(context).scaffoldBackgroundColor,
                          backgroundImage:
                              (photoURL != null && photoURL.isNotEmpty)
                                  ? CachedNetworkImageProvider(photoURL)
                                  : null,
                          child: (photoURL == null || photoURL.isEmpty)
                              ? Text(
                                  name.isNotEmpty
                                      ? name.substring(0, 1).toUpperCase()
                                      : 'U',
                                  style: TextStyle(
                                    fontSize: 34,
                                    color: primaryColor,
                                    fontWeight: FontWeight.bold,
                                  ),
                                )
                              : null,
                        ),
                      ),
                    ),

                    // Floating Camera Action Badge
                    Positioned(
                      bottom: 0,
                      right: 0,
                      child: ScaleTap(
                        onTap: _isUploadingProfile ? null : _updateProfilePicture,
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              colors: [primaryColor, secondaryColor],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            border: Border.all(
                              color: Theme.of(context).cardColor,
                              width: 3,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.25),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: _isUploadingProfile
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(
                                  Icons.camera_alt_rounded,
                                  size: 15,
                                  color: Colors.white,
                                ),
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 14),

                // ── Display Name with Sleek Edit Button ──
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(
                        name,
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.2,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    ScaleTap(
                      onTap: () => _showEditNameDialog(name),
                      child: Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          color: primaryColor.withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: primaryColor.withValues(alpha: 0.25),
                          ),
                        ),
                        child: Icon(
                          Icons.edit_rounded,
                          size: 14,
                          color: primaryColor,
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 6),

                // ── Email Pill with Tap to Copy ──
                ScaleTap(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: email));
                    HapticFeedback.lightImpact();
                    EnhancedDialog.showSuccessSnackbar(
                      context,
                      'Email copied to clipboard! 📋',
                    );
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.05)
                          : Colors.black.withValues(alpha: 0.03),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.06),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.mail_outline_rounded,
                          size: 13,
                          color: isDark ? Colors.white54 : Colors.black45,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            email,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                              color: isDark ? Colors.white70 : Colors.black87,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 18),

                // ── Bottom Cloud Status Ribbon ──
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.black.withValues(alpha: 0.25)
                        : Colors.black.withValues(alpha: 0.03),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.05),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _buildHeaderStatItem(
                        icon: Icons.lock_outline_rounded,
                        label: 'Security',
                        value: 'Encrypted',
                        color: const Color(0xFF10B981),
                        isDark: isDark,
                      ),
                      Container(
                        height: 22,
                        width: 1,
                        color: isDark ? Colors.white12 : Colors.black12,
                      ),
                      _buildHeaderStatItem(
                        icon: isPremium
                            ? Icons.star_rounded
                            : Icons.cloud_done_rounded,
                        label: 'Plan Tier',
                        value: isPremium ? 'Pro ✦' : 'Free',
                        color: primaryColor,
                        isDark: isDark,
                      ),
                      Container(
                        height: 22,
                        width: 1,
                        color: isDark ? Colors.white12 : Colors.black12,
                      ),
                      _buildHeaderStatItem(
                        icon: Icons.sync_rounded,
                        label: 'Sync Status',
                        value: 'Realtime',
                        color: secondaryColor,
                        isDark: isDark,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeaderStatItem({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
    required bool isDark,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 12, color: color),
        ),
        const SizedBox(width: 6),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w500,
                color: isDark ? Colors.white54 : Colors.black45,
              ),
            ),
            Text(
              value,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ─── Storage Analysis Card ─────────────────────────────────────────────────
  Widget _buildStorageAnalysisCard({
    required String userId,
    required Color primaryColor,
    required bool isDark,
  }) {
    return StreamBuilder<UserStorageInfo>(
      stream: _firestoreService.getUserStorageDetailsStream(userId),
      builder: (context, storageSnap) {
        return StreamBuilder<List<FileModel>>(
          stream: _firestoreService.getFiles(userId),
          builder: (context, filesSnap) {
            final files = filesSnap.data ?? [];
            int imageBytes = 0;
            int videoBytes = 0;
            int docBytes = 0;
            int audioBytes = 0;

            for (final f in files) {
              if (f.isDeleted) continue;
              final b = _parseBytes(f.size);
              if (f.type == FileType.image) imageBytes += b;
              if (f.type == FileType.video) videoBytes += b;
              if (f.type == FileType.document) docBytes += b;
              if (f.type == FileType.music) audioBytes += b;
            }

            final storageInfo = storageSnap.data;
            final maxBytes = (storageInfo != null && storageInfo.maxStorage > 0)
                ? storageInfo.maxStorage
                : (15 * 1024 * 1024 * 1024); // 15 GB default

            final totalCalculated = imageBytes + videoBytes + docBytes + audioBytes;
            final displayUsed = (storageInfo != null && storageInfo.usedStorage > 0)
                ? storageInfo.usedStorage
                : totalCalculated;

            final double usedPercent =
                maxBytes > 0 ? (displayUsed / maxBytes).clamp(0.0, 1.0) : 0.0;

            return Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Theme.of(context).cardColor,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: primaryColor.withValues(alpha: isDark ? 0.16 : 0.10),
                  width: 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.30 : 0.05),
                    blurRadius: 16,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: primaryColor.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              Icons.cloud_sync_rounded,
                              color: primaryColor,
                              size: 18,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            'Storage Analysis',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.white : Colors.black87,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        '${(usedPercent * 100).toStringAsFixed(1)}% Used',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.bold,
                          color: primaryColor,
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 14),

                  // Progress Bar
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: usedPercent,
                      minHeight: 8,
                      backgroundColor: isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : Colors.black.withValues(alpha: 0.06),
                      valueColor: AlwaysStoppedAnimation<Color>(
                        usedPercent > 0.9 ? Colors.redAccent : primaryColor,
                      ),
                    ),
                  ),

                  const SizedBox(height: 10),

                  Text(
                    '${_formatBytes(displayUsed)} of ${_formatBytes(maxBytes)} used',
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark ? Colors.white60 : Colors.black54,
                    ),
                  ),

                  const SizedBox(height: 14),

                  // Breakdown Badges
                  Row(
                    children: [
                      _categoryDot('Photos', imageBytes, Colors.blue, isDark),
                      const SizedBox(width: 8),
                      _categoryDot('Videos', videoBytes, const Color(0xFFEC4899), isDark),
                      const SizedBox(width: 8),
                      _categoryDot('Docs', docBytes, const Color(0xFFF59E0B), isDark),
                      const SizedBox(width: 8),
                      _categoryDot('Audio', audioBytes, const Color(0xFF8B5CF6), isDark),
                    ],
                  ),

                  const SizedBox(height: 16),

                  // Action Buttons
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(
                              color: primaryColor.withValues(alpha: 0.4),
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                          ),
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const StorageOverviewScreen(),
                            ),
                          ),
                          icon: Icon(
                            Icons.bar_chart_rounded,
                            size: 16,
                            color: primaryColor,
                          ),
                          label: Text(
                            'Full Analysis',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: primaryColor,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: primaryColor,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                          ),
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const PurchaseStorageScreen(),
                            ),
                          ),
                          icon: const Icon(
                            Icons.bolt_rounded,
                            size: 16,
                            color: Colors.white,
                          ),
                          label: const Text(
                            'Upgrade',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                            ),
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
      },
    );
  }

  Widget _categoryDot(String title, int bytes, Color color, bool isDark) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                ),
                const SizedBox(width: 4),
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white70 : Colors.black87,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              _formatBytes(bytes),
              style: TextStyle(
                fontSize: 9,
                color: isDark ? Colors.white54 : Colors.black54,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _navigateToChangePassword(String email) async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ChangePasswordScreen(
          email: email,
          hasPassword: _hasPassword,
        ),
      ),
    );
    if (result == true || mounted) {
      _checkPasswordStatus();
    }
  }

  // ─── Account Security Card ─────────────────────────────────────────────────
  Widget _buildSecurityCard(String email, bool isDark, Color primaryColor) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: primaryColor.withValues(alpha: isDark ? 0.16 : 0.10),
          width: 1.2,
        ),
      ),
      child: Column(
        children: [
          // Set / Change Password Tile
          _profileActionTile(
            icon: Icons.password_rounded,
            iconColor: Colors.blueAccent,
            title: _hasPassword ? 'Change Password' : 'Set Login Password',
            subtitle: _hasPassword
                ? 'Update your account login password'
                : 'Add a password to login directly',
            onTap: () => _navigateToChangePassword(email),
            isDark: isDark,
          ),
          Divider(
            height: 1,
            color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.05),
          ),
          // Forgot Password Tile
          _profileActionTile(
            icon: Icons.mark_email_read_rounded,
            iconColor: Colors.orangeAccent,
            title: 'Forgot Password (Reset Link)',
            subtitle: 'Send reset link to $email',
            onTap: () => _sendPasswordResetEmail(email),
            isDark: isDark,
          ),
          Divider(
            height: 1,
            color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.05),
          ),
          // Security Settings Shortcut
          _profileActionTile(
            icon: Icons.security_rounded,
            iconColor: const Color(0xFF10B981),
            title: 'App Lock & PIN Security',
            subtitle: 'Configure PIN code & Biometric lock',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            ),
            isDark: isDark,
          ),
          Divider(
            height: 1,
            color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.05),
          ),
          // Zero-Knowledge Vault Recovery Phrase Tile
          _profileActionTile(
            icon: Icons.key_rounded,
            iconColor: const Color(0xFF6366F1),
            title: 'Vault Recovery Key (12 Words)',
            subtitle: 'Backup your Zero-Knowledge E2EE encryption key',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const VaultRecoveryPhraseScreen()),
            ),
            isDark: isDark,
          ),
        ],
      ),
    );
  }

  // ─── Shortcuts Card ────────────────────────────────────────────────────────
  Widget _buildShortcutsCard(bool isDark, Color primaryColor) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: primaryColor.withValues(alpha: isDark ? 0.16 : 0.10),
          width: 1.2,
        ),
      ),
      child: Column(
        children: [
          _profileActionTile(
            icon: Icons.palette_rounded,
            iconColor: const Color(0xFFFF85A1),
            title: 'Themes & Appearance',
            subtitle: 'Change app colors, dark mode & style',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const ThemeAppearanceScreen(),
              ),
            ),
            isDark: isDark,
          ),
          Divider(
            height: 1,
            color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.05),
          ),
          _profileActionTile(
            icon: Icons.delete_outline_rounded,
            iconColor: Colors.redAccent,
            title: 'Trash Bin',
            subtitle: 'Recover or permanently delete files',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const TrashScreen()),
            ),
            isDark: isDark,
          ),
        ],
      ),
    );
  }

  Widget _profileActionTile({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    required bool isDark,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: iconColor, size: 20),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: isDark ? Colors.white54 : Colors.black45,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.arrow_forward_ios_rounded,
                size: 13,
                color: isDark ? Colors.white24 : Colors.black26,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
