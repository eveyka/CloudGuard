import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:personalcloud/models/category_model.dart';
import 'package:personalcloud/services/auth_service.dart';
import 'package:personalcloud/services/firestore_service.dart';

class CategoryForgotPasswordScreen extends StatefulWidget {
  final CategoryModel category;

  const CategoryForgotPasswordScreen({super.key, required this.category});

  @override
  State<CategoryForgotPasswordScreen> createState() => _CategoryForgotPasswordScreenState();
}

class _CategoryForgotPasswordScreenState extends State<CategoryForgotPasswordScreen> {
  final AuthService _authService = AuthService();
  final FirestoreService _firestoreService = FirestoreService();
  final TextEditingController _checkPasswordController = TextEditingController();
  final TextEditingController _newPasswordController = TextEditingController();
  
  bool _isVerified = false;
  bool _isLoading = false;
  String? _errorMessage;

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
              code: 'empty-password', message: 'Please enter your password');
        }
        await _authService.reauthenticateWithEmail(_checkPasswordController.text);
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
        icon: widget.category.icon,
        color: widget.category.color,
        subtitle: widget.category.subtitle,
        type: widget.category.type,
        password: _newPasswordController.text.isEmpty ? null : _newPasswordController.text,
      );

      await _firestoreService.updateCategory(user!.uid, updatedCategory);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
           SnackBar(content: Text(_newPasswordController.text.isEmpty ? 'Password Removed' : 'Password Updated')),
        );
        Navigator.pop(context, true); // Return true to indicate success
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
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
      appBar: AppBar(
        title: const Text('Reset Category Lock'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close, color: Colors.black),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(Icons.lock_reset, size: 64, color: Color(0xFF6C63FF)),
            const SizedBox(height: 16),
            Text(
              'Reset Password for\n"${widget.category.title}"',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 32),
            
            if (!_isVerified) ...[
               Text(
                'For security, please verify your identity.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey[600], fontSize: 16),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.grey[100],
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.email_outlined, size: 20, color: Colors.grey),
                    const SizedBox(width: 8),
                    Text(
                      user?.email ?? 'Unknown Email',
                      style: const TextStyle(fontWeight: FontWeight.w500),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              if (isGoogleAuth)
                ElevatedButton.icon(
                  onPressed: _isLoading ? null : _verifyIdentity,
                  icon: const Icon(Icons.g_mobiledata),
                  label: const Text('Verify with Google'),
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                )
              else 
                Column(
                  children: [
                    TextField(
                      controller: _checkPasswordController,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: 'Account Password',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.lock),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: _isLoading 
                            ? null 
                            : () async {
                                if (user?.email != null) {
                                  try {
                                    await _authService.sendPasswordResetEmail(user!.email!);
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(content: Text('Password reset email sent')),
                                      );
                                    }
                                  } catch (e) {
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(content: Text('Error: $e')),
                                      );
                                    }
                                  }
                                }
                              },
                        child: const Text('Forgot Account Password?', style: TextStyle(fontSize: 12)),
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _isLoading ? null : _verifyIdentity,
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          backgroundColor: const Color(0xFF6C63FF),
                        ),
                        child: _isLoading 
                          ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                          : const Text('Verify Identity'),
                      ),
                    ),
                  ],
                ),
              
              if (_errorMessage != null)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Text(
                    _errorMessage!,
                    style: const TextStyle(color: Colors.red, fontSize: 13),
                    textAlign: TextAlign.center,
                  ),
                ),

            ] else ...[
              // Step 2: Set New Password
              const Text(
                'Identity Verified!',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.green, fontWeight: FontWeight.bold, fontSize: 16),
              ),
              const SizedBox(height: 24),
              TextField(
                controller: _newPasswordController,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'New Category Password',
                  hintText: 'Leave empty to remove lock',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.key),
                ),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _updatePassword,
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    backgroundColor: const Color(0xFF6C63FF),
                  ),
                  child: Text(_newPasswordController.text.isEmpty ? 'Remove Lock' : 'Set New Password'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
