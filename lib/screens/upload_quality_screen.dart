import 'package:flutter/material.dart';
import 'package:personalcloud/services/upload_quality_service.dart';
import 'package:personalcloud/widgets/scale_tap.dart';

class UploadQualityScreen extends StatefulWidget {
  const UploadQualityScreen({super.key});

  @override
  State<UploadQualityScreen> createState() => _UploadQualityScreenState();
}

class _UploadQualityScreenState extends State<UploadQualityScreen> {
  UploadQuality _imageQuality = UploadQuality.medium;
  UploadQuality _videoQuality = UploadQuality.medium;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadQualities();
  }

  Future<void> _loadQualities() async {
    final img = await UploadQualityService.getImageQuality();
    final vid = await UploadQualityService.getVideoQuality();
    if (mounted) {
      setState(() {
        _imageQuality = img;
        _videoQuality = vid;
        _isLoading = false;
      });
    }
  }

  Future<void> _setImageQuality(UploadQuality quality) async {
    setState(() => _imageQuality = quality);
    await UploadQualityService.setImageQuality(quality);
  }

  Future<void> _setVideoQuality(UploadQuality quality) async {
    setState(() => _videoQuality = quality);
    await UploadQualityService.setVideoQuality(quality);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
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
          'Upload Quality',
          style: TextStyle(
            color: isDark ? Colors.white : Colors.black87,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 40),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ─── Header Info Card ─────────────────────────────────────
                  _buildHeaderBanner(isDark),

                  const SizedBox(height: 24),

                  // ─── Image Quality Section ────────────────────────────────
                  _buildQualityCard(
                    title: 'Image Upload Quality',
                    subtitle: 'Images are optimized before uploading',
                    icon: Icons.image_rounded,
                    accentColor: const Color(0xFFFF85A1),
                    selectedQuality: _imageQuality,
                    onSelect: _setImageQuality,
                    isDark: isDark,
                  ),

                  const SizedBox(height: 20),

                  // ─── Video Quality Section ────────────────────────────────
                  _buildQualityCard(
                    title: 'Video Upload Quality',
                    subtitle: 'Videos are compressed to save cloud storage',
                    icon: Icons.video_library_rounded,
                    accentColor: const Color(0xFF8A00FF),
                    selectedQuality: _videoQuality,
                    onSelect: _setVideoQuality,
                    isDark: isDark,
                  ),

                  const SizedBox(height: 24),

                  // ─── Storage Tip Banner ───────────────────────────────────
                  _buildTipBanner(isDark, primaryColor),
                ],
              ),
            ),
    );
  }

  // ─── Header Banner ────────────────────────────────────────────────────────
  Widget _buildHeaderBanner(bool isDark) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: primaryColor.withOpacity(0.2),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: primaryColor.withOpacity(0.06),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: primaryColor.withOpacity(0.14),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.cloud_upload_rounded,
              color: primaryColor,
              size: 26,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Cloud Optimization',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Configure compression levels to balance visual fidelity with your storage quota.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: isDark ? Colors.white60 : Colors.black54,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ─── Quality Card ─────────────────────────────────────────────────────────
  Widget _buildQualityCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color accentColor,
    required UploadQuality selectedQuality,
    required ValueChanged<UploadQuality> onSelect,
    required bool isDark,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: isDark ? Colors.white.withOpacity(0.05) : Colors.black.withOpacity(0.05),
          width: 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: accentColor.withOpacity(0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: accentColor, size: 22),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15.5,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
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
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Divider(
              height: 1,
              thickness: 1,
              color: isDark ? Colors.white10 : Colors.black12,
            ),
          ),
          ...UploadQuality.values.map(
            (quality) => _buildOptionTile(
              quality: quality,
              isSelected: selectedQuality == quality,
              accentColor: accentColor,
              onTap: () => onSelect(quality),
              isDark: isDark,
            ),
          ),
        ],
      ),
    );
  }

  // ─── Option Tile ──────────────────────────────────────────────────────────
  Widget _buildOptionTile({
    required UploadQuality quality,
    required bool isSelected,
    required Color accentColor,
    required VoidCallback onTap,
    required bool isDark,
  }) {
    final labels = {
      UploadQuality.original: 'Original',
      UploadQuality.medium: 'Medium (Recommended)',
      UploadQuality.low: 'Low (Data Saver)',
    };
    final descriptions = {
      UploadQuality.original: 'No compression, full original quality & raw resolution.',
      UploadQuality.medium: 'Balanced optimization — sharp visuals, saves ~70% storage.',
      UploadQuality.low: 'Maximum compression — smallest file size, fastest upload.',
    };

    return ScaleTap(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        decoration: BoxDecoration(
          color: isSelected ? accentColor.withOpacity(0.06) : Colors.transparent,
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        labels[quality]!,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                          color: isSelected
                              ? accentColor
                              : (isDark ? Colors.white : Colors.black87),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    descriptions[quality]!,
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark ? Colors.white54 : Colors.black45,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 14),
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isSelected ? accentColor : Colors.transparent,
                border: Border.all(
                  color: isSelected
                      ? accentColor
                      : (isDark ? Colors.white30 : Colors.black26),
                  width: 2,
                ),
              ),
              child: isSelected
                  ? const Icon(
                      Icons.check,
                      color: Colors.white,
                      size: 13,
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }

  // ─── Tip Banner ───────────────────────────────────────────────────────────
  Widget _buildTipBanner(bool isDark, Color primaryColor) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark ? Colors.white.withOpacity(0.05) : Colors.black.withOpacity(0.05),
          width: 1,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.info_outline_rounded,
            color: primaryColor,
            size: 20,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Your chosen quality is applied automatically to all future uploads while preserving fast parallel transfers to Cloudflare R2.',
              style: TextStyle(
                fontSize: 12,
                color: isDark ? Colors.white60 : Colors.black54,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
