import 'package:flutter/material.dart';
import 'package:personalcloud/widgets/scale_tap.dart';
import '../models/category_model.dart';

// ─── Icon mapping ─────────────────────────────────────────────────────────────
IconData _resolvedIcon(CategoryType type, String title) {
  switch (type) {
    case CategoryType.image:
      return Icons.image_rounded;
    case CategoryType.video:
      return Icons.play_arrow_rounded;
    case CategoryType.music:
      return Icons.music_note_rounded;
    case CategoryType.contact:
      return Icons.people_rounded;
    case CategoryType.password:
      return Icons.shield_rounded;
    case CategoryType.document:
      if (title.toLowerCase() == 'cards') return Icons.credit_card_rounded;
      return Icons.folder_rounded;
  }
}

// ─── Per-type colour palette ──────────────────────────────────────────────────
_CategoryPalette _palette(CategoryType type, String title) {
  switch (type) {
    case CategoryType.image:
      return const _CategoryPalette(
        gradA: Color(0xFF38BDF8),
        gradB: Color(0xFF0284C7),
        glow:  Color(0xFF0EA5E9),
        icon:  Colors.white,
      );
    case CategoryType.video:
      return const _CategoryPalette(
        gradA: Color(0xFFA78BFA),
        gradB: Color(0xFF6D28D9),
        glow:  Color(0xFF7C3AED),
        icon:  Colors.white,
      );
    case CategoryType.music:
      return const _CategoryPalette(
        gradA: Color(0xFFF472B6),
        gradB: Color(0xFFDB2777),
        glow:  Color(0xFFEC4899),
        icon:  Colors.white,
      );
    case CategoryType.contact:
      return const _CategoryPalette(
        gradA: Color(0xFF34D399),
        gradB: Color(0xFF059669),
        glow:  Color(0xFF10B981),
        icon:  Colors.white,
      );
    case CategoryType.password:
      return const _CategoryPalette(
        gradA: Color(0xFFFBBF24),
        gradB: Color(0xFFD97706),
        glow:  Color(0xFFF59E0B),
        icon:  Colors.white,
      );
    case CategoryType.document:
      if (title.toLowerCase() == 'cards') {
        return const _CategoryPalette(
          gradA: Color(0xFFFB923C),
          gradB: Color(0xFFEA580C),
          glow:  Color(0xFFF97316),
          icon:  Colors.white,
        );
      }
      return const _CategoryPalette(
        gradA: Color(0xFF22D3EE),
        gradB: Color(0xFF0891B2),
        glow:  Color(0xFF06B6D4),
        icon:  Colors.white,
      );
  }
}

class _CategoryPalette {
  final Color gradA, gradB, glow, icon;
  const _CategoryPalette({
    required this.gradA,
    required this.gradB,
    required this.glow,
    required this.icon,
  });
}

// ─── Widget ───────────────────────────────────────────────────────────────────
class CategoryCard extends StatelessWidget {
  final CategoryType type;
  final String title;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final String? subtitle;
  final bool hasHiddenFolder;
  final int? count;

  const CategoryCard({
    super.key,
    required this.type,
    required this.title,
    required this.icon,
    required this.color,
    required this.onTap,
    this.onLongPress,
    this.subtitle,
    this.hasHiddenFolder = false,
    this.count,
  });

  String _formatNumber(int n) {
    if (n < 1000) return n.toString();
    final s = n.toString();
    final buf = StringBuffer();
    for (int i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
      buf.write(s[i]);
    }
    return buf.toString();
  }

  @override
  Widget build(BuildContext context) {
    final isDark   = Theme.of(context).brightness == Brightness.dark;
    final p        = _palette(type, title);
    final iconData = _resolvedIcon(type, title);
    final countText = count != null
        ? '${_formatNumber(count!)} items'
        : (subtitle ?? '0 items');

    double progressValue = 0.05;
    if (count != null && count! > 0) {
      progressValue = (count! / 50.0).clamp(0.15, 1.0);
    }

    return ScaleTap(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF0C1020) : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isDark ? Colors.white.withValues(alpha: 0.04) : Colors.black.withValues(alpha: 0.06),
            width: 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.06),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            // Left: Icon Box with gradient background
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                gradient: LinearGradient(
                  colors: [p.gradA, p.gradB],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                boxShadow: [
                  BoxShadow(
                    color: p.glow.withValues(alpha: 0.2),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Icon(
                iconData,
                size: 22,
                color: Colors.white,
              ),
            ),
            const SizedBox(width: 12),

            // Middle: Text details
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    countText,
                    style: TextStyle(
                      fontSize: 11,
                      color: isDark ? Colors.white60 : Colors.black54,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 6),
                  // Progress line
                  SizedBox(
                    width: 32,
                    height: 2.5,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(2),
                      child: LinearProgressIndicator(
                        value: progressValue,
                        backgroundColor: isDark ? Colors.white12 : Colors.black12,
                        valueColor: AlwaysStoppedAnimation<Color>(p.glow),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),

            // Right: Chevron arrow circle button
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isDark ? Colors.white.withValues(alpha: 0.04) : Colors.black.withValues(alpha: 0.04),
              ),
              child: Icon(
                Icons.chevron_right_rounded,
                size: 14,
                color: isDark ? Colors.white38 : Colors.black38,
              ),
            ),
          ],
        ),
      ),
    );
  }
}