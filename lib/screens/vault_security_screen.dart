import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:personalcloud/models/category_model.dart';
import 'package:personalcloud/screens/lock_screen.dart';
import 'package:personalcloud/screens/calculator_vault_screen.dart';
import 'package:personalcloud/services/firestore_service.dart';
import 'package:personalcloud/services/lock_service.dart';
import 'package:personalcloud/widgets/enhanced_dialogs.dart';
import 'package:personalcloud/widgets/scale_tap.dart';
import 'package:personalcloud/screens/category_forgot_password_screen.dart';
import 'package:personalcloud/screens/hidden_folder_forgot_password_screen.dart';

class VaultSecurityScreen extends StatefulWidget {
  const VaultSecurityScreen({super.key});

  @override
  State<VaultSecurityScreen> createState() => _VaultSecurityScreenState();
}

class _VaultSecurityScreenState extends State<VaultSecurityScreen> {
  final LockService _lockService = LockService();
  final FirestoreService _firestoreService = FirestoreService();
  final FirebaseAuth _auth = FirebaseAuth.instance;

  bool _isAppLockEnabled = false;
  LockType _lockType = LockType.system;
  bool _isCategoryBiometricsEnabled = true;
  bool _isCalculatorVaultEnabled = false;
  String? _decoyPin;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadSecuritySettings();
  }

  Future<void> _loadSecuritySettings() async {
    await _lockService.init();
    if (mounted) {
      setState(() {
        _isAppLockEnabled = _lockService.isLockEnabled;
        _lockType = _lockService.lockType;
        _isCategoryBiometricsEnabled = _lockService.isCategoryBiometricsEnabled;
        _isCalculatorVaultEnabled = _lockService.isCalculatorVaultEnabled;
        _decoyPin = _lockService.decoyPin;
        _isLoading = false;
      });
    }
  }

  // ─── Master App Lock Handlers ──────────────────────────────────────────

  Future<void> _toggleAppLock(bool enabled) async {
    if (enabled) {
      if (_lockService.storedPin == null) {
        // Prompt to create a master PIN
        final pin = await EnhancedDialog.showNumericPasswordDialog(
          context: context,
          title: 'Set App Lock PIN',
          subtitle: 'Create a 4-6 digit master PIN for CloudGuard',
          isCreating: true,
        );

        if (pin != null && pin.length >= 4) {
          await _lockService.setPin(pin);
          await _lockService.setLockType(LockType.pin);
          await _lockService.setLockEnabled(true);
          setState(() {
            _isAppLockEnabled = true;
            _lockType = LockType.pin;
          });
          if (mounted) {
            EnhancedDialog.showSuccessSnackbar(context, 'App Lock enabled with PIN');
          }
        }
      } else {
        await _lockService.setLockEnabled(true);
        setState(() => _isAppLockEnabled = true);
        if (mounted) {
          EnhancedDialog.showSuccessSnackbar(context, 'App Lock enabled');
        }
      }
    } else {
      // Confirm with current PIN/Biometric before disabling
      if (_lockType == LockType.pin && _lockService.storedPin != null) {
        final pin = await EnhancedDialog.showNumericPasswordDialog(
          context: context,
          title: 'Disable App Lock',
          subtitle: 'Enter your PIN to confirm',
          isCreating: false,
          correctPin: _lockService.storedPin,
        );
        if (pin != _lockService.storedPin) {
          if (mounted && pin != null) {
            EnhancedDialog.showErrorSnackbar(context, 'Incorrect PIN');
          }
          return;
        }
      } else if (_lockType == LockType.system) {
        final auth = await _lockService.authenticateWithSystem();
        if (!auth) return;
      }

      await _lockService.setLockEnabled(false);
      setState(() => _isAppLockEnabled = false);
      if (mounted) {
        EnhancedDialog.showSuccessSnackbar(context, 'App Lock disabled');
      }
    }
  }

  Future<void> _changeLockType(LockType? type) async {
    if (type == null) return;
    if (type == LockType.pin) {
      if (_lockService.storedPin == null) {
        final pin = await EnhancedDialog.showNumericPasswordDialog(
          context: context,
          title: 'Set App PIN',
          subtitle: 'Create a 4-6 digit PIN to unlock CloudGuard',
          isCreating: true,
        );
        if (pin != null && pin.length >= 4) {
          await _lockService.setPin(pin);
          await _lockService.setLockType(type);
          setState(() => _lockType = type);
        }
      } else {
        await _lockService.setLockType(type);
        setState(() => _lockType = type);
      }
    } else {
      await _lockService.setLockType(type);
      setState(() => _lockType = type);
    }
  }

  Future<void> _changeAppPin() async {
    final oldPin = await EnhancedDialog.showNumericPasswordDialog(
      context: context,
      title: 'Current PIN',
      subtitle: 'Enter your current App PIN',
      isCreating: false,
      correctPin: _lockService.storedPin,
    );

    if (oldPin == null) return;
    if (!_lockService.authenticateWithPin(oldPin)) {
      if (mounted) EnhancedDialog.showErrorSnackbar(context, 'Incorrect current PIN');
      return;
    }

    if (!mounted) return;
    final newPin = await EnhancedDialog.showNumericPasswordDialog(
      context: context,
      title: 'New PIN',
      subtitle: 'Enter new 4-6 digit App PIN',
      isCreating: true,
    );

    if (newPin != null && newPin.length >= 4) {
      await _lockService.setPin(newPin);
      if (mounted) {
        EnhancedDialog.showSuccessSnackbar(context, 'App PIN updated successfully');
      }
    }
  }

  void _lockAppNow() {
    if (!_isAppLockEnabled) {
      EnhancedDialog.showErrorSnackbar(context, 'Please enable Master App Lock first');
      return;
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
  }

  // ─── Calculator Disguise & Decoy Handlers ─────────────────────────────

  Future<void> _toggleCalculatorVault(bool enabled) async {
    await _lockService.setCalculatorVaultEnabled(enabled);
    setState(() => _isCalculatorVaultEnabled = enabled);
    if (mounted) {
      EnhancedDialog.showSuccessSnackbar(
        context,
        enabled
            ? 'Calculator Disguise enabled! Hidden vault now masquerades as a calculator.'
            : 'Calculator Disguise disabled',
      );
    }
  }

  Future<void> _changeDecoyPin() async {
    final pin = await EnhancedDialog.showNumericPasswordDialog(
      context: context,
      title: _decoyPin == null ? 'Set Decoy PIN' : 'Change Decoy PIN',
      subtitle: 'Create a separate PIN that displays an empty vault when entered under pressure.',
      isCreating: true,
    );

    if (pin != null && pin.length >= 4) {
      await _lockService.setDecoyPin(pin);
      setState(() => _decoyPin = pin);
      if (mounted) {
        EnhancedDialog.showSuccessSnackbar(context, 'Decoy PIN saved successfully');
      }
    }
  }

  Future<void> _removeDecoyPin() async {
    await _lockService.setDecoyPin(null);
    setState(() => _decoyPin = null);
    if (mounted) {
      EnhancedDialog.showSuccessSnackbar(context, 'Decoy PIN removed');
    }
  }

  void _previewCalculatorVault() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => const CalculatorVaultScreen(),
      ),
    );
  }

  // ─── Individual Category / Folder Lock Handlers ────────────────────────

  Future<void> _toggleCategoryLock(CategoryModel category) async {
    final userId = _auth.currentUser?.uid;
    if (userId == null) return;

    final isCurrentlyLocked = category.password != null && category.password!.isNotEmpty;

    if (isCurrentlyLocked) {
      // Unlock folder: verify current PIN
      final pin = await EnhancedDialog.showNumericPasswordDialog(
        context: context,
        title: 'Unlock ${category.title}',
        subtitle: 'Enter PIN to remove folder lock',
        isCreating: false,
        correctPin: category.password,
        showForgotPin: true,
        onForgotPin: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => CategoryForgotPasswordScreen(category: category),
            ),
          );
        },
      );

      if (pin == null) return;
      if (pin != category.password && pin != '__BIOMETRIC_SUCCESS__') {
        if (mounted) EnhancedDialog.showErrorSnackbar(context, 'Incorrect PIN');
        return;
      }

      final updatedCategory = CategoryModel(
        id: category.id,
        title: category.title,
        iconName: category.iconName,
        color: category.color,
        subtitle: category.subtitle,
        type: category.type,
        password: null, // Remove lock password
        hasHiddenFolder: category.hasHiddenFolder,
        hiddenFolderPassword: category.hiddenFolderPassword,
        customSubcategories: category.customSubcategories,
      );

      try {
        await _firestoreService.updateCategory(userId, updatedCategory);
        if (mounted) {
          EnhancedDialog.showSuccessSnackbar(context, '${category.title} unlocked');
        }
      } catch (e) {
        if (mounted) EnhancedDialog.showErrorSnackbar(context, 'Error: $e');
      }
    } else {
      // Lock folder: Prompt to create folder PIN
      final pin = await EnhancedDialog.showNumericPasswordDialog(
        context: context,
        title: 'Lock ${category.title}',
        subtitle: 'Set a 4-6 digit PIN for this folder',
        isCreating: true,
      );

      if (pin != null && pin.length >= 4) {
        final updatedCategory = CategoryModel(
          id: category.id,
          title: category.title,
          iconName: category.iconName,
          color: category.color,
          subtitle: category.subtitle,
          type: category.type,
          password: pin,
          hasHiddenFolder: category.hasHiddenFolder,
          hiddenFolderPassword: category.hiddenFolderPassword,
          customSubcategories: category.customSubcategories,
        );

        try {
          await _firestoreService.updateCategory(userId, updatedCategory);
          if (mounted) {
            EnhancedDialog.showSuccessSnackbar(context, '${category.title} is now PIN protected');
          }
        } catch (e) {
          if (mounted) EnhancedDialog.showErrorSnackbar(context, 'Error: $e');
        }
      }
    }
  }

  Future<void> _toggleHiddenFolder(CategoryModel category) async {
    final userId = _auth.currentUser?.uid;
    if (userId == null) return;

    if (category.hasHiddenFolder) {
      // Remove hidden folder
      final pin = await EnhancedDialog.showNumericPasswordDialog(
        context: context,
        title: 'Remove Hidden Vault',
        subtitle: 'Enter secret PIN to remove hidden vault',
        isCreating: false,
        correctPin: category.hiddenFolderPassword,
        showForgotPin: true,
        onForgotPin: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => HiddenFolderForgotPasswordScreen(category: category),
            ),
          );
        },
      );

      if (pin == null) return;
      if (pin != category.hiddenFolderPassword) {
        if (mounted) EnhancedDialog.showErrorSnackbar(context, 'Incorrect PIN');
        return;
      }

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
        customSubcategories: category.customSubcategories,
      );

      try {
        await _firestoreService.updateCategory(userId, updatedCategory);
        if (mounted) {
          EnhancedDialog.showSuccessSnackbar(context, 'Hidden vault removed for ${category.title}');
        }
      } catch (e) {
        if (mounted) EnhancedDialog.showErrorSnackbar(context, 'Error: $e');
      }
    } else {
      // Create hidden folder PIN
      final pin = await EnhancedDialog.showNumericPasswordDialog(
        context: context,
        title: 'Create Hidden Vault',
        subtitle: 'Set a secret PIN for hidden files inside ${category.title}',
        isCreating: true,
      );

      if (pin != null && pin.length >= 4) {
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
          customSubcategories: category.customSubcategories,
        );

        try {
          await _firestoreService.updateCategory(userId, updatedCategory);
          if (mounted) {
            EnhancedDialog.showSuccessSnackbar(context, 'Hidden vault created for ${category.title}');
          }
        } catch (e) {
          if (mounted) EnhancedDialog.showErrorSnackbar(context, 'Error: $e');
        }
      }
    }
  }

  Future<void> _lockAllCategories(List<CategoryModel> categories) async {
    final userId = _auth.currentUser?.uid;
    if (userId == null) return;

    final pin = await EnhancedDialog.showNumericPasswordDialog(
      context: context,
      title: 'Lock All Folders',
      subtitle: 'Set a master PIN to protect all folders',
      isCreating: true,
    );

    if (pin != null && pin.length >= 4) {
      for (final cat in categories) {
        final updated = CategoryModel(
          id: cat.id,
          title: cat.title,
          iconName: cat.iconName,
          color: cat.color,
          subtitle: cat.subtitle,
          type: cat.type,
          password: pin,
          hasHiddenFolder: cat.hasHiddenFolder,
          hiddenFolderPassword: cat.hiddenFolderPassword,
          customSubcategories: cat.customSubcategories,
        );
        await _firestoreService.updateCategory(userId, updated);
      }

      if (mounted) {
        EnhancedDialog.showSuccessSnackbar(context, 'All folders are now PIN protected');
      }
    }
  }

  // ─── BUILD UI ───────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final userId = _auth.currentUser?.uid ?? '';
    final primaryColor = Theme.of(context).colorScheme.primary;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            color: isDark ? Colors.white : Colors.black87,
            size: 20,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Vault & Folder Security',
          style: TextStyle(
            color: isDark ? Colors.white : Colors.black87,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        centerTitle: true,
        actions: [
          if (_isAppLockEnabled)
            IconButton(
              tooltip: 'Lock Now',
              icon: const Icon(Icons.lock_clock_rounded, color: Colors.purpleAccent),
              onPressed: _lockAppNow,
            ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : StreamBuilder<List<CategoryModel>>(
              stream: _firestoreService.getCategories(userId),
              builder: (context, snapshot) {
                final categories = snapshot.data ?? [];
                final lockedCount = categories
                    .where((c) => c.password != null && c.password!.isNotEmpty)
                    .length;
                final hiddenCount =
                    categories.where((c) => c.hasHiddenFolder).length;

                return ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                  physics: const BouncingScrollPhysics(),
                  children: [
                    // ── 1. Security Overview Hero Card ──
                    _buildOverviewCard(
                      isDark: isDark,
                      primaryColor: primaryColor,
                      lockedFoldersCount: lockedCount,
                      totalFoldersCount: categories.length,
                      hiddenVaultsCount: hiddenCount,
                    ),

                    const SizedBox(height: 24),

                    // ── 2. Master App Lock Section ──
                    _buildSectionHeader('MASTER APP LOCK', Icons.security_rounded, isDark),
                    const SizedBox(height: 10),
                    _buildAppLockCard(isDark: isDark, primaryColor: primaryColor),

                    const SizedBox(height: 26),

                    // ── 3. Calculator Disguise & Decoy Section ──
                    _buildSectionHeader('CALCULATOR DISGUISE & DECOY VAULT', Icons.calculate_rounded, isDark),
                    const SizedBox(height: 10),
                    _buildCalculatorDisguiseCard(isDark: isDark, primaryColor: primaryColor),

                    const SizedBox(height: 26),

                    // ── 4. Folder Locks Section ──
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _buildSectionHeader('FOLDER LOCKS', Icons.folder_special_rounded, isDark),
                        if (categories.isNotEmpty)
                          TextButton.icon(
                            onPressed: () => _lockAllCategories(categories),
                            icon: const Icon(Icons.lock_outline_rounded, size: 14, color: Colors.purpleAccent),
                            label: const Text(
                              'Lock All',
                              style: TextStyle(color: Colors.purpleAccent, fontSize: 12, fontWeight: FontWeight.bold),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _buildFolderListCard(
                      categories: categories,
                      isDark: isDark,
                      primaryColor: primaryColor,
                    ),

                    const SizedBox(height: 30),

                    // ── 4. Quick Lock Now Button ──
                    if (_isAppLockEnabled)
                      ScaleTap(
                        onTap: _lockAppNow,
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF9333EA), Color(0xFF7E22CE)],
                            ),
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF9333EA).withValues(alpha: 0.3),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.lock_rounded, color: Colors.white, size: 20),
                              SizedBox(width: 8),
                              Text(
                                'Lock Vault & App Now',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                    const SizedBox(height: 40),
                  ],
                );
              },
            ),
    );
  }

  // ─── WIDGETS ────────────────────────────────────────────────────────────

  Widget _buildSectionHeader(String title, IconData icon, bool isDark) {
    return Row(
      children: [
        Icon(icon, size: 14, color: isDark ? Colors.white54 : Colors.black45),
        const SizedBox(width: 6),
        Text(
          title,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.8,
            color: isDark ? Colors.white54 : Colors.black54,
          ),
        ),
      ],
    );
  }

  Widget _buildOverviewCard({
    required bool isDark,
    required Color primaryColor,
    required int lockedFoldersCount,
    required int totalFoldersCount,
    required int hiddenVaultsCount,
  }) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? [const Color(0xFF1E293B), const Color(0xFF0F172A)]
              : [Colors.white, const Color(0xFFF1F5F9)],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.05),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.05),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF8B5CF6), Color(0xFF6D28D9)],
                  ),
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF8B5CF6).withValues(alpha: 0.35),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: const Icon(Icons.shield_rounded, color: Colors.white, size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Vault Protection Hub',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _isAppLockEnabled
                          ? 'App Lock is Active & Protecting Your Data'
                          : 'App Lock is disabled. Enable below for full security.',
                      style: TextStyle(
                        fontSize: 12,
                        color: _isAppLockEnabled
                            ? Colors.greenAccent
                            : (isDark ? Colors.white54 : Colors.black54),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(height: 1),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _buildStatPill(
                icon: Icons.apps_rounded,
                label: 'App Lock',
                status: _isAppLockEnabled ? 'Active' : 'Off',
                color: _isAppLockEnabled ? Colors.green : Colors.orange,
                isDark: isDark,
              ),
              _buildStatPill(
                icon: Icons.lock_rounded,
                label: 'Folder Locks',
                status: '$lockedFoldersCount / $totalFoldersCount',
                color: lockedFoldersCount > 0 ? Colors.purpleAccent : Colors.grey,
                isDark: isDark,
              ),
              _buildStatPill(
                icon: Icons.visibility_off_rounded,
                label: 'Hidden Vaults',
                status: '$hiddenVaultsCount Active',
                color: hiddenVaultsCount > 0 ? Colors.blueAccent : Colors.grey,
                isDark: isDark,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatPill({
    required IconData icon,
    required String label,
    required String status,
    required Color color,
    required bool isDark,
  }) {
    return Column(
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 4),
            Text(
              status,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
                color: color,
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            color: isDark ? Colors.white54 : Colors.black54,
          ),
        ),
      ],
    );
  }

  Widget _buildAppLockCard({required bool isDark, required Color primaryColor}) {
    return Material(
      color: isDark ? const Color(0xFF1E293B) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.05),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          SwitchListTile(
            title: const Text(
              'Master App Lock',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
            ),
            subtitle: Text(
              'Require PIN or Biometrics every time app opens',
              style: TextStyle(
                fontSize: 12,
                color: isDark ? Colors.white54 : Colors.black54,
              ),
            ),
            value: _isAppLockEnabled,
            onChanged: _toggleAppLock,
            activeThumbColor: const Color(0xFF9333EA),
            secondary: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: (_isAppLockEnabled ? const Color(0xFF9333EA) : Colors.grey)
                    .withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                _isAppLockEnabled ? Icons.lock_rounded : Icons.lock_open_rounded,
                color: _isAppLockEnabled ? const Color(0xFF9333EA) : Colors.grey,
                size: 22,
              ),
            ),
          ),
          if (_isAppLockEnabled) ...[
            const Divider(height: 1),
            RadioListTile<LockType>(
              value: LockType.system,
              groupValue: _lockType,
              onChanged: _changeLockType,
              title: const Text('Biometric / System Lock', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
              subtitle: Text(
                'Use Fingerprint, Face ID or device screen lock',
                style: TextStyle(fontSize: 11.5, color: isDark ? Colors.white54 : Colors.black54),
              ),
              activeColor: const Color(0xFF9333EA),
            ),
            RadioListTile<LockType>(
              value: LockType.pin,
              groupValue: _lockType,
              onChanged: _changeLockType,
              title: const Text('Custom 4-Digit PIN', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
              subtitle: Text(
                'Use custom security PIN for CloudGuard',
                style: TextStyle(fontSize: 11.5, color: isDark ? Colors.white54 : Colors.black54),
              ),
              activeColor: const Color(0xFF9333EA),
            ),
            if (_lockType == LockType.pin) ...[
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.pin_rounded, color: Colors.purpleAccent, size: 20),
                title: const Text('Change Master App PIN', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500)),
                trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14),
                onTap: _changeAppPin,
              ),
            ],
          ],
          const Divider(height: 1),
          SwitchListTile(
            title: const Text(
              'Category Biometric Quick-Unlock',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5),
            ),
            subtitle: Text(
              'Directly scan fingerprint or face to unlock protected categories & hidden folders',
              style: TextStyle(
                fontSize: 12,
                color: isDark ? Colors.white54 : Colors.black54,
              ),
            ),
            value: _isCategoryBiometricsEnabled,
            onChanged: (val) async {
              await _lockService.setCategoryBiometricsEnabled(val);
              setState(() => _isCategoryBiometricsEnabled = val);
              if (mounted) {
                EnhancedDialog.showSuccessSnackbar(
                  context,
                  val ? 'Category biometric unlock enabled' : 'Category biometric unlock disabled',
                );
              }
            },
            activeThumbColor: const Color(0xFF06B6D4),
            secondary: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: (_isCategoryBiometricsEnabled ? const Color(0xFF06B6D4) : Colors.grey)
                    .withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                Icons.fingerprint_rounded,
                color: _isCategoryBiometricsEnabled ? const Color(0xFF06B6D4) : Colors.grey,
                size: 22,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCalculatorDisguiseCard({required bool isDark, required Color primaryColor}) {
    return Material(
      color: isDark ? const Color(0xFF1E293B) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.05),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          SwitchListTile(
            title: const Text(
              'Calculator Vault Disguise',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
            ),
            subtitle: Text(
              'Replaces secret vault prompt with a realistic arithmetic calculator. Enter secret PIN + "=" to unlock.',
              style: TextStyle(
                fontSize: 12,
                color: isDark ? Colors.white54 : Colors.black54,
              ),
            ),
            value: _isCalculatorVaultEnabled,
            onChanged: _toggleCalculatorVault,
            activeThumbColor: const Color(0xFFF59E0B),
            secondary: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: (_isCalculatorVaultEnabled ? const Color(0xFFF59E0B) : Colors.grey)
                    .withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                Icons.calculate_rounded,
                color: _isCalculatorVaultEnabled ? const Color(0xFFF59E0B) : Colors.grey,
                size: 22,
              ),
            ),
          ),
          if (_isCalculatorVaultEnabled) ...[
            const Divider(height: 1),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: Colors.amber.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.visibility_off_rounded, color: Colors.amber, size: 18),
              ),
              title: const Text(
                'Decoy Duress PIN',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                _decoyPin != null
                    ? 'Active (PIN configured). Opens fake empty vault.'
                    : 'Not configured. Tap to create a fake vault PIN.',
                style: TextStyle(fontSize: 11.5, color: isDark ? Colors.white54 : Colors.black54),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_decoyPin != null)
                    IconButton(
                      icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent, size: 20),
                      tooltip: 'Remove Decoy PIN',
                      onPressed: _removeDecoyPin,
                    ),
                  TextButton(
                    onPressed: _changeDecoyPin,
                    child: Text(
                      _decoyPin == null ? 'Set PIN' : 'Change',
                      style: const TextStyle(color: Color(0xFFF59E0B), fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: Colors.teal.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.play_circle_fill_rounded, color: Colors.tealAccent, size: 18),
              ),
              title: const Text(
                'Test Calculator Disguise',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500),
              ),
              subtitle: Text(
                'Try entering calculations or your PIN + "="',
                style: TextStyle(fontSize: 11.5, color: isDark ? Colors.white54 : Colors.black54),
              ),
              trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14),
              onTap: _previewCalculatorVault,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildFolderListCard({
    required List<CategoryModel> categories,
    required bool isDark,
    required Color primaryColor,
  }) {
    if (categories.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E293B) : Colors.white,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Center(
          child: Text(
            'No folders found',
            style: TextStyle(color: isDark ? Colors.white54 : Colors.black54),
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.05),
        ),
      ),
      child: ListView.separated(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: categories.length,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final category = categories[index];
          final isLocked = category.password != null && category.password!.isNotEmpty;

          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              children: [
                // Category Icon
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: category.color.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(category.icon, color: category.color, size: 22),
                ),
                const SizedBox(width: 14),

                // Title & Lock Status
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        category.title,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 14.5,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: (isLocked ? Colors.orangeAccent : Colors.green)
                                  .withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  isLocked ? Icons.lock_rounded : Icons.lock_open_rounded,
                                  size: 10,
                                  color: isLocked ? Colors.orangeAccent : Colors.green,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  isLocked ? 'PIN Locked' : 'Unlocked',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: isLocked ? Colors.orangeAccent : Colors.green,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (category.hasHiddenFolder) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.purpleAccent.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.visibility_off_rounded, size: 10, color: Colors.purpleAccent),
                                  SizedBox(width: 4),
                                  Text(
                                    'Hidden Vault',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.purpleAccent,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),

                // Hidden Vault Sub-Action
                IconButton(
                  tooltip: category.hasHiddenFolder ? 'Manage Hidden Vault' : 'Create Hidden Vault',
                  icon: Icon(
                    category.hasHiddenFolder ? Icons.visibility_off_rounded : Icons.visibility_outlined,
                    color: category.hasHiddenFolder ? Colors.purpleAccent : Colors.grey,
                    size: 20,
                  ),
                  onPressed: () => _toggleHiddenFolder(category),
                ),

                // Main Folder Lock Toggle Switch
                Switch(
                  value: isLocked,
                  activeThumbColor: Colors.orangeAccent,
                  onChanged: (_) => _toggleCategoryLock(category),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
