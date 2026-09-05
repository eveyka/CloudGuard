import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui';
import 'package:archive/archive.dart';
import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:photo_view/photo_view.dart';
import 'package:printing/printing.dart';

import 'package:personalcloud/models/file_model.dart';
import 'package:personalcloud/services/download_service.dart';
import 'package:personalcloud/services/firestore_service.dart';
import 'package:personalcloud/services/r2_service.dart';
import 'package:personalcloud/widgets/enhanced_dialogs.dart';

enum DocumentFormatType {
  pdf,
  text,
  csv,
  word,
  excel,
  powerpoint,
  image,
  generic,
}

enum ReadingTheme {
  oledBlack,
  sepia,
  paperWhite,
}

class DocumentViewerScreen extends StatefulWidget {
  final FileModel file;
  final bool isHidden;
  final bool isFromImportantCategory;

  const DocumentViewerScreen({
    super.key,
    required this.file,
    this.isHidden = false,
    this.isFromImportantCategory = false,
  });

  @override
  State<DocumentViewerScreen> createState() => _DocumentViewerScreenState();
}

class _DocumentViewerScreenState extends State<DocumentViewerScreen> {
  final CloudflareR2Service _r2Service = CloudflareR2Service();
  final DownloadService _downloadService = DownloadService();
  final FirestoreService _firestoreService = FirestoreService();

  late FileModel _currentFile;
  late bool _isImportant;

  bool _isLoading = true;
  double _loadProgress = 0.0;
  String _loadingStatus = 'Preparing document...';
  String? _errorMessage;

  Uint8List? _fileBytes;
  String? _localCachedPath;
  DocumentFormatType _formatType = DocumentFormatType.generic;
  ReadingTheme _readingTheme = ReadingTheme.oledBlack;

  // Text viewer state
  String _textContent = '';
  List<String> _textLines = [];
  bool _wrapLines = true;
  double _fontSize = 13.0;
  bool _showSearch = false;
  final TextEditingController _searchController = TextEditingController();
  List<int> _searchMatchLineIndices = [];
  int _currentSearchMatchIndex = 0;

  // CSV viewer state
  List<List<String>> _csvRows = [];
  bool _showCsvTable = true;

  // Word docx extracted text
  String? _docxExtractedText;

  // Download state
  bool _isDownloading = false;
  double? _downloadProgress;

