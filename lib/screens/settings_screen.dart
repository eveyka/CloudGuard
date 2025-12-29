import 'package:flutter/material.dart';
import 'package:personalcloud/services/lock_service.dart';
import 'package:personalcloud/widgets/enhanced_dialogs.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final LockService _lockService = LockService();
  bool _isLockEnabled = false;
  LockType _lockType = LockType.system;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    await _lockService.init();
    setState(() {
      _isLockEnabled = _lockService.isLockEnabled;
      _lockType = _lockService.lockType;
    });
  }

  Future<void> _toggleLock(bool enabled) async {
    if (enabled) {
      // For simplicity, let's default to System when enabling first time.
      if (_lockService.storedPin == null) {
         // Force setup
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
      // If switching to PIN, ensure PIN is set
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
          // User cancelled, revert to System
          setState(() {
             _lockType = LockType.system;
          });
          return;
        }
      } else {
        await _lockService.setLockType(type);
      }
    } else {
      // Switching to System
      await _lockService.setLockType(type);
    }
    
    await _loadSettings();
  }

  Future<void> _changePin() async {
    // 1. Enter Old PIN if one exists
    if (_lockService.storedPin != null) {
      final oldPin = await EnhancedDialog.showNumericPasswordDialog(
        context: context,
        title: 'Enter Old PIN',
        subtitle: 'Please enter your current PIN',
        isCreating: false,
      );

      if (oldPin == null) return; // User cancelled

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

    // 2. Set New PIN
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FC),
      appBar: AppBar(
        title: const Text('Settings', style: TextStyle(color: Colors.black87)),
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.black87),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'Security',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: Colors.grey,
            ),
          ),
          const SizedBox(height: 16),
          
          // App Lock Toggle
          Container(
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
            child: Column(
              children: [
                SwitchListTile(
                  value: _isLockEnabled,
                  onChanged: _toggleLock,
                  title: const Text('App Lock'),
                  subtitle: const Text('Secure app with biometrics or PIN'),
                  activeColor: Colors.blue,
                  secondary: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.blue.withOpacity(0.1),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.lock_outline, color: Colors.blue),
                  ),
                ),
                if (_isLockEnabled) ...[
                  const Divider(height: 1),
                  RadioListTile<LockType>(
                    value: LockType.system,
                    groupValue: _lockType,
                    onChanged: (val) => _changeLockType(val),
                    title: const Text('System Default'),
                    subtitle: const Text('Use Fingerprint, Face ID, or Device PIN'),
                    secondary: const Icon(Icons.fingerprint),
                    activeColor: Colors.blue,
                  ),
                  const Divider(height: 1),
                  RadioListTile<LockType>(
                    value: LockType.pin,
                    groupValue: _lockType,
                    onChanged: (val) => _changeLockType(val),
                    title: const Text('Custom App PIN'),
                    subtitle: const Text('Use a separate PIN for this app'),
                    secondary: const Icon(Icons.dialpad),
                    activeColor: Colors.blue,
                  ),
                  if (_lockType == LockType.pin) ...[
                    const Divider(height: 1),
                    ListTile(
                      title: const Text('Change PIN'),
                      leading: const Icon(Icons.password),
                      trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                      onTap: _changePin,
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
}
