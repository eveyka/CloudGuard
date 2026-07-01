import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'firestore_service.dart';

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final GoogleSignIn _googleSignIn = GoogleSignIn();
  final FirestoreService _firestoreService = FirestoreService();

  // Stream of auth changes
  Stream<User?> get authStateChanges => _auth.authStateChanges();

  // Get current user
  User? get currentUser => _auth.currentUser;


  // Sign in with Email and Password
  Future<UserCredential> signInWithEmail(String emailOrId, String password) async {
    try {
      String email = emailOrId.trim();
      if (!email.contains('@')) {
        final retrievedEmail = await _firestoreService.getEmailByUniqueId(email);
        if (retrievedEmail == null) {
          throw FirebaseAuthException(
            code: 'user-not-found',
            message: 'No user found for this Unique ID.',
          );
        }
        email = retrievedEmail;
      }

      UserCredential result = await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      if (result.user != null) {
        await _firestoreService.saveUser(result.user!);
      }
      return result;
    } catch (e) {
      rethrow;
    }
  }

  // Register with Email and Password
  Future<UserCredential> signUpWithEmail(String email, String password, String uniqueId) async {
    try {
      final isAvailable = await _firestoreService.isUniqueIdAvailable(uniqueId);
      if (!isAvailable) {
        throw FirebaseAuthException(
          code: 'username-already-in-use',
          message: 'The Unique ID is already in use by another account.',
        );
      }

      UserCredential result = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      if (result.user != null) {
        await _firestoreService.saveUser(result.user!, uniqueId: uniqueId);
      }
      return result;
    } catch (e) {
      rethrow;
    }
  }

  // Sign in with Google
  Future<UserCredential?> signInWithGoogle() async {
    try {
      final GoogleSignInAccount? googleUser = await _googleSignIn.signIn();
      if (googleUser == null) return null; // User canceled

      final GoogleSignInAuthentication googleAuth =
          await googleUser.authentication;

      final AuthCredential credential = GoogleAuthProvider.credential(
        idToken: googleAuth.idToken,
        accessToken: googleAuth.accessToken,
      );

      UserCredential result = await _auth.signInWithCredential(credential);
      if (result.user != null) {
        await _firestoreService.saveUser(result.user!);
      }
      return result;
    } catch (e) {
      rethrow;
    }
  }

  // Password Reset
  Future<void> sendPasswordResetEmail(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email);
    } catch (e) {
      rethrow;
    }
  }

  // Set Password (for users logged in via Google)
  Future<void> setPassword(String password) async {
    User? user = _auth.currentUser;
    if (user != null) {
      await user.updatePassword(password);
    }
  }

  // Setup Unique ID and Password (linking for Google Sign-In or setting for old users)
  Future<void> setupUniqueIdAndPassword(String uniqueId, String? password) async {
    User? user = _auth.currentUser;
    if (user == null) throw Exception("No user logged in");

    // Check unique ID availability first (only if it is new/changing)
    final userData = await _firestoreService.getUserData(user.uid);
    final currentUniqueId = userData?['uniqueId'] as String?;

    if (currentUniqueId == null || currentUniqueId != uniqueId.trim().toLowerCase()) {
      final isAvailable = await _firestoreService.isUniqueIdAvailable(uniqueId);
      if (!isAvailable) {
        throw FirebaseAuthException(
          code: 'username-already-in-use',
          message: 'The Unique ID is already in use by another account.',
        );
      }
    }

    // Link/update password if provided
    if (password != null && password.isNotEmpty) {
      if (hasPasswordProvider()) {
        await user.updatePassword(password);
      } else {
        AuthCredential credential = EmailAuthProvider.credential(
          email: user.email!,
          password: password,
        );
        await user.linkWithCredential(credential);
      }
    }

    // Save/update Unique ID in Firestore
    await _firestoreService.saveUser(
      user,
      uniqueId: uniqueId,
      hasPassword: (password != null && password.isNotEmpty) || hasPasswordProvider(),
    );
  }

  // Check if user has password provider
  bool hasPasswordProvider() {
    User? user = _auth.currentUser;
    if (user != null) {
      for (UserInfo userInfo in user.providerData) {
        if (userInfo.providerId == 'password') {
          return true;
        }
      }
    }
    return false;
  }

  // Re-authenticate with Email
  Future<void> reauthenticateWithEmail(String password) async {
    User? user = _auth.currentUser;
    if (user != null && user.email != null) {
      AuthCredential credential = EmailAuthProvider.credential(
        email: user.email!,
        password: password,
      );
      await user.reauthenticateWithCredential(credential);
    }
  }

  // Re-authenticate with Google
  Future<void> reauthenticateWithGoogle() async {
    User? user = _auth.currentUser;
    if (user != null) {
      final GoogleSignInAccount? googleUser = await _googleSignIn.signIn();
      if (googleUser == null) {
        throw FirebaseAuthException(
          code: 'canceled',
          message: 'Re-authentication canceled',
        );
      }

      final GoogleSignInAuthentication googleAuth =
          await googleUser.authentication;

      final AuthCredential credential = GoogleAuthProvider.credential(
        idToken: googleAuth.idToken,
        accessToken: googleAuth.accessToken,
      );

      await user.reauthenticateWithCredential(credential);
    }
  }

  // Sign Out
  Future<void> signOut() async {
    await _googleSignIn.signOut();
    await _auth.signOut();
  }
}
