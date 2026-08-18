import 'package:flutter/material.dart';
import 'package:personalcloud/utils/app_theme.dart';
import 'package:personalcloud/widgets/scale_tap.dart';

class ThemeAppearanceScreen extends StatefulWidget {
  const ThemeAppearanceScreen({super.key});

  @override
  State<ThemeAppearanceScreen> createState() => _ThemeAppearanceScreenState();
}

class _ThemeAppearanceScreenState extends State<ThemeAppearanceScreen> {
  final List<Map<String, dynamic>> _themeList = [
    {
      'type': AppThemeType.systemCute,
      'title': 'Match System (Cute)',
      'subtitle': 'Auto follows your phone Light / Dark theme',
      'icon': '✨',
      'colors': [
        AppTheme.sunshineYellow,
        AppTheme.cuteBlossomPink,
        AppTheme.cuteCreamBg,
      ],
      'badge': 'AUTO • DEFAULT',
      'badgeColor': AppTheme.sunshineYellow,
      'description': 'Automatically matches your phone system theme while keeping the lovely cute penguin style.',
    },
    {
      'type': AppThemeType.cutePenguinDark,
      'title': 'Cute Penguin Dark',
      'subtitle': 'Warm Yellow & Blossom Pink on Charcoal Dark',
      'icon': '🐧',
      'colors': [
        AppTheme.sunshineYellow,
        AppTheme.cuteBlossomPink,
        AppTheme.penguinCharcoal,
      ],
      'badge': 'CUTE DARK',
      'badgeColor': AppTheme.sunshineYellow,
      'description': 'Dark aesthetic featuring our signature yellow & pink palette, designed for eye comfort at night.',
    },
    {
      'type': AppThemeType.cutePenguinLight,
      'title': 'Cute Penguin Light',
      'subtitle': 'Sunshine Yellow & Blossom Pink on Soft Cream',
      'icon': '🌸',
      'colors': [
        AppTheme.sunshineYellow,
        AppTheme.cuteBlossomPink,
        AppTheme.cuteCreamBg,
      ],
      'badge': 'CUTE LIGHT',
      'badgeColor': AppTheme.cuteBlossomPink,
      'description': 'Bright and cheerful cream-white theme with warm pastel penguin highlights.',
    },
    {
      'type': AppThemeType.classicDark,
      'title': 'Cyber Dark',
      'subtitle': 'Deep Navy & Cyber Blue OLED Dark',
      'icon': '🌙',
      'colors': [
        const Color(0xFF007DFF),
        const Color(0xFF0055FF),
        const Color(0xFF020813),
      ],
      'badge': 'OLED DARK',
      'badgeColor': const Color(0xFF007DFF),
      'description': 'High-tech deep navy blue with luminous cyber accents for maximum contrast.',
    },
    {
      'type': AppThemeType.classicLight,
      'title': 'Classic Light',
      'subtitle': 'Clean Blue & Modern Light Minimalist',
      'icon': '☀️',
      'colors': [
        const Color(0xFF2196F3),
        const Color(0xFF1976D2),
        const Color(0xFFF5F7FA),
      ],
      'badge': 'CLEAN LIGHT',
      'badgeColor': const Color(0xFF2196F3),
      'description': 'Crisp, modern cloud-blue minimalist palette with clean white surfaces.',
    },
  ];

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final currentTheme = AppTheme.themeNotifier.value;
    final primaryColor = Theme.of(context).colorScheme.primary;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            color: isDark ? Colors.white : Colors.black87,
            size: 20,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Theme & Appearance',
          style: TextStyle(
            color: isDark ? Colors.white : Colors.black87,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 40),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ─── Header Info Card ───────────────────────────────────────────
            _buildCurrentThemeHeader(currentTheme, isDark),

            const SizedBox(height: 24),

