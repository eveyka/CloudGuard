import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:personalcloud/services/update_service.dart';
import 'package:personalcloud/widgets/enhanced_dialogs.dart';

class InAppUpdateDialog extends StatefulWidget {
  final AppUpdateInfo updateInfo;
  final bool allowSkip;

  const InAppUpdateDialog({
    super.key,
    required this.updateInfo,
    this.allowSkip = true,
  });

  static Future<void> show(
    BuildContext context,
    AppUpdateInfo info, {
    bool allowSkip = true,
  }) {
    return showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => InAppUpdateDialog(updateInfo: info, allowSkip: allowSkip),
    );
  }

  @override
  State<InAppUpdateDialog> createState() => _InAppUpdateDialogState();
}

class _InAppUpdateDialogState extends State<InAppUpdateDialog> {
  final UpdateService _updateService = UpdateService();
  CancelToken? _cancelToken;

  bool _isDownloading = false;
  bool _isInstalling = false;
  String? _downloadedPath;
  String? _errorMessage;
  int _receivedBytes = 0;
  int _totalBytes = 0;

  @override
  void initState() {
    super.initState();
    _totalBytes = widget.updateInfo.assetSizeBytes;
    _checkExistingDownload();
  }

  Future<void> _checkExistingDownload() async {
    final existing = await _updateService.getExistingValidApkPath(widget.updateInfo);
    if (mounted && existing != null) {
      setState(() => _downloadedPath = existing);
    }
  }

  Future<void> _startDownload({bool forceRedownload = false}) async {
    _cancelToken = CancelToken();
    setState(() {
      _isDownloading = true;
      _errorMessage = null;
      _receivedBytes = 0;
      _totalBytes = widget.updateInfo.assetSizeBytes;
      if (forceRedownload) _downloadedPath = null;
    });

    try {
      final path = await _updateService.downloadUpdate(
        widget.updateInfo,
        forceRedownload: forceRedownload,
        cancelToken: _cancelToken,
        onProgress: (received, total) {
          if (!mounted) return;
          setState(() {
            _receivedBytes = received;
            if (total > 0) _totalBytes = total;
          });
        },
      );
      if (!mounted) return;
      setState(() {
        _isDownloading = false;
        _downloadedPath = path;
      });
    } on DioException catch (e) {
      if (!mounted) return;
      if (CancelToken.isCancel(e)) {
        setState(() {
          _isDownloading = false;
          _errorMessage = 'Download canceled.';
        });
      } else {
        setState(() {
          _isDownloading = false;
          _errorMessage = 'Download failed. Check your internet and try again.';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isDownloading = false;
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _install() async {
    if (_downloadedPath == null) return;
    setState(() {
      _isInstalling = true;
      _errorMessage = null;
    });
    try {
      await _updateService.installApk(_downloadedPath!);
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString().replaceFirst('Exception: ', '');
        });
      }
    } finally {
      if (mounted) setState(() => _isInstalling = false);
    }
  }

  String _formatMb(int bytes) {
    if (bytes <= 0) return '0 MB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  void dispose() {
    _cancelToken?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = Theme.of(context).colorScheme.primary;
    final textColor = isDark ? Colors.white : Colors.black87;
    final progress = _totalBytes > 0 ? (_receivedBytes / _totalBytes).clamp(0.0, 1.0) : 0.0;

    return Dialog(
      backgroundColor: Colors.transparent,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 380),
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: textColor.withValues(alpha: 0.08), width: 1.2),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.14),
              blurRadius: 30,
              offset: const Offset(0, 14),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: primaryColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(Icons.system_update_rounded, color: primaryColor, size: 26),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Update Available',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: textColor,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'v${widget.updateInfo.currentVersion} → v${widget.updateInfo.latestVersion} • ${_formatMb(widget.updateInfo.assetSizeBytes)}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: primaryColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Release Notes
            Container(
              constraints: const BoxConstraints(maxHeight: 150),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: textColor.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: textColor.withValues(alpha: 0.06)),
              ),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.updateInfo.releaseTitle,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: textColor,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      widget.updateInfo.releaseNotes,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.4,
                        color: textColor.withValues(alpha: 0.72),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Download progress
            if (_isDownloading) ...[
              const SizedBox(height: 16),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: _totalBytes > 0 ? progress : null,
                  minHeight: 7,
                  backgroundColor: primaryColor.withValues(alpha: 0.16),
                  valueColor: AlwaysStoppedAnimation<Color>(primaryColor),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${_formatMb(_receivedBytes)} / ${_formatMb(_totalBytes)}',
                    style: TextStyle(fontSize: 11.5, color: textColor.withValues(alpha: 0.65)),
                  ),
                  Text(
                    '${(progress * 100).toStringAsFixed(0)}%',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: primaryColor,
                    ),
                  ),
                ],
              ),
            ],

            if (_downloadedPath != null && !_isDownloading) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.3)),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.verified_rounded, color: Color(0xFF10B981), size: 17),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'APK verified & ready to install!',
                        style: TextStyle(
                          color: Color(0xFF10B981),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            if (_errorMessage != null) ...[
              const SizedBox(height: 12),
              Text(
                _errorMessage!,
                style: const TextStyle(color: Colors.redAccent, fontSize: 12),
              ),
            ],

            const SizedBox(height: 18),

            // Actions
            if (_isDownloading)
              OutlinedButton(
                onPressed: () => _cancelToken?.cancel(),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: const Text('Cancel Download'),
              )
            else if (_downloadedPath != null) ...[
              ElevatedButton.icon(
                onPressed: _isInstalling ? null : _install,
                icon: _isInstalling
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.install_mobile_rounded, size: 18),
                label: Text(_isInstalling ? 'Opening Installer...' : 'Install Update'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF10B981),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _startDownload(forceRedownload: true),
                      icon: const Icon(Icons.refresh_rounded, size: 16),
                      label: const Text('Re-download'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Later'),
                    ),
                  ),
                ],
              ),
            ] else ...[
              ElevatedButton.icon(
                onPressed: () => _startDownload(),
                icon: const Icon(Icons.download_rounded, size: 18),
                label: const Text('Download Update'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: primaryColor,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  if (widget.allowSkip)
                    Expanded(
                      child: TextButton(
                        onPressed: () async {
                          await _updateService.skipVersion(widget.updateInfo.latestVersion);
                          if (context.mounted) {
                            Navigator.pop(context);
                            EnhancedDialog.showSuccessSnackbar(
                              context,
                              'Skipped v${widget.updateInfo.latestVersion}',
                            );
                          }
                        },
                        child: Text(
                          'Skip Version',
                          style: TextStyle(color: textColor.withValues(alpha: 0.6)),
                        ),
                      ),
                    ),
                  Expanded(
                    child: TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Later'),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
