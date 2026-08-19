import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:path_provider/path_provider.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';
import 'package:personalcloud/services/auth_service.dart';
import 'package:personalcloud/services/lock_service.dart';
import 'package:personalcloud/services/upload_quality_service.dart';
import 'package:personalcloud/services/firestore_service.dart';
import 'package:personalcloud/services/r2_service.dart';
import 'package:personalcloud/widgets/enhanced_dialogs.dart';
import 'package:personalcloud/widgets/scale_tap.dart';
import 'package:personalcloud/screens/onboarding_screen.dart';
import 'package:personalcloud/screens/purchase_storage_screen.dart';
import 'package:personalcloud/screens/storage_overview_screen.dart';
import 'package:personalcloud/screens/theme_appearance_screen.dart';
import 'package:personalcloud/screens/upload_quality_screen.dart';
import 'package:personalcloud/utils/app_theme.dart';
import 'package:personalcloud/models/user_storage_model.dart';
import 'package:personalcloud/services/notification_service.dart';

class SettingsScreen extends StatefulWidget {
  final bool isTab;
  const SettingsScreen({super.key, this.isTab = false});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final AuthService _authService = AuthService();
  final LockService _lockService = LockService();
  final FirestoreService _firestoreService = FirestoreService();
  final CloudflareR2Service _r2Service = CloudflareR2Service();

  bool _isUploadingProfile = false;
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

  Future<void> _loadSettings() async {
    await _lockService.init();
    final imgQuality = await UploadQualityService.getImageQuality();
    final vidQuality = await UploadQualityService.getVideoQuality();
    final hasPass = _authService.hasPasswordProvider();

    bool dbHasPass = false;
    bool hasUid = false;
    final user = _authService.currentUser;
    if (user != null) {
      try {
        final userData = await _firestoreService.getUserData(user.uid);
        dbHasPass = userData?['hasPassword'] == true;
        hasUid = userData != null &&
            userData.containsKey('uniqueId') &&
            (userData['uniqueId'] as String).isNotEmpty;
      } catch (_) {}
    }

    if (mounted) {
      setState(() {
        _isLockEnabled = _lockService.isLockEnabled;
        _lockType = _lockService.lockType;
        _imageQuality = imgQuality;
        _videoQuality = vidQuality;
        _hasPassword = hasPass || dbHasPass;
        _needsPassword = !(hasPass || dbHasPass);
        _needsSetup = !hasUid;
        _settingsLoaded = true;
      });
    }
  }

  // ─── Profile Picture Upload ───────────────────────────────────────────────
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

