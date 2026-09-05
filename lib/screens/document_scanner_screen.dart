import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:personalcloud/models/category_model.dart';
import 'package:personalcloud/models/file_model.dart';
import 'package:personalcloud/screens/document_viewer_screen.dart';
import 'package:personalcloud/services/auth_service.dart';
import 'package:personalcloud/services/firestore_service.dart';
import 'package:personalcloud/services/r2_service.dart';
import 'package:personalcloud/utils/app_router.dart';
import 'package:personalcloud/widgets/enhanced_dialogs.dart';
import 'package:personalcloud/widgets/scale_tap.dart';

/// Multi-page Document Camera Scanner that compiles scanned pages into a high-quality PDF.
class DocumentScannerScreen extends StatefulWidget {
  final CategoryModel? targetCategory;
  final bool targetIsHidden;

  const DocumentScannerScreen({
    super.key,
    this.targetCategory,
    this.targetIsHidden = false,
  });

  @override
  State<DocumentScannerScreen> createState() => _DocumentScannerScreenState();
}

class _DocumentScannerScreenState extends State<DocumentScannerScreen> {
  final ImagePicker _picker = ImagePicker();
  final List<File> _pages = [];
  int _currentPageIndex = 0;
  bool _isGeneratingPdf = false;
  bool _isUploading = false;
  final PageController _pageController = PageController();

