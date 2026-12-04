import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:personalcloud/models/file_model.dart';
import 'package:personalcloud/models/user_storage_model.dart';
import 'package:personalcloud/services/auth_service.dart';
import 'package:personalcloud/services/firestore_service.dart';
import 'package:personalcloud/widgets/enhanced_dialogs.dart';
import 'package:personalcloud/widgets/scale_tap.dart';
import 'package:personalcloud/screens/purchase_storage_screen.dart';
import 'package:personalcloud/screens/trash_screen.dart';
import 'package:personalcloud/utils/app_theme.dart';

class StorageOverviewScreen extends StatefulWidget {
  const StorageOverviewScreen({super.key});

  @override
  State<StorageOverviewScreen> createState() => _StorageOverviewScreenState();
}

class _StorageOverviewScreenState extends State<StorageOverviewScreen> {
  final AuthService _authService = AuthService();
  final FirestoreService _firestoreService = FirestoreService();

  String _cacheSizeStr = '0.0 MB';
  bool _isCleaning = false;

  @override
  void initState() {
    super.initState();
    _calculateCacheSize();
  }

  Future<void> _calculateCacheSize() async {
    try {
      final tempDir = await getTemporaryDirectory();
      int tempBytes = await _getDirectorySizeBytes(tempDir);
      if (mounted) {
        setState(() {
          _cacheSizeStr = _formatBytes(tempBytes);
        });
      }
    } catch (_) {}
  }

  Future<int> _getDirectorySizeBytes(Directory dir) async {
    int size = 0;
    try {
      if (await dir.exists()) {
        await for (final file in dir.list(recursive: true, followLinks: false)) {
          if (file is File) {
            try {
              size += await file.length();
            } catch (_) {}
          }
        }
      }
    } catch (_) {}
    return size;
  }

  Future<void> _clearCache() async {
    setState(() => _isCleaning = true);
    try {
      final tempDir = await getTemporaryDirectory();
      if (await tempDir.exists()) {
        await for (final file in tempDir.list()) {
          try {
            await file.delete(recursive: true);
          } catch (_) {}
        }
      }
      await _calculateCacheSize();
      if (mounted) {
        EnhancedDialog.showSuccessSnackbar(
          context,
          'Local cache cleared successfully! ✨',
        );
      }
    } catch (e) {
      if (mounted) {
        EnhancedDialog.showErrorSnackbar(
          context,
          'Failed to clear cache: $e',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isCleaning = false);
      }
    }
  }

  int _parseFileSizeBytes(String sizeStr) {
    if (sizeStr.isEmpty) return 0;
    final clean = sizeStr.trim().toUpperCase();
    final regex = RegExp(r'([\d.]+)\s*([A-Z]+)');
    final match = regex.firstMatch(clean);
    if (match == null) {
      return int.tryParse(clean) ?? 0;
    }
    final value = double.tryParse(match.group(1) ?? '0') ?? 0;
    final unit = match.group(2) ?? 'B';
    if (unit.startsWith('GB')) return (value * 1024 * 1024 * 1024).round();
    if (unit.startsWith('MB')) return (value * 1024 * 1024).round();
    if (unit.startsWith('KB')) return (value * 1024).round();
    return value.round();
  }

