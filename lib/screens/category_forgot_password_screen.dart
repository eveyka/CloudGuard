import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:personalcloud/models/category_model.dart';
import 'package:personalcloud/services/auth_service.dart';
import 'package:personalcloud/services/firestore_service.dart';
import 'package:email_otp/email_otp.dart';
import 'package:personalcloud/widgets/enhanced_dialogs.dart';

class CategoryForgotPasswordScreen extends StatefulWidget {
  final CategoryModel category;

  const CategoryForgotPasswordScreen({super.key, required this.category});

  @override
  State<CategoryForgotPasswordScreen> createState() =>
      _CategoryForgotPasswordScreenState();
}

class _CategoryForgotPasswordScreenState
    extends State<CategoryForgotPasswordScreen> {
  final AuthService _authService = AuthService();
  final FirestoreService _firestoreService = FirestoreService();
  final TextEditingController _checkPasswordController =
      TextEditingController();
  final TextEditingController _newPasswordController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _otpController = TextEditingController();

  bool _isVerified = false;
  bool _isLoading = false;
  bool _isOtpSent = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _emailController.text = user?.email ?? '';
  }

  Future<void> _sendOtp() async {
    if (_emailController.text.isEmpty) {
      setState(() => _errorMessage = 'Please enter your email');
      return;
    }
    if (_emailController.text.trim() != user?.email) {
      setState(() => _errorMessage = 'Email does not match your account email');
      return;
    }
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      EmailOTP.config(
        appName: 'CloudGuard',
        otpType: OTPType.numeric,
        emailTheme: EmailTheme.v1,
      );

      // TODO: Configure your generic SMTP app password here!
      // For Gmail, enable 2-Step Verification and generate an "App Password"
      EmailOTP.setSMTP(
        host: "smtp.gmail.com",
        emailPort: EmailPort.port587,
        secureType: SecureType.tls,
        username: "YOUR_GMAIL_ADDRESS@gmail.com", // <-- REPLACE THIS
        password: "YOUR_16_DIGIT_APP_PASSWORD", // <-- REPLACE THIS
      );

      bool success = await EmailOTP.sendOTP(
        email: _emailController.text.trim(),
      );
      if (success) {
        setState(() {
          _isOtpSent = true;
          _isLoading = false;
          _errorMessage = null;
        });
      } else {
        setState(() {
          _errorMessage = 'Failed: Please add your SMTP/App Password in code';
          _isLoading = false;
        });
      }
    } catch (e) {
      setState(() {
        _errorMessage = 'Error: $e';
        _isLoading = false;
      });
    }
  }

  void _verifyOtp() {
    if (_otpController.text.isEmpty) {
      setState(() => _errorMessage = 'Please enter the OTP');
      return;
    }
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      bool isVerified = EmailOTP.verifyOTP(otp: _otpController.text.trim());
      if (isVerified) {
        setState(() {
          _isVerified = true;
          _isLoading = false;
          _errorMessage = null;
        });
      } else {
        setState(() {
          _errorMessage = 'Invalid OTP. Please try again.';
          _isLoading = false;
        });
      }
    } catch (e) {
      setState(() {
        _errorMessage = 'Error: $e';
        _isLoading = false;
      });
    }
  }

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

  Future<void> _updatePassword() async {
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
        password: _newPasswordController.text.isEmpty
            ? null
            : _newPasswordController.text,
      );

      await _firestoreService.updateCategory(user!.uid, updatedCategory);

      if (mounted) {
        EnhancedDialog.showSuccessSnackbar(
          context,
          _newPasswordController.text.isEmpty
              ? 'Password Removed'
              : 'Password Updated',
        );
        Navigator.pop(context, true); // Return true to indicate success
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
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(
          'Reset Category Lock',
          style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87)),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.close_rounded, color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87)),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.symmetric(horizontal: 24.0, vertical: 32.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header Icon
            Center(
              child: Container(
                padding: EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.purple.withOpacity(0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.lock_reset_rounded,
                  size: 56,
                  color: Colors.purpleAccent,
                ),
              ),
            ),
            SizedBox(height: 24),

            // Title
            Text(
              'Reset Password for\n"${widget.category.title}"',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                height: 1.3,
              ),
            ),
            SizedBox(height: 40),

            if (!_isVerified) ...[
              Text(
                'For security, please verify your identity.',
                textAlign: TextAlign.center,
                style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : Colors.black54), fontSize: 15),
              ),
              SizedBox(height: 16),

              // Email Identifier
              if (!_isOtpSent) ...[
                TextField(
                  controller: _emailController,
                  style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87)),
                  decoration: InputDecoration(
                    labelText: 'Account Email',
                    labelStyle: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : Colors.black54)),
                    prefixIcon: Icon(
                      Icons.email_outlined,
                      color: Colors.blueAccent,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white12 : Colors.black12)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white12 : Colors.black12)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide(
                        color: Colors.blueAccent,
                        width: 2,
                      ),
                    ),
                    filled: true,
                    fillColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.05),
                  ),
                ),
                SizedBox(height: 32),

                if (isGoogleAuth)
                  // Google Verify Button
                  Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white12 : Colors.black12)),
                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.05),
                    ),
                    child: ElevatedButton.icon(
                      onPressed: _isLoading ? null : _verifyIdentity,
                      icon: _isLoading
                          ? SizedBox.shrink()
                          : Icon(
                              Icons.g_mobiledata,
                              size: 32,
                              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                            ),
                      label: _isLoading
                          ? SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(
                                color: Colors.purpleAccent,
                                strokeWidth: 2,
                              ),
                            )
                          : Text(
                              'Verify with Google',
                              style: TextStyle(
                                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.transparent,
                        shadowColor: Colors.transparent,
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
                        obscureText: true,
                        style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87)),
                        decoration: InputDecoration(
                          labelText: 'Account Password',
                          labelStyle: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : Colors.black54)),
                          prefixIcon: Icon(
                            Icons.lock_outline_rounded,
                            color: Colors.purpleAccent,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white12 : Colors.black12)),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white12 : Colors.black12)),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide(
                              color: Colors.purpleAccent,
                              width: 2,
                            ),
                          ),
                          filled: true,
                          fillColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.05),
                        ),
                      ),
                      SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: _isLoading
                              ? null
                              : () async {
                                  if (user?.email != null) {
                                    try {
                                      await _authService.sendPasswordResetEmail(
                                        user!.email!,
                                      );
                                      if (context.mounted) {
                                        EnhancedDialog.showSuccessSnackbar(
                                          context,
                                          'Reset link sent to ${user!.email}. Please check Inbox & Spam folder.',
                                        );
                                      }
                                    } catch (e) {
                                      if (context.mounted) {
                                        EnhancedDialog.showErrorSnackbar(
                                          context,
                                          'Error: $e',
                                        );
                                      }
                                    }
                                  }
                                },
                          child: Text(
                            'Forgot Account Password?',
                            style: TextStyle(
                              color: Colors.purpleAccent,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ),
                      SizedBox(height: 16),

                      // Verify Identity Button
                      Container(
                        width: double.infinity,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              Colors.purple.shade400,
                              Colors.purple.shade700,
                            ],
                          ),
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.purple.withOpacity(0.3),
                              blurRadius: 8,
                              offset: Offset(0, 4),
                            ),
                          ],
                        ),
                        child: ElevatedButton(
                          onPressed: _isLoading ? null : _verifyIdentity,
                          style: ElevatedButton.styleFrom(
                            padding: EdgeInsets.symmetric(vertical: 16),
                            backgroundColor: Colors.transparent,
                            shadowColor: Colors.transparent,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          child: _isLoading
                              ? SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(
                                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                                    strokeWidth: 2,
                                  ),
                                )
                              : Text(
                                  'Verify Identity',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),

                SizedBox(height: 32),
                Row(
                  children: [
                    Expanded(child: Divider(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white12 : Colors.black12))),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: 16),
                      child: Text(
                        'OR',
                        style: TextStyle(
                          color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Colors.black45),
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    Expanded(child: Divider(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white12 : Colors.black12))),
                  ],
                ),
                SizedBox(height: 32),

                // Send OTP Button
                Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: Colors.blueAccent.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: Colors.blueAccent.withOpacity(0.3),
                    ),
                  ),
                  child: ElevatedButton(
                    onPressed: _isLoading ? null : _sendOtp,
                    style: ElevatedButton.styleFrom(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      backgroundColor: Colors.transparent,
                      shadowColor: Colors.transparent,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: _isLoading
                        ? SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                              color: Colors.blueAccent,
                              strokeWidth: 2,
                            ),
                          )
                        : Text(
                            'Send Email OTP',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: Colors.blueAccent,
                            ),
                          ),
                  ),
                ),
              ] else ...[
                TextField(
                  controller: _otpController,
                  keyboardType: TextInputType.number,
                  style: TextStyle(
                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                    fontSize: 24,
                    letterSpacing: 8,
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                  decoration: InputDecoration(
                    labelText: 'Enter 6-digit OTP',
                    labelStyle: TextStyle(
                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : Colors.black54),
                      fontSize: 16,
                      letterSpacing: 0,
                    ),
                    prefixIcon: Icon(
                      Icons.password_rounded,
                      color: Colors.greenAccent,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white12 : Colors.black12)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white12 : Colors.black12)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide(
                        color: Colors.greenAccent,
                        width: 2,
                      ),
                    ),
                    filled: true,
                    fillColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.05),
                  ),
                ),
                SizedBox(height: 24),
                // Verify OTP Button
                Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Colors.green.shade400, Colors.green.shade700],
                    ),
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.green.withOpacity(0.3),
                        blurRadius: 8,
                        offset: Offset(0, 4),
                      ),
                    ],
                  ),
                  child: ElevatedButton(
                    onPressed: _isLoading ? null : _verifyOtp,
                    style: ElevatedButton.styleFrom(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      backgroundColor: Colors.transparent,
                      shadowColor: Colors.transparent,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: _isLoading
                        ? SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                              strokeWidth: 2,
                            ),
                          )
                        : Text(
                            'Verify OTP',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                            ),
                          ),
                  ),
                ),
                SizedBox(height: 16),
                TextButton(
                  onPressed: () {
                    setState(() {
                      _isOtpSent = false;
                      _otpController.clear();
                      _errorMessage = null;
                    });
                  },
                  child: Text(
                    'Use a different verification method',
                    style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Colors.black45)),
                  ),
                ),
              ],

              if (_errorMessage != null)
                Padding(
                  padding: EdgeInsets.only(top: 24),
                  child: Container(
                    padding: EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.red.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.red.withOpacity(0.2)),
                    ),
                    child: Text(
                      _errorMessage!,
                      style: TextStyle(
                        color: Colors.red.shade400,
                        fontSize: 13,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
            ] else ...[
              // Step 2: Set New Password
              Container(
                padding: EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.green.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.green.withOpacity(0.3)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: const [
                    Icon(
                      Icons.check_circle_outline_rounded,
                      color: Colors.greenAccent,
                    ),
                    SizedBox(width: 8),
                    Text(
                      'Identity Verified!',
                      style: TextStyle(
                        color: Colors.greenAccent,
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: 32),
              TextField(
                controller: _newPasswordController,
                obscureText: true,
                style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87)),
                decoration: InputDecoration(
                  labelText: 'New Category Password',
                  labelStyle: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : Colors.black54)),
                  hintText: 'Leave empty to remove lock',
                  hintStyle: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white38 : Colors.black38)),
                  prefixIcon: Icon(
                    Icons.key_rounded,
                    color: Colors.purpleAccent,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white12 : Colors.black12)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white12 : Colors.black12)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(
                      color: Colors.purpleAccent,
                      width: 2,
                    ),
                  ),
                  filled: true,
                  fillColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withOpacity(0.05),
                ),
                onChanged: (text) {
                  setState(() {});
                },
              ),
              SizedBox(height: 32),

              // Set New Password Button
              Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Colors.purple.shade400, Colors.purple.shade700],
                  ),
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.purple.withOpacity(0.3),
                      blurRadius: 8,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _updatePassword,
                  style: ElevatedButton.styleFrom(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    backgroundColor: Colors.transparent,
                    shadowColor: Colors.transparent,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: _isLoading
                      ? SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                            strokeWidth: 2,
                          ),
                        )
                      : Text(
                          _newPasswordController.text.isEmpty
                              ? 'Remove Lock'
                              : 'Set New Password',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                          ),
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
