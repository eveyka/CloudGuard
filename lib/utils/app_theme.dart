import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AppThemeType {
  cutePenguinDark,
  cutePenguinLight,
  classicDark,
  classicLight,
}

class AppTheme {
  static const String _prefKey = 'app_theme_type';
  static final ValueNotifier<AppThemeType> themeNotifier =
      ValueNotifier<AppThemeType>(AppThemeType.cutePenguinDark);

  // ─── Penguin Brand Color Palette (Derived from Logo Image) ─────────────────
  static const Color sunshineYellow = Color(0xFFFFDE59);     // Main Image Yellow
  static const Color warmYellow = Color(0xFFFFC727);         // Rich Gold/Yellow
  static const Color pastelYellowLight = Color(0xFFFFF7D6);  // Soft pastel yellow
  static const Color cuteBlossomPink = Color(0xFFFF85A1);    // Head Flower Pink
  static const Color softPastelPink = Color(0xFFFFB3C6);     // Soft Blush Pink
  static const Color cuteBeakOrange = Color(0xFFFF9F1C);     // Cute Beak Tangerine
  static const Color penguinCharcoal = Color(0xFF13151B);    // Penguin Charcoal Black
  static const Color penguinCardDark = Color(0xFF1C1F28);    // Soft Dark Card
  static const Color penguinSurfaceDark = Color(0xFF252A36); // Elevated Card / Nav
  static const Color cuteCreamBg = Color(0xFFFFFDF5);        // Belly Cream Light BG
  static const Color cuteCreamCard = Color(0xFFFFFFFF);      // Crisp White Card
  static const Color cuteCreamAccent = Color(0xFFFFF8E7);    // Soft Warm Light Tint

