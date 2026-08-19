import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:personalcloud/widgets/enhanced_dialogs.dart';
import 'package:personalcloud/main.dart';
import '../services/auth_service.dart';
import 'forgot_password_screen.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:personalcloud/utils/app_theme.dart';


class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailController = TextEditingController();
  final _uniqueIdController = TextEditingController();
  final _passwordController = TextEditingController();
  final _authService = AuthService();
  bool _isLogin = true;
  bool _isLoading = false;
  bool _obscurePassword = true;

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _uniqueIdController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _showErrorSnackBar(String message) {
    if (!mounted) return;
    EnhancedDialog.showErrorSnackbar(context, message);
  }

  String _getReadableAuthErrorMessage(dynamic error, String input) {
    if (error is FirebaseAuthException) {
      switch (error.code) {
        case 'user-not-found':
          return input.contains('@')
              ? 'No account found with this email. Please create an account first.'
              : 'No account found with this Unique ID / Username. Please create an account first.';
        case 'username-not-found':
          return 'No account found with this Unique ID / Username. Please create an account first.';
        case 'wrong-password':
        case 'invalid-password':
          return 'Incorrect password. Please try again.';
        case 'invalid-credential':
          return 'Incorrect email or password. If you do not have an account, please create one first.';
        case 'invalid-email':
          return 'Please enter a valid email address format.';
        case 'email-already-in-use':
          return 'An account with this email already exists. Please log in instead.';
        case 'username-already-in-use':
          return 'This Unique ID is already taken. Please choose a different one.';
        case 'weak-password':
          return 'Password is too weak. Please enter at least 6 characters.';
        case 'user-disabled':
          return 'This account has been disabled. Please contact support.';
        case 'too-many-requests':
          return 'Too many failed login attempts. Please try again in a few minutes or reset your password.';
        case 'network-request-failed':
          return 'Network error. Please check your internet connection.';
        default:
          if (error.message != null && error.message!.isNotEmpty) {
            return error.message!;
          }
          return 'Authentication failed. Please try again.';
      }
    }

    final str = error.toString();
    final lower = str.toLowerCase();
    if (lower.contains('user-not-found') || lower.contains('no user found') || lower.contains('no account found')) {
      return input.contains('@')
          ? 'No account found with this email. Please create an account first.'
          : 'No account found with this Unique ID / Username. Please create an account first.';
    }
    if (lower.contains('wrong-password') || lower.contains('incorrect password') || lower.contains('invalid password')) {
      return 'Incorrect password. Please try again.';
    }
    if (lower.contains('invalid-credential')) {
      return 'Incorrect login credentials. Please check your details or create an account first.';
    }
    if (lower.contains('network')) {
      return 'Network connection error. Please check your internet.';
    }

    return str.replaceFirst(RegExp(r'^Exception:\s*'), '').replaceFirst(RegExp(r'^\[.*?\]\s*'), '');
  }

  void _submit() async {
    final emailOrId = _emailController.text.trim();
    final password = _passwordController.text.trim();
    final uniqueId = _uniqueIdController.text.trim();

    if (_isLogin) {
      if (emailOrId.isEmpty || password.isEmpty) {
        _showErrorSnackBar('Please fill in all fields');
        return;
      }
    } else {
      if (emailOrId.isEmpty || password.isEmpty || uniqueId.isEmpty) {
        _showErrorSnackBar('Please fill in all fields');
        return;
      }

      // Validate unique ID format: alphanumeric + underscores/dots only, no spaces
      final idRegex = RegExp(r'^[a-zA-Z0-9_\.]+$');
      if (!idRegex.hasMatch(uniqueId)) {
        _showErrorSnackBar('Unique ID must only contain letters, numbers, underscores, or dots.');
        return;
      }
      if (uniqueId.length < 3) {
        _showErrorSnackBar('Unique ID must be at least 3 characters long.');
        return;
      }
    }

    setState(() => _isLoading = true);
    try {
      if (_isLogin) {
        await _authService.signInWithEmail(emailOrId, password);
      } else {
        await _authService.signUpWithEmail(emailOrId, password, uniqueId);
      }
      if (mounted) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const AuthWrapper()),
          (route) => false,
        );
      }
    } catch (e) {
      if (mounted) {
        _showErrorSnackBar(_getReadableAuthErrorMessage(e, emailOrId));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _googleSignIn() async {
    setState(() => _isLoading = true);
    try {
      final cred = await _authService.signInWithGoogle();
      if (cred != null && mounted) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const AuthWrapper()),
          (route) => false,
        );
      }
    } catch (e) {
      if (mounted) {
        _showErrorSnackBar(_getReadableAuthErrorMessage(e, ''));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = Theme.of(context).colorScheme.primary;
    final secondaryColor = Theme.of(context).colorScheme.secondary;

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
                    AppTheme.cuteCreamAccent.withOpacity(0.5),
                    Theme.of(context).scaffoldBackgroundColor,
                  ],
          ),
        ),
        child: SafeArea(
          child: Stack(
            children: [
              // Decorative blobs
              Positioned(
                top: -80,
                right: -60,
                child: Container(
                  width: 280,
                  height: 280,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        primaryColor.withValues(alpha: isDark ? 0.22 : 0.15),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                bottom: 50,
                left: -80,
                child: Container(
                  width: 240,
                  height: 240,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        secondaryColor.withValues(alpha: isDark ? 0.18 : 0.12),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),

              // Main content
              Center(
                child: SingleChildScrollView(
                  padding: EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 32,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Logo + Brand
                      _buildHeader()
                          .animate()
                          .fadeIn(duration: 500.ms)
                          .scale(begin: Offset(0.9, 0.9), end: Offset(1, 1), curve: Curves.easeOutBack),
                      SizedBox(height: 40),

                      // Glass Card
                      _buildGlassCard()
                          .animate()
                          .fadeIn(duration: 500.ms, delay: 150.ms)
                          .slideY(begin: 0.1, end: 0, curve: Curves.easeOutCubic),

                      SizedBox(height: 28),

                      // OR divider
                      Row(
                        children: [
                          Expanded(
                            child: Divider(
                              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.15),
                              thickness: 1,
                            ),
                          ),
                          Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: 16,
                            ),
                            child: Text(
                              'OR',
                              style: TextStyle(
                                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.4),
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 1.5,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Divider(
                              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.15),
                              thickness: 1,
                            ),
                          ),
                        ],
                      ).animate().fadeIn(duration: 400.ms, delay: 300.ms),

                      SizedBox(height: 20),

                      // Google Sign In
                      _buildGoogleButton()
                          .animate()
                          .fadeIn(duration: 400.ms, delay: 350.ms)
                          .slideY(begin: 0.1, end: 0),

                      SizedBox(height: 32),

                      // Toggle
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            _isLogin
                                ? "Don't have an account?  "
                                : "Already have an account?  ",
                            style: TextStyle(
                              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.5),
                              fontSize: 14,
                            ),
                          ),
                          GestureDetector(
                            onTap: () {
                              setState(() {
                                _isLogin = !_isLogin;
                                _emailController.clear();
                                _uniqueIdController.clear();
                                _passwordController.clear();
                              });
                            },
                            child: Text(
                              _isLogin ? 'Sign Up' : 'Login',
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.primary,
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                          ),
                        ],
                      ).animate().fadeIn(duration: 400.ms, delay: 400.ms),
                      const SizedBox(height: 20),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = Theme.of(context).colorScheme.primary;
    final secondaryColor = Theme.of(context).colorScheme.secondary;

    return Column(
      children: [
        // Cute Penguin Logo Container
        Container(
          width: 96,
          height: 96,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [primaryColor, secondaryColor],
            ),
            boxShadow: [
              BoxShadow(
                color: primaryColor.withValues(alpha: 0.40),
                blurRadius: 28,
                spreadRadius: 2,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isDark ? const Color(0xFF13151B) : Colors.white,
            ),
            padding: const EdgeInsets.all(2),
            child: ClipOval(
              child: Image.asset(
                'assets/icon/icon.png',
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Icon(
                  Icons.cloud_rounded,
                  color: primaryColor,
                  size: 44,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          _isLogin ? 'Welcome Back ✨' : 'Join CloudGuard 🐧',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.bold,
            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          _isLogin
              ? 'Sign in to access your secure private vault'
              : 'Sign up to keep your memories safe & encrypted',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13.5,
            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.55),
            height: 1.35,
          ),
        ),
        const SizedBox(height: 14),
        // Zero-Knowledge E2EE Promotion Pill Badge
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: const Color(0xFF10B981).withValues(alpha: isDark ? 0.12 : 0.08),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: const Color(0xFF10B981).withValues(alpha: isDark ? 0.35 : 0.25),
              width: 1.1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.enhanced_encryption_rounded,
                color: Color(0xFF10B981),
                size: 14,
              ),
              const SizedBox(width: 6),
              Text(
                'Zero-Knowledge End-to-End Encryption (E2EE)',
                style: TextStyle(
                  color: isDark ? const Color(0xFF34D399) : const Color(0xFF059669),
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.2,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildGlassCard() {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        color: Theme.of(context).cardColor.withValues(alpha: 0.6),
        border: Border.all(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.08), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: Theme.of(context).brightness == Brightness.dark ? 0.3 : 0.08),
            blurRadius: 32,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // First field (Email or Email/Unique ID)
          _buildTextField(
            controller: _emailController,
            label: _isLogin ? 'Email or Unique ID' : 'Email Address',
            hint: _isLogin ? 'you@example.com or unique_id' : 'you@example.com',
            icon: _isLogin ? Icons.alternate_email_rounded : Icons.email_outlined,
            keyboardType: _isLogin ? TextInputType.text : TextInputType.emailAddress,
          ),
          const SizedBox(height: 16),

          // Unique ID field (only shown on Sign Up / Registration)
          if (!_isLogin) ...[
            _buildTextField(
              controller: _uniqueIdController,
              label: 'Unique ID',
              hint: 'e.g. username_123',
              icon: Icons.assignment_ind_outlined,
              keyboardType: TextInputType.text,
            ),
            const SizedBox(height: 16),
          ],

          // Password field
          _buildPasswordField(),

          // Forgot Password
          if (_isLogin)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const ForgotPasswordScreen(),
                    ),
                  );
                },
                style: TextButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.primary,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 8,
                  ),
                ),
                child: const Text(
                  'Forgot Password?',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ),
            ),

          const SizedBox(height: 8),

          // Main button
          _buildMainButton(),
        ],
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    TextInputType keyboardType = TextInputType.text,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.65),
            fontSize: 13,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.3,
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: controller,
          keyboardType: keyboardType,
          style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87), fontSize: 15),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(
              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.3),
              fontSize: 14,
            ),
            prefixIcon: Icon(icon, color: Theme.of(context).colorScheme.primary, size: 20),
            filled: true,
            fillColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.03),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 16,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.08)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(
                color: Theme.of(context).colorScheme.primary,
                width: 1.5,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPasswordField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Password',
          style: TextStyle(
            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.65),
            fontSize: 13,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.3,
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _passwordController,
          obscureText: _obscurePassword,
          style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87), fontSize: 15),
          decoration: InputDecoration(
            hintText: '••••••••',
            hintStyle: TextStyle(
              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.3),
              fontSize: 18,
            ),
            prefixIcon: Icon(
              Icons.lock_outline,
              color: Theme.of(context).colorScheme.primary,
              size: 20,
            ),
            suffixIcon: IconButton(
              icon: Icon(
                _obscurePassword
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.4),
                size: 20,
              ),
              onPressed: () =>
                  setState(() => _obscurePassword = !_obscurePassword),
            ),
            filled: true,
            fillColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.03),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 16,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.08)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(
                color: Theme.of(context).colorScheme.primary,
                width: 1.5,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMainButton() {
    final primaryColor = Theme.of(context).colorScheme.primary;
    final secondaryColor = Theme.of(context).colorScheme.secondary;
    final isCute = AppTheme.isCuteTheme(AppTheme.themeNotifier.value);
    final buttonTextColor = isCute ? const Color(0xFF13151B) : Colors.white;

    return Container(
      height: 54,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: LinearGradient(
          colors: [primaryColor, secondaryColor],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: primaryColor.withValues(alpha: 0.40),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ElevatedButton(
        onPressed: _isLoading ? null : _submit,
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        child: _isLoading
            ? SizedBox(
                height: 22,
                width: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: buttonTextColor,
                ),
              )
            : Text(
                _isLogin ? 'Sign In ✨' : 'Create Account 🐧',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: buttonTextColor,
                  letterSpacing: 0.5,
                ),
              ),
      ),
    );
  }

  Widget _buildGoogleButton() {
    return GestureDetector(
      onTap: _isLoading ? null : _googleSignIn,
      child: Container(
        height: 54,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.05),
          border: Border.all(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.08)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CachedNetworkImage(
              imageUrl:
                  'https://upload.wikimedia.org/wikipedia/commons/thumb/c/c1/Google_%22G%22_logo.svg/1200px-Google_%22G%22_logo.svg.png',
              height: 22,
              width: 22,
              placeholder: (context, url) => SizedBox(
                height: 22,
                width: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : Colors.black45),
                ),
              ),
              errorWidget: (context, url, error) => Icon(
                Icons.g_mobiledata,
                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : Colors.black54),
                size: 24,
              ),
            ),
            SizedBox(width: 12),
            Text(
              'Continue with Google',
              style: TextStyle(
                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.85),
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
