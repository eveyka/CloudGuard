import 'package:flutter/material.dart';

/// Smooth, fast page transitions for CloudGuard.
/// Usage:  Navigator.push(context, AppRouter.slideUp(const MyScreen()));
///         Navigator.push(context, AppRouter.slide(const MyScreen()));
///         Navigator.push(context, AppRouter.fade(const MyScreen()));
class AppRouter {
  AppRouter._();

  // ─── Slide from bottom (detail views, sheets becoming full pages) ───
  static PageRouteBuilder slideUp(
    Widget page, {
    Duration duration = const Duration(milliseconds: 280),
  }) {
    return PageRouteBuilder(
      transitionDuration: duration,
      reverseTransitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (_, __, ___) => page,
      transitionsBuilder: (_, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.08),
            end: Offset.zero,
          ).animate(curved),
          child: FadeTransition(opacity: curved, child: child),
        );
      },
    );
  }

  // ─── Slide from right (standard forward navigation) ──────────────────
  static PageRouteBuilder slide(
    Widget page, {
    Duration duration = const Duration(milliseconds: 260),
  }) {
    return PageRouteBuilder(
      transitionDuration: duration,
      reverseTransitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (_, __, ___) => page,
      transitionsBuilder: (_, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );

        // Primary page slides in from the right
        final slideIn = SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0.06, 0),
            end: Offset.zero,
          ).animate(curved),
          child: FadeTransition(opacity: curved, child: child),
        );

        // Previous page slides out slightly to the left
        return SlideTransition(
          position:
              Tween<Offset>(
                begin: Offset.zero,
                end: const Offset(-0.03, 0),
              ).animate(
                CurvedAnimation(
                  parent: secondaryAnimation,
                  curve: Curves.easeInCubic,
                ),
              ),
          child: slideIn,
        );
      },
    );
  }

  // ─── Fade (full-screen immersive views like Image Viewer) ────────────
  static PageRouteBuilder fade(
    Widget page, {
    Duration duration = const Duration(milliseconds: 260),
  }) {
    return PageRouteBuilder(
      opaque: false, // Prevents underlying screen from flashing/blinking on hero close
      barrierColor: Colors.transparent, // Prevents sudden black flash
      transitionDuration: duration,
      reverseTransitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (_, __, ___) => page,
      transitionsBuilder: (_, animation, __, child) {
        return FadeTransition(
          opacity: CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
          child: child,
        );
      },
    );
  }
}