            // ─── Section Title ──────────────────────────────────────────────
            Row(
              children: [
                Icon(
                  Icons.palette_rounded,
                  color: primaryColor,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Text(
                  'Select Theme',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // ─── Theme Cards ────────────────────────────────────────────────
            ..._themeList.map((t) {
              final type = t['type'] as AppThemeType;
              final isSelected = currentTheme == type;
              return _buildThemeCard(t, isSelected, isDark);
            }),

            const SizedBox(height: 24),

            // ─── Live Preview Playground Card ───────────────────────────────
            _buildLivePreviewCard(currentTheme, isDark),
          ],
        ),
      ),
    );
  }

  // ─── Current Theme Header ─────────────────────────────────────────────────
  Widget _buildCurrentThemeHeader(AppThemeType currentTheme, bool isDark) {
    final primaryColor = Theme.of(context).colorScheme.primary;
    final secondaryColor = Theme.of(context).colorScheme.secondary;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: primaryColor.withValues(alpha: 0.25),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: primaryColor.withValues(alpha: 0.08),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [primaryColor, secondaryColor],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: primaryColor.withValues(alpha: 0.35),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            alignment: Alignment.center,
            child: Text(
              AppTheme.getThemeIcon(currentTheme),
              style: const TextStyle(fontSize: 26),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'ACTIVE THEME',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.1,
                        color: primaryColor,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: primaryColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  AppTheme.getThemeTitle(currentTheme),
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  AppTheme.getThemeSubtitle(currentTheme),
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? Colors.white60 : Colors.black54,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ─── Theme Card ───────────────────────────────────────────────────────────
  Widget _buildThemeCard(
    Map<String, dynamic> themeData,
    bool isSelected,
    bool isDark,
  ) {
    final type = themeData['type'] as AppThemeType;
    final colors = themeData['colors'] as List<Color>;
    final badge = themeData['badge'] as String?;
    final badgeColor = themeData['badgeColor'] as Color;
    final primaryColor = Theme.of(context).colorScheme.primary;

    return ScaleTap(
      onTap: () async {
        if (!isSelected) {
          await AppTheme.setTheme(type);
          if (mounted) setState(() {});
        }
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected
                ? primaryColor
                : (isDark ? Colors.white10 : Colors.black12),
            width: isSelected ? 2 : 1,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: primaryColor.withValues(alpha: 0.16),
                    blurRadius: 16,
                    offset: const Offset(0, 4),
                  ),
                ]
              : [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.03),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
        ),
        child: Row(
          children: [
            // Icon Avatar
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: colors[0].withValues(alpha: 0.18),
                shape: BoxShape.circle,
                border: Border.all(
                  color: colors[0].withValues(alpha: 0.4),
                  width: 1.2,
                ),
              ),
              alignment: Alignment.center,
              child: Text(
                themeData['icon'] as String,
                style: const TextStyle(fontSize: 20),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          themeData['title'] as String,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (badge != null) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: badgeColor.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            badge,
                            style: TextStyle(
                              fontSize: 8.5,
                              fontWeight: FontWeight.bold,
                              color: badgeColor,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      ...colors.map((c) => Container(
                            width: 12,
                            height: 12,
                            margin: const EdgeInsets.only(right: 5),
                            decoration: BoxDecoration(
                              color: c,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: isDark ? Colors.white24 : Colors.black26,
                                width: 0.8,
                              ),
                            ),
                          )),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          themeData['subtitle'] as String,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: isDark ? Colors.white54 : Colors.black45,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            // Radio Selection Indicator
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isSelected ? primaryColor : Colors.transparent,
                border: Border.all(
                  color: isSelected
                      ? primaryColor
                      : (isDark ? Colors.white30 : Colors.black26),
                  width: 2,
                ),
              ),
              child: isSelected
                  ? Icon(
                      Icons.check,
                      color: isDark && AppTheme.isCuteTheme(type)
                          ? const Color(0xFF13151B)
                          : Colors.white,
                      size: 13,
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }

  // ─── Live Preview Playground Card ─────────────────────────────────────────
  Widget _buildLivePreviewCard(AppThemeType currentTheme, bool isDark) {
    final primaryColor = Theme.of(context).colorScheme.primary;
    final secondaryColor = Theme.of(context).colorScheme.secondary;
    final isCute = AppTheme.isCuteTheme(currentTheme);
    final buttonTextColor =
        isDark && isCute ? const Color(0xFF13151B) : Colors.white;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: isDark ? Colors.white.withValues(alpha: 0.05) : Colors.black.withValues(alpha: 0.05),
          width: 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.remove_red_eye_rounded, color: primaryColor, size: 20),
              const SizedBox(width: 8),
              Text(
                'Live Element Preview',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          // Sample Button Preview
          Row(
            children: [
              Expanded(
                child: Container(
                  height: 44,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [primaryColor, secondaryColor],
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    'Primary Button',
                    style: TextStyle(
                      color: buttonTextColor,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Container(
                  height: 44,
                  decoration: BoxDecoration(
                    color: primaryColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: primaryColor.withValues(alpha: 0.35)),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    'Outlined Action',
                    style: TextStyle(
                      color: primaryColor,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Sample Switch & Chip
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: primaryColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.shield_rounded, size: 14, color: primaryColor),
                    const SizedBox(width: 6),
                    Text(
                      'Protected Cloud',
                      style: TextStyle(
                        color: primaryColor,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                value: true,
                onChanged: (_) {},
                activeThumbColor: primaryColor,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
