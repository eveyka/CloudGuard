import 'package:flutter/material.dart';
import 'package:personalcloud/services/auth_service.dart';
import 'package:personalcloud/services/lock_service.dart';
import 'package:personalcloud/services/upload_quality_service.dart';
import 'package:personalcloud/widgets/enhanced_dialogs.dart';
import 'package:personalcloud/screens/onboarding_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final LockService _lockService = LockService();
  final AuthService _authService = AuthService();
  bool _isLockEnabled = false;
  LockType _lockType = LockType.system;
  UploadQuality _uploadQuality = UploadQuality.medium;
  bool _settingsLoaded = false;
  bool _hasPassword = true;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    await _lockService.init();
    final quality = await UploadQualityService.getQuality();
    final hasPass = _authService.hasPasswordProvider();
    setState(() {
      _isLockEnabled = _lockService.isLockEnabled;
      _lockType = _lockService.lockType;
      _uploadQuality = quality;
      _hasPassword = hasPass;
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

  Future<void> _setUploadQuality(UploadQuality quality) async {
    setState(() => _uploadQuality = quality);
    await UploadQualityService.setQuality(quality);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(
                Icons.check_circle_rounded,
                color: Colors.white,
                size: 18,
              ),
              const SizedBox(width: 10),
              Text(
                'Upload quality set to ${quality.label}',
                style: const TextStyle(color: Colors.white),
              ),
            ],
          ),
          backgroundColor: const Color(0xFF1DB954),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F0F1A), // Deep dark navy
      body: CustomScrollView(
        slivers: [
          // App Bar
          SliverAppBar(
            pinned: true,
            expandedHeight: 120,
            elevation: 0,
            backgroundColor: const Color(0xFF0F0F1A),
            surfaceTintColor: Colors.transparent,
            leading: GestureDetector(
              onTap: () => Navigator.pop(context),
              child: Container(
                margin: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.05),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.arrow_back_ios_new_rounded,
                  color: Colors.white,
                  size: 18,
                ),
              ),
            ),
            flexibleSpace: FlexibleSpaceBar(
              title: const Text(
                'Settings',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 20,
                ),
              ),
              titlePadding: const EdgeInsets.fromLTRB(20, 0, 0, 16),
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
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // ──────── ACCOUNT ────────
                        _sectionLabel(
                          'Account',
                          Icons.person_rounded,
                          Colors.teal,
                        ),
                        const SizedBox(height: 12),
                        _buildAccountCard(),

                        const SizedBox(height: 32),

                        // ──────── UPLOAD QUALITY ────────
                        _sectionLabel(
                          'Upload Quality',
                          Icons.high_quality_rounded,
                          Colors.purple,
                        ),
                        const SizedBox(height: 12),
                        _buildUploadQualityCard(),

                        const SizedBox(height: 32),

                        // ──────── SECURTY ────────
                        _sectionLabel(
                          'Security',
                          Icons.security_rounded,
                          Colors.blue,
                        ),
                        const SizedBox(height: 12),
                        _buildSecurityCard(),

                        const SizedBox(height: 32),

                        // ──────── ABOUT & GUIDE ────────
                        _sectionLabel(
                          'About & Guide',
                          Icons.info_rounded,
                          Colors.orange,
                        ),
                        const SizedBox(height: 12),
                        _buildAboutCard(),

                        const SizedBox(height: 40),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _sectionLabel(String title, IconData icon, Color color) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: color.withOpacity(0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: color, size: 16),
        ),
        const SizedBox(width: 10),
        Text(
          title,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.bold,
            color: Colors.white70,
            letterSpacing: 0.5,
          ),
        ),
      ],
    );
  }

  // ──────────── UPLOAD QUALITY CARD ────────────
  Widget _buildUploadQualityCard() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.04),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.2),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: [
          // Info header
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.purple.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.tune_rounded,
                    color: Colors.purple,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Image Upload Quality',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Images will be compressed before uploading',
                        style: TextStyle(fontSize: 12, color: Colors.white60),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 20),
            child: Divider(height: 24, color: Colors.white12),
          ),

          // Quality options
          ...UploadQuality.values.asMap().entries.map((entry) {
            final quality = entry.value;
            final isLast = entry.key == UploadQuality.values.length - 1;
            final isSelected = _uploadQuality == quality;
            return _buildQualityOption(quality, isSelected, isLast);
          }),

          const SizedBox(height: 4),

          // Current quality chip
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.purple.withOpacity(0.08),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    color: Colors.purple.shade400,
                    size: 16,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _uploadQuality == UploadQuality.original
                          ? 'Images will be uploaded at full original quality without any compression.'
                          : _uploadQuality == UploadQuality.medium
                          ? 'Images will be resized to max 1920px and compressed to 70% quality before uploading.'
                          : 'Images will be resized to max 960px and compressed to 40% quality before uploading.',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.purple.shade200,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQualityOption(
    UploadQuality quality,
    bool isSelected,
    bool isLast,
  ) {
    final colors = {
      UploadQuality.original: Colors.green,
      UploadQuality.medium: Colors.orange,
      UploadQuality.low: Colors.red,
    };
    final icons = {
      UploadQuality.original: Icons.hd_rounded,
      UploadQuality.medium: Icons.sd_rounded,
      UploadQuality.low: Icons.compress_rounded,
    };

    final color = colors[quality]!;
    final icon = icons[quality]!;

    return Column(
      children: [
        InkWell(
          onTap: () => _setUploadQuality(quality),
          borderRadius: isLast
              ? const BorderRadius.vertical(bottom: Radius.circular(20))
              : BorderRadius.zero,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            child: Row(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? color.withOpacity(0.15)
                        : Colors.white.withOpacity(0.05),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    icon,
                    color: isSelected ? color : Colors.white38,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        quality.label,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: isSelected ? Colors.white : Colors.white70,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        quality.description,
                        style: TextStyle(fontSize: 12, color: Colors.white54),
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
                    color: isSelected ? color : Colors.transparent,
                    border: Border.all(
                      color: isSelected ? color : Colors.white24,
                      width: 2,
                    ),
                  ),
                  child: isSelected
                      ? const Icon(Icons.check, color: Colors.white, size: 14)
                      : null,
                ),
              ],
            ),
          ),
        ),
        if (!isLast)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 20),
            child: Divider(height: 1, color: Colors.white12),
          ),
      ],
    );
  }

  // ──────────── SECURITY CARD ────────────
  Widget _buildSecurityCard() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.04),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.2),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: [
          SwitchListTile(
            value: _isLockEnabled,
            onChanged: _toggleLock,
            title: const Text(
              'App Lock',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
            subtitle: Text(
              'Secure app with biometrics or PIN',
              style: TextStyle(fontSize: 13, color: Colors.white60),
            ),
            activeColor: Colors.blueAccent,
            activeTrackColor: Colors.blueAccent.withOpacity(0.3),
            inactiveTrackColor: Colors.white12,
            inactiveThumbColor: Colors.white60,
            secondary: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.blueAccent.withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.lock_outline_rounded,
                color: Colors.blueAccent,
                size: 22,
              ),
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
          ),
          if (_isLockEnabled) ...[
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20),
              child: Divider(height: 1, color: Colors.white12),
            ),
            RadioListTile<LockType>(
              value: LockType.system,
              groupValue: _lockType,
              onChanged: (val) => _changeLockType(val),
              title: const Text(
                'System Default',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                  color: Colors.white,
                ),
              ),
              subtitle: Text(
                'Fingerprint, Face ID or Device PIN',
                style: TextStyle(fontSize: 12, color: Colors.white60),
              ),
              secondary: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.teal.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.fingerprint_rounded,
                  color: Colors.tealAccent,
                  size: 20,
                ),
              ),
              activeColor: Colors.blueAccent,
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20),
              child: Divider(height: 1, color: Colors.white12),
            ),
            RadioListTile<LockType>(
              value: LockType.pin,
              groupValue: _lockType,
              onChanged: (val) => _changeLockType(val),
              title: const Text(
                'Custom App PIN',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                  color: Colors.white,
                ),
              ),
              subtitle: Text(
                'Use a separate PIN for this app',
                style: TextStyle(fontSize: 12, color: Colors.white60),
              ),
              secondary: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.orange.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.dialpad_rounded,
                  color: Colors.orangeAccent,
                  size: 20,
                ),
              ),
              activeColor: Colors.blueAccent,
            ),
            if (_lockType == LockType.pin) ...[
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20),
                child: Divider(height: 1, color: Colors.white12),
              ),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.purple.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.password_rounded,
                    color: Colors.purpleAccent,
                    size: 20,
                  ),
                ),
                title: const Text(
                  'Change PIN',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                    color: Colors.white,
                  ),
                ),
                subtitle: Text(
                  'Update your app unlock PIN',
                  style: TextStyle(fontSize: 12, color: Colors.white60),
                ),
                trailing: Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 14,
                  color: Colors.white38,
                ),
                onTap: _changePin,
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.vertical(
                    bottom: Radius.circular(20),
                  ),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  // ──────────── ACCOUNT CARD ────────────
  Widget _buildAccountCard() {
    final user = _authService.currentUser;
    final email = user?.email ?? 'Unknown Email';

    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.04),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.2),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: [
          ListTile(
            leading: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.teal.withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.email_rounded,
                color: Colors.tealAccent,
                size: 20,
              ),
            ),
            title: const Text(
              'Email Address',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 14,
                color: Colors.white,
              ),
            ),
            subtitle: Text(
              email,
              style: TextStyle(fontSize: 12, color: Colors.white60),
            ),
          ),
          if (!_hasPassword) ...[
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20),
              child: Divider(height: 1, color: Colors.white12),
            ),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.orange.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.password_rounded,
                  color: Colors.orangeAccent,
                  size: 20,
                ),
              ),
              title: const Text(
                'Set Backup Password',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                  color: Colors.white,
                ),
              ),
              subtitle: Text(
                'Set a password to login with email',
                style: TextStyle(fontSize: 12, color: Colors.white60),
              ),
              trailing: Icon(
                Icons.arrow_forward_ios_rounded,
                size: 14,
                color: Colors.white38,
              ),
              onTap: _showSetPasswordDialog,
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.vertical(
                  bottom: Radius.circular(20),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _showSetPasswordDialog() async {
    final TextEditingController passwordController = TextEditingController();
    bool isLoading = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          backgroundColor: const Color(0xFF1E1E2A),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: Colors.white12),
          ),
          title: const Text(
            'Set Password',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 18,
              color: Colors.white,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Add a password to your account so you can also log in using your email and password.',
                style: TextStyle(color: Colors.white70),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: passwordController,
                obscureText: true,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  labelText: 'New Password',
                  labelStyle: const TextStyle(color: Colors.white60),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Colors.white24),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Colors.white12),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Colors.blueAccent),
                  ),
                  prefixIcon: const Icon(
                    Icons.lock_rounded,
                    color: Colors.blueAccent,
                  ),
                  fillColor: Colors.white.withOpacity(0.05),
                  filled: true,
                ),
              ),
            ],
          ),
          actions: [
            if (!isLoading)
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text(
                  'Cancel',
                  style: TextStyle(color: Colors.white60),
                ),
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
                    child: const Text(
                      'Save',
                      style: TextStyle(color: Colors.white),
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
        color: Colors.white.withOpacity(0.04),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.2),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: [
          ListTile(
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
            ),
            leading: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.orange.withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.explore_rounded,
                color: Colors.orangeAccent,
                size: 20,
              ),
            ),
            title: const Text(
              'App Tour & Features',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 14,
                color: Colors.white,
              ),
            ),
            subtitle: Text(
              'Replay the welcome guide',
              style: TextStyle(fontSize: 12, color: Colors.white60),
            ),
            trailing: Icon(
              Icons.arrow_forward_ios_rounded,
              size: 14,
              color: Colors.white38,
            ),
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
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 20),
            child: Divider(height: 1, color: Colors.white12),
          ),
          ListTile(
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(20)),
            ),
            leading: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.pink.withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.visibility_off_rounded,
                color: Colors.pinkAccent,
                size: 20,
              ),
            ),
            title: const Text(
              'Hidden Folder Guide',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 14,
                color: Colors.white,
              ),
            ),
            subtitle: Text(
              'Learn how to hide files securely',
              style: TextStyle(fontSize: 12, color: Colors.white60),
            ),
            trailing: Icon(
              Icons.arrow_forward_ios_rounded,
              size: 14,
              color: Colors.white38,
            ),
            onTap: _showHiddenFolderGuide,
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
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        decoration: const BoxDecoration(
          color: Color(0xFF0F0F1A),
          borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header Icon
            Center(
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.pink.withOpacity(0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.folder_special_rounded,
                  size: 48,
                  color: Colors.pinkAccent,
                ),
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              'How to Use\nHidden Folders',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: Colors.white,
                height: 1.2,
              ),
            ),
            const SizedBox(height: 32),

            // Steps
            _buildGuideStep(
              icon: Icons.touch_app_rounded,
              title: '1. Long-press any Category',
              description:
                  'Go to your home screen and simply long-press on any folder/category you have created.',
            ),
            const SizedBox(height: 20),
            _buildGuideStep(
              icon: Icons.password_rounded,
              title: '2. Create a Secret PIN',
              description:
                  'You will be prompted to create a 4-6 digit secret PIN. Do not forget this PIN!',
            ),
            const SizedBox(height: 20),
            _buildGuideStep(
              icon: Icons.visibility_off_rounded,
              title: '3. Hide Your Files',
              description:
                  'Once inside, any image or document you upload here will be completely invisible from the main app.',
            ),

            const SizedBox(height: 40),
            ElevatedButton(
              onPressed: () => Navigator.pop(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.pinkAccent,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: const Text(
                'Got it!',
                style: TextStyle(
                  color: Colors.white,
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
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.05),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: Colors.pinkAccent, size: 24),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                description,
                style: const TextStyle(
                  color: Colors.white60,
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
