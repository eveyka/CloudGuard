import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:personalcloud/models/category_model.dart';
import 'package:personalcloud/screens/hidden_folder_screen.dart';
import 'package:personalcloud/services/lock_service.dart';
import 'package:personalcloud/widgets/enhanced_dialogs.dart';

/// A fully working, disguise calculator screen that unlocks the Hidden Vault
/// when the user enters their secret PIN and presses '='.
class CalculatorVaultScreen extends StatefulWidget {
  final CategoryModel? category;
  final String? correctPin;
  final VoidCallback? onUnlocked;

  const CalculatorVaultScreen({
    super.key,
    this.category,
    this.correctPin,
    this.onUnlocked,
  });

  @override
  State<CalculatorVaultScreen> createState() => _CalculatorVaultScreenState();
}

class _CalculatorVaultScreenState extends State<CalculatorVaultScreen> {
  final LockService _lockService = LockService();

  String _displayValue = '0';
  String _expression = '';
  String _inputBuffer = '';
  double? _firstOperand;
  String? _pendingOperator;
  bool _shouldResetDisplayOnNextDigit = false;
  final List<String> _historyTape = [];

  @override
  void initState() {
    super.initState();
    _lockService.init();
  }

  // ─── Calculator Logic ───────────────────────────────────────────────────

  void _onDigitPressed(String digit) {
    HapticFeedback.selectionClick();
    setState(() {
      _inputBuffer += digit;

      if (_shouldResetDisplayOnNextDigit || _displayValue == '0' || _displayValue == 'Error') {
        _displayValue = digit;
        _shouldResetDisplayOnNextDigit = false;
      } else {
        if (_displayValue.length < 15) {
          _displayValue += digit;
        }
      }
    });
  }

  void _onDecimalPressed() {
    HapticFeedback.selectionClick();
    setState(() {
      _inputBuffer += '.';
      if (_shouldResetDisplayOnNextDigit || _displayValue == 'Error') {
        _displayValue = '0.';
        _shouldResetDisplayOnNextDigit = false;
      } else if (!_displayValue.contains('.')) {
        _displayValue += '.';
      }
    });
  }

  void _onOperatorPressed(String op) {
    HapticFeedback.lightImpact();
    setState(() {
      final currentVal = _parseDisplayValue();

      if (_firstOperand != null && _pendingOperator != null && !_shouldResetDisplayOnNextDigit) {
        _firstOperand = _computeResult(_firstOperand!, currentVal, _pendingOperator!);
        _displayValue = _formatNumber(_firstOperand!);
      } else {
        _firstOperand = currentVal;
      }

      _pendingOperator = op;
      _expression = '${_formatNumber(_firstOperand!)} $op';
      _shouldResetDisplayOnNextDigit = true;
      _inputBuffer = '';
    });
  }

  Future<void> _onEqualPressed() async {
    HapticFeedback.mediumImpact();
    await _lockService.init();
    if (!mounted) return;

    // ── Check Secret PIN ──
    final widgetPin = widget.correctPin;
    final categoryPin = widget.category?.hiddenFolderPassword;
    final targetPin = (widgetPin != null && widgetPin.isNotEmpty)
        ? widgetPin
        : (categoryPin != null && categoryPin.isNotEmpty)
            ? categoryPin
            : _lockService.storedPin;

    final decoyPin = _lockService.decoyPin;

    // Check if the input buffer matches secret PIN
    if (targetPin != null && targetPin.isNotEmpty && _inputBuffer == targetPin) {
      _unlockVault(isDecoy: false);
      return;
    }

    // Check if decoy PIN was entered
    if (decoyPin != null && decoyPin.isNotEmpty && _inputBuffer == decoyPin) {
      _unlockVault(isDecoy: true);
      return;
    }

    // Otherwise, calculate math normally without giving away that this is a vault
    setState(() {
      if (_firstOperand != null && _pendingOperator != null) {
        final secondOperand = _parseDisplayValue();
        final result = _computeResult(_firstOperand!, secondOperand, _pendingOperator!);

        _expression = '${_formatNumber(_firstOperand!)} $_pendingOperator ${_formatNumber(secondOperand)} =';
        _displayValue = _formatNumber(result);
        _historyTape.insert(0, '$_expression $_displayValue');
        _firstOperand = null;
        _pendingOperator = null;
        _shouldResetDisplayOnNextDigit = true;
        _inputBuffer = '';
      }
    });
  }

