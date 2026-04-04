import 'package:flutter/material.dart';
import 'package:personalcloud/services/lock_service.dart';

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
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Incorrect PIN'),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
          ),
        );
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
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFFE0EAFC),
              Color(0xFFCFDEF3),
            ], // Light subtle gradient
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
                        color: Theme.of(context).cardColor,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.blue.withOpacity(0.15),
                            blurRadius: 30,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.lock_rounded,
                        size: 48,
                        color: Color(0xFF1565C0),
                      ),
                    ),
                    const SizedBox(height: 32),
                    const Text(
                      'Personal Cloud Locked',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _lockService.lockType == LockType.system
                          ? 'Authenticate to continue'
                          : 'Enter your PIN',
                      style: TextStyle(fontSize: 15, color: Colors.white70),
                    ),

                    const SizedBox(height: 60),

                    if (_lockService.lockType == LockType.pin) ...[
                      // PIN Dots
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: List.generate(
                          _lockService.storedPin?.length ?? 4,
                          (index) => Container(
                            margin: const EdgeInsets.symmetric(
                              horizontal: 10.0,
                            ),
                            width: 18,
                            height: 18,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: index < _pin.length
                                  ? const Color(0xFF1565C0)
                                  : Colors.grey.withOpacity(0.3),
                              border: Border.all(
                                color: index < _pin.length
                                    ? const Color(0xFF1565C0)
                                    : Colors.grey.withOpacity(0.3),
                                width: 2,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 60),
                      // Keypad
                      _buildKeypad(),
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
                                color: const Color(0xFF1565C0).withOpacity(0.3),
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
                              backgroundColor: Theme.of(
                                context,
                              ).scaffoldBackgroundColor,
                              foregroundColor: const Color(0xFF1565C0),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 48,
                                vertical: 18,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(30),
                              ),
                              elevation: 0,
                            ),
                          ),
                        )
                      else
                        const CircularProgressIndicator(),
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
          _buildKeypadRow(['', '0', 'DEL']),
        ],
      ),
    );
  }

  Widget _buildKeypadRow(List<String> keys) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: keys.map((key) {
        if (key.isEmpty) return const SizedBox(width: 70, height: 70);

        if (key == 'DEL') {
          return InkWell(
            onTap: _onDelete,
            borderRadius: BorderRadius.circular(35),
            child: Container(
              width: 70,
              height: 70,
              alignment: Alignment.center,
              child: const Icon(Icons.backspace_rounded, color: Colors.white54),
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
              color: Theme.of(context).cardColor.withOpacity(0.5),
            ),
            alignment: Alignment.center,
            child: Text(
              key,
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}