  // ─── Gradients ─────────────────────────────────────────────────────────────
  static const LinearGradient cutePrimaryGradient = LinearGradient(
    colors: [Color(0xFFFFDE59), Color(0xFFFF9F1C)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient cutePinkYellowGradient = LinearGradient(
    colors: [Color(0xFFFF85A1), Color(0xFFFFDE59)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient cuteBlossomGradient = LinearGradient(
    colors: [Color(0xFFFF85A1), Color(0xFFFF6584)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient cuteYellowBlossomGradient = LinearGradient(
    colors: [Color(0xFFFFDE59), Color(0xFFFF85A1)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient cuteDarkCardGradient = LinearGradient(
    colors: [Color(0xFF212530), Color(0xFF181A22)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  // ─── Theme Initialization & Persistence ───────────────────────────────────
  static Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_prefKey);
    if (saved != null) {
      final match = AppThemeType.values.firstWhere(
        (e) => e.name == saved,
        orElse: () => AppThemeType.cutePenguinDark,
      );
      themeNotifier.value = match;
    } else {
      // Check legacy is_dark_mode
      final isDark = prefs.getBool('is_dark_mode');
      if (isDark != null) {
        themeNotifier.value =
            isDark ? AppThemeType.cutePenguinDark : AppThemeType.cutePenguinLight;
      } else {
        // Default is Cute Penguin Dark
        themeNotifier.value = AppThemeType.cutePenguinDark;
      }
    }
    updateSystemOverlay(themeNotifier.value);
  }

  static Future<void> setTheme(AppThemeType type) async {
    themeNotifier.value = type;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKey, type.name);
    // Maintain backwards compatibility with is_dark_mode flag
    final isDark = (type == AppThemeType.cutePenguinDark ||
        type == AppThemeType.classicDark);
    await prefs.setBool('is_dark_mode', isDark);
    updateSystemOverlay(type);
  }

  static void updateSystemOverlay(AppThemeType type) {
    final isDark = isDarkTheme(type);
    final theme = getThemeData(type);
    SystemChrome.setSystemUIOverlayStyle(
      SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
        statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: theme.scaffoldBackgroundColor,
        systemNavigationBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
        systemNavigationBarDividerColor: Colors.transparent,
      ),
    );
  }

  // ─── Helpers ───────────────────────────────────────────────────────────────
  static bool isDarkTheme(AppThemeType type) {
    return type == AppThemeType.cutePenguinDark ||
        type == AppThemeType.classicDark;
  }

  static bool isCuteTheme(AppThemeType type) {
    return type == AppThemeType.cutePenguinDark ||
        type == AppThemeType.cutePenguinLight;
  }

  static Color getPrimaryColor(BuildContext context) {
    final type = themeNotifier.value;
    if (isCuteTheme(type)) {
      return sunshineYellow;
    }
    return isDarkTheme(type) ? const Color(0xFF007DFF) : const Color(0xFF2196F3);
  }

  static Color getAccentColor(BuildContext context) {
    final type = themeNotifier.value;
    if (isCuteTheme(type)) {
      return cuteBlossomPink;
    }
    return const Color(0xFF8A00FF);
  }

  static Color getSecondaryColor(BuildContext context) {
    final type = themeNotifier.value;
    if (isCuteTheme(type)) {
      return cuteBeakOrange;
    }
    return const Color(0xFF0055FF);
  }

  // ─── ThemeData Builders ───────────────────────────────────────────────────

  /// Cute Penguin Dark Theme (Warm Yellow + Flower Pink + Soft Slate Charcoal)
  static ThemeData get cutePenguinDarkTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: penguinCharcoal,
      cardColor: penguinCardDark,
      dividerColor: Colors.white.withOpacity(0.06),
      colorScheme: const ColorScheme.dark(
        primary: sunshineYellow,
        secondary: cuteBlossomPink,
        tertiary: cuteBeakOrange,
        surface: penguinCardDark,
        onSurface: Colors.white,
        onPrimary: Color(0xFF1F1B00),
        error: Color(0xFFFF5252),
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
          letterSpacing: 0.5,
        ),
      ),
      cardTheme: CardThemeData(
        color: penguinCardDark,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(
            color: Colors.white.withOpacity(0.06),
            width: 1.2,
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: sunshineYellow,
          foregroundColor: const Color(0xFF1A1500),
          elevation: 4,
          shadowColor: sunshineYellow.withOpacity(0.4),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          textStyle: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 15,
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: penguinCardDark,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(28),
          side: BorderSide(color: sunshineYellow.withOpacity(0.15)),
        ),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: SlideOverPageTransitionsBuilder(),
          TargetPlatform.iOS: SlideOverPageTransitionsBuilder(),
        },
      ),
    );
  }

  /// Cute Penguin Light Theme (Sunshine Yellow + Cream White + Flower Pink)
  static ThemeData get cutePenguinLightTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: cuteCreamBg,
      cardColor: cuteCreamCard,
      dividerColor: Colors.black.withOpacity(0.05),
      colorScheme: const ColorScheme.light(
        primary: Color(0xFFE5A800),
        secondary: cuteBlossomPink,
        tertiary: cuteBeakOrange,
        surface: cuteCreamCard,
        onSurface: Color(0xFF1E2026),
        onPrimary: Colors.white,
        error: Color(0xFFEF4444),
      ),
      fontFamily: 'Roboto',
      appBarTheme: const AppBarTheme(
        elevation: 0,
        backgroundColor: Colors.transparent,
        systemOverlayStyle: SystemUiOverlayStyle.dark,
        iconTheme: IconThemeData(color: Color(0xFF1E2026)),
        titleTextStyle: TextStyle(
          color: Color(0xFF1E2026),
          fontSize: 20,
          fontWeight: FontWeight.bold,
          letterSpacing: 0.5,
        ),
      ),
      cardTheme: CardThemeData(
        color: cuteCreamCard,
        elevation: 2,
        shadowColor: sunshineYellow.withOpacity(0.15),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(
            color: sunshineYellow.withOpacity(0.3),
            width: 1.2,
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: warmYellow,
          foregroundColor: const Color(0xFF1A1500),
          elevation: 4,
          shadowColor: warmYellow.withOpacity(0.35),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          textStyle: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 15,
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(28),
          side: BorderSide(color: sunshineYellow.withOpacity(0.25)),
        ),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: SlideOverPageTransitionsBuilder(),
          TargetPlatform.iOS: SlideOverPageTransitionsBuilder(),
        },
      ),
    );
  }

  /// Classic Cyber Dark Theme (Original Deep Blue Dark)
  static ThemeData get classicDarkTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: const Color(0xFF020813),
      cardColor: const Color(0xFF0C1020),
      dividerColor: Colors.white12,
      colorScheme: const ColorScheme.dark(
        primary: Color(0xFF007DFF),
        secondary: Color(0xFF0055FF),
        surface: Color(0xFF0C1020),
        onSurface: Colors.white,
        error: Colors.redAccent,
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
          letterSpacing: 0.5,
        ),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: SlideOverPageTransitionsBuilder(),
          TargetPlatform.iOS: SlideOverPageTransitionsBuilder(),
        },
      ),
    );
  }

  /// Classic Light Theme (Original Light)
  static ThemeData get classicLightTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: const Color(0xFFF5F7FA),
      cardColor: Colors.white,
      dividerColor: Colors.black12,
      colorScheme: const ColorScheme.light(
        primary: Color(0xFF2196F3),
        secondary: Color(0xFF1976D2),
        surface: Colors.white,
        onSurface: Colors.black87,
        error: Colors.redAccent,
      ),
      fontFamily: 'Roboto',
      appBarTheme: const AppBarTheme(
        elevation: 0,
        backgroundColor: Colors.transparent,
        systemOverlayStyle: SystemUiOverlayStyle.dark,
        iconTheme: IconThemeData(color: Colors.black87),
        titleTextStyle: TextStyle(
          color: Colors.black87,
          fontSize: 20,
          fontWeight: FontWeight.bold,
          letterSpacing: 0.5,
        ),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: SlideOverPageTransitionsBuilder(),
          TargetPlatform.iOS: SlideOverPageTransitionsBuilder(),
        },
      ),
    );
  }

  /// Resolves ThemeData from AppThemeType
  static ThemeData getThemeData(AppThemeType type) {
    switch (type) {
      case AppThemeType.cutePenguinDark:
        return cutePenguinDarkTheme;
      case AppThemeType.cutePenguinLight:
        return cutePenguinLightTheme;
      case AppThemeType.classicDark:
        return classicDarkTheme;
      case AppThemeType.classicLight:
        return classicLightTheme;
    }
  }

  static String getThemeTitle(AppThemeType type) {
    switch (type) {
      case AppThemeType.cutePenguinDark:
        return 'Cute Penguin Dark';
      case AppThemeType.cutePenguinLight:
        return 'Cute Penguin Light';
      case AppThemeType.classicDark:
        return 'Cyber Dark';
      case AppThemeType.classicLight:
        return 'Classic Light';
    }
  }

  static String getThemeSubtitle(AppThemeType type) {
    switch (type) {
      case AppThemeType.cutePenguinDark:
        return 'Warm Yellow & Charcoal Dark';
      case AppThemeType.cutePenguinLight:
        return 'Sunshine Yellow & Soft Cream';
      case AppThemeType.classicDark:
        return 'Deep Navy & Cyber Blue';
      case AppThemeType.classicLight:
        return 'Clean Blue & Modern Light';
    }
  }

  static String getThemeIcon(AppThemeType type) {
    switch (type) {
      case AppThemeType.cutePenguinDark:
        return '🐧';
      case AppThemeType.cutePenguinLight:
        return '🌸';
      case AppThemeType.classicDark:
        return '🌙';
      case AppThemeType.classicLight:
        return '☀️';
    }
  }
}

/// Seamless, zero-flicker slide page transition.
/// The entering route slides smoothly in from the right, while the underlying
/// page (e.g. HomeScreen) remains 100% stationary and solid with no parallax,
/// dimming, zoom, or blink when returning.
class SlideOverPageTransitionsBuilder extends PageTransitionsBuilder {
  const SlideOverPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );

    return SlideTransition(
      position: Tween<Offset>(
        begin: const Offset(1.0, 0.0),
        end: Offset.zero,
      ).animate(curved),
      child: child,
    );
  }
}
