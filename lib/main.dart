import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:personalcloud/screens/home_screen.dart';
import 'package:personalcloud/screens/login_screen.dart';
import 'package:personalcloud/screens/onboarding_screen.dart';
import 'package:personalcloud/services/auth_service.dart';
import 'package:personalcloud/services/notification_service.dart';
import 'package:personalcloud/screens/lock_screen.dart';
import 'package:personalcloud/screens/splash_screen.dart';
import 'package:personalcloud/services/lock_service.dart';

import 'package:personalcloud/utils/app_theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Fast parallel initialization of core services
  await Future.wait([
    Firebase.initializeApp(),
    LockService().init(),
    AppTheme.init(),
  ]);

  // Initialize notifications asynchronously in background without blocking startup UI
  NotificationService().init().then((_) {
    NotificationService().requestPermissions();
  }).catchError((_) {});

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  static ValueNotifier<ThemeMode> get themeNotifier =>
      ValueNotifier(AppTheme.isDarkTheme(AppTheme.themeNotifier.value)
          ? ThemeMode.dark
          : ThemeMode.light);

  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppThemeType>(
      valueListenable: AppTheme.themeNotifier,
      builder: (context, AppThemeType currentThemeType, child) {
        final currentTheme = AppTheme.getThemeData(currentThemeType);
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'CloudGuard',
          theme: currentTheme,
          darkTheme: currentTheme,
          themeMode: AppTheme.isDarkTheme(currentThemeType)
              ? ThemeMode.dark
              : ThemeMode.light,
          home: const SplashScreen(),
        );
      },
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

  @override
  Widget build(BuildContext context) {
    // Still loading prefs
    if (_onboardingDone == null) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: Center(
          child: CircularProgressIndicator(
            color: Theme.of(context).colorScheme.primary,
          ),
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

        final user = snapshot.data;
        if (user != null) {
          return LockWrapper(
            key: ValueKey('lock_${user.uid}'),
            child: HomeScreen(key: ValueKey('home_${user.uid}')),
          );
        }

        return const LoginScreen(key: ValueKey('login_screen'));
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
  late bool _isLocked = _lockService.isLockEnabled;

  @override
  void initState() {
    super.initState();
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
