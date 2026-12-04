import 'dart:async';
import 'package:google_sign_in/google_sign_in.dart';
import 'api_client.dart';
import 'firestore_service.dart';

class AuthService {
  static final AuthService _instance = AuthService._internal();
  factory AuthService() => _instance;
  AuthService._internal();

  final ApiClient _api = ApiClient();
  final GoogleSignIn _googleSignIn = GoogleSignIn();
  final StreamController<CloudGuardUser?> _authController =
      StreamController<CloudGuardUser?>.broadcast();

  Stream<CloudGuardUser?> get authStateChanges async* {
    yield _api.currentUser;
    yield* _authController.stream;
  }

  CloudGuardUser? get currentUser => _api.currentUser;

  Future<void> init() async {
    await _api.init();
    if (_api.token != null && _api.token!.isNotEmpty) {
      try {
        final me = await _api.get('/auth/me');
        final user = CloudGuardUser.fromJson(me);
        await _api.updateCachedUser(user);
      } catch (e) {
        if (e is ApiException && e.code == 'http-401') {
          await _api.clearSession();
        }
      }
    }
    _authController.add(_api.currentUser);
  }

  // Send OTP via Cloudflare Worker (using your own SMTP email)
  Future<void> sendOtp(String email, {String purpose = 'register'}) async {
    await _api.post('/auth/send-otp', {
      'email': email.trim(),
      'purpose': purpose,
    });
  }

  // Verify OTP
  Future<bool> verifyOtp(String email, String otp, {String purpose = 'register'}) async {
    final res = await _api.post('/auth/verify-otp', {
      'email': email.trim(),
      'otp': otp.trim(),
      'purpose': purpose,
    });
    return res['verified'] == true;
  }

  // Sign in with Email / Username and Password
  Future<CloudGuardUser> signInWithEmail(String emailOrId, String password) async {
    final res = await _api.post('/auth/login', {
      'identifier': emailOrId.trim(),
      'password': password,
    });
    final user = CloudGuardUser.fromJson(res['user'] as Map<String, dynamic>);
    await _api.saveSession(res['token'] as String, user);
    _authController.add(user);
    await FirestoreService().ensureDefaultCategories(user.uid);
    return user;
  }

  // Register with Email, Password, and optional OTP
  Future<CloudGuardUser> signUpWithEmail(
    String email,
    String password, [
    String? uniqueId,
    String? otp,
    String? displayName,
  ]) async {
    final cleanUnique = uniqueId?.trim().toLowerCase();
    final res = await _api.post('/auth/register', {
      'email': email.trim(),
      'password': password,
      if (cleanUnique != null && cleanUnique.isNotEmpty) 'username': cleanUnique,
      if (displayName != null && displayName.isNotEmpty) 'displayName': displayName,
      if (otp != null) 'otp': otp.trim(),
    });
    final user = CloudGuardUser.fromJson(res['user'] as Map<String, dynamic>);
    await _api.saveSession(res['token'] as String, user);
    _authController.add(user);
    await FirestoreService().ensureDefaultCategories(user.uid);
    return user;
  }

  // Sign in with Google (verifies Google ID token on Cloudflare Worker)
  Future<CloudGuardUser?> signInWithGoogle() async {
    final GoogleSignInAccount? googleUser = await _googleSignIn.signIn();
    if (googleUser == null) return null;

    final GoogleSignInAuthentication googleAuth = await googleUser.authentication;
    final idToken = googleAuth.idToken;
    if (idToken == null || idToken.isEmpty) {
      throw ApiException('google-token-missing', 'Failed to get Google ID token');
    }

    final res = await _api.post('/auth/google', {'idToken': idToken});
    final user = CloudGuardUser.fromJson(res['user'] as Map<String, dynamic>);
    await _api.saveSession(res['token'] as String, user);
    _authController.add(user);
    await FirestoreService().ensureDefaultCategories(user.uid);
    return user;
  }

  // Password Reset via OTP
  Future<void> sendPasswordResetEmail(String email) async {
    await sendOtp(email, purpose: 'reset');
  }

  Future<void> resetPasswordWithOtp(String email, String newPassword, {String? otp}) async {
    await _api.post('/auth/reset-password', {
      'email': email.trim(),
      'newPassword': newPassword,
      if (otp != null) 'otp': otp.trim(),
    });
  }

  // Set / Update Password for logged-in user
  Future<void> setPassword(String password, {String? currentPassword}) async {
    final user = _api.currentUser;
    if (user == null || user.email == null) {
      throw ApiException('unauthenticated', 'No user logged in');
    }
    await _api.post('/api/user/change-password', {
      if (currentPassword != null && currentPassword.isNotEmpty)
        'currentPassword': currentPassword,
      'newPassword': password,
    });
    final updatedExtra = {...user.extra, 'hasPassword': true};
    await _api.updateCachedUser(CloudGuardUser.fromJson({
      ...user.toJson(),
      'extra': updatedExtra,
      'hasPassword': true,
    }));
  }

  // Setup Unique ID and Password
  Future<void> setupUniqueIdAndPassword(String uniqueId, String? password) async {
    final user = _api.currentUser;
    if (user == null) throw ApiException('unauthenticated', 'No user logged in');

    final cleanId = uniqueId.trim().toLowerCase();
    await _api.patch('/api/user/profile', {
      'username': cleanId,
      'uniqueId': cleanId,
      if (password != null && password.isNotEmpty) 'hasPassword': true,
      'setupCompleted': true,
      'setupDismissed': true,
    });
  }

  bool hasPasswordProvider() {
    return _api.currentUser?.extra['hasPassword'] == true ||
        _api.currentUser?.extra['authProvider'] == 'email';
  }

  Future<void> reauthenticateWithEmail(String password) async {
    final email = _api.currentUser?.email;
    if (email == null) throw ApiException('unauthenticated', 'No user logged in');
    await signInWithEmail(email, password);
  }

  Future<void> reauthenticateWithGoogle() async {
    final res = await signInWithGoogle();
    if (res == null) {
      throw ApiException('canceled', 'Re-authentication canceled');
    }
  }

  Future<void> signOut() async {
    try {
      await _googleSignIn.signOut();
    } catch (_) {}
    await _api.clearSession();
    _authController.add(null);
  }
}
