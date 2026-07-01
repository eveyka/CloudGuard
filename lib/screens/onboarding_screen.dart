import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_animate/flutter_animate.dart';

class OnboardingScreen extends StatefulWidget {
  final VoidCallback onComplete;
  const OnboardingScreen({super.key, required this.onComplete});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen>
    with TickerProviderStateMixin {
  final PageController _controller = PageController();
  int _currentPage = 0;
  late AnimationController _fadeController;
  late Animation<double> _fadeAnimation;

  final List<_OnboardPage> _pages = [
    _OnboardPage(
      gradient: [Color(0xFF0F0F2E), Color(0xFF1A1040), Color(0xFF0D1B3E)],
      accentColor: Color(0xFF1976D2),
      glowColor: Color(0xFF1976D2),
      icon: Icons.shield_rounded,
      title: 'Welcome to CloudGuard',
      subtitle: 'Your Personal Vault',
      description:
          'CloudGuard is your ultra-secure personal cloud vault. Store your most sensitive photos, documents, passwords, and contacts — all encrypted and protected.',
      badge: '100% Secure',
      badgeColor: Color(0xFF1976D2),
      features: [],
    ),
    _OnboardPage(
      gradient: [Color(0xFF0F1E2E), Color(0xFF0A2540), Color(0xFF071A30)],
      accentColor: Color(0xFF3B82F6),
      glowColor: Color(0xFF3B82F6),
      icon: Icons.photo_library_rounded,
      title: 'Secure Photo Gallery',
      subtitle: 'Your Private Album',
      description:
          'Upload, view, and protect your personal photos and images inside encrypted categories only you can access.',
      badge: 'Private',
      badgeColor: Color(0xFF3B82F6),
      features: [
        _Feature(Icons.upload_rounded, 'Upload from gallery or camera'),
        _Feature(Icons.grid_view_rounded, 'View images in a beautiful grid'),
        _Feature(Icons.star_rounded, 'Mark images as Favorite/Important'),
        _Feature(
          Icons.visibility_off_rounded,
          'Hide images in a secret folder',
        ),
      ],
    ),
    _OnboardPage(
      gradient: [Color(0xFF1A1209), Color(0xFF2D1F05), Color(0xFF1A1209)],
      accentColor: Color(0xFFF59E0B),
      glowColor: Color(0xFFF59E0B),
      icon: Icons.description_rounded,
      title: 'Document Safe',
      subtitle: 'Store Vital Records',
      description:
          'Keep PDFs, Word files, spreadsheets, and all important documents locked away safely in your private cloud.',
      badge: 'Encrypted',
      badgeColor: Color(0xFFF59E0B),
      features: [
        _Feature(Icons.picture_as_pdf_rounded, 'PDFs, Word, Excel & more'),
        _Feature(Icons.folder_special_rounded, 'Important Documents section'),
        _Feature(Icons.download_rounded, 'Download anytime, anywhere'),
        _Feature(Icons.delete_sweep_rounded, 'Trash & restore deleted files'),
      ],
    ),
    _OnboardPage(
      gradient: [Color(0xFF0A1A15), Color(0xFF0D2B1E), Color(0xFF0A1A15)],
      accentColor: Color(0xFF10B981),
      glowColor: Color(0xFF10B981),
      icon: Icons.lock_rounded,
      title: 'Password Manager',
      subtitle: 'Never Forget a Password',
      description:
          'Save all your passwords securely with service icons. View, copy, and manage your credentials — all in one place.',
      badge: 'Zero-Knowledge',
      badgeColor: Color(0xFF10B981),
      features: [
        _Feature(Icons.add_circle_rounded, 'Add passwords with service icons'),
        _Feature(Icons.copy_rounded, 'One-tap copy username/password'),
        _Feature(Icons.visibility_rounded, 'Toggle password visibility'),
        _Feature(Icons.search_rounded, 'Search passwords instantly'),
      ],
    ),
    _OnboardPage(
      gradient: [Color(0xFF1A0A1E), Color(0xFF2D0F3A), Color(0xFF1A0A1E)],
      accentColor: Color(0xFFEC4899),
      glowColor: Color(0xFFEC4899),
      icon: Icons.folder_special_rounded,
      title: 'Hidden Folder',
      subtitle: '🔐 Maximum Privacy',
      description:
          'Long-press on any category folder to access its **Hidden Folder**. Files here are completely invisible and protected by a secret numeric PIN.',
      badge: '⭐ Most Secure Feature',
      badgeColor: Color(0xFFEC4899),
      features: [
        _Feature(Icons.touch_app_rounded, 'Long-press category to open'),
        _Feature(Icons.pin_rounded, '4–6 digit secret PIN lock'),
        _Feature(Icons.visibility_off_rounded, 'Files invisible by default'),
        _Feature(Icons.lock_reset_rounded, 'PIN reset via identity verify'),
        _Feature(Icons.folder_off_rounded, 'Separate from main files'),
      ],
    ),
    _OnboardPage(
      gradient: [Color(0xFF0A1520), Color(0xFF0F2030), Color(0xFF0A1520)],
      accentColor: Color(0xFF06B6D4),
      glowColor: Color(0xFF06B6D4),
      icon: Icons.contacts_rounded,
      title: 'Contact Vault',
      subtitle: 'Save Important Numbers',
      description:
          'Store important contacts privately. Ideal for saving emergency numbers, private contacts, and business details.',
      badge: 'Private',
      badgeColor: Color(0xFF06B6D4),
      features: [
        _Feature(Icons.person_add_rounded, 'Add contacts with full details'),
        _Feature(Icons.phone_rounded, 'Quick dial & copy numbers'),
        _Feature(Icons.lock_rounded, 'Category password protection'),
        _Feature(Icons.cloud_done_rounded, 'Synced across devices'),
      ],
    ),
    _OnboardPage(
      gradient: [Color(0xFF0F1525), Color(0xFF151F35), Color(0xFF0A1020)],
      accentColor: Color(0xFF818CF8),
      glowColor: Color(0xFF818CF8),
      icon: Icons.verified_user_rounded,
      title: 'Your Data is 100% Secure',
      subtitle: 'Military-Grade Protection',
      description:
          'CloudGuard never shares your data. Everything is stored in your personal encrypted cloud — only you have access.',
      badge: '🛡️ Bank-Level Security',
      badgeColor: Color(0xFF818CF8),
      features: [
        _Feature(Icons.cloud_rounded, 'Private Cloudflare R2 storage'),
        _Feature(Icons.fingerprint_rounded, 'Biometric app lock'),
        _Feature(
          Icons.no_encryption_gmailerrorred_rounded,
          'End-to-end encrypted',
        ),
        _Feature(
          Icons.security_rounded,
          'Secure your passwords, images, emails & more',
        ),
      ],
    ),
  ];

  @override
  void initState() {
    super.initState();
    _fadeController = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: 400),
    );
    _fadeAnimation = CurvedAnimation(
      parent: _fadeController,
      curve: Curves.easeIn,
    );
    _fadeController.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    _fadeController.dispose();
    super.dispose();
  }

  void _next() {
    if (_currentPage < _pages.length - 1) {
      _controller.nextPage(
        duration: Duration(milliseconds: 400),
        curve: Curves.easeInOut,
      );
    } else {
      _finish();
    }
  }

  void _finish() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('onboarding_done', true);
    widget.onComplete();
  }

  void _skip() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('onboarding_done', true);
    widget.onComplete();
  }

  @override
  Widget build(BuildContext context) {
    final page = _pages[_currentPage];
    final isLast = _currentPage == _pages.length - 1;

    return Scaffold(
      body: AnimatedContainer(
        duration: Duration(milliseconds: 500),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: page.gradient,
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              // Top bar with skip
              Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // Logo
                    Row(
                      children: [
                        Icon(
                          Icons.shield_rounded,
                          color: page.accentColor,
                          size: 20,
                        ),
                        SizedBox(width: 6),
                        Text(
                          'CloudGuard',
                          style: TextStyle(
                            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : Colors.black54),
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                    // Skip button
                    if (!isLast)
                      GestureDetector(
                        onTap: _skip,
                        child: Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white12 : Colors.black12)),
                          ),
                          child: Text(
                            'Skip',
                            style: TextStyle(
                              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : Colors.black54),
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),

              // Page content
              Expanded(
                child: PageView.builder(
                  controller: _controller,
                  itemCount: _pages.length,
                  onPageChanged: (index) {
                    setState(() {
                      _currentPage = index;
                    });
                    _fadeController.reset();
                    _fadeController.forward();
                  },
                  itemBuilder: (context, index) {
                    return _buildPage(_pages[index]);
                  },
                ),
              ),

              // Bottom controls
              _buildBottomControls(isLast, page),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPage(_OnboardPage page) {
    return SingleChildScrollView(
      key: ValueKey('page_$_currentPage'),
      padding: EdgeInsets.symmetric(horizontal: 28),
      child: Column(
        children: [
          SizedBox(height: 10),

          // Glow Icon
          _buildGlowIcon(page)
              .animate()
              .fadeIn(duration: 400.ms)
              .scale(begin: Offset(0.85, 0.85), end: Offset(1, 1), curve: Curves.easeOutBack),

          SizedBox(height: 28),

          // Badge
          Container(
            padding: EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: page.badgeColor.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: page.badgeColor.withValues(alpha: 0.4)),
            ),
            child: Text(
              page.badge,
              style: TextStyle(
                color: page.badgeColor,
                fontSize: 12,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
              ),
            ),
          )
              .animate()
              .fadeIn(duration: 400.ms, delay: 100.ms)
              .slideY(begin: 0.2, end: 0),

          SizedBox(height: 16),

          // Title
          Text(
            page.title,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
              fontSize: 26,
              fontWeight: FontWeight.w800,
              height: 1.2,
              letterSpacing: -0.3,
            ),
          )
              .animate()
              .fadeIn(duration: 400.ms, delay: 200.ms)
              .slideY(begin: 0.2, end: 0),
          SizedBox(height: 6),

          // Subtitle
          Text(
            page.subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: page.accentColor,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          )
              .animate()
              .fadeIn(duration: 400.ms, delay: 250.ms)
              .slideY(begin: 0.2, end: 0),

          SizedBox(height: 18),

          // Description
          Text(
            page.description.replaceAll('**', ''),
            textAlign: TextAlign.center,
            style: TextStyle(
              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.65),
              fontSize: 14.5,
              height: 1.6,
            ),
          )
              .animate()
              .fadeIn(duration: 400.ms, delay: 300.ms)
              .slideY(begin: 0.2, end: 0),

          // Feature list
          if (page.features.isNotEmpty) ...[
            SizedBox(height: 24),
            ...page.features.asMap().entries.map(
                  (entry) => _buildFeatureTile(entry.value, page.accentColor)
                      .animate()
                      .fadeIn(duration: 300.ms, delay: (350 + entry.key * 50).ms)
                      .slideX(begin: 0.1, end: 0),
                ),
          ],
          SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildGlowIcon(_OnboardPage page) {
    return Stack(
      alignment: Alignment.center,
      children: [
        // Outer glow ring
        Container(
          width: 130,
          height: 130,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: page.glowColor.withValues(alpha: 0.07),
          ),
        ),
        // Middle glow ring
        Container(
          width: 100,
          height: 100,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: page.glowColor.withValues(alpha: 0.12),
          ),
        ),
        // Inner icon box
        Container(
          width: 80,
          height: 80,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                page.accentColor.withValues(alpha: 0.9),
                page.accentColor.withValues(alpha: 0.5),
              ],
            ),
            boxShadow: [
              BoxShadow(
                color: page.glowColor.withValues(alpha: 0.4),
                blurRadius: 24,
                spreadRadius: 4,
              ),
            ],
          ),
          child: Icon(page.icon, color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87), size: 38),
        ),
      ],
    );
  }

  Widget _buildFeatureTile(_Feature feature, Color accentColor) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(feature.icon, color: accentColor, size: 18),
          ),
          SizedBox(width: 14),
          Expanded(
            child: Text(
              feature.label,
              style: TextStyle(
                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.8),
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Icon(Icons.check_circle_rounded, color: accentColor, size: 16),
        ],
      ),
    );
  }

  Widget _buildBottomControls(bool isLast, _OnboardPage page) {
    return Padding(
      padding: EdgeInsets.fromLTRB(28, 12, 28, 28),
      child: Column(
        children: [
          // Dot indicators
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(_pages.length, (i) {
              final isActive = i == _currentPage;
              return AnimatedContainer(
                duration: Duration(milliseconds: 300),
                margin: EdgeInsets.symmetric(horizontal: 3),
                width: isActive ? 24 : 7,
                height: 7,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(4),
                  color: isActive
                      ? page.accentColor
                      : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.2),
                ),
              );
            }),
          ),
          SizedBox(height: 20),

          // Next / Get Started button
          GestureDetector(
            onTap: _next,
            child: AnimatedContainer(
              duration: Duration(milliseconds: 300),
              width: double.infinity,
              height: 54,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [page.accentColor, page.accentColor.withValues(alpha: 0.7)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: page.accentColor.withValues(alpha: 0.4),
                    blurRadius: 16,
                    offset: Offset(0, 6),
                  ),
                ],
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    isLast ? '🚀  Get Started' : 'Next',
                    style: TextStyle(
                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (!isLast) ...[
                    SizedBox(width: 8),
                    Icon(
                      Icons.arrow_forward_rounded,
                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                      size: 18,
                    ),
                  ],
                ],
              ),
            ),
          ),

          // Page counter
          SizedBox(height: 12),
          Text(
            '${_currentPage + 1} of ${_pages.length}',
            style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white30 : Colors.black26), fontSize: 12),
          ),
        ],
      ),
    );
  }
}

// ─── Data models ───
class _OnboardPage {
  final List<Color> gradient;
  final Color accentColor;
  final Color glowColor;
  final IconData icon;
  final String title;
  final String subtitle;
  final String description;
  final String badge;
  final Color badgeColor;
  final List<_Feature> features;

  const _OnboardPage({
    required this.gradient,
    required this.accentColor,
    required this.glowColor,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.description,
    required this.badge,
    required this.badgeColor,
    required this.features,
  });
}

class _Feature {
  final IconData icon;
  final String label;
  const _Feature(this.icon, this.label);
}
