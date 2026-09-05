import 'package:flutter/material.dart';
import 'package:personalcloud/utils/app_theme.dart';
import 'package:personalcloud/widgets/enhanced_dialogs.dart';
import 'package:personalcloud/services/lock_service.dart';
import 'package:flutter_animate/flutter_animate.dart';

class LockScreen extends StatefulWidget {
  final VoidCallback onAuthenticated;

  const LockScreen({super.key, required this.onAuthenticated});

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> with WidgetsBindingObserver {
  final LockService _lockService = LockService();
  String _pin = '';
  bool _isLoading = false;
  bool _isAuthenticating = false;
  bool _canUseBiometrics = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initAndAuthenticate();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.resumed) {
      _checkAndAuthenticateOnForeground();
    }
  }

  Future<void> _initAndAuthenticate() async {
    await _lockService.init();
    final canBio = await _lockService.canAuthenticateWithBiometrics();
    if (mounted) {
      setState(() {
        _canUseBiometrics = canBio;
      });
    }

    // Wait until the initial frame is rendered and confirm app is in foreground
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _checkAndAuthenticateOnForeground();
      }
    });
  }

  Future<void> _checkAndAuthenticateOnForeground() async {
    // Only attempt biometric auth when app is actively in the foreground
    final lifecycleState = WidgetsBinding.instance.lifecycleState;
    if (lifecycleState != null && lifecycleState != AppLifecycleState.resumed) {
      return;
    }

    if (_isAuthenticating) return;

    if (_lockService.lockType == LockType.system || _canUseBiometrics) {
      // 150ms buffer allows Android Activity focus to settle after app switch
      await Future.delayed(const Duration(milliseconds: 150));
      if (!mounted) return;
      await _authenticateSystem();
    }
  }

  Future<void> _authenticateSystem() async {
    if (_isAuthenticating) return;
    _isAuthenticating = true;
    if (mounted) setState(() => _isLoading = true);

    try {
      final success = await _lockService.authenticateWithSystem();
      if (success && mounted) {
        widget.onAuthenticated();
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _isAuthenticating = false;
        });
      } else {
        _isAuthenticating = false;
      }
    }
  }

  void _onNumberPressed(String number) {
    if (_pin.length < 4) {
      setState(() {
        _pin += number;
      });
      // For now, let's verify immediately if length >= 4
      _verifyPin();
    }
  }

  void _verifyPin() {
    final stored = _lockService.storedPin;
    if (stored == null) {
      // Should not happen if LockType is PIN
      widget.onAuthenticated();
      return;
    }

    if (_pin.length == stored.length) {
      if (_pin == stored) {
        widget.onAuthenticated();
      } else {
        // Shake animation or error
        EnhancedDialog.showErrorSnackbar(context, 'Incorrect PIN');
        setState(() {
          _pin = '';
        });
      }
    }
  }

  void _onDelete() {
    if (_pin.isNotEmpty) {
      setState(() {
        _pin = _pin.substring(0, _pin.length - 1);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = Theme.of(context).colorScheme.primary;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isDark
                ? [
                    Theme.of(context).scaffoldBackgroundColor,
                    Theme.of(context).cardColor,
                    Theme.of(context).scaffoldBackgroundColor,
                  ]
                : [
                    Theme.of(context).scaffoldBackgroundColor,
                    AppTheme.cuteCreamAccent.withValues(alpha: 0.4),
                    Theme.of(context).scaffoldBackgroundColor,
                  ],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 40),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const SizedBox(height: 60),
                    // Icon
                    Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: Theme.of(context).cardColor.withValues(alpha: 0.6),
                        shape: BoxShape.circle,
                        border: Border.all(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.08)),
                        boxShadow: [
                          BoxShadow(
                            color: primaryColor.withValues(alpha: 0.25),
                            blurRadius: 30,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      child: Icon(
                        Icons.lock_rounded,
                        size: 48,
                        color: primaryColor,
                      ),
                    ).animate().fadeIn(duration: 500.ms).scale(begin: const Offset(0.9, 0.9), end: const Offset(1, 1), curve: Curves.easeOutBack),
                    const SizedBox(height: 32),
                    Text(
                      'Personal Cloud Locked',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                        letterSpacing: 0.5,
                      ),
                    ).animate().fadeIn(duration: 500.ms, delay: 100.ms),
                    const SizedBox(height: 12),
                    Text(
                      _lockService.lockType == LockType.system
                          ? 'Authenticate to continue'
                          : 'Enter your PIN',
                      style: TextStyle(fontSize: 15, color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.6)),
                    ).animate().fadeIn(duration: 500.ms, delay: 150.ms),

                    const SizedBox(height: 60),

                    if (_lockService.lockType == LockType.pin) ...[
                      // PIN Dots
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: List.generate(
                          _lockService.storedPin?.length ?? 4,
                          (index) => AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            margin: const EdgeInsets.symmetric(
                              horizontal: 10.0,
                            ),
                            width: 16,
                            height: 16,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: index < _pin.length
                                  ? primaryColor
                                  : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.15),
                              border: Border.all(
                                color: index < _pin.length
                                    ? primaryColor
                                    : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.25),
                                width: 2,
                              ),
                              boxShadow: index < _pin.length
                                  ? [
                                      BoxShadow(
                                        color: primaryColor.withValues(alpha: 0.5),
                                        blurRadius: 10,
                                        spreadRadius: 1,
                                      )
                                    ]
                                  : null,
                            ),
                          ),
                        ),
                      ).animate().fadeIn(duration: 400.ms, delay: 200.ms),
                      const SizedBox(height: 60),
                      // Keypad
                      _buildKeypad().animate().fadeIn(duration: 400.ms, delay: 250.ms).slideY(begin: 0.1, end: 0),
                      const SizedBox(height: 40),
                    ] else ...[
                      // System Auth Button
                      const SizedBox(height: 40),
                      if (!_isLoading)
                        Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(30),
                            boxShadow: [
                              BoxShadow(
                                color: primaryColor.withValues(alpha: 0.2),
                                blurRadius: 20,
                                offset: const Offset(0, 10),
                              ),
                            ],
                          ),
                          child: ElevatedButton.icon(
                            onPressed: _authenticateSystem,
                            icon: const Icon(Icons.fingerprint, size: 24),
                            label: const Text(
                              'Unlock',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Theme.of(context).cardColor,
                              foregroundColor: primaryColor,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 48,
                                vertical: 18,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(30),
                                side: BorderSide(color: primaryColor.withValues(alpha: 0.3)),
                              ),
                            ),
                          ),
                        ).animate().fadeIn(duration: 500.ms, delay: 200.ms).scale(begin: const Offset(0.9, 0.9), end: const Offset(1, 1))
                      else
                        CircularProgressIndicator(color: primaryColor),
                      const SizedBox(height: 60),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildKeypad() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 40),
      child: Column(
        children: [
          _buildKeypadRow(['1', '2', '3']),
          const SizedBox(height: 20),
          _buildKeypadRow(['4', '5', '6']),
          const SizedBox(height: 20),
          _buildKeypadRow(['7', '8', '9']),
          const SizedBox(height: 20),
          _buildKeypadRow([_canUseBiometrics ? 'BIO' : '', '0', 'DEL']),
        ],
      ),
    );
  }

  Widget _buildKeypadRow(List<String> keys) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: keys.map((key) {
        if (key.isEmpty) return const SizedBox(width: 70, height: 70);

        if (key == 'BIO') {
          return InkWell(
            onTap: _authenticateSystem,
            borderRadius: BorderRadius.circular(35),
            child: Container(
              width: 70,
              height: 70,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
                border: Border.all(
                  color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.25),
                ),
              ),
              alignment: Alignment.center,
              child: Icon(
                Icons.fingerprint_rounded,
                size: 32,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
          );
        }

        if (key == 'DEL') {
          return InkWell(
            onTap: _onDelete,
            borderRadius: BorderRadius.circular(35),
            child: Container(
              width: 70,
              height: 70,
              alignment: Alignment.center,
              child: Icon(
                Icons.backspace_rounded,
                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87)
                    .withValues(alpha: 0.6),
              ),
            ),
          );
        }

        return InkWell(
          onTap: () => _onNumberPressed(key),
          borderRadius: BorderRadius.circular(35),
          child: Container(
            width: 70,
            height: 70,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87)
                  .withValues(alpha: 0.05),
              border: Border.all(
                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87)
                    .withValues(alpha: 0.08),
              ),
            ),
            alignment: Alignment.center,
            child: Text(
              key,
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w600,
                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}
