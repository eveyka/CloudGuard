import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AppThemeType {
  systemCute,
  cutePenguinDark,
  cutePenguinLight,
  classicDark,
  classicLight,
}

class AppTheme {
  static const String _prefKey = 'app_theme_type';
  static final ValueNotifier<AppThemeType> themeNotifier =
      ValueNotifier<AppThemeType>(AppThemeType.systemCute);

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
  static const Color cuteCreamBg = Color(0xFFF8FAFC);        // Crisp Modern Slate Light BG
  static const Color cuteCreamCard = Color(0xFFFFFFFF);      // Pure Crisp White Card
  static const Color cuteCreamAccent = Color(0xFFF1F5F9);    // Crisp Light Slate Accent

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
        orElse: () => AppThemeType.systemCute,
      );
      themeNotifier.value = match;
    } else {
      // Check legacy is_dark_mode if previously saved
      final isDark = prefs.getBool('is_dark_mode');
      if (isDark != null) {
        themeNotifier.value =
            isDark ? AppThemeType.cutePenguinDark : AppThemeType.cutePenguinLight;
      } else {
        // Default is Match Phone System with Cute aesthetic
        themeNotifier.value = AppThemeType.systemCute;
      }
    }
    updateSystemOverlay(themeNotifier.value);
  }

  static Future<void> setTheme(AppThemeType type) async {
    themeNotifier.value = type;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKey, type.name);
    // Maintain backwards compatibility with is_dark_mode flag
    if (type == AppThemeType.systemCute) {
      await prefs.remove('is_dark_mode');
    } else {
      final isDark = (type == AppThemeType.cutePenguinDark ||
          type == AppThemeType.classicDark);
      await prefs.setBool('is_dark_mode', isDark);
    }
    updateSystemOverlay(type);
  }

  static AppThemeType resolveEffectiveTheme(AppThemeType type, [Brightness? brightness]) {
    if (type == AppThemeType.systemCute) {
      final currentBrightness = brightness ??
          WidgetsBinding.instance.platformDispatcher.platformBrightness;
      return currentBrightness == Brightness.dark
          ? AppThemeType.cutePenguinDark
          : AppThemeType.cutePenguinLight;
    }
    return type;
  }

  static ThemeMode getThemeMode(AppThemeType type) {
    switch (type) {
      case AppThemeType.systemCute:
        return ThemeMode.system;
      case AppThemeType.cutePenguinDark:
      case AppThemeType.classicDark:
        return ThemeMode.dark;
      case AppThemeType.cutePenguinLight:
      case AppThemeType.classicLight:
        return ThemeMode.light;
    }
  }

  static void updateSystemOverlay([AppThemeType? type]) {
    final currentType = type ?? themeNotifier.value;
    final effectiveType = resolveEffectiveTheme(currentType);
    final isDark = isDarkTheme(effectiveType);
    final theme = getThemeData(effectiveType);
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
    if (type == AppThemeType.systemCute) {
      return WidgetsBinding.instance.platformDispatcher.platformBrightness ==
          Brightness.dark;
    }
    return type == AppThemeType.cutePenguinDark ||
        type == AppThemeType.classicDark;
  }

  static bool isCuteTheme(AppThemeType type) {
    return type == AppThemeType.systemCute ||
        type == AppThemeType.cutePenguinDark ||
        type == AppThemeType.cutePenguinLight;
  }

  static Color getPrimaryColor(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final type = themeNotifier.value;
    if (type == AppThemeType.systemCute) {
      return isDark ? sunshineYellow : const Color(0xFFD97706);
    } else if (type == AppThemeType.cutePenguinDark) {
      return sunshineYellow;
    } else if (type == AppThemeType.cutePenguinLight) {
      return const Color(0xFFD97706); // Rich amber gold with high contrast on white
    } else if (type == AppThemeType.classicDark) {
      return const Color(0xFF007DFF);
    } else {
      return const Color(0xFF0284C7);
    }
  }

  static Color getAccentColor(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final type = themeNotifier.value;
    if (type == AppThemeType.systemCute) {
      return isDark ? cuteBlossomPink : const Color(0xFFE11D48);
    } else if (type == AppThemeType.cutePenguinDark) {
      return cuteBlossomPink;
    } else if (type == AppThemeType.cutePenguinLight) {
      return const Color(0xFFE11D48); // Deep vibrant rose for crisp readability
    } else if (type == AppThemeType.classicDark) {
      return const Color(0xFF8A00FF);
    } else {
      return const Color(0xFF7C3AED);
    }
  }

  static Color getSecondaryColor(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final type = themeNotifier.value;
    if (type == AppThemeType.systemCute) {
      return isDark ? cuteBeakOrange : const Color(0xFFEA580C);
    } else if (type == AppThemeType.cutePenguinDark) {
      return cuteBeakOrange;
    } else if (type == AppThemeType.cutePenguinLight) {
      return const Color(0xFFEA580C); // Warm rich tangerine
    } else if (type == AppThemeType.classicDark) {
      return const Color(0xFF0055FF);
    } else {
      return const Color(0xFF1D4ED8);
    }
  }

  // ─── ThemeData Builders ───────────────────────────────────────────────────

  /// Cute Penguin Dark Theme (Warm Yellow + Flower Pink + Soft Slate Charcoal)
  static ThemeData get cutePenguinDarkTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: penguinCharcoal,
      cardColor: penguinCardDark,
      dividerColor: Colors.white.withValues(alpha: 0.06),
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
            color: Colors.white.withValues(alpha: 0.06),
            width: 1.2,
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: sunshineYellow,
          foregroundColor: const Color(0xFF1A1500),
          elevation: 4,
          shadowColor: sunshineYellow.withValues(alpha: 0.4),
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
          side: BorderSide(color: sunshineYellow.withValues(alpha: 0.15)),
        ),
      ),
      iconTheme: const IconThemeData(
        color: Colors.white,
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: SlideOverPageTransitionsBuilder(),
          TargetPlatform.iOS: SlideOverPageTransitionsBuilder(),
        },
      ),
    );
  }

  /// Cute Penguin Light Theme (Sunshine Amber + Clean Crisp White + Blossom Pink)
  static ThemeData get cutePenguinLightTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: const Color(0xFFF8FAFC),
      cardColor: Colors.white,
      dividerColor: const Color(0xFFE2E8F0),
      colorScheme: const ColorScheme.light(
        primary: Color(0xFFD97706),
        secondary: Color(0xFFE11D48),
        tertiary: Color(0xFFEA580C),
        surface: Colors.white,
        onSurface: Color(0xFF0F172A),
        onPrimary: Colors.white,
        error: Color(0xFFEF4444),
      ),
      fontFamily: 'Roboto',
      appBarTheme: const AppBarTheme(
        elevation: 0,
        backgroundColor: Colors.transparent,
        systemOverlayStyle: SystemUiOverlayStyle.dark,
        iconTheme: IconThemeData(color: Color(0xFF0F172A)),
        titleTextStyle: TextStyle(
          color: Color(0xFF0F172A),
          fontSize: 20,
          fontWeight: FontWeight.bold,
          letterSpacing: 0.5,
        ),
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        shadowColor: const Color(0x0A0F172A),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(
            color: Color(0xFFE2E8F0),
            width: 1.2,
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFFD97706),
          foregroundColor: Colors.white,
          elevation: 2,
          shadowColor: const Color(0xFFD97706).withValues(alpha: 0.35),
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
          side: const BorderSide(color: Color(0xFFE2E8F0)),
        ),
      ),
      iconTheme: const IconThemeData(
        color: Color(0xFF0F172A),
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
      scaffoldBackgroundColor: const Color(0xFFF8FAFC),
      cardColor: Colors.white,
      dividerColor: const Color(0xFFE2E8F0),
      colorScheme: const ColorScheme.light(
        primary: Color(0xFF0284C7),
        secondary: Color(0xFF0369A1),
        surface: Colors.white,
        onSurface: Color(0xFF0F172A),
        error: Colors.redAccent,
      ),
      fontFamily: 'Roboto',
      appBarTheme: const AppBarTheme(
        elevation: 0,
        backgroundColor: Colors.transparent,
        systemOverlayStyle: SystemUiOverlayStyle.dark,
        iconTheme: IconThemeData(color: Color(0xFF0F172A)),
        titleTextStyle: TextStyle(
          color: Color(0xFF0F172A),
          fontSize: 20,
          fontWeight: FontWeight.bold,
          letterSpacing: 0.5,
        ),
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        shadowColor: const Color(0x0A0F172A),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(
            color: Color(0xFFE2E8F0),
            width: 1.2,
          ),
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
    final effectiveType = resolveEffectiveTheme(type);
    switch (effectiveType) {
      case AppThemeType.systemCute:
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
      case AppThemeType.systemCute:
        return 'Match System (Cute)';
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
      case AppThemeType.systemCute:
        return 'Auto adapts to your phone Light/Dark theme';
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
      case AppThemeType.systemCute:
        return '✨';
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
/// The entering route slides smoothly in from the right with a subtle fade, while the underlying
/// page recedes slightly without flashing or blank frames.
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

    final secondaryCurved = CurvedAnimation(
      parent: secondaryAnimation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );

    final enteringPage = SlideTransition(
      position: Tween<Offset>(
        begin: const Offset(0.20, 0.0),
        end: Offset.zero,
      ).animate(curved),
      child: FadeTransition(
        opacity: Tween<double>(begin: 0.0, end: 1.0).animate(curved),
        child: child,
      ),
    );

    return SlideTransition(
      position: Tween<Offset>(
        begin: Offset.zero,
        end: const Offset(-0.06, 0.0),
      ).animate(secondaryCurved),
      child: enteringPage,
    );
  }
}
