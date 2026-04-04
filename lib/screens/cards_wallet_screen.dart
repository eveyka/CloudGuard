import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:personalcloud/models/category_model.dart';
import 'package:personalcloud/models/file_model.dart';
import 'package:personalcloud/services/auth_service.dart';
import 'package:personalcloud/services/firestore_service.dart';
import 'package:personalcloud/services/r2_service.dart';
import 'package:personalcloud/screens/category_detail_screen.dart';
import 'package:personalcloud/screens/image_viewer_screen.dart';

class CardsWalletScreen extends StatefulWidget {
  final CategoryModel category;

  const CardsWalletScreen({super.key, required this.category});

  @override
  State<CardsWalletScreen> createState() => _CardsWalletScreenState();
}

class _CardsWalletScreenState extends State<CardsWalletScreen> {
  final FirestoreService _firestoreService = FirestoreService();
  final AuthService _authService = AuthService();
  final CloudflareR2Service _r2Service = CloudflareR2Service();

  void _manageCards() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CategoryDetailScreen(category: widget.category),
      ),
    );
  }

  void _openCard(FileModel file, List<FileModel> allFiles) {
    Navigator.push(
      context,
      PageRouteBuilder(
        pageBuilder: (context, animation, secondaryAnimation) {
          return FadeTransition(
            opacity: animation,
            child: ImageViewerScreen(
              file: file,
              allImages: allFiles,
              initialIndex: allFiles.indexOf(file),
              isFromImportantCategory: false,
              isImageCategory: true,
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = _authService.currentUser;
    if (user == null) {
      return const Scaffold(
        backgroundColor: Color(0xFF0F0F1A),
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final accentColor = widget.category.color;

    return Scaffold(
      backgroundColor: const Color(0xFF0F0F1A),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          widget.category.title,
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            icon: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.15),
                shape: BoxShape.circle,
                border: Border.all(color: accentColor.withValues(alpha: 0.4)),
              ),
              child: Icon(Icons.add_rounded, color: accentColor, size: 20),
            ),
            onPressed: _manageCards,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: StreamBuilder<List<FileModel>>(
        stream: _firestoreService.getFiles(user.uid),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(color: Colors.white70),
            );
          }

          final allFiles = snapshot.data ?? [];
          final cards = allFiles.where((f) {
            return !f.isDeleted && !f.isHidden && f.categoryId == widget.category.id;
          }).toList();

          if (cards.isEmpty) {
            return _buildEmptyState(accentColor);
          }

          return CustomScrollView(
            physics: const BouncingScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
                  child: Text(
                    'Your Digital Wallet',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.6),
                      fontSize: 14,
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 100),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      return _buildWalletCard(cards[index], cards, index)
                          .animate()
                          .fadeIn(delay: Duration(milliseconds: 100 * index))
                          .slideY(begin: 0.1, end: 0, curve: Curves.easeOutQuad);
                    },
                    childCount: cards.length,
                  ),
                ),
              ),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _manageCards,
        backgroundColor: accentColor,
        icon: const Icon(Icons.settings_rounded, color: Colors.white),
        label: const Text('Manage Cards', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
      ),
    );
  }

  Widget _buildWalletCard(FileModel file, List<FileModel> allFiles, int index) {
    // Generate a sleek gradient based on the index to make each card look unique!
    final gradients = [
      [const Color(0xFF1E3C72), const Color(0xFF2A5298)],
      [const Color(0xFF2C3E50), const Color(0xFF000000)],
      [const Color(0xFF0F2027), const Color(0xFF203A43), const Color(0xFF2C5364)],
      [const Color(0xFF141E30), const Color(0xFF243B55)],
    ];
    final gradient = gradients[index % gradients.length];

    return GestureDetector(
      onTap: () => _openCard(file, allFiles),
      child: Container(
        margin: const EdgeInsets.only(bottom: 24),
        height: 220, // Typical Card Ratio
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: LinearGradient(
            colors: gradient,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          boxShadow: [
            BoxShadow(
              color: gradient.last.withValues(alpha: 0.5),
              blurRadius: 15,
              offset: const Offset(0, 8),
            ),
          ],
          border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Glassmorphism background texture / image if possible
              if (file.path.isNotEmpty)
                FutureBuilder<String>(
                  future: _r2Service.getPresignedUrl(file.path),
                  builder: (ctx, snap) {
                    if (snap.hasData) {
                      return ShaderMask(
                        shaderCallback: (rect) {
                          return LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.black.withValues(alpha: 0.2),
                              Colors.black.withValues(alpha: 0.8),
                            ],
                          ).createShader(rect);
                        },
                        blendMode: BlendMode.darken,
                        child: CachedNetworkImage(
                          imageUrl: snap.data!,
                          cacheKey: file.path,
                          fit: BoxFit.cover,
                        ),
                      );
                    }
                    return const SizedBox.shrink();
                  },
                ),
              if (file.localFile != null)
                ShaderMask(
                  shaderCallback: (rect) => LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.2),
                      Colors.black.withValues(alpha: 0.8),
                    ],
                  ).createShader(rect),
                  blendMode: BlendMode.darken,
                  child: Image.file(file.localFile!, fit: BoxFit.cover),
                ),

              // Chip icon overlay (like a real credit card)
              Positioned(
                top: 20,
                right: 20,
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.contactless_rounded,
                    color: Colors.white70,
                    size: 24,
                  ),
                ),
              ),

              // Card Title & Subtitle
              Positioned(
                bottom: 24,
                left: 24,
                right: 24,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ID / RECORD',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.6),
                        fontSize: 10,
                        letterSpacing: 2,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      file.name,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.1,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        const Icon(Icons.security_rounded, color: Colors.greenAccent, size: 14),
                        const SizedBox(width: 4),
                        Text(
                          'Encrypted',
                          style: TextStyle(color: Colors.white.withValues(alpha: 0.5), fontSize: 12),
                        ),
                        const Spacer(),
                        Text(
                          '${file.dateAdded.year}/${file.dateAdded.month.toString().padLeft(2, '0')}',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 1.5,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState(Color accentColor) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(30),
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.add_card_rounded, color: accentColor, size: 60),
          ),
          const SizedBox(height: 30),
          const Text(
            'Your Wallet is Empty',
            style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 40),
            child: Text(
              'Add your Pan Card, Aadhar Card, or any other important records here to view them magically.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white.withValues(alpha: 0.5), fontSize: 14),
            ),
          ),
          const SizedBox(height: 40),
        ],
      ),
    );
  }
}
