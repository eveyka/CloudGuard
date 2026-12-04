import 'package:flutter/material.dart';

/// ─────────────────────────────────────────────────────────────────────────────
/// HIGH-PERFORMANCE SHIMMER / SKELETON LOADER SYSTEM FOR CLOUDGUARD
/// ─────────────────────────────────────────────────────────────────────────────

/// Core Shimmer Container providing synchronized sweeping gradient animation
class ShimmerLoading extends StatefulWidget {
  final Widget child;
  final bool isLoading;
  final Color? baseColor;
  final Color? highlightColor;
  final Duration duration;

  const ShimmerLoading({
    super.key,
    required this.child,
    this.isLoading = true,
    this.baseColor,
    this.highlightColor,
    this.duration = const Duration(milliseconds: 1400),
  });

  @override
  State<ShimmerLoading> createState() => _ShimmerLoadingState();
}

class _ShimmerLoadingState extends State<ShimmerLoading>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isLoading) return widget.child;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final defaultBase = isDark
        ? const Color(0xFF1E293B) // Slate-800
        : const Color(0xFFE2E8F0); // Slate-200
    final defaultHighlight = isDark
        ? const Color(0xFF334155) // Slate-700
        : const Color(0xFFF8FAFC); // Slate-50

    final baseColor = widget.baseColor ?? defaultBase;
    final highlightColor = widget.highlightColor ?? defaultHighlight;

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (bounds) {
            return LinearGradient(
              begin: const Alignment(-1.0, -0.3),
              end: const Alignment(1.0, 0.3),
              stops: const [0.0, 0.35, 0.5, 0.65, 1.0],
              colors: [
                baseColor,
                baseColor,
                highlightColor,
                baseColor,
                baseColor,
              ],
              transform: _SlidingGradientTransform(slidePercent: _controller.value),
            ).createShader(bounds);
          },
          child: widget.child,
        );
      },
    );
  }
}

class _SlidingGradientTransform extends GradientTransform {
  final double slidePercent;
  const _SlidingGradientTransform({required this.slidePercent});

  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) {
    return Matrix4.translationValues(bounds.width * (slidePercent * 2 - 1), 0.0, 0.0);
  }
}

/// ─────────────────────────────────────────────────────────────────────────────
/// ATOMIC SKELETON PRIMITIVES
/// ─────────────────────────────────────────────────────────────────────────────

/// Generic rounded rectangle skeleton block
class SkeletonBox extends StatelessWidget {
  final double? width;
  final double? height;
  final double borderRadius;
  final BoxShape shape;
  final EdgeInsetsGeometry? margin;

  const SkeletonBox({
    super.key,
    this.width,
    this.height,
    this.borderRadius = 12.0,
    this.shape = BoxShape.rectangle,
    this.margin,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0);

    return Container(
      width: width,
      height: height,
      margin: margin,
      decoration: BoxDecoration(
        color: color,
        shape: shape,
        borderRadius: shape == BoxShape.circle ? null : BorderRadius.circular(borderRadius),
      ),
    );
  }
}

/// Circular avatar / button skeleton
class SkeletonCircle extends StatelessWidget {
  final double size;
  final EdgeInsetsGeometry? margin;

  const SkeletonCircle({super.key, this.size = 40.0, this.margin});

  @override
  Widget build(BuildContext context) {
    return SkeletonBox(
      width: size,
      height: size,
      shape: BoxShape.circle,
      margin: margin,
    );
  }
}

/// Text line skeleton
class SkeletonLine extends StatelessWidget {
  final double? width;
  final double height;
  final double borderRadius;
  final EdgeInsetsGeometry? margin;

  const SkeletonLine({
    super.key,
    this.width,
    this.height = 14.0,
    this.borderRadius = 6.0,
    this.margin,
  });

  @override
  Widget build(BuildContext context) {
    return SkeletonBox(
      width: width,
      height: height,
      borderRadius: borderRadius,
      margin: margin,
    );
  }
}

/// ─────────────────────────────────────────────────────────────────────────────
/// FULL-FEATURED SCREEN SKELETON VIEW COMPONENTS
/// ─────────────────────────────────────────────────────────────────────────────

/// 0. Structured Category Grid Skeleton (matches HomeScreen 2x2 category cards)
class SkeletonCategoriesGrid extends StatelessWidget {
  final int itemCount;

