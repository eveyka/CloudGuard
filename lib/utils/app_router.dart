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
      pageBuilder: (_, _, _) => page,
      transitionsBuilder: (_, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.07),
            end: Offset.zero,
          ).animate(curved),
          child: FadeTransition(
            opacity: curved,
            child: RepaintBoundary(child: child),
          ),
        );
      },
    );
  }

  // ─── Slide from right (standard forward navigation) ──────────────────
  static PageRouteBuilder slide(
    Widget page, {
    Duration duration = const Duration(milliseconds: 280),
  }) {
    return PageRouteBuilder(
      transitionDuration: duration,
      reverseTransitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (_, _, _) => page,
      transitionsBuilder: (_, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );

        // Primary page slides in from the right with smooth fade
        final slideIn = SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0.08, 0),
            end: Offset.zero,
          ).animate(curved),
          child: FadeTransition(
            opacity: curved,
            child: RepaintBoundary(child: child),
          ),
        );

        // Previous page slides out slightly to the left (parallax effect)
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
  // opaque:true + black background ensures no blink when the Hero flies back.
  // The reverse duration is near-instant — the Hero widget carries the visual
  // animation on close, so we don't need a fade-out of the whole page.
  static PageRouteBuilder fade(
    Widget page, {
    Duration duration = const Duration(milliseconds: 240),
  }) {
    return PageRouteBuilder(
      opaque: true,
      barrierColor: Colors.black,
      transitionDuration: duration,
      reverseTransitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (_, _, _) => page,
      transitionsBuilder: (_, animation, _, child) {
        // Fade in only — reverse is handled by the Hero animation.
        // We clamp to avoid any overshoot flash on the way back.
        return FadeTransition(
          opacity: CurvedAnimation(
            parent: animation,
            curve: Curves.easeOut,
            reverseCurve: Curves.easeIn,
          ),
          child: RepaintBoundary(child: child),
        );
      },
    );
  }
}
