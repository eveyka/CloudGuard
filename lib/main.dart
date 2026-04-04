import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:personalcloud/screens/home_screen.dart';
import 'package:personalcloud/screens/login_screen.dart';
import 'package:personalcloud/screens/onboarding_screen.dart';
import 'package:personalcloud/services/auth_service.dart';
import 'package:personalcloud/services/notification_service.dart';
import 'package:personalcloud/screens/lock_screen.dart';
import 'package:personalcloud/services/lock_service.dart';
import 'package:personalcloud/services/firestore_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();

  // Initialize Services
  await LockService().init();

  final notificationService = NotificationService();
  await notificationService.init();
  await notificationService.requestPermissions();

  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light, // white icons on dark bg
      systemNavigationBarColor: Color(0xFF0F0F1A),
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'CloudGuard',
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0F0F1A), // Deep Navy
        colorScheme: ColorScheme.dark(
          primary: const Color(0xFF3B82F6), // Professional Blue
          secondary: const Color(0xFF8B5CF6), // Deep Purple
          surface: const Color(0xFF1E1E2A),
          background: const Color(0xFF0F0F1A),
        ),
        fontFamily: 'Roboto',
        appBarTheme: const AppBarTheme(
          elevation: 0,
          backgroundColor: Colors.transparent,
          systemOverlayStyle: SystemUiOverlayStyle.light,
          iconTheme: IconThemeData(color: Colors.white),
          titleTextStyle: TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        pageTransitionsTheme: const PageTransitionsTheme(
          builders: {
            TargetPlatform.android: CupertinoPageTransitionsBuilder(),
            TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          },
        ),
      ),
      home: const AuthWrapper(),
    );
  }
}

class AuthWrapper extends StatefulWidget {
  const AuthWrapper({super.key});

  @override
  State<AuthWrapper> createState() => _AuthWrapperState();
}

class _AuthWrapperState extends State<AuthWrapper> {
  bool? _onboardingDone;
  final FirestoreService _firestoreService = FirestoreService();

  @override
  void initState() {
    super.initState();
    _checkOnboarding();
  }

  Future<void> _checkOnboarding() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _onboardingDone = prefs.getBool('onboarding_done') ?? false;
    });
  }

  /// Re-schedule all notifications from Firestore data on app start.
  Future<void> _rescheduleNotifications(String userId) async {
    try {
      final reminders = await _firestoreService.getReminders(userId).first;
      final dates = await _firestoreService.getImportantDates(userId).first;
      await NotificationService().rescheduleAllFromFirestore(
        reminders: reminders,
        importantDates: dates,
      );
    } catch (_) {
      // Silently ignore — notifications are non-critical
    }
  }

  @override
  Widget build(BuildContext context) {
    // Still loading prefs
    if (_onboardingDone == null) {
      return const Scaffold(
        backgroundColor: Color(0xFF0F0F1A),
        body: Center(
          child: CircularProgressIndicator(color: Color(0xFF7C3AED)),
        ),
      );
    }

    // Show onboarding on first launch
    if (_onboardingDone == false) {
      return OnboardingScreen(
        onComplete: () {
          setState(() => _onboardingDone = true);
        },
      );
    }

    return StreamBuilder<User?>(
      stream: AuthService().authStateChanges,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        if (snapshot.hasData) {
          // Re-schedule notifications every time app opens with a logged-in user
          _rescheduleNotifications(snapshot.data!.uid);
          return const LockWrapper(child: HomeScreen());
        }

        return const LoginScreen();
      },
    );
  }
}

class LockWrapper extends StatefulWidget {
  final Widget child;

  const LockWrapper({super.key, required this.child});

  @override
  State<LockWrapper> createState() => _LockWrapperState();
}

class _LockWrapperState extends State<LockWrapper> {
  final LockService _lockService = LockService();
  bool _isLocked = true; // Default to locked, will resolve quickly

  @override
  void initState() {
    super.initState();
    _checkLock();
  }

  void _checkLock() {
    // If lock is not enabled, unlock immediately
    if (!_lockService.isLockEnabled) {
      setState(() {
        _isLocked = false;
      });
    }
  }

  void _onAuthenticated() {
    setState(() {
      _isLocked = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_isLocked) {
      return LockScreen(onAuthenticated: _onAuthenticated);
    }
    return widget.child;
  }
}