  const SkeletonCategoriesGrid({super.key, this.itemCount = 4});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: GridView.builder(
        physics: const NeverScrollableScrollPhysics(),
        shrinkWrap: true,
        padding: EdgeInsets.zero,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: 1.45,
        ),
        itemCount: itemCount,
        itemBuilder: (context, index) {
          return Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Theme.of(context).cardColor,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: (isDark ? Colors.white : Colors.black87).withValues(alpha: 0.06),
              ),
            ),
            child: ShimmerLoading(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: const [
                      SkeletonBox(width: 40, height: 40, borderRadius: 12),
                      SkeletonLine(width: 34, height: 18, borderRadius: 9),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: const [
                      SkeletonLine(width: 88, height: 14, borderRadius: 6),
                      SizedBox(height: 6),
                      SkeletonLine(width: 56, height: 10, borderRadius: 5),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// 1. Home Screen Skeleton Loading View
class SkeletonHomeView extends StatelessWidget {
  const SkeletonHomeView({super.key});

  @override
  Widget build(BuildContext context) {
    return ShimmerLoading(
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 80),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Storage banner card
            const SkeletonBox(
              width: double.infinity,
              height: 140,
              borderRadius: 22,
            ),
            const SizedBox(height: 20),

            // 4 Category Cards (2x2 Grid)
            Row(
              children: const [
                Expanded(child: SkeletonBox(height: 110, borderRadius: 18)),
                SizedBox(width: 12),
                Expanded(child: SkeletonBox(height: 110, borderRadius: 18)),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: const [
                Expanded(child: SkeletonBox(height: 110, borderRadius: 18)),
                SizedBox(width: 12),
                Expanded(child: SkeletonBox(height: 110, borderRadius: 18)),
              ],
            ),
            const SizedBox(height: 24),

            // Section Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: const [
                SkeletonLine(width: 120, height: 18, borderRadius: 8),
                SkeletonLine(width: 60, height: 14, borderRadius: 6),
              ],
            ),
            const SizedBox(height: 14),

            // Recent Files List
            ...List.generate(
              4,
              (index) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  children: const [
                    SkeletonBox(width: 52, height: 52, borderRadius: 14),
                    SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SkeletonLine(width: 150, height: 14),
                          SizedBox(height: 6),
                          SkeletonLine(width: 90, height: 11),
                        ],
                      ),
                    ),
                    SkeletonCircle(size: 28),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 2. Grid Files Skeleton Loading
class SkeletonFilesGrid extends StatelessWidget {
  final int itemCount;
  final int crossAxisCount;

  const SkeletonFilesGrid({
    super.key,
    this.itemCount = 8,
    this.crossAxisCount = 2,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GridView.builder(
      physics: const NeverScrollableScrollPhysics(),
      shrinkWrap: true,
      padding: const EdgeInsets.all(16),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: crossAxisCount,
        crossAxisSpacing: 14,
        mainAxisSpacing: 14,
        childAspectRatio: 0.85,
      ),
      itemCount: itemCount,
      itemBuilder: (context, index) {
        return Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            color: Theme.of(context).cardColor,
            border: Border.all(
              color: (isDark ? Colors.white : Colors.black87).withValues(alpha: 0.06),
            ),
          ),
          padding: const EdgeInsets.all(10),
          child: ShimmerLoading(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                Expanded(
                  child: SkeletonBox(
                    width: double.infinity,
                    borderRadius: 14,
                  ),
                ),
                SizedBox(height: 10),
                SkeletonLine(width: 90, height: 13),
                SizedBox(height: 5),
                SkeletonLine(width: 50, height: 10),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// 3. List Files Skeleton Loading
class SkeletonFilesList extends StatelessWidget {
  final int itemCount;
  final EdgeInsetsGeometry padding;

  const SkeletonFilesList({
    super.key,
    this.itemCount = 7,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ListView.separated(
      physics: const NeverScrollableScrollPhysics(),
      shrinkWrap: true,
      padding: padding,
      itemCount: itemCount,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        return Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            color: Theme.of(context).cardColor,
            border: Border.all(
              color: (isDark ? Colors.white : Colors.black87).withValues(alpha: 0.06),
            ),
          ),
          child: ShimmerLoading(
            child: Row(
              children: const [
                SkeletonBox(width: 48, height: 48, borderRadius: 12),
                SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SkeletonLine(width: 160, height: 14),
                      SizedBox(height: 6),
                      SkeletonLine(width: 95, height: 11),
                    ],
                  ),
                ),
                SkeletonCircle(size: 24),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// 4. Notes Skeleton Loading View
class SkeletonNotesView extends StatelessWidget {
  final int itemCount;

  const SkeletonNotesView({super.key, this.itemCount = 6});

  @override
  Widget build(BuildContext context) {
    return ShimmerLoading(
      child: ListView.separated(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        itemCount: itemCount,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          final isLong = index % 2 == 0;
          return Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              color: Theme.of(context).cardColor,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: const [
                    SkeletonLine(width: 140, height: 16, borderRadius: 6),
                    SkeletonBox(width: 50, height: 20, borderRadius: 8),
                  ],
                ),
                const SizedBox(height: 10),
                SkeletonLine(width: double.infinity, height: 12),
                const SizedBox(height: 6),
                if (isLong) ...[
                  SkeletonLine(width: double.infinity, height: 12),
                  const SizedBox(height: 6),
                ],
                SkeletonLine(width: 180, height: 12),
                const SizedBox(height: 12),
                Row(
                  children: const [
                    SkeletonBox(width: 45, height: 16, borderRadius: 6),
                    SizedBox(width: 8),
                    SkeletonBox(width: 55, height: 16, borderRadius: 6),
                    Spacer(),
                    SkeletonLine(width: 60, height: 10),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// 5. Notifications Skeleton Loading View
class SkeletonNotificationsView extends StatelessWidget {
  final int itemCount;

  const SkeletonNotificationsView({super.key, this.itemCount = 6});

  @override
  Widget build(BuildContext context) {
    return ShimmerLoading(
      child: ListView.separated(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        itemCount: itemCount,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          return Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              color: Theme.of(context).cardColor,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                SkeletonCircle(size: 42),
                SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SkeletonLine(width: 130, height: 14),
                      SizedBox(height: 6),
                      SkeletonLine(width: double.infinity, height: 11),
                      SizedBox(height: 6),
                      SkeletonLine(width: 70, height: 9),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// 6. Passwords List Skeleton Loading View
class SkeletonPasswordsView extends StatelessWidget {
  final int itemCount;

  const SkeletonPasswordsView({super.key, this.itemCount = 6});

  @override
  Widget build(BuildContext context) {
    return ShimmerLoading(
      child: ListView.separated(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        itemCount: itemCount,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          return Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              color: Theme.of(context).cardColor,
            ),
            child: Row(
              children: const [
                SkeletonBox(width: 44, height: 44, borderRadius: 12),
                SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SkeletonLine(width: 110, height: 14),
                      SizedBox(height: 6),
                      SkeletonLine(width: 150, height: 11),
                    ],
                  ),
                ),
                SkeletonCircle(size: 32),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// 7. Dynamic Shimmer Placeholder for Images (Grid, Thumbnails, Banners)
class ShimmerImagePlaceholder extends StatelessWidget {
  final double? width;
  final double? height;
  final double borderRadius;
  final IconData? icon;
  final BoxFit fit;

  const ShimmerImagePlaceholder({
    super.key,
    this.width,
    this.height,
    this.borderRadius = 12.0,
    this.icon,
    this.fit = BoxFit.cover,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ShimmerLoading(
      child: Container(
        width: width ?? double.infinity,
        height: height ?? double.infinity,
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
          borderRadius: BorderRadius.circular(borderRadius),
        ),
        child: icon != null
            ? Center(
                child: Icon(
                  icon,
                  size: 30,
                  color: isDark ? Colors.white12 : Colors.black12,
                ),
              )
            : null,
      ),
    );
  }
}

/// 8. Dynamic Shimmer Placeholder for Video Cards & Players
class ShimmerVideoPlaceholder extends StatelessWidget {
  final double? width;
  final double? height;
  final double borderRadius;

  const ShimmerVideoPlaceholder({
    super.key,
    this.width,
    this.height,
    this.borderRadius = 16.0,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ShimmerLoading(
      child: Container(
        width: width ?? double.infinity,
        height: height ?? double.infinity,
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
          borderRadius: BorderRadius.circular(borderRadius),
        ),
        child: Center(
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: isDark ? Colors.white10 : Colors.black12,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.play_arrow_rounded,
              size: 28,
              color: isDark ? Colors.white30 : Colors.black26,
            ),
          ),
        ),
      ),
    );
  }
}