  String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  @override
  Widget build(BuildContext context) {
    final user = _authService.currentUser;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = Theme.of(context).colorScheme.primary;

    if (user == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Storage Overview')),
        body: const Center(child: Text('Please sign in to view storage details')),
      );
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            color: isDark ? Colors.white : Colors.black87,
            size: 20,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Storage Overview',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.white : Colors.black87,
          ),
        ),
        actions: [
          IconButton(
            icon: Icon(
              Icons.shopping_bag_outlined,
              color: primaryColor,
              size: 22,
            ),
            tooltip: 'Upgrade Storage',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const PurchaseStorageScreen()),
              );
            },
          ),
        ],
      ),
      body: StreamBuilder<UserStorageInfo>(
        stream: _firestoreService.getUserStorageDetailsStream(user.uid),
        builder: (context, storageSnap) {
          final storageInfo = storageSnap.data ??
              UserStorageInfo(
                usedStorage: 0,
                maxStorage: 100 * 1024 * 1024,
                baseStorage: 100 * 1024 * 1024,
              );

          return StreamBuilder<List<FileModel>>(
            stream: _firestoreService.getFiles(user.uid),
            builder: (context, filesSnap) {
              final allFiles = filesSnap.data ?? [];

              // Segregate categories
              final nonDeletedFiles = allFiles.where((f) => !f.isDeleted).toList();
              final trashFiles = allFiles.where((f) => f.isDeleted).toList();
              final hiddenFiles = allFiles.where((f) => f.isHidden && !f.isDeleted).toList();

              // Type breakdown
              final imageFiles = nonDeletedFiles.where((f) => f.type == FileType.image).toList();
              final videoFiles = nonDeletedFiles.where((f) => f.type == FileType.video).toList();
              final audioFiles = nonDeletedFiles.where((f) => f.type == FileType.music).toList();
              final docFiles = nonDeletedFiles.where((f) => f.type == FileType.document).toList();

              // Compute sizes
              int imageBytes = imageFiles.fold(0, (sum, f) => sum + _parseFileSizeBytes(f.size));
              int videoBytes = videoFiles.fold(0, (sum, f) => sum + _parseFileSizeBytes(f.size));
              int audioBytes = audioFiles.fold(0, (sum, f) => sum + _parseFileSizeBytes(f.size));
              int docBytes = docFiles.fold(0, (sum, f) => sum + _parseFileSizeBytes(f.size));
              int trashBytes = trashFiles.fold(0, (sum, f) => sum + _parseFileSizeBytes(f.size));
              int hiddenBytes = hiddenFiles.fold(0, (sum, f) => sum + _parseFileSizeBytes(f.size));

              int totalCalculatedUsed = imageBytes + videoBytes + audioBytes + docBytes + trashBytes;
              int displayUsed = storageInfo.usedStorage > 0 ? storageInfo.usedStorage : totalCalculatedUsed;
              int maxStorage = storageInfo.maxStorage > 0 ? storageInfo.maxStorage : 100 * 1024 * 1024;
              int freeStorage = (maxStorage - displayUsed).clamp(0, maxStorage);
              double usageRatio = (displayUsed / maxStorage).clamp(0.0, 1.0);

              // Top 5 heaviest files
              final sortedHeaviest = List<FileModel>.from(allFiles)
                ..sort((a, b) => _parseFileSizeBytes(b.size).compareTo(_parseFileSizeBytes(a.size)));
              final topFiles = sortedHeaviest.take(5).toList();

              return SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 30),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Top Hero Card
                    _buildHeroStorageCard(
                      context,
                      storageInfo: storageInfo,
                      usedBytes: displayUsed,
                      maxBytes: maxStorage,
                      freeBytes: freeStorage,
                      ratio: usageRatio,
                      imageBytes: imageBytes,
                      videoBytes: videoBytes,
                      audioBytes: audioBytes,
                      docBytes: docBytes,
                      trashBytes: trashBytes,
                    ).animate().fadeIn(duration: 350.ms).slideY(begin: 0.1, end: 0),

                    const SizedBox(height: 24),

                    // Section: Category Breakdown
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Category Breakdown',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                        ),
                        Text(
                          '${nonDeletedFiles.length + trashFiles.length} ${(nonDeletedFiles.length + trashFiles.length) == 1 ? 'item' : 'items'}',
                          style: TextStyle(
                            fontSize: 13,
                            color: isDark ? Colors.white54 : Colors.black54,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    _buildCategoryGrid(
                      context,
                      imageCount: imageFiles.length,
                      imageBytes: imageBytes,
                      videoCount: videoFiles.length,
                      videoBytes: videoBytes,
                      audioCount: audioFiles.length,
                      audioBytes: audioBytes,
                      docCount: docFiles.length,
                      docBytes: docBytes,
                      trashCount: trashFiles.length,
                      trashBytes: trashBytes,
                      hiddenCount: hiddenFiles.length,
                      hiddenBytes: hiddenBytes,
                      totalUsed: displayUsed,
                    ).animate().fadeIn(delay: 150.ms, duration: 350.ms),

                    const SizedBox(height: 28),

                    // Section: Top Heavy Files
                    if (topFiles.isNotEmpty) ...[
                      Text(
                        'Largest Files',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                      ),
                      const SizedBox(height: 12),
                      _buildTopFilesList(context, topFiles)
                          .animate()
                          .fadeIn(delay: 250.ms, duration: 350.ms),
                      const SizedBox(height: 28),
                    ],

                    // Section: Quick Clean & Storage Optimization
                    Text(
                      'Storage Optimization',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _buildOptimizationCard(
                      context,
                      trashCount: trashFiles.length,
                      trashBytes: trashBytes,
                      trashFiles: trashFiles,
                    ).animate().fadeIn(delay: 350.ms, duration: 350.ms),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  // ─── Top Hero Card ────────────────────────────────────────────────────────
  Widget _buildHeroStorageCard(
    BuildContext context, {
    required UserStorageInfo storageInfo,
    required int usedBytes,
    required int maxBytes,
    required int freeBytes,
    required double ratio,
    required int imageBytes,
    required int videoBytes,
    required int audioBytes,
    required int docBytes,
    required int trashBytes,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isCute = AppTheme.isCuteTheme(AppTheme.themeNotifier.value);
    final primaryColor = Theme.of(context).colorScheme.primary;

    final bool isPro = storageInfo.maxStorage > 5 * 1024 * 1024 * 1024 && !storageInfo.isExpired;
    final String planTitle = storageInfo.isExpired
        ? 'PLAN EXPIRED'
        : (isPro ? 'PRO VAULT' : 'FREE VAULT');
    final Color badgeColor = storageInfo.isExpired
        ? Colors.redAccent
        : (isPro ? primaryColor : const Color(0xFF10B981));

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.black.withValues(alpha: 0.06),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: (isDark ? Colors.black : Colors.black.withValues(alpha: 0.04)),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Row Header: Plan Badge & Percentage
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: badgeColor.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      isPro ? Icons.workspace_premium_rounded : Icons.cloud_done_rounded,
                      color: badgeColor,
                      size: 16,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      planTitle,
                      style: TextStyle(
                        color: badgeColor,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                '${(ratio * 100).toStringAsFixed(1)}% Used',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: ratio > 0.9 ? Colors.redAccent : primaryColor,
                ),
              ),
            ],
          ),

          const SizedBox(height: 20),

          // Big Storage Numbers
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                _formatBytes(usedBytes),
                style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w900,
                  color: isDark ? Colors.white : Colors.black87,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'used of ${_formatBytes(maxBytes)}',
                style: TextStyle(
                  fontSize: 15,
                  color: isDark ? Colors.white54 : Colors.black54,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),

          const SizedBox(height: 6),

          Text(
            '${_formatBytes(freeBytes)} Available Storage Space',
            style: TextStyle(
              fontSize: 13,
              color: isDark ? Colors.white38 : Colors.black45,
            ),
          ),

          const SizedBox(height: 18),

          // Multi-Segment Progress Bar
          _buildMultiSegmentBar(
            usedBytes: usedBytes,
            maxBytes: maxBytes,
            imageBytes: imageBytes,
            videoBytes: videoBytes,
            audioBytes: audioBytes,
            docBytes: docBytes,
            trashBytes: trashBytes,
          ),

          const SizedBox(height: 16),

          // Legend Indicators
          Wrap(
            spacing: 14,
            runSpacing: 8,
            children: [
              _buildLegendDot(Colors.blue, 'Images'),
              _buildLegendDot(Colors.purple, 'Videos'),
              _buildLegendDot(Colors.amber.shade700, 'Audio'),
              _buildLegendDot(Colors.teal, 'Docs'),
              _buildLegendDot(Colors.redAccent, 'Trash'),
              _buildLegendDot(
                isDark ? Colors.white24 : Colors.black12,
                'Free Space',
              ),
            ],
          ),

          const SizedBox(height: 20),

          // Upgrade Vault Button
          ScaleTap(
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const PurchaseStorageScreen()),
              );
            },
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    primaryColor,
                    isCute ? const Color(0xFFFF9F1C) : const Color(0xFF0055FF),
                  ],
                ),
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: primaryColor.withValues(alpha: 0.35),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              alignment: Alignment.center,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.bolt_rounded,
                    color: isCute ? const Color(0xFF1F1B00) : Colors.white,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Upgrade / Expand Storage',
                    style: TextStyle(
                      color: isCute ? const Color(0xFF1F1B00) : Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMultiSegmentBar({
    required int usedBytes,
    required int maxBytes,
    required int imageBytes,
    required int videoBytes,
    required int audioBytes,
    required int docBytes,
    required int trashBytes,
  }) {
    if (maxBytes <= 0) return const SizedBox.shrink();

    double imgFlex = (imageBytes / maxBytes).clamp(0.0, 1.0);
    double vidFlex = (videoBytes / maxBytes).clamp(0.0, 1.0);
    double audFlex = (audioBytes / maxBytes).clamp(0.0, 1.0);
    double docFlex = (docBytes / maxBytes).clamp(0.0, 1.0);
    double trashFlex = (trashBytes / maxBytes).clamp(0.0, 1.0);
    double usedFlex = imgFlex + vidFlex + audFlex + docFlex + trashFlex;
    double freeFlex = (1.0 - usedFlex).clamp(0.0, 1.0);

    return Container(
      height: 14,
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.grey.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(8),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Row(
          children: [
            if (imgFlex > 0)
              Expanded(
                flex: (imgFlex * 1000).toInt().clamp(1, 1000),
                child: Container(color: Colors.blue),
              ),
            if (vidFlex > 0)
              Expanded(
                flex: (vidFlex * 1000).toInt().clamp(1, 1000),
                child: Container(color: Colors.purple),
              ),
            if (audFlex > 0)
              Expanded(
                flex: (audFlex * 1000).toInt().clamp(1, 1000),
                child: Container(color: Colors.amber.shade700),
              ),
            if (docFlex > 0)
              Expanded(
                flex: (docFlex * 1000).toInt().clamp(1, 1000),
                child: Container(color: Colors.teal),
              ),
            if (trashFlex > 0)
              Expanded(
                flex: (trashFlex * 1000).toInt().clamp(1, 1000),
                child: Container(color: Colors.redAccent),
              ),
            if (freeFlex > 0)
              Expanded(
                flex: (freeFlex * 1000).toInt().clamp(1, 1000),
                child: Container(color: Colors.transparent),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildLegendDot(Color color, String label) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            color: isDark ? Colors.white60 : Colors.black54,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  // ─── Category Breakdown Grid ──────────────────────────────────────────────
  Widget _buildCategoryGrid(
    BuildContext context, {
    required int imageCount,
    required int imageBytes,
    required int videoCount,
    required int videoBytes,
    required int audioCount,
    required int audioBytes,
    required int docCount,
    required int docBytes,
    required int trashCount,
    required int trashBytes,
    required int hiddenCount,
    required int hiddenBytes,
    required int totalUsed,
  }) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _buildCategoryCard(
                icon: Icons.image_rounded,
                iconColor: Colors.blue,
                title: 'Images',
                count: imageCount,
                sizeStr: _formatBytes(imageBytes),
                percentage: totalUsed > 0 ? (imageBytes / totalUsed) * 100 : 0,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildCategoryCard(
                icon: Icons.videocam_rounded,
                iconColor: Colors.purple,
                title: 'Videos',
                count: videoCount,
                sizeStr: _formatBytes(videoBytes),
                percentage: totalUsed > 0 ? (videoBytes / totalUsed) * 100 : 0,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _buildCategoryCard(
                icon: Icons.headphones_rounded,
                iconColor: Colors.amber.shade700,
                title: 'Audio',
                count: audioCount,
                sizeStr: _formatBytes(audioBytes),
                percentage: totalUsed > 0 ? (audioBytes / totalUsed) * 100 : 0,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildCategoryCard(
                icon: Icons.description_rounded,
                iconColor: Colors.teal,
                title: 'Documents',
                count: docCount,
                sizeStr: _formatBytes(docBytes),
                percentage: totalUsed > 0 ? (docBytes / totalUsed) * 100 : 0,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _buildCategoryCard(
                icon: Icons.lock_person_rounded,
                iconColor: const Color(0xFF6366F1),
                title: 'Hidden Vault',
                count: hiddenCount,
                sizeStr: _formatBytes(hiddenBytes),
                percentage: totalUsed > 0 ? (hiddenBytes / totalUsed) * 100 : 0,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildCategoryCard(
                icon: Icons.delete_outline_rounded,
                iconColor: Colors.redAccent,
                title: 'Trash Bin',
                count: trashCount,
                sizeStr: _formatBytes(trashBytes),
                percentage: totalUsed > 0 ? (trashBytes / totalUsed) * 100 : 0,
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const TrashScreen()),
                  );
                },
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildCategoryCard({
    required IconData icon,
    required Color iconColor,
    required String title,
    required int count,
    required String sizeStr,
    required double percentage,
    VoidCallback? onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return ScaleTap(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.06)
                : Colors.black.withValues(alpha: 0.05),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.15 : 0.02),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: iconColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: iconColor, size: 20),
                ),
                Text(
                  '${percentage.toStringAsFixed(0)}%',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: iconColor,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              title,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
            const SizedBox(height: 2),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '$count ${count == 1 ? 'item' : 'items'}',
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? Colors.white54 : Colors.black45,
                  ),
                ),
                Text(
                  sizeStr,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white70 : Colors.black87,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ─── Top Heaviest Files ───────────────────────────────────────────────────
  Widget _buildTopFilesList(BuildContext context, List<FileModel> topFiles) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.06)
              : Colors.black.withValues(alpha: 0.05),
          width: 1.2,
        ),
      ),
      child: ListView.separated(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: topFiles.length,
        separatorBuilder: (_, _) => Divider(
          height: 1,
          color: isDark
              ? Colors.white.withValues(alpha: 0.06)
              : Colors.black.withValues(alpha: 0.05),
        ),
        itemBuilder: (context, index) {
          final file = topFiles[index];
          IconData fileIcon;
          Color iconColor;

          switch (file.type) {
            case FileType.image:
              fileIcon = Icons.image_rounded;
              iconColor = Colors.blue;
              break;
            case FileType.video:
              fileIcon = Icons.videocam_rounded;
              iconColor = Colors.purple;
              break;
            case FileType.music:
              fileIcon = Icons.headphones_rounded;
              iconColor = Colors.amber.shade700;
              break;
            case FileType.document:
              fileIcon = Icons.description_rounded;
              iconColor = Colors.teal;
              break;
          }

          return ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            leading: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(fileIcon, color: iconColor, size: 22),
            ),
            title: Text(
              file.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
            subtitle: Text(
              file.isDeleted
                  ? '🗑️ In Trash'
                  : (file.isHidden ? '🔐 Hidden Vault' : 'Active Vault'),
              style: TextStyle(
                fontSize: 12,
                color: file.isDeleted
                    ? Colors.redAccent
                    : (isDark ? Colors.white38 : Colors.black45),
              ),
            ),
            trailing: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.05)
                    : Colors.black.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                file.size,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white70 : Colors.black87,
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  // ─── Optimization & Cleanup Tools ─────────────────────────────────────────
  Widget _buildOptimizationCard(
    BuildContext context, {
    required int trashCount,
    required int trashBytes,
    required List<FileModel> trashFiles,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.06)
              : Colors.black.withValues(alpha: 0.05),
          width: 1.2,
        ),
      ),
      child: Column(
        children: [
          // Trash cleanup tile
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.redAccent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.delete_sweep_rounded,
                  color: Colors.redAccent,
                  size: 22,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Trash Bin Cleanup',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                    Text(
                      trashCount > 0
                          ? '$trashCount items (${_formatBytes(trashBytes)}) can be emptied'
                          : 'Trash is empty (0 items)',
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.white54 : Colors.black45,
                      ),
                    ),
                  ],
                ),
              ),
              if (trashCount > 0)
                ScaleTap(
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const TrashScreen()),
                    );
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.redAccent,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Text(
                      'Empty',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
            ],
          ),

          Divider(
            height: 24,
            color: isDark
                ? Colors.white.withValues(alpha: 0.06)
                : Colors.black.withValues(alpha: 0.05),
          ),

          // Cache cleanup tile
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.orange.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.cleaning_services_rounded,
                  color: Colors.orange,
                  size: 22,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Local App Cache',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                    Text(
                      'Temporary cache size: $_cacheSizeStr',
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.white54 : Colors.black45,
                      ),
                    ),
                  ],
                ),
              ),
              ScaleTap(
                onTap: _isCleaning ? null : _clearCache,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.08)
                        : Colors.black.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: _isCleaning
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(
                          'Clear',
                          style: TextStyle(
                            color: isDark ? Colors.white70 : Colors.black87,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
