import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:personalcloud/models/category_model.dart';
import 'package:personalcloud/services/auth_service.dart';
import 'package:personalcloud/services/firestore_service.dart';
import 'package:personalcloud/widgets/enhanced_dialogs.dart';

class HiddenFolderForgotPasswordScreen extends StatefulWidget {
  final CategoryModel category;

  const HiddenFolderForgotPasswordScreen({super.key, required this.category});

  @override
  State<HiddenFolderForgotPasswordScreen> createState() =>
      _HiddenFolderForgotPasswordScreenState();
}

class _HiddenFolderForgotPasswordScreenState
    extends State<HiddenFolderForgotPasswordScreen> {
  final AuthService _authService = AuthService();
  final FirestoreService _firestoreService = FirestoreService();
  final TextEditingController _checkPasswordController =
      TextEditingController();
  final TextEditingController _newPinController = TextEditingController();

  bool _isVerified = false;
  bool _isLoading = false;
  String? _errorMessage;
  bool _obscurePassword = true;

  User? get user => _authService.currentUser;

  bool get isGoogleAuth {
    if (user == null) return false;
    for (var userInfo in user!.providerData) {
      if (userInfo.providerId == 'google.com') {
        return true;
      }
    }
    return false;
  }

  Future<void> _verifyIdentity() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      if (isGoogleAuth) {
        await _authService.reauthenticateWithGoogle();
      } else {
        if (_checkPasswordController.text.isEmpty) {
          throw FirebaseAuthException(
            code: 'empty-password',
            message: 'Please enter your password',
          );
        }
        await _authService.reauthenticateWithEmail(
          _checkPasswordController.text,
        );
      }

      setState(() {
        _isVerified = true;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _errorMessage = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _updatePin() async {
    if (_newPinController.text.length < 4 ||
        _newPinController.text.length > 6) {
      setState(() {
        _errorMessage = 'PIN must be 4-6 digits';
      });
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      final updatedCategory = CategoryModel(
        id: widget.category.id,
        title: widget.category.title,
        iconName: widget.category.iconName,
        color: widget.category.color,
        subtitle: widget.category.subtitle,
        type: widget.category.type,
        password: widget.category.password,
        hasHiddenFolder: true,
        hiddenFolderPassword: _newPinController.text, // Set new PIN
      );

      await _firestoreService.updateCategory(user!.uid, updatedCategory);

      if (mounted) {
        EnhancedDialog.showSuccessSnackbar(context, 'Hidden Folder PIN Updated');
        Navigator.pop(context); // Close the screen
      }
    } catch (e) {
      if (mounted) {
        EnhancedDialog.showErrorSnackbar(context, 'Error: $e');
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor, // Deep navy dark background
      appBar: AppBar(
        title: Text(
          'Reset Hidden Folder PIN',
          style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87)),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.close, color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : Colors.black54)),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: 100,
                  height: 100,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.amber.withOpacity(0.12),
                  ),
                ),
                Container(
                  padding: EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Colors.amber.shade400, Colors.amber.shade700],
                    ),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.amber.withOpacity(0.35),
                        blurRadius: 20,
                        offset: Offset(0, 10),
                      ),
                    ],
                  ),
                  child: Icon(
                    Icons.lock_reset_rounded,
                    size: 48,
                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                  ),
                ),
              ],
            ),
            SizedBox(height: 24),
            Text(
              'Reset PIN for Hidden Folder in\n"${widget.category.title}"',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
              ),
            ),
            SizedBox(height: 12),
            Text(
              'Verify your identity to create a new PIN',
              textAlign: TextAlign.center,
              style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Colors.black45), fontSize: 16),
            ),
            SizedBox(height: 40),

            if (!_isVerified) ...[
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 16,
                ),
                decoration: BoxDecoration(
                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.04),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.08)),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.blue.withOpacity(0.2),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.person_rounded,
                        size: 24,
                        color: Colors.blueAccent,
                      ),
                    ),
                    SizedBox(width: 16),
                    Expanded(
                      child: Text(
                        user?.email ?? 'Unknown Email',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 16,
                          color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: 24),

              if (isGoogleAuth)
                Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.blue.withOpacity(0.3),
                        blurRadius: 12,
                        offset: Offset(0, 6),
                      ),
                    ],
                  ),
                  child: ElevatedButton.icon(
                    onPressed: _isLoading ? null : _verifyIdentity,
                    icon: Icon(
                      Icons.g_mobiledata,
                      size: 32,
                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                    ),
                    label: Text(
                      'Verify with Google',
                      style: TextStyle(
                        color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.blue.shade600,
                      padding: EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  ),
                )
              else
                Column(
                  children: [
                    TextField(
                      controller: _checkPasswordController,
                      obscureText: _obscurePassword,
                      style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87)),
                      decoration: InputDecoration(
                        labelText: 'Account Password',
                        labelStyle: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : Colors.black54)),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide(
                            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.1),
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide(
                            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.1),
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide(
                            color: Colors.blue.shade400,
                            width: 2,
                          ),
                        ),
                        prefixIcon: Icon(
                          Icons.lock_outline_rounded,
                          color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Colors.black45),
                        ),
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_off
                                : Icons.visibility,
                            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Colors.black45),
                          ),
                          onPressed: () => setState(
                            () => _obscurePassword = !_obscurePassword,
                          ),
                        ),
                        filled: true,
                        fillColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.04),
                      ),
                    ),
                    SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            if (!_isLoading)
                              BoxShadow(
                                color: Colors.blue.withOpacity(0.3),
                                blurRadius: 12,
                                offset: Offset(0, 6),
                              ),
                          ],
                        ),
                        child: ElevatedButton(
                          onPressed: _isLoading ? null : _verifyIdentity,
                          style: ElevatedButton.styleFrom(
                            padding: EdgeInsets.symmetric(vertical: 16),
                            backgroundColor: Colors.blue.shade600,
                            disabledBackgroundColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(
                              0.1,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          child: _isLoading
                              ? SizedBox(
                                  height: 24,
                                  width: 24,
                                  child: CircularProgressIndicator(
                                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                                    strokeWidth: 2,
                                  ),
                                )
                              : Text(
                                  'Verify Identity',
                                  style: TextStyle(
                                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                        ),
                      ),
                    ),
                  ],
                ),

              if (_errorMessage != null)
                Padding(
                  padding: EdgeInsets.only(top: 24),
                  child: Container(
                    padding: EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.red.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.red.withOpacity(0.3)),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.error_outline_rounded,
                          color: Colors.red.shade400,
                          size: 24,
                        ),
                        SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            _errorMessage!,
                            style: TextStyle(
                              color: Colors.red.shade300,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ] else ...[
              // Step 2: Set New PIN
              Container(
                padding: EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.green.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.green.withOpacity(0.3)),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.green.withOpacity(0.2),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.check_rounded,
                        color: Colors.green.shade400,
                      ),
                    ),
                    SizedBox(width: 16),
                    Text(
                      'Identity Verified Successfully!',
                      style: TextStyle(
                        color: Colors.green.shade300,
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: 32),

              TextField(
                controller: _newPinController,
                obscureText: true,
                autofocus: true,
                keyboardType: TextInputType.number,
                maxLength: 6,
                style: TextStyle(
                  fontSize: 32,
                  letterSpacing: 16,
                  fontWeight: FontWeight.bold,
                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                ),
                textAlign: TextAlign.center,
                decoration: InputDecoration(
                  labelText: 'New PIN',
                  labelStyle: TextStyle(
                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : Colors.black54),
                    fontSize: 16,
                    letterSpacing: 0,
                  ),
                  hintText: '••••••',
                  hintStyle: TextStyle(
                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white24 : Colors.black12),
                    letterSpacing: 16,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(
                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.1),
                    ),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(
                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.1),
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(
                      color: Colors.amber.shade500,
                      width: 2,
                    ),
                  ),
                  prefixIcon: Icon(
                    Icons.dialpad_rounded,
                    color: Colors.amber.shade500,
                  ),
                  counterText: "",
                  filled: true,
                  fillColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.04),
                  contentPadding: EdgeInsets.symmetric(vertical: 24),
                ),
                onChanged: (value) {
                  if (value.isNotEmpty &&
                      !RegExp(r'^[0-9]+$').hasMatch(value)) {
                    _newPinController.text = value.substring(
                      0,
                      value.length - 1,
                    );
                    _newPinController.selection = TextSelection.fromPosition(
                      TextPosition(offset: _newPinController.text.length),
                    );
                  }
                },
              ),
              SizedBox(height: 12),

              Container(
                padding: EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.amber.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.amber.withOpacity(0.15)),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      size: 18,
                      color: Colors.amber.shade500,
                    ),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        "Enter a 4-6 digit numeric PIN. Only numbers are allowed.",
                        style: TextStyle(
                          color: Colors.amber.shade300,
                          fontSize: 13,
                          height: 1.3,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              SizedBox(height: 32),
              SizedBox(
                width: double.infinity,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      if (!_isLoading)
                        BoxShadow(
                          color: Colors.amber.withOpacity(0.3),
                          blurRadius: 12,
                          offset: Offset(0, 6),
                        ),
                    ],
                  ),
                  child: ElevatedButton(
                    onPressed: _isLoading ? null : _updatePin,
                    style: ElevatedButton.styleFrom(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      backgroundColor: Colors.amber.shade600,
                      disabledBackgroundColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.1),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: _isLoading
                        ? SizedBox(
                            height: 24,
                            width: 24,
                            child: CircularProgressIndicator(
                              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                              strokeWidth: 2,
                            ),
                          )
                        : Text(
                            'Set New PIN',
                            style: TextStyle(
                              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                  ),
                ),
              ),
              if (_errorMessage != null)
                Padding(
                  padding: EdgeInsets.only(top: 24),
                  child: Container(
                    padding: EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.red.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.red.withOpacity(0.3)),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.error_outline_rounded,
                          color: Colors.red.shade400,
                          size: 24,
                        ),
                        SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            _errorMessage!,
                            style: TextStyle(
                              color: Colors.red.shade300,
                              fontSize: 14,
                            ),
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
    );
  }
}