  @override
  void initState() {
    super.initState();
    // Auto-launch camera on entry for immediate scan experience
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _captureFromCamera();
    });
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  // ─── Camera / Gallery Capture ──────────────────────────────────────────

  Future<void> _captureFromCamera() async {
    try {
      final XFile? photo = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 92,
      );
      if (photo != null) {
        setState(() {
          _pages.add(File(photo.path));
          _currentPageIndex = _pages.length - 1;
        });
        _animateToPage(_currentPageIndex);
      }
    } catch (e) {
      if (mounted) {
        EnhancedDialog.showErrorSnackbar(context, 'Camera error: $e');
      }
    }
  }

  Future<void> _pickFromGallery() async {
    try {
      final List<XFile> images = await _picker.pickMultiImage(
        imageQuality: 92,
      );
      if (images.isNotEmpty) {
        setState(() {
          _pages.addAll(images.map((img) => File(img.path)));
          _currentPageIndex = _pages.length - 1;
        });
        _animateToPage(_currentPageIndex);
      }
    } catch (e) {
      if (mounted) {
        EnhancedDialog.showErrorSnackbar(context, 'Gallery picker error: $e');
      }
    }
  }

  void _animateToPage(int index) {
    if (_pageController.hasClients && index < _pages.length) {
      _pageController.animateToPage(
        index,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _removePage(int index) {
    if (index >= 0 && index < _pages.length) {
      setState(() {
        _pages.removeAt(index);
        if (_currentPageIndex >= _pages.length) {
          _currentPageIndex = (_pages.length - 1).clamp(0, 9999);
        }
      });
      _animateToPage(_currentPageIndex);
    }
  }

  void _movePage(int fromIndex, int toIndex) {
    if (toIndex < 0 || toIndex >= _pages.length) return;
    setState(() {
      final item = _pages.removeAt(fromIndex);
      _pages.insert(toIndex, item);
      _currentPageIndex = toIndex;
    });
    _animateToPage(toIndex);
  }

  // ─── PDF Generation ───────────────────────────────────────────────────

  Future<File?> _generatePdf(String documentName) async {
    if (_pages.isEmpty) return null;

    final pdf = pw.Document(
      title: documentName,
      author: 'CloudGuard Scanner',
    );

    for (int i = 0; i < _pages.length; i++) {
      final file = _pages[i];
      final imageBytes = await file.readAsBytes();
      final image = pw.MemoryImage(imageBytes);

      pdf.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: pw.EdgeInsets.zero,
          build: (pw.Context ctx) {
            return pw.FullPage(
              ignoreMargins: true,
              child: pw.Center(
                child: pw.Image(
                  image,
                  fit: pw.BoxFit.contain,
                ),
              ),
            );
          },
        ),
      );
    }

    final outputDir = await getTemporaryDirectory();
    final cleanName = documentName.toLowerCase().endsWith('.pdf')
        ? documentName
        : '$documentName.pdf';
    final outputFile = File('${outputDir.path}/$cleanName');
    final pdfBytes = await pdf.save();
    await outputFile.writeAsBytes(pdfBytes);
    return outputFile;
  }

  // ─── Complete & Save / Upload ──────────────────────────────────────────

  Future<void> _handleSavePdf() async {
    if (_pages.isEmpty) {
      EnhancedDialog.showErrorSnackbar(context, 'Please scan at least one page');
      return;
    }

    final defaultName = 'Scan_${DateFormat('yyyyMMdd_HHmmss').format(DateTime.now())}.pdf';
    final customName = await EnhancedDialog.showFileNameDialog(
      context: context,
      defaultName: defaultName,
      title: 'Save Scanned PDF',
      hint: 'Enter document name',
    );

    if (customName == null || customName.trim().isEmpty) return;
    final finalName = customName.trim().endsWith('.pdf') ? customName.trim() : '${customName.trim()}.pdf';

    setState(() => _isGeneratingPdf = true);

    try {
      final pdfFile = await _generatePdf(finalName);
      if (pdfFile == null) throw 'Failed to generate PDF document';

      if (!mounted) return;
      setState(() => _isGeneratingPdf = false);

      // Present options: Upload directly or Open & View
      _showSaveOptionsModal(pdfFile, finalName);
    } catch (e) {
      if (mounted) {
        setState(() => _isGeneratingPdf = false);
        EnhancedDialog.showErrorSnackbar(context, 'Failed to create PDF: $e');
      }
    }
  }

  void _showSaveOptionsModal(File pdfFile, String finalName) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (modalCtx) {
        return Container(
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border.all(
              color: isDark ? Colors.white12 : Colors.black12,
            ),
          ),
          padding: EdgeInsets.fromLTRB(
            24,
            16,
            24,
            MediaQuery.of(context).padding.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? Colors.white24 : Colors.black26,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.red.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(
                      Icons.picture_as_pdf_rounded,
                      color: Colors.redAccent,
                      size: 28,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          finalName,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${_pages.length} ${_pages.length == 1 ? "page" : "pages"} • Ready to save',
                          style: TextStyle(
                            fontSize: 13,
                            color: isDark ? Colors.white54 : Colors.black54,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              // Option 1: Upload to Cloud Vault
              _modalOptionTile(
                icon: widget.targetIsHidden ? Icons.vpn_key_rounded : Icons.cloud_upload_rounded,
                title: widget.targetIsHidden
                    ? 'Save to Hidden Vault'
                    : 'Upload to Secure Cloud',
                subtitle: widget.targetIsHidden
                    ? 'Encrypted & protected in Hidden Folder'
                    : 'Save in Documents category',
                color: widget.targetIsHidden ? Colors.amber : Colors.blueAccent,
                onTap: () {
                  Navigator.pop(modalCtx);
                  _uploadPdfToCloud(pdfFile, finalName);
                },
              ),
              const SizedBox(height: 10),
              // Option 2: View Document Now (with Print & Share)
              _modalOptionTile(
                icon: Icons.visibility_rounded,
                title: 'View & Print Document',
                subtitle: 'Inspect pages, print, or share with other apps',
                color: Colors.teal,
                onTap: () {
                  Navigator.pop(modalCtx);
                  final tempModel = FileModel(
                    id: 'temp_scan_${DateTime.now().millisecondsSinceEpoch}',
                    name: finalName,
                    path: pdfFile.path,
                    type: FileType.document,
                    dateAdded: DateTime.now(),
                    size: '${(pdfFile.lengthSync() / 1024).toStringAsFixed(1)} KB',
                    localFile: pdfFile,
                  );
                  Navigator.push(
                    context,
                    AppRouter.slide(
                      DocumentViewerScreen(
                        file: tempModel,
                        isHidden: widget.targetIsHidden,
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _modalOptionTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required VoidCallback onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: isDark ? Colors.white.withOpacity(0.04) : Colors.black.withOpacity(0.03),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isDark ? Colors.white10 : Colors.black12,
            ),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color, size: 22),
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
                        fontSize: 14.5,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.white54 : Colors.black54,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.arrow_forward_ios_rounded,
                size: 13,
                color: isDark ? Colors.white30 : Colors.black26,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _uploadPdfToCloud(File pdfFile, String finalName) async {
    final user = AuthService().currentUser;
    if (user == null) return;

    setState(() => _isUploading = true);

    try {
      final categoryTitle = widget.targetCategory?.title ?? 'Documents';
      final categoryId = widget.targetCategory?.id ?? 'documents';
      final actualSize = await pdfFile.length();

      // Upload to secure cloud
      final uploadResult = await CloudflareR2Service().uploadFile(
        pdfFile,
        user.uid,
        categoryTitle,
      );

      final tempId = DateTime.now().millisecondsSinceEpoch.toString();
      final newFile = FileModel(
        id: tempId,
        name: finalName,
        path: uploadResult.objectName,
        type: FileType.document,
        dateAdded: DateTime.now(),
        size: '${(actualSize / 1024).toStringAsFixed(1)} KB',
        downloadUrl: uploadResult.downloadUrl,
        categoryId: categoryId,
        isHidden: widget.targetIsHidden,
        localFile: pdfFile,
      );

      await FirestoreService().addFile(user.uid, newFile, customId: tempId);
      await FirestoreService().updateUsedStorage(user.uid, actualSize);

      if (mounted) {
        setState(() => _isUploading = false);
        EnhancedDialog.showSuccessSnackbar(
          context,
          '"$finalName" uploaded successfully',
        );
        Navigator.pop(context, pdfFile);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isUploading = false);
        EnhancedDialog.showErrorSnackbar(context, 'Upload failed: $e');
      }
    }
  }

  // ─── UI BUILD ──────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0C101A) : const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(
            Icons.close_rounded,
            color: isDark ? Colors.white : Colors.black87,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Document Scanner',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 18,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
            if (_pages.isNotEmpty)
              Text(
                'Page ${_currentPageIndex + 1} of ${_pages.length}',
                style: TextStyle(
                  fontSize: 12,
                  color: isDark ? Colors.white54 : Colors.black54,
                ),
              ),
          ],
        ),
        actions: [
          if (_pages.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: ScaleTap(
                onTap: _isGeneratingPdf || _isUploading ? () {} : _handleSavePdf,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF2563EB), Color(0xFF1D4ED8)],
                    ),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.blue.withOpacity(0.3),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_isGeneratingPdf || _isUploading)
                        const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      else ...[
                        const Icon(
                          Icons.picture_as_pdf_rounded,
                          color: Colors.white,
                          size: 16,
                        ),
                        const SizedBox(width: 6),
                        const Text(
                          'Save PDF',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
      body: _pages.isEmpty ? _buildEmptyState() : _buildScannerView(),
      bottomNavigationBar: _buildBottomActionsBar(),
    );
  }

  Widget _buildEmptyState() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                color: Colors.blue.withOpacity(0.12),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.blue.withOpacity(0.25)),
              ),
              child: const Icon(
                Icons.document_scanner_rounded,
                size: 72,
                color: Color(0xFF2563EB),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'No Pages Scanned Yet',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Tap the camera button below to take a photo of your document or import existing photos.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: isDark ? Colors.white54 : Colors.black54,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 32),
            ScaleTap(
              onTap: _captureFromCamera,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                decoration: BoxDecoration(
                  color: const Color(0xFF2563EB),
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.blue.withOpacity(0.35),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.camera_alt_rounded, color: Colors.white),
                    SizedBox(width: 10),
                    Text(
                      'Capture First Page',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildScannerView() {
    return Column(
      children: [
        // Main page preview
        Expanded(
          child: PageView.builder(
            controller: _pageController,
            itemCount: _pages.length,
            onPageChanged: (idx) {
              setState(() => _currentPageIndex = idx);
            },
            itemBuilder: (context, index) {
              final file = _pages[index];
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.black12,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: Colors.white.withOpacity(0.12),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.2),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        InteractiveViewer(
                          maxScale: 4.0,
                          child: Image.file(
                            file,
                            fit: BoxFit.contain,
                          ),
                        ),
                        // Page badge tag
                        Positioned(
                          top: 12,
                          left: 12,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.black.withOpacity(0.65),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              'Page ${index + 1}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                        // Action buttons on page (delete, reorder)
                        Positioned(
                          top: 12,
                          right: 12,
                          child: Row(
                            children: [
                              if (index > 0)
                                _iconBadgeBtn(
                                  icon: Icons.arrow_back_ios_new_rounded,
                                  tooltip: 'Move Left',
                                  onTap: () => _movePage(index, index - 1),
                                ),
                              if (index < _pages.length - 1)
                                _iconBadgeBtn(
                                  icon: Icons.arrow_forward_ios_rounded,
                                  tooltip: 'Move Right',
                                  onTap: () => _movePage(index, index + 1),
                                ),
                              _iconBadgeBtn(
                                icon: Icons.delete_outline_rounded,
                                color: Colors.redAccent,
                                tooltip: 'Remove Page',
                                onTap: () => _removePage(index),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),

        // Thumbnail strip
        Container(
          height: 72,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            itemCount: _pages.length,
            itemBuilder: (context, idx) {
              final isSelected = idx == _currentPageIndex;
              return GestureDetector(
                onTap: () {
                  setState(() => _currentPageIndex = idx);
                  _animateToPage(idx);
                },
                child: Container(
                  width: 52,
                  margin: const EdgeInsets.only(right: 10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: isSelected ? const Color(0xFF2563EB) : Colors.transparent,
                      width: 2.5,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: Image.file(
                      _pages[idx],
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _iconBadgeBtn({
    required IconData icon,
    required VoidCallback onTap,
    required String tooltip,
    Color color = Colors.white,
  }) {
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: Tooltip(
        message: tooltip,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.black.withOpacity(0.65),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 16),
          ),
        ),
      ),
    );
  }

  Widget _buildBottomActionsBar() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return SafeArea(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          border: Border(
            top: BorderSide(
              color: isDark ? Colors.white10 : Colors.black12,
            ),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _pickFromGallery,
                icon: const Icon(Icons.photo_library_rounded, size: 18),
                label: const Text('Add Photos'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: ElevatedButton.icon(
                onPressed: _captureFromCamera,
                icon: const Icon(Icons.camera_alt_rounded, size: 18, color: Colors.white),
                label: const Text('Add Page', style: TextStyle(color: Colors.white)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF2563EB),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
