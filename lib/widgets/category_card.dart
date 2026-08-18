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
    if (n < 1000000) {
      final double k = n / 1000.0;
      final str = k.toStringAsFixed(k < 10 ? 1 : (k < 100 && n % 1000 != 0 ? 1 : 0));
      return '${str.replaceAll(RegExp(r'\.0$'), '')}k';
    }
    final double m = n / 1000000.0;
    final str = m.toStringAsFixed(1);
    return '${str.replaceAll(RegExp(r'\.0$'), '')}M';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final p = _palette(type, title);
    final iconData = _resolvedIcon(type, title);
    final countText = count != null
        ? (count == 1 ? '1 item' : '${_formatNumber(count!)} items')
        : (subtitle != null && subtitle!.isNotEmpty ? subtitle! : '0 items');

    return ScaleTap(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1C1F28) : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.07)
                : const Color(0xFFE2E8F0),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: isDark
                  ? Colors.black.withValues(alpha: 0.35)
                  : const Color(0x0A0F172A),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          children: [
            // Left: Icon Box with vibrant gradient background
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(13),
                gradient: LinearGradient(
                  colors: [p.gradA, p.gradB],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                boxShadow: [
                  BoxShadow(
                    color: p.glow.withValues(alpha: isDark ? 0.30 : 0.22),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Icon(
                iconData,
                size: 21,
                color: Colors.white,
              ),
            ),
            const SizedBox(width: 9),

            // Middle: Text details
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                      letterSpacing: -0.2,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 3),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: p.glow.withValues(alpha: isDark ? 0.16 : 0.12),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      countText,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                        color: isDark ? p.glow : p.gradB,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}