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
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final accentColor = widget.category.color;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new_rounded, color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87)),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          widget.category.title,
          style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87), fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            icon: Container(
              padding: EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.15),
                shape: BoxShape.circle,
                border: Border.all(color: accentColor.withValues(alpha: 0.4)),
              ),
              child: Icon(Icons.add_rounded, color: accentColor, size: 20),
            ),
            onPressed: _manageCards,
          ),
          SizedBox(width: 8),
        ],
      ),
      body: StreamBuilder<List<FileModel>>(
        stream: _firestoreService.getFiles(user.uid),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
            return Center(
              child: CircularProgressIndicator(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : Colors.black54)),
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
            physics: BouncingScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(20, 10, 20, 20),
                  child: Text(
                    'Your Digital Wallet',
                    style: TextStyle(
                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.6),
                      fontSize: 14,
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
              ),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 100),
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
        icon: Icon(Icons.settings_rounded, color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87)),
        label: Text('Manage Cards', style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87), fontWeight: FontWeight.bold)),
      ),
    );
  }

  Widget _buildWalletCard(FileModel file, List<FileModel> allFiles, int index) {
    // Generate a sleek gradient based on the index to make each card look unique!
    final gradients = [
      [Color(0xFF1E3C72), Color(0xFF2A5298)],
      [Color(0xFF2C3E50), Color(0xFF000000)],
      [Color(0xFF0F2027), Color(0xFF203A43), Color(0xFF2C5364)],
      [Color(0xFF141E30), Color(0xFF243B55)],
    ];
    final gradient = gradients[index % gradients.length];

    return GestureDetector(
      onTap: () => _openCard(file, allFiles),
      child: Container(
        margin: EdgeInsets.only(bottom: 24),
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
              offset: Offset(0, 8),
            ),
          ],
          border: Border.all(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.15)),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Glassmorphism background texture / image if possible
              if (file.downloadUrl != null && file.downloadUrl!.isNotEmpty)
                ShaderMask(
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
                    imageUrl: file.downloadUrl!,
                    cacheKey: file.path.isNotEmpty ? file.path : file.downloadUrl!,
                    fit: BoxFit.cover,
                    placeholder: (context, url) => file.localFile != null
                        ? Image.file(file.localFile!, fit: BoxFit.cover)
                        : Container(
                            color: Colors.black38,
                            child: Center(
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                valueColor: AlwaysStoppedAnimation<Color>((Theme.of(context).brightness == Brightness.dark ? Colors.white24 : Colors.black12)),
                              ),
                            ),
                          ),
                    errorWidget: (context, url, error) => Container(
                      color: Colors.black38,
                      alignment: Alignment.center,
                      child: Icon(
                        Icons.broken_image_rounded,
                        color: (Theme.of(context).brightness == Brightness.dark ? Colors.white24 : Colors.black12),
                        size: 32,
                      ),
                    ),
                  ),
                )
              else if (file.localFile != null)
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
                )
              else if (file.path.isNotEmpty)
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
                          placeholder: (context, url) => file.localFile != null
                              ? Image.file(file.localFile!, fit: BoxFit.cover)
                              : Container(
                                  color: Colors.black38,
                                  child: Center(
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      valueColor: AlwaysStoppedAnimation<Color>((Theme.of(context).brightness == Brightness.dark ? Colors.white24 : Colors.black12)),
                                    ),
                                  ),
                                ),
                          errorWidget: (context, url, error) => Container(
                            color: Colors.black38,
                            alignment: Alignment.center,
                            child: Icon(
                              Icons.broken_image_rounded,
                              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white24 : Colors.black12),
                              size: 32,
                            ),
                          ),
                        ),
                      );
                    }
                    return SizedBox.shrink();
                  },
                ),

              // Chip icon overlay (like a real credit card)
              Positioned(
                top: 20,
                right: 20,
                child: Container(
                  padding: EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.contactless_rounded,
                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : Colors.black54),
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
                        color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.6),
                        fontSize: 10,
                        letterSpacing: 2,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      file.name,
                      style: TextStyle(
                        color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.1,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    SizedBox(height: 12),
                    Row(
                      children: [
                        Icon(Icons.security_rounded, color: Colors.greenAccent, size: 14),
                        SizedBox(width: 4),
                        Text(
                          'Encrypted',
                          style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.5), fontSize: 12),
                        ),
                        Spacer(),
                        Text(
                          '${file.dateAdded.year}/${file.dateAdded.month.toString().padLeft(2, '0')}',
                          style: TextStyle(
                            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : Colors.black54),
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
            padding: EdgeInsets.all(30),
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.add_card_rounded, color: accentColor, size: 60),
          ),
          SizedBox(height: 30),
          Text(
            'Your Wallet is Empty',
            style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87), fontSize: 22, fontWeight: FontWeight.bold),
          ),
          SizedBox(height: 10),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 40),
            child: Text(
              'Add your Pan Card, Aadhar Card, or any other important records here to view them magically.',
              textAlign: TextAlign.center,
              style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.5), fontSize: 14),
            ),
          ),
          SizedBox(height: 40),
        ],
      ),
    );
  }
}
