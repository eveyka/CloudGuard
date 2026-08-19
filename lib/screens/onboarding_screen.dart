import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:personalcloud/main.dart';

class OnboardingScreen extends StatefulWidget {
  final VoidCallback onComplete;
  const OnboardingScreen({super.key, required this.onComplete});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _currentPage = 0;
  bool _isNavigating = false;

  final List<_OnboardSlide> _slides = const [
    _OnboardSlide(
      badge: 'Zero-Knowledge E2EE',
      badgeColor: Color(0xFF10B981),
      icon: Icons.enhanced_encryption_rounded,
      title: 'Zero-Knowledge E2EE Vault',
      subtitle: 'Client-Side AES-256 Encryption',
      description:
          'Every photo, video, card, and document is encrypted on your device with AES-256 before upload. Zero server access—your data is 100% private to you.',
      glowColor: const Color(0xFF059669),
      gradientColors: const [Color(0xFF081F17), Color(0xFF0F3628), Color(0xFF05120D)],
      features: [
        'Zero-Knowledge End-to-End Encryption (E2EE)',
        'Encrypted on phone before upload to R2 cloud',
        'No one—not even servers or admins—can see files',
      ],
    ),
    _OnboardSlide(
      badge: '12-Word Recovery Key',
      badgeColor: Color(0xFF6366F1),
      icon: Icons.key_rounded,
      title: 'Your Private Cryptographic Key',
      subtitle: 'Hardware Keystore & Backup Phrase',
      description:
          'Your master key stays securely in your device Hardware Keystore. Generate and backup your 12-word recovery phrase to restore your vault anytime.',
      glowColor: Color(0xFF4F46E5),
      gradientColors: [Color(0xFF140D2B), Color(0xFF22164A), Color(0xFF0C071C)],
      features: [
        'Master key derived with PBKDF2 & SHA-256',
        '12-Word Mnemonic backup for new devices',
        'Hardware Keystore level protection',
      ],
    ),
    _OnboardSlide(
      badge: 'Maximum Privacy',
      badgeColor: Color(0xFFF43F5E),
      icon: Icons.shield_rounded,
      title: 'Hidden Folder & App Lock',
      subtitle: 'Secret Vault Protected by PIN',
      description:
          'Long-press any folder to open its secret PIN-protected Hidden Vault. Keep your sensitive files completely invisible and encrypted.',
      glowColor: Color(0xFFBE123C),
      gradientColors: [Color(0xFF240B13), Color(0xFF3B101F), Color(0xFF14050A)],
      features: [
        'Stealth Hidden Folder with custom PIN',
        'Biometric fingerprint & system lock',
        'Automatic E2EE encryption for all media',
      ],
    ),
    _OnboardSlide(
      badge: 'High-Speed Cloud',
      badgeColor: Color(0xFF38BDF8),
      icon: Icons.cloud_done_rounded,
      title: 'Welcome to CloudGuard',
      subtitle: 'Ultra-Fast, Secure & Private',
      description:
          'Experience smooth streaming, full-resolution backups, and instant search in your personal Zero-Knowledge encrypted cloud vault.',
      glowColor: Color(0xFF0284C7),
      gradientColors: [Color(0xFF081326), Color(0xFF0C213D), Color(0xFF060D1A)],
      features: [
        'Zero-Knowledge End-to-End Encryption (E2EE)',
        'Full-resolution photo & video cloud stream',
        '30-day automatic trash bin with R2 purge',
      ],
    ),
  ];

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _completeOnboarding() async {
    if (_isNavigating) return;
    setState(() => _isNavigating = true);

    try {
      HapticFeedback.mediumImpact();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('onboarding_done', true);

      widget.onComplete();

      if (mounted) {
        Navigator.of(context).pushAndRemoveUntil(
          PageRouteBuilder(
            transitionDuration: const Duration(milliseconds: 350),
            pageBuilder: (_, animation, __) => const AuthWrapper(),
            transitionsBuilder: (_, animation, __, child) =>
                FadeTransition(opacity: animation, child: child),
          ),
          (route) => false,
        );
      }
    } catch (_) {
      if (mounted) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const AuthWrapper()),
          (route) => false,
        );
      }
    }
  }

  void _onNextTap() {
    HapticFeedback.lightImpact();
    if (_currentPage < _slides.length - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeOutCubic,
      );
    } else {
      _completeOnboarding();
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentSlide = _slides[_currentPage];
    final isLast = _currentPage == _slides.length - 1;

    return Scaffold(
      backgroundColor: Colors.black,
      body: AnimatedContainer(
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeInOut,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: currentSlide.gradientColors,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              // ── Header Bar ──────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // Brand Badge
                    Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              colors: [
                                currentSlide.badgeColor,
                                currentSlide.glowColor,
                              ],
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: currentSlide.badgeColor.withOpacity(0.35),
                                blurRadius: 10,
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.shield_rounded,
                            color: Colors.white,
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 10),
                        const Text(
                          'CloudGuard',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ],
                    ),

                    // Skip Button
                    if (!isLast)
                      GestureDetector(
                        onTap: _completeOnboarding,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.08),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: Colors.white.withOpacity(0.12),
                            ),
                          ),
                          child: const Text(
                            'Skip',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),

              // ── Page Content ─────────────────────────────────────────
              Expanded(
                child: PageView.builder(
                  controller: _pageController,
                  itemCount: _slides.length,
                  onPageChanged: (index) {
                    setState(() => _currentPage = index);
                  },
                  itemBuilder: (context, index) {
                    return _buildSlideCard(_slides[index]);
                  },
                ),
              ),

              // ── Bottom Navigation & Controls ─────────────────────────
              _buildBottomControls(currentSlide, isLast),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSlideCard(_OnboardSlide slide) {
    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const SizedBox(height: 12),

          // Glowing Center Visual
          Center(
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: 120,
                  height: 120,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: slide.glowColor.withOpacity(0.15),
                  ),
                ),
                Container(
                  width: 90,
                  height: 90,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: slide.glowColor.withOpacity(0.3),
                  ),
                ),
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      colors: [
                        slide.badgeColor,
                        slide.glowColor,
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: slide.badgeColor.withOpacity(0.45),
                        blurRadius: 20,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: Icon(
                    slide.icon,
                    color: Colors.white,
                    size: 34,
                  ),
                ),
              ],
            ),
          )
              .animate(key: ValueKey('glow_${slide.title}'))
          .fadeIn(duration: 350.ms)
          .scale(begin: const Offset(0.85, 0.85), end: const Offset(1, 1), curve: Curves.easeOutBack),

          const SizedBox(height: 24),

          // Category Badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
            decoration: BoxDecoration(
              color: slide.badgeColor.withOpacity(0.15),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: slide.badgeColor.withOpacity(0.35)),
            ),
            child: Text(
              slide.badge.toUpperCase(),
              style: TextStyle(
                color: slide.badgeColor,
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
              ),
            ),
          )
              .animate(key: ValueKey('badge_${slide.title}'))
              .fadeIn(duration: 300.ms)
              .slideY(begin: 0.15, end: 0),

          const SizedBox(height: 14),

          // Title
          Text(
            slide.title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 24,
              fontWeight: FontWeight.w800,
              height: 1.25,
              letterSpacing: -0.2,
            ),
          )
              .animate(key: ValueKey('title_${slide.title}'))
              .fadeIn(duration: 350.ms, delay: 50.ms)
              .slideY(begin: 0.15, end: 0),

          const SizedBox(height: 6),

          // Subtitle
          Text(
            slide.subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: slide.badgeColor,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          )
              .animate(key: ValueKey('subtitle_${slide.title}'))
              .fadeIn(duration: 350.ms, delay: 100.ms)
              .slideY(begin: 0.15, end: 0),

          const SizedBox(height: 14),

          // Description
          Text(
            slide.description,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white.withOpacity(0.72),
              fontSize: 13.5,
              height: 1.5,
            ),
          )
              .animate(key: ValueKey('desc_${slide.title}'))
              .fadeIn(duration: 350.ms, delay: 150.ms)
              .slideY(begin: 0.15, end: 0),

          const SizedBox(height: 20),

          // Feature Highlights Card
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.05),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white.withOpacity(0.08)),
            ),
            child: Column(
              children: slide.features.map((feat) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: slide.badgeColor.withOpacity(0.2),
                        ),
                        child: Icon(
                          Icons.check_rounded,
                          color: slide.badgeColor,
                          size: 14,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          feat,
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.85),
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          )
              .animate(key: ValueKey('card_${slide.title}'))
              .fadeIn(duration: 400.ms, delay: 200.ms)
              .slideY(begin: 0.12, end: 0),

          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildBottomControls(_OnboardSlide slide, bool isLast) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(26, 10, 26, 22),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Expanding Pill Page Indicators
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(_slides.length, (i) {
              final isActive = i == _currentPage;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeInOut,
                margin: const EdgeInsets.symmetric(horizontal: 4),
                width: isActive ? 28 : 8,
                height: 7,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(6),
                  color: isActive
                      ? slide.badgeColor
                      : Colors.white.withOpacity(0.2),
                  boxShadow: isActive
                      ? [
                          BoxShadow(
                            color: slide.badgeColor.withOpacity(0.5),
                            blurRadius: 8,
                          ),
                        ]
                      : null,
                ),
              );
            }),
          ),

          const SizedBox(height: 20),

          // Primary Action Button (Next / Get Started)
          GestureDetector(
            onTap: _onNextTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              width: double.infinity,
              height: 54,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [slide.badgeColor, slide.glowColor],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: slide.badgeColor.withOpacity(0.4),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      isLast ? 'Get Started' : 'Next',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.3,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(
                      isLast
                          ? Icons.arrow_forward_rounded
                          : Icons.chevron_right_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OnboardSlide {
  final String badge;
  final Color badgeColor;
  final IconData icon;
  final String title;
  final String subtitle;
  final String description;
  final Color glowColor;
  final List<Color> gradientColors;
  final List<String> features;

  const _OnboardSlide({
    required this.badge,
    required this.badgeColor,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.description,
    required this.glowColor,
    required this.gradientColors,
    required this.features,
  });
}