  @override
  void initState() {
    super.initState();
    _currentFile = widget.file;
    _isImportant = _currentFile.isImportant;
    _detectFormatType();
    _loadDocument();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _detectFormatType() {
    final ext = _currentFile.name.contains('.')
        ? _currentFile.name.split('.').last.toLowerCase()
        : '';

    if (ext == 'pdf') {
      _formatType = DocumentFormatType.pdf;
    } else if (['txt', 'json', 'log', 'xml', 'html', 'css', 'js', 'ts', 'dart', 'java', 'py', 'c', 'cpp', 'h', 'sql', 'yaml', 'yml', 'sh', 'bat', 'md', 'ini', 'conf', 'env'].contains(ext)) {
      _formatType = DocumentFormatType.text;
    } else if (ext == 'csv') {
      _formatType = DocumentFormatType.csv;
    } else if (['docx', 'doc'].contains(ext)) {
      _formatType = DocumentFormatType.word;
    } else if (['xlsx', 'xls'].contains(ext)) {
      _formatType = DocumentFormatType.excel;
    } else if (['pptx', 'ppt'].contains(ext)) {
      _formatType = DocumentFormatType.powerpoint;
    } else if (['jpg', 'jpeg', 'png', 'webp', 'gif', 'bmp', 'svg'].contains(ext)) {
      _formatType = DocumentFormatType.image;
    } else {
      _formatType = DocumentFormatType.generic;
    }
  }

  Future<void> _loadDocument() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _loadProgress = 0.0;
      _loadingStatus = 'Connecting to storage...';
    });

    try {
      // 1. Check if localFile exists
      if (_currentFile.localFile != null && await _currentFile.localFile!.exists()) {
        _localCachedPath = _currentFile.localFile!.path;
        _fileBytes = await _currentFile.localFile!.readAsBytes();
      } else {
        // 2. Resolve download URL (from R2 or downloadUrl)
        String? directUrl = _currentFile.downloadUrl;
        if (_currentFile.path.isNotEmpty && !_currentFile.path.startsWith('http')) {
          try {
            directUrl = await _r2Service.getPresignedUrl(_currentFile.path);
          } catch (e) {
            debugPrint('Failed to get presigned URL: $e');
          }
        }
        directUrl ??= _currentFile.downloadUrl;

        if (directUrl == null || directUrl.isEmpty) {
          throw Exception('Document link is not available');
        }

        // 3. Download to temporary cache
        final tempDir = await getTemporaryDirectory();
        final sanitizedName = _currentFile.name.replaceAll(RegExp(r'[^\w\s\-\.]'), '_');
        final targetPath = '${tempDir.path}/PersonalCloud_cache_${_currentFile.id}_$sanitizedName';
        final cachedFile = File(targetPath);

        if (await cachedFile.exists() && await cachedFile.length() > 0) {
          _localCachedPath = targetPath;
          _fileBytes = await cachedFile.readAsBytes();
        } else {
          setState(() {
            _loadingStatus = 'Downloading document...';
          });

          await Dio().download(
            directUrl,
            targetPath,
            onReceiveProgress: (received, total) {
              if (total > 0 && mounted) {
                setState(() {
                  _loadProgress = received / total;
                  _loadingStatus = 'Downloading ${(received / 1024).toStringAsFixed(1)} KB of ${(total / 1024).toStringAsFixed(1)} KB';
                });
              }
            },
          );

          _localCachedPath = targetPath;
          _fileBytes = await cachedFile.readAsBytes();
        }
      }

      // Process content based on format
      if (_fileBytes != null) {
        if (_formatType == DocumentFormatType.text || _formatType == DocumentFormatType.csv) {
          _textContent = utf8.decode(_fileBytes!, allowMalformed: true);
          _textLines = _textContent.split('\n');

          if (_formatType == DocumentFormatType.csv) {
            _parseCsvData(_textContent);
          }
        } else if (_formatType == DocumentFormatType.word && _currentFile.name.toLowerCase().endsWith('.docx')) {
          _docxExtractedText = _extractDocxText(_fileBytes!);
        }
      }

      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Document loading failed: $e');
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Could not load document: $e';
        });
      }
    }
  }

  String? _extractDocxText(Uint8List bytes) {
    try {
      final archive = ZipDecoder().decodeBytes(bytes);
      final docFile = archive.findFile('word/document.xml');
      if (docFile != null) {
        final xml = utf8.decode(docFile.content as List<int>, allowMalformed: true);
        final buffer = StringBuffer();
        final pRegex = RegExp(r'<w:p[ >](.*?)</w:p>', dotAll: true);
        final tRegex = RegExp(r'<w:t[ >](.*?)</w:t>', dotAll: true);

        final pMatches = pRegex.allMatches(xml);
        if (pMatches.isNotEmpty) {
          for (final p in pMatches) {
            final pContent = p.group(1) ?? '';
            final tMatches = tRegex.allMatches(pContent);
            final line = tMatches.map((m) => m.group(1) ?? '').join('');
            if (line.isNotEmpty) {
              final unescaped = line
                  .replaceAll('&amp;', '&')
                  .replaceAll('&lt;', '<')
                  .replaceAll('&gt;', '>')
                  .replaceAll('&quot;', '"')
                  .replaceAll('&apos;', "'");
              buffer.writeln(unescaped);
            }
          }
        } else {
          for (final m in tRegex.allMatches(xml)) {
            buffer.write(m.group(1) ?? '');
          }
        }
        final result = buffer.toString().trim();
        return result.isNotEmpty ? result : null;
      }
    } catch (e) {
      debugPrint('Error parsing docx text: $e');
    }
    return null;
  }

  void _parseCsvData(String content) {
    final lines = content.split('\n');
    final rows = <List<String>>[];
    for (final line in lines) {
      if (line.trim().isEmpty) continue;
      // Handle simple CSV splitting (supporting comma, semicolon, or tab)
      final delimiter = line.contains('\t') ? '\t' : (line.contains(';') && !line.contains(',') ? ';' : ',');
      final cells = line.split(delimiter).map((c) => c.trim().replaceAll(RegExp(r'^"|"$'), '')).toList();
      rows.add(cells);
    }
    _csvRows = rows;
  }

  void _onSearchChanged(String query) {
    if (query.trim().isEmpty) {
      setState(() {
        _searchMatchLineIndices = [];
        _currentSearchMatchIndex = 0;
      });
      return;
    }

    final lower = query.toLowerCase();
    final matches = <int>[];
    for (int i = 0; i < _textLines.length; i++) {
      if (_textLines[i].toLowerCase().contains(lower)) {
        matches.add(i);
      }
    }

    setState(() {
      _searchMatchLineIndices = matches;
      _currentSearchMatchIndex = matches.isNotEmpty ? 0 : 0;
    });
  }

  // ─────────────────── Actions ───────────────────

  /// 1. Print action: Native system print dialog
  Future<void> _printDocument() async {
    if (_fileBytes == null) {
      EnhancedDialog.showNotification(context, 'Document is still loading...', isError: true);
      return;
    }

    try {
      if (_formatType == DocumentFormatType.pdf) {
        // Direct PDF print
        await Printing.layoutPdf(
          onLayout: (PdfPageFormat format) async => _fileBytes!,
          name: _currentFile.name,
        );
      } else if (_formatType == DocumentFormatType.text || _formatType == DocumentFormatType.csv) {
        // Convert Text to PDF for printing
        final doc = pw.Document();
        final textToPrint = _textContent;
        doc.addPage(
          pw.MultiPage(
            pageFormat: PdfPageFormat.a4,
            margin: const pw.EdgeInsets.all(32),
            header: (pw.Context ctx) => pw.Container(
              padding: const pw.EdgeInsets.only(bottom: 12),
              decoration: const pw.BoxDecoration(
                border: pw.Border(bottom: pw.BorderSide(color: PdfColors.grey300)),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(_currentFile.name, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 12)),
                  pw.Text(
                    DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now()),
                    style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey600),
                  ),
                ],
              ),
            ),
            footer: (pw.Context ctx) => pw.Container(
              padding: const pw.EdgeInsets.only(top: 8),
              alignment: pw.Alignment.centerRight,
              child: pw.Text(
                'Page ${ctx.pageNumber} of ${ctx.pagesCount}',
                style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey600),
              ),
            ),
            build: (pw.Context ctx) => [
              pw.Paragraph(
                text: textToPrint,
                style: const pw.TextStyle(fontSize: 10, lineSpacing: 2),
              ),
            ],
          ),
        );

        final bytes = await doc.save();
        await Printing.layoutPdf(onLayout: (_) => bytes, name: _currentFile.name);
      } else if (_formatType == DocumentFormatType.image) {
        // Convert Image to printable PDF
        final doc = pw.Document();
        final img = pw.MemoryImage(_fileBytes!);
        doc.addPage(
          pw.Page(
            pageFormat: PdfPageFormat.a4,
            build: (pw.Context ctx) => pw.Center(
              child: pw.Image(img, fit: pw.BoxFit.contain),
            ),
          ),
        );
        final bytes = await doc.save();
        await Printing.layoutPdf(onLayout: (_) => bytes, name: _currentFile.name);
      } else if (_docxExtractedText != null && _docxExtractedText!.isNotEmpty) {
        // Print extracted Word document text
        final doc = pw.Document();
        doc.addPage(
          pw.MultiPage(
            pageFormat: PdfPageFormat.a4,
            margin: const pw.EdgeInsets.all(32),
            header: (pw.Context ctx) => pw.Container(
              padding: const pw.EdgeInsets.only(bottom: 12),
              decoration: const pw.BoxDecoration(
                border: pw.Border(bottom: pw.BorderSide(color: PdfColors.grey300)),
              ),
              child: pw.Text(_currentFile.name, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 13)),
            ),
            build: (pw.Context ctx) => [
              pw.Paragraph(
                text: _docxExtractedText!,
                style: const pw.TextStyle(fontSize: 11, lineSpacing: 3),
              ),
            ],
          ),
        );
        final bytes = await doc.save();
        await Printing.layoutPdf(onLayout: (_) => bytes, name: _currentFile.name);
      } else {
        // For Office docs without text or generic files, prompt to open in external app
        _openInOtherApp();
      }
    } catch (e) {
      debugPrint('Print error: $e');
      if (mounted) {
        EnhancedDialog.showNotification(context, 'Print error: $e', isError: true);
      }
    }
  }

  /// 2. View in other app action: Native external app picker (Word, Adobe, Excel, Docs, etc.)
  Future<void> _openInOtherApp() async {
    final cached = _localCachedPath;
    final exists = cached != null && await File(cached).exists();
    if (!exists) {
      if (mounted) {
        EnhancedDialog.showNotification(context, 'Preparing file for other app...', isError: false);
      }
      await _loadDocument();
    }

    final updatedCached = _localCachedPath;
    final updatedExists = updatedCached != null && await File(updatedCached).exists();
    if (!updatedExists) {
      if (mounted) {
        EnhancedDialog.showNotification(context, 'Could not prepare file for opening', isError: true);
      }
      return;
    }

    try {
      final result = await OpenFilex.open(_localCachedPath!);
      if (result.type != ResultType.done && mounted) {
        if (result.type == ResultType.noAppToOpen) {
          EnhancedDialog.showNotification(
            context,
            'No app found on device to open "${_currentFile.name}". Please install a viewer app.',
            isError: true,
          );
        } else if (result.type == ResultType.permissionDenied) {
          EnhancedDialog.showNotification(context, 'Permission denied to open file', isError: true);
        } else {
          EnhancedDialog.showNotification(context, 'Cannot open file: ${result.message}', isError: true);
        }
      }
    } catch (e) {
      debugPrint('Open in other app error: $e');
      if (mounted) {
        EnhancedDialog.showNotification(context, 'Failed to open external app: $e', isError: true);
      }
    }
  }

  /// 3. Download action: Saves to public Downloads directory
  Future<void> _downloadDocument() async {
    if (_isDownloading) return;
    setState(() {
      _isDownloading = true;
      _downloadProgress = 0.0;
    });

    try {
      final savedMessage = await _downloadService.downloadFile(
        file: _currentFile,
        onProgress: (received, total) {
          if (total > 0 && mounted) {
            setState(() {
              _downloadProgress = received / total;
            });
          }
        },
      );

      if (mounted) {
        EnhancedDialog.showNotification(context, savedMessage, isError: false);
      }
    } catch (e) {
      if (mounted) {
        EnhancedDialog.showNotification(context, 'Download failed: $e', isError: true);
      }
    } finally {
      if (mounted) {
        setState(() {
          _isDownloading = false;
          _downloadProgress = null;
        });
      }
    }
  }

  /// 4. Share action
  Future<void> _shareDocument() async {
    if (_localCachedPath != null && await File(_localCachedPath!).exists()) {
      try {
        await Printing.sharePdf(
          bytes: _fileBytes ?? await File(_localCachedPath!).readAsBytes(),
          filename: _currentFile.name,
        );
      } catch (_) {
        _openInOtherApp();
      }
    } else {
      if (mounted) {
        EnhancedDialog.showNotification(context, 'File not ready to share', isError: true);
      }
    }
  }

  /// 5. Toggle Star / Important
  Future<void> _toggleImportant() async {
    final newImportant = !_isImportant;
    setState(() => _isImportant = newImportant);

    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      try {
        final updated = _currentFile.copyWith(isImportant: newImportant);
        await _firestoreService.updateFile(user.uid, updated);
        _currentFile = updated;
        if (mounted) {
          EnhancedDialog.showNotification(
            context,
            newImportant ? 'Starred as Important ★' : 'Removed from Important',
          );
        }
      } catch (e) {
        setState(() => _isImportant = !newImportant);
        if (mounted) {
          EnhancedDialog.showNotification(context, 'Failed to update star: $e', isError: true);
        }
      }
    }
  }

  void _showFileDetails() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => Container(
        margin: const EdgeInsets.all(16),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.1),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.3),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _getFormatColor().withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(_getFormatIcon(), color: _getFormatColor(), size: 28),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _currentFile.name,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _formatType.name.toUpperCase(),
                        style: TextStyle(
                          fontSize: 12,
                          color: _getFormatColor(),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            const Divider(),
            const SizedBox(height: 10),
            _infoRow('File Size', _currentFile.size),
            _infoRow('Date Added', DateFormat('MMM dd, yyyy • hh:mm a').format(_currentFile.dateAdded)),
            if (_localCachedPath != null)
              _infoRow('Local Status', 'Cached on device ✓'),
            _infoRow('Vault', widget.isHidden ? 'Hidden Vault 🔐' : 'Standard Storage 📁'),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.check_rounded, size: 18),
                label: const Text('Close'),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(color: Theme.of(context).brightness == Brightness.dark ? Colors.white60 : Colors.black54, fontSize: 13)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
        ],
      ),
    );
  }

  void _showRenameDialog() async {
    final newName = await EnhancedDialog.showRenameDialog(
      context: context,
      currentName: _currentFile.name,
      title: 'Rename Document',
      hint: 'Enter new document name',
    );

    if (newName != null && newName != _currentFile.name) {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        final updated = _currentFile.copyWith(name: newName);
        await _firestoreService.updateFile(user.uid, updated);
        setState(() {
          _currentFile = updated;
          _detectFormatType();
        });
        if (mounted) {
          EnhancedDialog.showNotification(context, 'Document renamed successfully ✓');
        }
      }
    }
  }

  void _confirmDelete() async {
    final confirmed = await EnhancedDialog.showDeleteConfirmation(
      context: context,
      title: 'Delete Document?',
      message: 'Are you sure you want to move "${_currentFile.name}" to Trash?',
      confirmText: 'Delete',
      cancelText: 'Cancel',
    );

    if (confirmed == true) {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        await _firestoreService.softDeleteFile(user.uid, _currentFile.id);
        if (mounted) {
          EnhancedDialog.showNotification(context, 'Moved to Trash ✓');
          Navigator.pop(context);
        }
      }
    }
  }

  void _showMoreMenu() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => Container(
        margin: const EdgeInsets.all(16),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.1),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.info_outline_rounded, color: Colors.blueAccent),
              title: const Text('Document Details'),
              onTap: () {
                Navigator.pop(context);
                _showFileDetails();
              },
            ),
            ListTile(
              leading: Icon(
                _isImportant ? Icons.star_rounded : Icons.star_outline_rounded,
                color: Colors.amber,
              ),
              title: Text(_isImportant ? 'Unstar Document' : 'Star as Important'),
              onTap: () {
                Navigator.pop(context);
                _toggleImportant();
              },
            ),
            ListTile(
              leading: const Icon(Icons.edit_rounded, color: Colors.orangeAccent),
              title: const Text('Rename Document'),
              onTap: () {
                Navigator.pop(context);
                _showRenameDialog();
              },
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.delete_rounded, color: Colors.redAccent),
              title: const Text('Move to Trash', style: TextStyle(color: Colors.redAccent)),
              onTap: () {
                Navigator.pop(context);
                _confirmDelete();
              },
            ),
          ],
        ),
      ),
    );
  }

  // ─────────────────── Format Icons & Colors ───────────────────

  IconData _getFormatIcon() {
    switch (_formatType) {
      case DocumentFormatType.pdf:
        return Icons.picture_as_pdf_rounded;
      case DocumentFormatType.text:
        return Icons.article_rounded;
      case DocumentFormatType.csv:
        return Icons.table_chart_rounded;
      case DocumentFormatType.word:
        return Icons.description_rounded;
      case DocumentFormatType.excel:
        return Icons.grid_on_rounded;
      case DocumentFormatType.powerpoint:
        return Icons.slideshow_rounded;
      case DocumentFormatType.image:
        return Icons.image_rounded;
      case DocumentFormatType.generic:
        return Icons.insert_drive_file_rounded;
    }
  }

  Color _getFormatColor() {
    switch (_formatType) {
      case DocumentFormatType.pdf:
        return const Color(0xFFEF4444); // Red
      case DocumentFormatType.text:
        return const Color(0xFF3B82F6); // Blue
      case DocumentFormatType.csv:
        return const Color(0xFF10B981); // Emerald
      case DocumentFormatType.word:
        return const Color(0xFF2563EB); // Word Blue
      case DocumentFormatType.excel:
        return const Color(0xFF16A34A); // Excel Green
      case DocumentFormatType.powerpoint:
        return const Color(0xFFEA580C); // PPT Orange
      case DocumentFormatType.image:
        return const Color(0xFF8B5CF6); // Purple
      case DocumentFormatType.generic:
        return const Color(0xFF64748B); // Slate
    }
  }

  // ─────────────────── BUILD ───────────────────

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
      appBar: _buildAppBar(isDark),
      body: Stack(
        children: [
          Positioned.fill(
            child: _isLoading
                ? _buildLoadingState(isDark)
                : (_errorMessage != null
                    ? _buildErrorState(isDark)
                    : _buildContentBody(isDark)),
          ),
          // Bottom Bar
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: _buildBottomActionBar(isDark),
          ),
        ],
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(bool isDark) {
    final ext = _currentFile.name.contains('.') ? _currentFile.name.split('.').last.toUpperCase() : 'DOC';

    return AppBar(
      backgroundColor: isDark ? const Color(0xFF1E293B).withValues(alpha: 0.85) : Colors.white.withValues(alpha: 0.85),
      elevation: 0,
      titleSpacing: 0,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
        onPressed: () => Navigator.pop(context),
      ),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: _getFormatColor().withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: _getFormatColor().withValues(alpha: 0.3)),
            ),
            child: Text(
              ext,
              style: TextStyle(
                color: _getFormatColor(),
                fontSize: 11,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.5,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _currentFile.name,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  _currentFile.size,
                  style: TextStyle(
                    fontSize: 11,
                    color: isDark ? Colors.white54 : Colors.black45,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        if (_formatType == DocumentFormatType.text)
          IconButton(
            icon: Icon(_showSearch ? Icons.search_off_rounded : Icons.search_rounded),
            tooltip: 'Find in text',
            onPressed: () {
              setState(() {
                _showSearch = !_showSearch;
                if (!_showSearch) {
                  _searchController.clear();
                  _searchMatchLineIndices = [];
                }
              });
            },
          ),
        IconButton(
          icon: Icon(
            _isImportant ? Icons.star_rounded : Icons.star_outline_rounded,
            color: _isImportant ? Colors.amber : null,
          ),
          tooltip: 'Star / Important',
          onPressed: _toggleImportant,
        ),
        IconButton(
          icon: const Icon(Icons.more_vert_rounded),
          tooltip: 'More options',
          onPressed: _showMoreMenu,
        ),
        const SizedBox(width: 4),
      ],
    );
  }

  Widget _buildLoadingState(bool isDark) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: _getFormatColor().withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(_getFormatIcon(), size: 48, color: _getFormatColor()),
            ),
            const SizedBox(height: 24),
            Text(
              _currentFile.name,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              textAlign: TextAlign.center,
              maxLines: 2,
            ),
            const SizedBox(height: 8),
            Text(
              _loadingStatus,
              style: TextStyle(color: isDark ? Colors.white60 : Colors.black54, fontSize: 13),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: 220,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: _loadProgress > 0 ? _loadProgress : null,
                  backgroundColor: isDark ? Colors.white12 : Colors.black12,
                  valueColor: AlwaysStoppedAnimation<Color>(_getFormatColor()),
                  minHeight: 6,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorState(bool isDark) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline_rounded, size: 64, color: Colors.redAccent),
            const SizedBox(height: 16),
            const Text(
              'Could not open document',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
            ),
            const SizedBox(height: 8),
            Text(
              _errorMessage ?? 'An error occurred while loading this document.',
              textAlign: TextAlign.center,
              style: TextStyle(color: isDark ? Colors.white60 : Colors.black54, fontSize: 13),
            ),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                OutlinedButton.icon(
                  onPressed: _loadDocument,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Try Again'),
                ),
                const SizedBox(width: 12),
                ElevatedButton.icon(
                  onPressed: _openInOtherApp,
                  icon: const Icon(Icons.open_in_new_rounded, size: 18),
                  label: const Text('Open with External App'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContentBody(bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 90), // Space for bottom action bar
      child: _buildFormatSpecificViewer(isDark),
    );
  }

  Widget _buildFormatSpecificViewer(bool isDark) {
    switch (_formatType) {
      case DocumentFormatType.pdf:
        return _buildPdfViewer(isDark);
      case DocumentFormatType.text:
        return _buildTextViewer(isDark);
      case DocumentFormatType.csv:
        return _buildCsvViewer(isDark);
      case DocumentFormatType.word:
        return _buildWordViewer(isDark);
      case DocumentFormatType.excel:
      case DocumentFormatType.powerpoint:
      case DocumentFormatType.generic:
        return _buildOfficeOrGenericCard(isDark);
      case DocumentFormatType.image:
        return _buildImageViewer();
    }
  }

  // ─── 1. PDF Viewer ───
  Widget _buildPdfViewer(bool isDark) {
    if (_fileBytes == null) {
      return const Center(child: CircularProgressIndicator());
    }

    return PdfPreview(
      build: (format) async => _fileBytes!,
      canChangeOrientation: false,
      canChangePageFormat: false,
      canDebug: false,
      allowPrinting: false, // Unified in our bottom bar
      allowSharing: false, // Unified in our bottom bar
      pdfFileName: _currentFile.name,
      loadingWidget: _buildLoadingState(isDark),
      scrollViewDecoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
      ),
      previewPageMargin: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
    );
  }

  Color _getReadingBg(bool isDark) {
    switch (_readingTheme) {
      case ReadingTheme.oledBlack:
        return const Color(0xFF070B14);
      case ReadingTheme.sepia:
        return const Color(0xFFFBF0D9);
      case ReadingTheme.paperWhite:
        return const Color(0xFFFFFFFF);
    }
  }

  Color _getReadingTextColor() {
    switch (_readingTheme) {
      case ReadingTheme.oledBlack:
        return const Color(0xFFE2E8F0);
      case ReadingTheme.sepia:
        return const Color(0xFF382914);
      case ReadingTheme.paperWhite:
        return const Color(0xFF0F172A);
    }
  }

  Color _getReadingLineNumColor() {
    switch (_readingTheme) {
      case ReadingTheme.oledBlack:
        return Colors.white24;
      case ReadingTheme.sepia:
        return const Color(0xFF9E8A6C);
      case ReadingTheme.paperWhite:
        return Colors.black26;
    }
  }

  Widget _readingThemeDot(ReadingTheme theme, Color color, String label) {
    final isSelected = _readingTheme == theme;
    return GestureDetector(
      onTap: () => setState(() => _readingTheme = theme),
      child: Container(
        width: 17,
        height: 17,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(
            color: isSelected ? const Color(0xFF2563EB) : Colors.grey.withValues(alpha: 0.5),
            width: isSelected ? 2.0 : 1.0,
          ),
        ),
      ),
    );
  }

  // ─── 2. Text / Code Viewer ───
  Widget _buildTextViewer(bool isDark) {
    return Column(
      children: [
        // Quick control strip
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E293B) : Colors.white,
            border: Border(
              bottom: BorderSide(
                color: (isDark ? Colors.white : Colors.black87).withValues(alpha: 0.06),
              ),
            ),
          ),
          child: Row(
            children: [
              Text(
                '${_textLines.length} lines • ${_textContent.split(RegExp(r'\s+')).where((s) => s.isNotEmpty).length} words',
                style: TextStyle(
                  fontSize: 12,
                  color: isDark ? Colors.white60 : Colors.black54,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const Spacer(),
              // Reading Theme Dots
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _readingThemeDot(ReadingTheme.oledBlack, const Color(0xFF0F172A), 'Dark'),
                  const SizedBox(width: 5),
                  _readingThemeDot(ReadingTheme.sepia, const Color(0xFFFBF0D9), 'Sepia'),
                  const SizedBox(width: 5),
                  _readingThemeDot(ReadingTheme.paperWhite, const Color(0xFFFFFFFF), 'White'),
                ],
              ),
              const SizedBox(width: 10),
              // Wrap lines toggle
              InkWell(
                onTap: () => setState(() => _wrapLines = !_wrapLines),
                borderRadius: BorderRadius.circular(6),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: _wrapLines
                        ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.15)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.wrap_text_rounded,
                        size: 15,
                        color: _wrapLines ? Theme.of(context).colorScheme.primary : (isDark ? Colors.white60 : Colors.black54),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Wrap',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: _wrapLines ? Theme.of(context).colorScheme.primary : (isDark ? Colors.white60 : Colors.black54),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // Font size adjustment
              InkWell(
                onTap: () {
                  if (_fontSize > 10) setState(() => _fontSize -= 1);
                },
                child: Padding(
                  padding: const EdgeInsets.all(4.0),
                  child: Text('A-', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: isDark ? Colors.white70 : Colors.black54)),
                ),
              ),
              InkWell(
                onTap: () {
                  if (_fontSize < 24) setState(() => _fontSize += 1);
                },
                child: Padding(
                  padding: const EdgeInsets.all(4.0),
                  child: Text('A+', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: isDark ? Colors.white70 : Colors.black54)),
                ),
              ),
              const SizedBox(width: 8),
              // Copy all
              IconButton(
                icon: const Icon(Icons.copy_rounded, size: 18),
                tooltip: 'Copy all text',
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: _textContent));
                  EnhancedDialog.showNotification(context, 'Text copied to clipboard ✓');
                },
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
            ],
          ),
        ),

        // Search Bar (if visible)
        if (_showSearch)
          Container(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            color: isDark ? const Color(0xFF1E293B) : Colors.white,
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    autofocus: true,
                    decoration: InputDecoration(
                      hintText: 'Search in document...',
                      hintStyle: const TextStyle(fontSize: 13),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      suffixIcon: _searchController.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear, size: 16),
                              onPressed: () {
                                _searchController.clear();
                                _onSearchChanged('');
                              },
                            )
                          : null,
                    ),
                    style: const TextStyle(fontSize: 13),
                    onChanged: _onSearchChanged,
                  ),
                ),
                if (_searchMatchLineIndices.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  Text(
                    '${_currentSearchMatchIndex + 1}/${_searchMatchLineIndices.length}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white70 : Colors.black54,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.keyboard_arrow_up, size: 20),
                    onPressed: () {
                      if (_currentSearchMatchIndex > 0) {
                        setState(() => _currentSearchMatchIndex--);
                      }
                    },
                  ),
                  IconButton(
                    icon: const Icon(Icons.keyboard_arrow_down, size: 20),
                    onPressed: () {
                      if (_currentSearchMatchIndex < _searchMatchLineIndices.length - 1) {
                        setState(() => _currentSearchMatchIndex++);
                      }
                    },
                  ),
                ],
              ],
            ),
          ),

        // Text body with line numbers
        Expanded(
          child: Container(
            color: _getReadingBg(isDark),
            child: SingleChildScrollView(
              scrollDirection: Axis.vertical,
              padding: const EdgeInsets.all(12),
              child: SingleChildScrollView(
                scrollDirection: _wrapLines ? Axis.vertical : Axis.horizontal,
                child: SelectableText.rich(
                  TextSpan(
                    children: List.generate(_textLines.length, (index) {
                      final line = _textLines[index];
                      final lineNumber = '${index + 1}'.padLeft(4, ' ');
                      final isMatched = _searchMatchLineIndices.contains(index);

                      return TextSpan(
                        children: [
                          TextSpan(
                            text: '$lineNumber  ',
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: _fontSize,
                              color: _getReadingLineNumColor(),
                            ),
                          ),
                          TextSpan(
                            text: '$line\n',
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: _fontSize,
                              color: _getReadingTextColor(),
                              backgroundColor: isMatched
                                  ? Colors.amber.withValues(alpha: 0.35)
                                  : Colors.transparent,
                            ),
                          ),
                        ],
                      );
                    }),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ─── 3. CSV Spreadsheet Viewer ───
  Widget _buildCsvViewer(bool isDark) {
    if (_csvRows.isEmpty) {
      return _buildTextViewer(isDark);
    }

    return Column(
      children: [
        // Mode toggle strip
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          color: isDark ? const Color(0xFF1E293B) : Colors.white,
          child: Row(
            children: [
              Text(
                '${_csvRows.length} Rows • ${_csvRows.first.length} Columns',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white70 : Colors.black54,
                ),
              ),
              const Spacer(),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: true, label: Text('Table', style: TextStyle(fontSize: 12))),
                  ButtonSegment(value: false, label: Text('Raw', style: TextStyle(fontSize: 12))),
                ],
                selected: {_showCsvTable},
                onSelectionChanged: (set) => setState(() => _showCsvTable = set.first),
                style: const ButtonStyle(
                  visualDensity: VisualDensity.compact,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: _showCsvTable
              ? SingleChildScrollView(
                  scrollDirection: Axis.vertical,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.all(12),
                    child: DataTable(
                      headingRowColor: WidgetStateProperty.all(
                        _getFormatColor().withValues(alpha: 0.15),
                      ),
                      columns: _csvRows.first
                          .map((col) => DataColumn(
                                label: Text(
                                  col,
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: _getFormatColor(),
                                  ),
                                ),
                              ))
                          .toList(),
                      rows: _csvRows.skip(1).take(200).map((row) {
                        return DataRow(
                          cells: List.generate(_csvRows.first.length, (i) {
                            final cellText = i < row.length ? row[i] : '';
                            return DataCell(
                              Text(
                                cellText,
                                style: const TextStyle(fontSize: 13),
                              ),
                            );
                          }),
                        );
                      }).toList(),
                    ),
                  ),
                )
              : _buildTextViewer(isDark),
        ),
      ],
    );
  }

  // ─── 4. Word (.docx / .doc) Viewer ───
  Widget _buildWordViewer(bool isDark) {
    if (_docxExtractedText != null && _docxExtractedText!.isNotEmpty) {
      return SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Word header card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF2563EB).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFF2563EB).withValues(alpha: 0.2)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.description_rounded, color: Color(0xFF2563EB), size: 28),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Word Document Preview',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF2563EB)),
                        ),
                        Text(
                          'Viewing in-app extracted text. Tap "Open in App" below to view full formatted document.',
                          style: TextStyle(fontSize: 12, color: isDark ? Colors.white70 : Colors.black54),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            // Document text
            SelectableText(
              _docxExtractedText!,
              style: TextStyle(
                fontSize: 14,
                height: 1.6,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
          ],
        ),
      );
    }

    return _buildOfficeOrGenericCard(isDark);
  }

  // ─── 5. Office (Excel, PPT) or Generic Binary Preview Card ───
  Widget _buildOfficeOrGenericCard(bool isDark) {
    final color = _getFormatColor();
    final icon = _getFormatIcon();
    final typeName = _formatType.name.toUpperCase();

    String appRecommendation = 'external document viewer';
    if (_formatType == DocumentFormatType.word) appRecommendation = 'Microsoft Word or Google Docs';
    if (_formatType == DocumentFormatType.excel) appRecommendation = 'Microsoft Excel or Google Sheets';
    if (_formatType == DocumentFormatType.powerpoint) appRecommendation = 'Microsoft PowerPoint or Slides';

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Container(
          width: double.infinity,
          constraints: const BoxConstraints(maxWidth: 480),
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E293B) : Colors.white,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: color.withValues(alpha: 0.2)),
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: 0.08),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                  border: Border.all(color: color.withValues(alpha: 0.25), width: 2),
                ),
                child: Icon(icon, size: 54, color: color),
              ),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  typeName,
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                    letterSpacing: 1,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                _currentFile.name,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 8),
              Text(
                '${_currentFile.size} • ${DateFormat('yyyy-MM-dd').format(_currentFile.dateAdded)}',
                style: TextStyle(color: isDark ? Colors.white60 : Colors.black54, fontSize: 13),
              ),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: (isDark ? Colors.white : Colors.black87).withValues(alpha: 0.04),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    Icon(Icons.info_outline_rounded, size: 20, color: color),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Open this file directly in $appRecommendation installed on your phone.',
                        style: TextStyle(fontSize: 12, color: isDark ? Colors.white70 : Colors.black54),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              // Big "View in Other App" CTA
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _openInOtherApp,
                  icon: const Icon(Icons.open_in_new_rounded, size: 20),
                  label: const Text('View in Other App', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: color,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    elevation: 4,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              // Download button
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _downloadDocument,
                  icon: const Icon(Icons.download_rounded, size: 20),
                  label: const Text('Download to Device'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─── 6. Image Viewer ───
  Widget _buildImageViewer() {
    if (_fileBytes == null) {
      return const Center(child: CircularProgressIndicator());
    }

    return PhotoView(
      imageProvider: MemoryImage(_fileBytes!),
      initialScale: PhotoViewComputedScale.contained,
      minScale: PhotoViewComputedScale.contained,
      maxScale: PhotoViewComputedScale.covered * 4.0,
      backgroundDecoration: const BoxDecoration(color: Colors.transparent),
    );
  }

  // ─── Bottom Action Bar (Floating Glassmorphic Action Dock) ───
  Widget _buildBottomActionBar(bool isDark) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(26),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.12),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(26),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: (isDark ? const Color(0xFF1E293B) : Colors.white).withValues(alpha: 0.90),
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(
                    color: (isDark ? Colors.white : Colors.black87).withValues(alpha: 0.12),
                    width: 1.2,
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    // 1. Print Button
                    _bottomActionButton(
                      icon: Icons.print_rounded,
                      label: 'Print',
                      color: const Color(0xFF6366F1), // Indigo
                      onTap: _printDocument,
                    ),

                    // 2. View in other app
                    _bottomActionButton(
                      icon: Icons.open_in_new_rounded,
                      label: 'Other App',
                      color: const Color(0xFF0EA5E9), // Sky Blue
                      onTap: _openInOtherApp,
                    ),

                    // 3. Download Button
                    _bottomActionButton(
                      icon: _isDownloading ? Icons.hourglass_top_rounded : Icons.download_rounded,
                      label: _isDownloading
                          ? (_downloadProgress != null ? '${(_downloadProgress! * 100).toInt()}%' : 'Saving...')
                          : 'Download',
                      color: const Color(0xFF10B981), // Emerald
                      onTap: _isDownloading ? null : _downloadDocument,
                      isLoading: _isDownloading,
                    ),

                    // 4. Share Button
                    _bottomActionButton(
                      icon: Icons.share_rounded,
                      label: 'Share',
                      color: const Color(0xFFF59E0B), // Amber
                      onTap: _shareDocument,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _bottomActionButton({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback? onTap,
    bool isLoading = false,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.15),
                shape: BoxShape.circle,
                border: Border.all(color: color.withValues(alpha: 0.25)),
              ),
              child: isLoading
                  ? SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(color),
                      ),
                    )
                  : Icon(icon, color: color, size: 20),
            ),
            const SizedBox(height: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
