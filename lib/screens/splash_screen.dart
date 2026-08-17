import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:personalcloud/main.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  static const String _gifAsset =
      'assets/icon/Yellow and Black Cute Penguin WhatsApp Profile Picture.gif';

  Widget? _targetScreen;
  bool _precached = false;

  @override
  void initState() {
    super.initState();
    // System UI overlay
    SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.edgeToEdge,
      overlays: [SystemUiOverlay.top, SystemUiOverlay.bottom],
    );

    _prepareApp();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_precached) {
      _precached = true;
      // Precache GIF so first-frame decoding doesn't drop frames
      precacheImage(const AssetImage(_gifAsset), context);
    }
  }

  Future<void> _prepareApp() async {
    // Resolve next screen and run display timer in parallel for zero lag
    final results = await Future.wait([
      _resolveDestination(),
      Future.delayed(const Duration(milliseconds: 2400)),
    ]);

    _targetScreen = results[0] as Widget;

    if (mounted) {
      _navigate();
    }
  }

  Future<Widget> _resolveDestination() async {
    return const AuthWrapper();
  }

  void _navigate() {
    if (!mounted || _targetScreen == null) return;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 400),
        pageBuilder: (context, animation, secondaryAnimation) =>
            _targetScreen!,
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return FadeTransition(
            opacity: CurvedAnimation(
              parent: animation,
              curve: Curves.easeOut,
            ),
            child: child,
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SizedBox.expand(
        child: Image.asset(
          _gifAsset,
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          gaplessPlayback: true,
          excludeFromSemantics: true,
          filterQuality: FilterQuality.low,
          errorBuilder: (context, error, stackTrace) {
            return const SizedBox.shrink();
          },
        ),
      ),
    );
  }
}