    if (user == null) {
      setState(() => _isUploadingProfile = false);
      return;
    }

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
          'Failed to update profile picture: $e',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isUploadingProfile = false;
        });
      }
    }
  }

  // ─── Cache Calculation & Cleanup ──────────────────────────────────────────
  Future<void> _calculateCacheSize() async {
    try {
      final tempDir = await getTemporaryDirectory();
      double tempSize = _getDirectorySize(tempDir);
      if (mounted) {
        setState(() {
          _cacheSizeStr = '${tempSize.toStringAsFixed(1)} MB';
        });
      }
    } catch (_) {}
  }

  double _getDirectorySize(Directory directory) {
    double totalSize = 0;
    try {
      if (directory.existsSync()) {
        directory
            .listSync(recursive: true, followLinks: false)
            .forEach((FileSystemEntity entity) {
          if (entity is File) {
            totalSize += entity.lengthSync();
          }
        });
      }
    } catch (_) {}
    return totalSize / (1024 * 1024);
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
      if (mounted) {
        EnhancedDialog.showSuccessSnackbar(context, 'Cache cleared successfully! 🧹');
        _calculateCacheSize();
      }
    } catch (e) {
      if (mounted) {
        EnhancedDialog.showErrorSnackbar(context, 'Failed to clear cache');
      }
    }
  }

  // ─── Lock & Security Handlers ──────────────────────────────────────────────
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
          subtitle: 'Create a 4-digit PIN for CloudGuard',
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

  String _formatBytes(int bytes, [int decimals = 1]) {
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

  // ─── Main Build ────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final user = _authService.currentUser;

    if (user == null) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(),
          slivers: [
            // Header Bar
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
                child: Row(
                  children: [
                    if (!widget.isTab) ...[
                      GestureDetector(
                        onTap: () => Navigator.pop(context),
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          margin: const EdgeInsets.only(right: 14),
                          decoration: BoxDecoration(
                            color: Theme.of(context).cardColor,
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
                          const SizedBox(height: 2),
                          Text(
                            'Manage account, themes & preferences',
                            style: TextStyle(
                              fontSize: 13,
                              color: isDark ? Colors.white60 : Colors.black54,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ).animate().fadeIn().slideY(begin: -0.15, end: 0),
            ),

            // Profile Hero Card (Live Firestore Stream)
            SliverToBoxAdapter(
              child: StreamBuilder<DocumentSnapshot>(
                stream: FirebaseFirestore.instance
                    .collection('users')
                    .doc(user.uid)
                    .snapshots(),
                builder: (context, snapshot) {
                  String name = user.displayName ?? 'CloudGuard User';
                  String email = user.email ?? '';
                  String? photoURL = user.photoURL;
                  String uniqueId = '';
                  UserStorageInfo storage = UserStorageInfo(
                    usedStorage: 0,
                    maxStorage: 100 * 1024 * 1024,
                    baseStorage: 100 * 1024 * 1024,
                  );

                  if (snapshot.hasData && snapshot.data!.exists) {
                    final data = snapshot.data!.data() as Map<String, dynamic>?;
                    if (data != null) {
                      name = data['displayName'] ?? name;
                      email = data['email'] ?? email;
                      photoURL = data['photoURL'] ?? photoURL;
                      uniqueId = data['uniqueId'] ?? '';
                      storage = UserStorageInfo.fromFirestore(data);
                    }
                  }

                  final isPremium = storage.maxStorage > 100 * 1024 * 1024 && !storage.isExpired;

                  return _buildUserProfileCard(
                    name: name,
                    email: email,
                    uniqueId: uniqueId,
                    photoURL: photoURL,
                    isPremium: isPremium,
                    storage: storage,
                    usedStorageStr: _formatBytes(storage.usedStorage),
                    maxStorageStr: _formatBytes(storage.maxStorage),
                    availableStorageStr: _formatBytes(storage.availableStorage),
                    percentage: storage.usagePercentage,
                  );
                },
              ),
            ),

            // Settings Sections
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
                          const SizedBox(height: 10),

                          // ──────── PREFERENCES & CUSTOMIZATION ────────
                          _sectionLabel(
                            'Preferences & Appearance',
                            Icons.tune_rounded,
                            const Color(0xFFFFDE59),
                            infoTitle: 'Theme & Appearance',
                            infoDescription: 'Personalize CloudGuard styling. Switch between Cute Penguin and Classic OLED dark/light themes, or configure image & video compression quality.',
                          ),
                          const SizedBox(height: 12),
                          _buildPreferencesCard(),

                          const SizedBox(height: 28),

                          // ──────── ACCOUNT ────────
                          _sectionLabel(
                            'Account Security',
                            Icons.person_rounded,
                            const Color(0xFF10B981),
                            infoTitle: 'Account Security',
                            infoDescription: 'Manage your verified email address, Google account linking, direct login passwords, and profile credentials.',
                          ),
                          const SizedBox(height: 12),
                          _buildAccountCard(),

                          const SizedBox(height: 28),

                          // ──────── APP LOCK & SECURITY ────────
                          _sectionLabel(
                            'App Lock',
                            Icons.security_rounded,
                            Theme.of(context).colorScheme.primary,
                            infoTitle: 'App Lock & Biometrics',
                            infoDescription: 'Secure your entire CloudGuard vault with biometric fingerprint/FaceID or a private 4-digit PIN code whenever you leave or reopen the app.',
                          ),
                          const SizedBox(height: 12),
                          _buildSecurityCard(),

                          const SizedBox(height: 28),

                          // ──────── DATA & CACHE ────────
                          _sectionLabel(
                            'Storage & Data',
                            Icons.storage_rounded,
                            const Color(0xFF8A00FF),
                            infoTitle: 'Storage & Cache Breakdown',
                            infoDescription: 'View real-time storage consumption by categories (Images, Videos, Documents, Trash), inspect the heaviest files, and clean up temporary cached files safely.',
                          ),
                          const SizedBox(height: 12),
                          _buildStorageAndDataCard(),

                          const SizedBox(height: 28),

                          // ──────── GUIDES & ABOUT ────────
                          _sectionLabel(
                            'About & Features',
                            Icons.info_rounded,
                            const Color(0xFFF59E0B),
                            infoTitle: 'About CloudGuard',
                            infoDescription: 'CloudGuard is a zero-knowledge cloud vault application with end-to-end encryption, built-in media streaming, and offline encrypted caching.',
                          ),
                          const SizedBox(height: 12),
                          _buildAboutCard(),

                          const SizedBox(height: 28),

                          // ──────── LOGOUT ────────
                          _buildLogoutCard(),

                          const SizedBox(height: 160),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── Profile Hero Card ────────────────────────────────────────────────────
  Widget _buildUserProfileCard({
    required String name,
    required String email,
    required String uniqueId,
    required String? photoURL,
    required bool isPremium,
    required UserStorageInfo storage,
    required String usedStorageStr,
    required String maxStorageStr,
    required String availableStorageStr,
    required double percentage,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = Theme.of(context).colorScheme.primary;
    final isExpired = storage.isExpired;
    final inGrace = storage.isInGracePeriod;
    final meterColor = isExpired ? Colors.redAccent : primaryColor;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: isExpired
                ? Colors.redAccent.withOpacity(0.5)
                : (isDark
                    ? Colors.white.withOpacity(0.06)
                    : Colors.black.withOpacity(0.06)),
            width: isExpired ? 1.5 : 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: isExpired
                  ? Colors.red.withOpacity(0.12)
                  : Colors.black.withOpacity(isDark ? 0.35 : 0.05),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          children: [
            Row(
              children: [
                // Profile Avatar with Camera Button
                Stack(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          colors: isExpired
                              ? [const Color(0xFFE53935), const Color(0xFFFF5252)]
                              : [
                                  primaryColor,
                                  Theme.of(context).colorScheme.secondary,
                                ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: (isExpired ? Colors.red : primaryColor).withOpacity(0.35),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: CircleAvatar(
                        radius: 36,
                        backgroundColor: isDark
                            ? const Color(0xFF13151B)
                            : const Color(0xFFFFF7D6),
                        backgroundImage: (photoURL != null && photoURL.isNotEmpty)
                            ? CachedNetworkImageProvider(photoURL)
                            : null,
                        child: (photoURL == null || photoURL.isEmpty)
                            ? Text(
                                name.isNotEmpty
                                    ? name.substring(0, 1).toUpperCase()
                                    : 'U',
                                style: TextStyle(
                                  fontSize: 28,
                                  color: isExpired ? Colors.redAccent : primaryColor,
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
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isExpired ? Colors.redAccent : primaryColor,
                            border: Border.all(
                              color: Theme.of(context).cardColor,
                              width: 2,
                            ),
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
                                  size: 13,
                                  color: Colors.white,
                                ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 16),

                // Name, Email, Unique ID & Status Tag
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
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                                color: isDark ? Colors.white : Colors.black87,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 4),
                          // Premium / Free / Expired Tag
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: isExpired
                                  ? Colors.red.withOpacity(0.18)
                                  : (isPremium
                                      ? primaryColor.withOpacity(0.15)
                                      : (isDark
                                          ? Colors.white.withOpacity(0.08)
                                          : Colors.black.withOpacity(0.05))),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: isExpired
                                    ? Colors.redAccent.withOpacity(0.5)
                                    : (isPremium
                                        ? primaryColor.withOpacity(0.4)
                                        : (isDark
                                            ? Colors.white12
                                            : Colors.black12)),
                              ),
                            ),
                            child: Text(
                              isExpired
                                  ? 'EXPIRED'
                                  : (isPremium ? 'PRO' : 'FREE'),
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: isExpired
                                    ? Colors.redAccent
                                    : (isPremium
                                        ? primaryColor
                                        : (isDark
                                            ? Colors.white54
                                            : Colors.black54)),
                                letterSpacing: 0.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        email,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: isDark ? Colors.white60 : Colors.black54,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (uniqueId.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        GestureDetector(
                          onTap: () {
                            // Copy to clipboard
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? Colors.black.withOpacity(0.3)
                                  : Colors.black.withOpacity(0.04),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: isDark
                                    ? Colors.white10
                                    : Colors.black.withOpacity(0.06),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.tag_rounded,
                                  size: 12,
                                  color: primaryColor,
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  uniqueId,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontFamily: 'monospace',
                                    fontWeight: FontWeight.w600,
                                    color: primaryColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),

            const SizedBox(height: 18),

            // Storage Meter Bar
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isExpired
                    ? Colors.red.withOpacity(isDark ? 0.12 : 0.05)
                    : (isDark
                        ? Colors.black.withOpacity(0.25)
                        : Colors.black.withOpacity(0.03)),
                borderRadius: BorderRadius.circular(16),
                border: isExpired
                    ? Border.all(color: Colors.redAccent.withOpacity(0.35))
                    : null,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Icon(
                            isExpired
                                ? Icons.warning_amber_rounded
                                : Icons.cloud_done_rounded,
                            size: 15,
                            color: meterColor,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '$usedStorageStr / $maxStorageStr',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: isExpired
                                  ? Colors.redAccent
                                  : (isDark ? Colors.white70 : Colors.black87),
                            ),
                          ),
                        ],
                      ),
                      Text(
                        '$availableStorageStr Free',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                          color: isExpired ? Colors.red.shade300 : Colors.green,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: percentage,
                      minHeight: 5,
                      backgroundColor:
                          isDark ? Colors.white12 : Colors.black12,
                      valueColor: AlwaysStoppedAnimation<Color>(meterColor),
                    ),
                  ),
                  if (isExpired) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            inGrace
                                ? '⚠️ Plan Expired (${storage.gracePeriodDaysRemaining}d grace period)'
                                : '⚠️ Plan Expired (Quota reset)',
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.redAccent.shade100,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        GestureDetector(
                          onTap: () {
                            _showSectionInfoSheet(
                              context,
                              title: 'Storage Plan Expired',
                              description: inGrace
                                  ? 'Your subscription has expired. You have ${storage.gracePeriodDaysRemaining} days remaining in your grace period. Please renew your plan to prevent excess files from being removed.'
                                  : 'Your subscription grace period has ended. Storage quota has been reset to the free 100 MB tier.',
                              icon: Icons.warning_amber_rounded,
                              color: Colors.redAccent,
                            );
                          },
                          child: Container(
                            padding: const EdgeInsets.all(2),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.redAccent.withValues(alpha: 0.15),
                            ),
                            child: Icon(
                              Icons.info_outline_rounded,
                              size: 14,
                              color: Colors.redAccent.shade100,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 14),

            // Storage Overview & Upgrade Buttons
            Row(
              children: [
                Expanded(
                  child: ScaleTap(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const StorageOverviewScreen(),
                        ),
                      );
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        color: isDark
                            ? Colors.white.withOpacity(0.08)
                            : Colors.black.withOpacity(0.05),
                        border: Border.all(
                          color: isDark
                              ? Colors.white.withOpacity(0.12)
                              : Colors.black.withOpacity(0.08),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.pie_chart_rounded,
                            color: isDark ? Colors.white70 : Colors.black87,
                            size: 17,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Overview',
                            style: TextStyle(
                              color: isDark ? Colors.white : Colors.black87,
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ScaleTap(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const PurchaseStorageScreen(),
                        ),
                      );
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        gradient: LinearGradient(
                          colors: isExpired
                              ? [const Color(0xFFE53935), const Color(0xFFFF5252)]
                              : [
                                  primaryColor,
                                  Theme.of(context).colorScheme.secondary,
                                ],
                        ),
                        boxShadow: isExpired
                            ? [
                                BoxShadow(
                                  color: Colors.red.withOpacity(0.3),
                                  blurRadius: 8,
                                  offset: const Offset(0, 3),
                                ),
                              ]
                            : [],
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.star_rounded,
                            color: AppTheme.isCuteTheme(
                                    AppTheme.themeNotifier.value)
                                ? const Color(0xFF13151B)
                                : Colors.white,
                            size: 17,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Upgrade',
                            style: TextStyle(
                              color: AppTheme.isCuteTheme(
                                      AppTheme.themeNotifier.value)
                                  ? const Color(0xFF13151B)
                                  : Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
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
    ).animate().fadeIn(delay: 100.ms).slideY(begin: 0.08, end: 0);
  }

  // ─── Section Header ───────────────────────────────────────────────────────
  Widget _sectionLabel(
    String title,
    IconData icon,
    Color color, {
    String? infoTitle,
    String? infoDescription,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: color, size: 15),
        ),
        const SizedBox(width: 10),
        Text(
          title,
          style: TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.white.withValues(alpha: 0.9) : Colors.black87,
          ),
        ),
        if (infoDescription != null) ...[
          const Spacer(),
          GestureDetector(
            onTap: () {
              _showSectionInfoSheet(
                context,
                title: infoTitle ?? title,
                description: infoDescription,
                icon: icon,
                color: color,
              );
            },
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color.withValues(alpha: isDark ? 0.14 : 0.08),
                border: Border.all(
                  color: color.withValues(alpha: 0.25),
                  width: 0.8,
                ),
              ),
              child: Icon(
                Icons.info_outline_rounded,
                size: 14,
                color: color,
              ),
            ),
          ),
        ],
      ],
    );
  }

  void _showSectionInfoSheet(
    BuildContext context, {
    required String title,
    required String description,
    required IconData icon,
    required Color color,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          padding: EdgeInsets.fromLTRB(
            22,
            16,
            22,
            MediaQuery.of(context).padding.bottom + 22,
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
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 18),
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white30 : Colors.black26,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(icon, color: color, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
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
              const SizedBox(height: 14),
              Text(
                description,
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.45,
                  color: isDark ? Colors.white70 : Colors.black87,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // ─── Preferences & Appearance Card ───────────────────────────────────────
  Widget _buildPreferencesCard() {
    return ValueListenableBuilder<AppThemeType>(
      valueListenable: AppTheme.themeNotifier,
      builder: (context, currentTheme, _) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final primaryColor = Theme.of(context).colorScheme.primary;

        return Container(
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.05)
                  : Colors.black.withValues(alpha: 0.05),
              width: 1.2,
            ),
          ),
          child: Column(
            children: [
              // ─── Theme & Appearance Tile ───
              _buildSettingsTile(
                icon: Icons.palette_rounded,
                iconColor: primaryColor,
                title: 'Theme & Appearance',
                subtitle: AppTheme.getThemeTitle(currentTheme),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: primaryColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: primaryColor.withValues(alpha: 0.3),
                          width: 0.8,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            AppTheme.getThemeIcon(currentTheme),
                            style: const TextStyle(fontSize: 12),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            AppTheme.getThemeTitle(currentTheme).split(' ').first,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: primaryColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(
                      Icons.chevron_right_rounded,
                      color: isDark ? Colors.white30 : Colors.black26,
                      size: 20,
                    ),
                  ],
                ),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const ThemeAppearanceScreen(),
                    ),
                  ).then((_) {
                    if (mounted) setState(() {});
                  });
                },
              ),
              // ─── Upload Quality Tile ───
              _buildSettingsTile(
                icon: Icons.high_quality_rounded,
                iconColor: const Color(0xFFFF85A1),
                title: 'Upload Quality',
                subtitle: 'Image: ${_imageQuality.label} • Video: ${_videoQuality.label}',
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFF85A1).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: const Color(0xFFFF85A1).withValues(alpha: 0.3),
                          width: 0.8,
                        ),
                      ),
                      child: Text(
                        _imageQuality.label,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFFFF85A1),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(
                      Icons.chevron_right_rounded,
                      color: isDark ? Colors.white30 : Colors.black26,
                      size: 20,
                    ),
                  ],
                ),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const UploadQualityScreen(),
                    ),
                  ).then((_) {
                    _loadSettings();
                  });
                },
                isLast: true,
              ),
            ],
          ),
        );
      },
    );
  }

  // ─── Account Settings Card ────────────────────────────────────────────────
  Widget _buildAccountCard() {
    final user = _authService.currentUser;
    final email = user?.email ?? 'Unknown Email';
    final isGoogleUser = user?.providerData
            .any((info) => info.providerId == 'google.com') ??
        false;

    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: Theme.of(context).brightness == Brightness.dark
              ? Colors.white.withOpacity(0.05)
              : Colors.black.withOpacity(0.05),
          width: 1.2,
        ),
      ),
      child: Column(
        children: [
          _buildSettingsTile(
            icon: Icons.email_rounded,
            iconColor: const Color(0xFF10B981),
            title: 'Email Address',
            subtitle: email,
            trailing: const SizedBox.shrink(),
          ),
          if (isGoogleUser && _needsSetup)
            _buildSettingsTile(
              icon: Icons.link_rounded,
              iconColor: Theme.of(context).colorScheme.primary,
              title: 'Connect Email & Password',
              subtitle: 'Set up Unique ID and password for direct login',
              onTap: _showDirectLoginSetup,
              isLast: true,
            )
          else if (!_hasPassword)
            _buildSettingsTile(
              icon: Icons.password_rounded,
              iconColor: const Color(0xFFF59E0B),
              title: 'Set Backup Password',
              subtitle: 'Set a password to login with email',
              onTap: _showSetPasswordDialog,
              isLast: true,
            )
          else
            _buildSettingsTile(
              icon: Icons.lock_reset_rounded,
              iconColor: const Color(0xFFF59E0B),
              title: 'Change Password',
              subtitle: 'Update your account login password',
              onTap: _showChangePasswordDialog,
              isLast: true,
            ),
        ],
      ),
    );
  }

  // ─── Security Card ────────────────────────────────────────────────────────
  Widget _buildSecurityCard() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? Colors.white.withOpacity(0.05)
              : Colors.black.withOpacity(0.05),
          width: 1.2,
        ),
      ),
      child: Column(
        children: [
          _buildSettingsTile(
            icon: Icons.lock_outline_rounded,
            iconColor: Theme.of(context).colorScheme.primary,
            title: 'App Lock',
            subtitle: 'Secure app with biometrics or PIN',
            trailing: Switch(
              value: _isLockEnabled,
              onChanged: _toggleLock,
              activeColor: Theme.of(context).colorScheme.primary,
            ),
          ),
          if (_isLockEnabled) ...[
            _buildRadioTile<LockType>(
              value: LockType.system,
              groupValue: _lockType,
              icon: Icons.fingerprint_rounded,
              iconColor: const Color(0xFF10B981),
              title: 'Biometric / System Lock',
              subtitle: 'Use fingerprint or device screen lock',
              onChanged: _changeLockType,
            ),
            _buildRadioTile<LockType>(
              value: LockType.pin,
              groupValue: _lockType,
              icon: Icons.pin_rounded,
              iconColor: const Color(0xFFF59E0B),
              title: 'Custom App PIN',
              subtitle: 'Use a 4-digit PIN code for CloudGuard',
              onChanged: _changeLockType,
            ),
            if (_lockType == LockType.pin)
              _buildSettingsTile(
                icon: Icons.key_rounded,
                iconColor: const Color(0xFFF59E0B),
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

  // ─── Storage & Data Card ──────────────────────────────────────────────────
  Widget _buildStorageAndDataCard() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? Colors.white.withOpacity(0.05)
              : Colors.black.withOpacity(0.05),
          width: 1.2,
        ),
      ),
      child: Column(
        children: [
          _buildSettingsTile(
            icon: Icons.pie_chart_rounded,
            iconColor: const Color(0xFF007DFF),
            title: 'Storage Breakdown & Details',
            subtitle: 'View detailed space usage across categories',
            trailing: Icon(
              Icons.chevron_right_rounded,
              color: isDark ? Colors.white30 : Colors.black26,
              size: 20,
            ),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const StorageOverviewScreen(),
                ),
              );
            },
          ),
          _buildSettingsTile(
            icon: Icons.cleaning_services_rounded,
            iconColor: Theme.of(context).colorScheme.primary,
            title: 'Clear Local Cache',
            subtitle: 'Free up local temporary files',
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
            icon: Icons.help_outline_rounded,
            iconColor: const Color(0xFF8A00FF),
            title: 'Help & Support',
            subtitle: 'Get assistance and documentation',
            onTap: () => _showHelpDialog(context),
            isLast: true,
          ),
        ],
      ),
    );
  }

  // ─── About & Guide Card ───────────────────────────────────────────────────
  Widget _buildAboutCard() {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: Theme.of(context).brightness == Brightness.dark
              ? Colors.white.withOpacity(0.05)
              : Colors.black.withOpacity(0.05),
          width: 1.2,
        ),
      ),
      child: Column(
        children: [
          _buildSettingsTile(
            icon: Icons.explore_rounded,
            iconColor: const Color(0xFFF59E0B),
            title: 'App Tour & Welcome Guide',
            subtitle: 'Replay the onboarding feature guide',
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
            icon: Icons.notifications_active_rounded,
            iconColor: const Color(0xFF10B981),
            title: 'Test Notification & Alarms',
            subtitle: 'Send instant notification to check device alerts',
            onTap: () async {
              await NotificationService().requestPermissions();
              await NotificationService().showTestNotification();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: const Row(
                      children: [
                        Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text('Test notification sent! Check your notification bar.'),
                        ),
                      ],
                    ),
                    backgroundColor: const Color(0xFF10B981),
                    behavior: SnackBarBehavior.floating,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                );
              }
            },
          ),
          _buildSettingsTile(
            icon: Icons.visibility_off_rounded,
            iconColor: const Color(0xFFFF85A1),
            title: 'Hidden Folder Guide',
            subtitle: 'Learn how to hide private files safely',
            onTap: _showHiddenFolderGuide,
            isLast: true,
          ),
        ],
      ),
    );
  }

  // ─── Logout Card ──────────────────────────────────────────────────────────
  Widget _buildLogoutCard() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? Colors.white.withOpacity(0.05)
              : Colors.black.withOpacity(0.05),
          width: 1.2,
        ),
      ),
      child: _buildSettingsTile(
        icon: Icons.logout_rounded,
        iconColor: const Color(0xFFEF4444),
        title: 'Sign Out',
        subtitle: 'Log out from your CloudGuard account',
        onTap: _showLogoutConfirmation,
        isLast: true,
      ),
    );
  }

  // ─── Settings Tile Helper ─────────────────────────────────────────────────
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
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          leading: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: iconColor, size: 20),
          ),
          title: Text(
            title,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 15,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
          subtitle: Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              color: isDark ? Colors.white60 : Colors.black54,
            ),
          ),
          trailing: trailing ??
              Icon(
                Icons.chevron_right_rounded,
                color: isDark ? Colors.white30 : Colors.black26,
                size: 20,
              ),
          onTap: onTap,
        ),
        if (!isLast)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Divider(
              height: 1,
              thickness: 1,
              color: isDark
                  ? Colors.white.withValues(alpha: 0.04)
                  : Colors.black.withValues(alpha: 0.04),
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
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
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
            activeColor: const Color(0xFFFFDE59),
          ),
          onTap: () => onChanged(value),
        ),
        if (!isLast)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Divider(
              height: 1,
              thickness: 1,
              color: isDark
                  ? Colors.white.withOpacity(0.04)
                  : Colors.black.withOpacity(0.04),
            ),
          ),
      ],
    );
  }

  // ─── Dialogs ──────────────────────────────────────────────────────────────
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
          'Sign Out',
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
              style: TextStyle(
                color: isDark ? Colors.white60 : Colors.black54,
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text(
              'Logout',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
    if (confirm == true) {
      if (mounted) {
        Navigator.of(context, rootNavigator: true).popUntil((route) => route.isFirst);
      }
      await _authService.signOut();
    }
  }

  Future<void> _showDirectLoginSetup() async {
    final success = await EnhancedDialog.showSetupUniqueIdAndPasswordDialog(
      context: context,
      requirePassword: _needsPassword,
    );
    if (success == true) {
      if (mounted) {
        EnhancedDialog.showSuccessSnackbar(
          context,
          'Direct login connected successfully!',
        );
      }
      await _loadSettings();
    }
  }

  Future<void> _showSetPasswordDialog() async {
    final TextEditingController passwordController = TextEditingController();
    bool isLoading = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: Theme.of(context).cardColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(
              color: Theme.of(context).brightness == Brightness.dark
                  ? Colors.white12
                  : Colors.black12,
            ),
          ),
          title: Text(
            'Set Password',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 18,
              color: Theme.of(context).brightness == Brightness.dark
                  ? Colors.white
                  : Colors.black87,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Add a password so you can log in with email and password directly.',
                style: TextStyle(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? Colors.white70
                      : Colors.black54,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: passwordController,
                obscureText: true,
                style: TextStyle(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? Colors.white
                      : Colors.black87,
                ),
                decoration: InputDecoration(
                  labelText: 'New Password',
                  prefixIcon: const Icon(Icons.lock_rounded),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            if (!isLoading)
              TextButton(
                onPressed: () => Navigator.pop(dialogCtx),
                child: const Text('Cancel'),
              ),
            isLoading
                ? const Padding(
                    padding: EdgeInsets.only(right: 16),
                    child: CircularProgressIndicator(),
                  )
                : ElevatedButton(
                    onPressed: () async {
                      if (passwordController.text.length < 6) {
                        EnhancedDialog.showErrorSnackbar(
                          dialogCtx,
                          'Password must be at least 6 characters',
                        );
                        return;
                      }
                      setDialogState(() => isLoading = true);
                      try {
                        await _authService.setPassword(passwordController.text);
                        if (!mounted) return;
                        Navigator.pop(dialogCtx);
                        EnhancedDialog.showSuccessSnackbar(
                          context,
                          'Password set successfully',
                        );
                        await _loadSettings();
                      } catch (e) {
                        setDialogState(() => isLoading = false);
                        if (!mounted) return;
                        EnhancedDialog.showErrorSnackbar(
                          dialogCtx,
                          'Failed to set password. Try logging out and back in.',
                        );
                      }
                    },
                    child: const Text('Save'),
                  ),
          ],
        ),
      ),
    );
  }

  Future<void> _showChangePasswordDialog() async {
    final TextEditingController currentPasswordController =
        TextEditingController();
    final TextEditingController newPasswordController =
        TextEditingController();
    final TextEditingController confirmPasswordController =
        TextEditingController();
    bool isLoading = false;
    bool obscureCurrent = true;
    bool obscureNew = true;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: Theme.of(context).cardColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(
              color: Theme.of(context).brightness == Brightness.dark
                  ? Colors.white12
                  : Colors.black12,
            ),
          ),
          title: Text(
            'Change Password',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 18,
              color: Theme.of(context).brightness == Brightness.dark
                  ? Colors.white
                  : Colors.black87,
            ),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: currentPasswordController,
                  obscureText: obscureCurrent,
                  decoration: InputDecoration(
                    labelText: 'Current Password',
                    prefixIcon: const Icon(Icons.lock_open_rounded),
                    suffixIcon: IconButton(
                      icon: Icon(
                        obscureCurrent
                            ? Icons.visibility_off
                            : Icons.visibility,
                      ),
                      onPressed: () =>
                          setDialogState(() => obscureCurrent = !obscureCurrent),
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: newPasswordController,
                  obscureText: obscureNew,
                  decoration: InputDecoration(
                    labelText: 'New Password',
                    prefixIcon: const Icon(Icons.lock_rounded),
                    suffixIcon: IconButton(
                      icon: Icon(
                        obscureNew
                            ? Icons.visibility_off
                            : Icons.visibility,
                      ),
                      onPressed: () => setDialogState(() => obscureNew = !obscureNew),
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: confirmPasswordController,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: 'Confirm New Password',
                    prefixIcon: const Icon(Icons.lock_rounded),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            if (!isLoading)
              TextButton(
                onPressed: () => Navigator.pop(dialogCtx),
                child: const Text('Cancel'),
              ),
            isLoading
                ? const Padding(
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
                          dialogCtx,
                          'Please enter your current password',
                        );
                        return;
                      }
                      if (newPass.length < 6) {
                        EnhancedDialog.showErrorSnackbar(
                          dialogCtx,
                          'New password must be at least 6 characters',
                        );
                        return;
                      }
                      if (newPass != confirmPass) {
                        EnhancedDialog.showErrorSnackbar(
                          dialogCtx,
                          'Passwords do not match',
                        );
                        return;
                      }

                      setDialogState(() => isLoading = true);
                      try {
                        await _authService.reauthenticateWithEmail(currentPass);
                        await _authService.setPassword(newPass);

                        if (!mounted) return;
                        Navigator.pop(dialogCtx);
                        EnhancedDialog.showSuccessSnackbar(
                          context,
                          'Password changed successfully! ✨',
                        );
                        await _loadSettings();
                      } catch (e) {
                        setDialogState(() => isLoading = false);
                        if (!mounted) return;
                        EnhancedDialog.showErrorSnackbar(
                          dialogCtx,
                          'Failed to change password. Make sure current password is correct.',
                        );
                      }
                    },
                    child: const Text('Save'),
                  ),
          ],
        ),
      ),
    );
  }

  void _showHiddenFolderGuide() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: const Color(0xFFFF85A1).withOpacity(0.18),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.folder_special_rounded,
                  size: 48,
                  color: Color(0xFFFF85A1),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'How to Use\nHidden Vault Folders 🐧',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: Theme.of(context).brightness == Brightness.dark
                    ? Colors.white
                    : Colors.black87,
                height: 1.2,
              ),
            ),
            const SizedBox(height: 28),
            _buildGuideStep(
              icon: Icons.touch_app_rounded,
              title: '1. Long-press any Category',
              description:
                  'From your home screen, press and hold on any category card.',
            ),
            const SizedBox(height: 18),
            _buildGuideStep(
              icon: Icons.password_rounded,
              title: '2. Create a Secret PIN',
              description:
                  'Set a 4-6 digit secret PIN to protect this hidden vault.',
            ),
            const SizedBox(height: 18),
            _buildGuideStep(
              icon: Icons.visibility_off_rounded,
              title: '3. Store Private Files',
              description:
                  'Files uploaded inside remain completely invisible to others.',
            ),
            const SizedBox(height: 32),
            ElevatedButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Got it! ✨'),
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFFF85A1).withOpacity(0.12),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: const Color(0xFFFF85A1), size: 22),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: isDark ? Colors.white : Colors.black87,
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                description,
                style: TextStyle(
                  color: isDark ? Colors.white60 : Colors.black54,
                  fontSize: 13,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ─── Backwards Compatibility Class ──────────────────────────────────────────
class GeneralSettingsScreen extends StatelessWidget {
  final bool isTab;
  const GeneralSettingsScreen({super.key, this.isTab = false});

  @override
  Widget build(BuildContext context) {
    return SettingsScreen(isTab: isTab);
  }
}
