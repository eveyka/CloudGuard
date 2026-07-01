import 'package:flutter/material.dart';
import 'package:personalcloud/widgets/enhanced_dialogs.dart';
import 'package:personalcloud/services/lock_service.dart';
import 'package:flutter_animate/flutter_animate.dart';

class LockScreen extends StatefulWidget {
  final VoidCallback onAuthenticated;

  const LockScreen({super.key, required this.onAuthenticated});

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  final LockService _lockService = LockService();
  String _pin = '';
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _checkLockTypeAndAuthenticate();
  }

  Future<void> _checkLockTypeAndAuthenticate() async {
    // Ensure service is initialized (it might be already, but safe check)
    await _lockService.init(); // It's cheap if already init

    if (_lockService.lockType == LockType.system) {
      _authenticateSystem();
    }
  }

  Future<void> _authenticateSystem() async {
    setState(() => _isLoading = true);
    final success = await _lockService.authenticateWithSystem();
    setState(() => _isLoading = false);

    if (success) {
      widget.onAuthenticated();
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
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF05050A),
              Color(0xFF080816),
              Color(0xFF120822),
            ],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 40),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(height: 60),
                    // Icon
                    Container(
                      padding: EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: Theme.of(context).cardColor.withValues(alpha: 0.6),
                        shape: BoxShape.circle,
                        border: Border.all(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.08)),
                        boxShadow: [
                          BoxShadow(
                            color: Color(0xFF2196F3).withValues(alpha: 0.25),
                            blurRadius: 30,
                            offset: Offset(0, 10),
                          ),
                        ],
                      ),
                      child: Icon(
                        Icons.lock_rounded,
                        size: 48,
                        color: Color(0xFF2196F3),
                      ),
                    ).animate().fadeIn(duration: 500.ms).scale(begin: Offset(0.9, 0.9), end: Offset(1, 1), curve: Curves.easeOutBack),
                    SizedBox(height: 32),
                    Text(
                      'Personal Cloud Locked',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                        letterSpacing: 0.5,
                      ),
                    ).animate().fadeIn(duration: 500.ms, delay: 100.ms),
                    SizedBox(height: 12),
                    Text(
                      _lockService.lockType == LockType.system
                          ? 'Authenticate to continue'
                          : 'Enter your PIN',
                      style: TextStyle(fontSize: 15, color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.6)),
                    ).animate().fadeIn(duration: 500.ms, delay: 150.ms),

                    SizedBox(height: 60),

                    if (_lockService.lockType == LockType.pin) ...[
                      // PIN Dots
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: List.generate(
                          _lockService.storedPin?.length ?? 4,
                          (index) => AnimatedContainer(
                            duration: Duration(milliseconds: 200),
                            margin: EdgeInsets.symmetric(
                              horizontal: 10.0,
                            ),
                            width: 16,
                            height: 16,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: index < _pin.length
                                  ? Color(0xFF2196F3)
                                  : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.15),
                              border: Border.all(
                                color: index < _pin.length
                                    ? Color(0xFF2196F3)
                                    : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.25),
                                width: 2,
                              ),
                              boxShadow: index < _pin.length
                                  ? [
                                      BoxShadow(
                                        color: Color(0xFF2196F3).withValues(alpha: 0.5),
                                        blurRadius: 10,
                                        spreadRadius: 1,
                                      )
                                    ]
                                  : null,
                            ),
                          ),
                        ),
                      ).animate().fadeIn(duration: 400.ms, delay: 200.ms),
                      SizedBox(height: 60),
                      // Keypad
                      _buildKeypad().animate().fadeIn(duration: 400.ms, delay: 250.ms).slideY(begin: 0.1, end: 0),
                      SizedBox(height: 40),
                    ] else ...[
                      // System Auth Button
                      SizedBox(height: 40),
                      if (!_isLoading)
                        Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(30),
                            boxShadow: [
                              BoxShadow(
                                color: Color(0xFF2196F3).withValues(alpha: 0.2),
                                blurRadius: 20,
                                offset: Offset(0, 10),
                              ),
                            ],
                          ),
                          child: ElevatedButton.icon(
                            onPressed: _authenticateSystem,
                            icon: Icon(Icons.fingerprint, size: 24),
                            label: Text(
                              'Unlock',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Theme.of(context).cardColor,
                              foregroundColor: Color(0xFF2196F3),
                              elevation: 0,
                              padding: EdgeInsets.symmetric(
                                horizontal: 48,
                                vertical: 18,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(30),
                                side: BorderSide(color: Color(0xFF2196F3).withValues(alpha: 0.3)),
                              ),
                            ),
                          ),
                        ).animate().fadeIn(duration: 500.ms, delay: 200.ms).scale(begin: Offset(0.9, 0.9), end: Offset(1, 1))
                      else
                        CircularProgressIndicator(color: Color(0xFF2196F3)),
                      SizedBox(height: 60),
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
      padding: EdgeInsets.symmetric(horizontal: 40),
      child: Column(
        children: [
          _buildKeypadRow(['1', '2', '3']),
          SizedBox(height: 20),
          _buildKeypadRow(['4', '5', '6']),
          SizedBox(height: 20),
          _buildKeypadRow(['7', '8', '9']),
          SizedBox(height: 20),
          _buildKeypadRow(['', '0', 'DEL']),
        ],
      ),
    );
  }

  Widget _buildKeypadRow(List<String> keys) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: keys.map((key) {
        if (key.isEmpty) return SizedBox(width: 70, height: 70);

        if (key == 'DEL') {
          return InkWell(
            onTap: _onDelete,
            borderRadius: BorderRadius.circular(35),
            child: Container(
              width: 70,
              height: 70,
              alignment: Alignment.center,
              child: Icon(Icons.backspace_rounded, color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.6)),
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
              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.05),
              border: Border.all(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.08)),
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