  void _showHistorySheet() {
    HapticFeedback.lightImpact();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          color: Color(0xFF1E222D),
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: EdgeInsets.fromLTRB(24, 16, 24, MediaQuery.of(context).padding.bottom + 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Row(
                  children: [
                    Icon(Icons.history_rounded, color: Color(0xFFFF9F0A), size: 20),
                    SizedBox(width: 8),
                    Text(
                      'Calculation History',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                if (_historyTape.isNotEmpty)
                  TextButton(
                    onPressed: () {
                      setState(() => _historyTape.clear());
                      Navigator.pop(ctx);
                    },
                    child: const Text('Clear', style: TextStyle(color: Colors.redAccent)),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (_historyTape.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 28),
                child: Center(
                  child: Text(
                    'No calculations logged yet',
                    style: TextStyle(color: Colors.white38, fontSize: 14),
                  ),
                ),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 280),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: _historyTape.length,
                  separatorBuilder: (_, _) => const Divider(color: Colors.white10),
                  itemBuilder: (context, i) {
                    final item = _historyTape[i];
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        item,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 16,
                          fontFamily: 'monospace',
                        ),
                        textAlign: TextAlign.right,
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _onClearPressed() {
    HapticFeedback.lightImpact();
    setState(() {
      _displayValue = '0';
      _expression = '';
      _inputBuffer = '';
      _firstOperand = null;
      _pendingOperator = null;
      _shouldResetDisplayOnNextDigit = false;
    });
  }

  void _onToggleSignPressed() {
    HapticFeedback.selectionClick();
    setState(() {
      if (_displayValue != '0' && _displayValue != 'Error') {
        if (_displayValue.startsWith('-')) {
          _displayValue = _displayValue.substring(1);
        } else {
          _displayValue = '-$_displayValue';
        }
      }
    });
  }

  void _onPercentPressed() {
    HapticFeedback.selectionClick();
    setState(() {
      final val = _parseDisplayValue();
      final result = val / 100.0;
      _displayValue = _formatNumber(result);
      _shouldResetDisplayOnNextDigit = true;
    });
  }

  double _parseDisplayValue() {
    return double.tryParse(_displayValue.replaceAll(',', '')) ?? 0.0;
  }

  double _computeResult(double a, double b, String op) {
    switch (op) {
      case '+':
        return a + b;
      case '−':
      case '-':
        return a - b;
      case '×':
      case '*':
        return a * b;
      case '÷':
      case '/':
        return b == 0 ? double.nan : a / b;
      default:
        return b;
    }
  }

  String _formatNumber(double num) {
    if (num.isNaN || num.isInfinite) return 'Error';
    if (num == num.truncateToDouble() && num.abs() < 9007199254740992) {
      return NumberFormat('#,##0').format(num.toInt());
    }
    return NumberFormat('#,##0.######').format(num);
  }

  void _unlockVault({required bool isDecoy}) {
    if (widget.onUnlocked != null) {
      widget.onUnlocked!();
      return;
    }

    if (widget.category == null) {
      if (mounted) {
        EnhancedDialog.showSuccessSnackbar(
          context,
          isDecoy
              ? 'Decoy PIN verified! Decoy empty vault unlocked.'
              : 'Secret PIN verified! Real vault unlocked.',
        );
      }
      Navigator.pop(context);
      return;
    }

    final cat = widget.category!;

    if (isDecoy) {
      // Decoy vault: show empty decoy view
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (context) => HiddenFolderScreen(
            category: CategoryModel(
              id: 'decoy_${cat.id}',
              title: cat.title,
              iconName: cat.iconName,
              color: cat.color,
              subtitle: cat.subtitle,
              type: cat.type,
              hasHiddenFolder: true,
              hiddenFolderPassword: '',
            ),
          ),
        ),
      );
    } else {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (context) => HiddenFolderScreen(category: cat),
        ),
      );
    }
  }

  // ─── UI BUILD ──────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF000000), // Pure OLED black
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_rounded, color: Colors.white70),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.history_rounded, color: Colors.white70),
            tooltip: 'Calculation History',
            onPressed: _showHistorySheet,
          ),
          IconButton(
            icon: const Icon(Icons.info_outline_rounded, color: Colors.white24, size: 20),
            onPressed: () {
              EnhancedDialog.showSuccessSnackbar(
                context,
                'Standard Calculator • Enter equation and tap =',
              );
            },
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Display screen
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
                alignment: Alignment.bottomRight,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (_expression.isNotEmpty)
                      Text(
                        _expression,
                        style: const TextStyle(
                          color: Colors.white38,
                          fontSize: 22,
                          fontWeight: FontWeight.w400,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    const SizedBox(height: 8),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        _displayValue,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 64,
                          fontWeight: FontWeight.w300,
                          letterSpacing: -1.0,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Keypad
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              child: Column(
                children: [
                  Row(
                    children: [
                      _calcBtn('AC', bgColor: const Color(0xFFA5A5A5), textColor: Colors.black, onTap: _onClearPressed),
                      _calcBtn('+/-', bgColor: const Color(0xFFA5A5A5), textColor: Colors.black, onTap: _onToggleSignPressed),
                      _calcBtn('%', bgColor: const Color(0xFFA5A5A5), textColor: Colors.black, onTap: _onPercentPressed),
                      _calcBtn('÷', bgColor: const Color(0xFFFF9F0A), textColor: Colors.white, onTap: () => _onOperatorPressed('÷')),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      _calcBtn('7', onTap: () => _onDigitPressed('7')),
                      _calcBtn('8', onTap: () => _onDigitPressed('8')),
                      _calcBtn('9', onTap: () => _onDigitPressed('9')),
                      _calcBtn('×', bgColor: const Color(0xFFFF9F0A), textColor: Colors.white, onTap: () => _onOperatorPressed('×')),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      _calcBtn('4', onTap: () => _onDigitPressed('4')),
                      _calcBtn('5', onTap: () => _onDigitPressed('5')),
                      _calcBtn('6', onTap: () => _onDigitPressed('6')),
                      _calcBtn('−', bgColor: const Color(0xFFFF9F0A), textColor: Colors.white, onTap: () => _onOperatorPressed('−')),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      _calcBtn('1', onTap: () => _onDigitPressed('1')),
                      _calcBtn('2', onTap: () => _onDigitPressed('2')),
                      _calcBtn('3', onTap: () => _onDigitPressed('3')),
                      _calcBtn('+', bgColor: const Color(0xFFFF9F0A), textColor: Colors.white, onTap: () => _onOperatorPressed('+')),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      _calcBtn('0', flex: 2, isZero: true, onTap: () => _onDigitPressed('0')),
                      _calcBtn('.', onTap: _onDecimalPressed),
                      _calcBtn(
                        '=',
                        bgColor: const Color(0xFFFF9F0A),
                        textColor: Colors.white,
                        onTap: _onEqualPressed,
                        onLongPress: _onEqualPressed,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _calcBtn(
    String label, {
    int flex = 1,
    bool isZero = false,
    Color bgColor = const Color(0xFF333333),
    Color textColor = Colors.white,
    required VoidCallback onTap,
    VoidCallback? onLongPress,
  }) {
    return Expanded(
      flex: flex,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Material(
          color: bgColor,
          borderRadius: BorderRadius.circular(36),
          child: InkWell(
            onTap: onTap,
            onLongPress: onLongPress,
            borderRadius: BorderRadius.circular(36),
            splashColor: Colors.white24,
            child: Container(
              height: 72,
              alignment: isZero ? Alignment.centerLeft : Alignment.center,
              padding: isZero ? const EdgeInsets.only(left: 28) : EdgeInsets.zero,
              child: Text(
                label,
                style: TextStyle(
                  color: textColor,
                  fontSize: 27,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
