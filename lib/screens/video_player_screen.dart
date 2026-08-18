import 'dart:async';
import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import 'package:personalcloud/models/file_model.dart';
import 'package:personalcloud/services/r2_service.dart';
import 'package:personalcloud/services/notification_service.dart';
import 'package:path_provider/path_provider.dart';
import 'package:dio/dio.dart';
import 'package:gal/gal.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:personalcloud/widgets/enhanced_dialogs.dart';

class VideoPlayerScreen extends StatefulWidget {
  final FileModel file;

  const VideoPlayerScreen({
    super.key,
    required this.file,
  });

  @override
  State<VideoPlayerScreen> createState() => _VideoPlayerScreenState();
}

class _VideoPlayerScreenState extends State<VideoPlayerScreen> {
  VideoPlayerController? _controller;
  bool _isInitialized = false;
  bool _isLoading = true;
  String? _errorMessage;
  bool _showControls = true;
  Timer? _controlsTimer;

  bool _showLeftSeekOverlay = false;
  bool _showRightSeekOverlay = false;

  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;

  bool _isLandscape = false;
  bool _isMuted = false;
  bool _isSaving = false;
  double _downloadProgress = 0.0;

  void _showSnackBar(String message, {bool isError = false}) {
    if (!mounted) return;
    EnhancedDialog.showNotification(context, message, isError: isError);
  }

  Future<void> _downloadVideo() async {
    if (_isSaving) return;
    _userInteraction();

    try {
      PermissionStatus status = PermissionStatus.denied;
      if (Platform.isAndroid) {
        try {
          status = await Permission.photos.request();
        } catch (_) {}
        if (!status.isGranted) status = await Permission.storage.request();
      } else {
        status = await Permission.photos.request();
      }

      if (!status.isGranted && status != PermissionStatus.limited) {
        _showSnackBar('Storage permission denied', isError: true);
        return;
      }

      setState(() {
        _isSaving = true;
        _downloadProgress = 0.0;
      });

      String? videoPath;
      if (widget.file.localFile != null) {
        videoPath = widget.file.localFile!.path;
      } else {
        String? url = await _resolveVideoUrl();

        if (url == null || url.isEmpty) {
          throw Exception("No valid download URL found");
        }

        // Download to a temporary file
        final tempDir = await getTemporaryDirectory();
        videoPath = '${tempDir.path}/${widget.file.name}';

        final notificationId = widget.file.id.hashCode;
        await NotificationService().showProgressNotification(
          id: notificationId,
          title: 'Downloading ${widget.file.name}',
          body: '0%',
          progress: 0,
          maxProgress: 100,
        );

        await Dio().download(
          url,
          videoPath,
          onReceiveProgress: (received, total) {
            if (total > 0) {
              final progress = (received / total * 100).toInt();
              if (mounted) {
                setState(() {
                  _downloadProgress = received / total;
                });
              }
              NotificationService().showProgressNotification(
                id: notificationId,
                title: 'Downloading ${widget.file.name}',
                body: '$progress%',
                progress: progress,
                maxProgress: 100,
              );
            }
          },
        );

        await NotificationService().showFinishedNotification(
          id: notificationId,
          title: 'Download Complete',
          body: '${widget.file.name} downloaded successfully',
          isSuccess: true,
        );
      }

      await Gal.putVideo(videoPath);

      if (mounted) {
        _showSnackBar('Saved to Gallery ✓');
      }
    } catch (e) {
      await NotificationService().showFinishedNotification(
        id: widget.file.id.hashCode,
        title: 'Download Failed ✗',
        body: widget.file.name,
        isSuccess: false,
      );
      if (mounted) {
        _showSnackBar('Save failed: $e', isError: true);
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _downloadProgress = 0.0;
        });
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _initializePlayer();
  }

  Future<String?> _resolveVideoUrl() async {
    // 1. If path exists and is an R2 object path (not direct http URL), generate a FRESH presigned URL
    // to ensure old expired URLs (older than 7 days) are refreshed automatically.
    if (widget.file.path.isNotEmpty && !widget.file.path.startsWith('http')) {
      try {
        final r2Service = CloudflareR2Service();
        final freshUrl = await r2Service.getPresignedUrl(widget.file.path);
        if (freshUrl.isNotEmpty) return freshUrl;
      } catch (e) {
        debugPrint('Error getting fresh presigned URL for video path (${widget.file.path}): $e');
      }
    }

    // 2. Fallback to downloadUrl if stored in Firestore
    if (widget.file.downloadUrl != null && widget.file.downloadUrl!.isNotEmpty) {
      return widget.file.downloadUrl;
    }

    // 3. Fallback to path if it's an HTTP URL
    if (widget.file.path.startsWith('http')) {
      return widget.file.path;
    }

    return null;
  }

  Future<void> _initializePlayer() async {
    try {
      if (widget.file.localFile != null) {
        _controller = VideoPlayerController.file(widget.file.localFile!);
      } else {
        String? url = await _resolveVideoUrl();

        if (url == null || url.isEmpty) {
          throw Exception("No valid video source URL or path found.");
        }

        _controller = VideoPlayerController.networkUrl(Uri.parse(url));
      }

      await _controller!.initialize();
      _controller!.addListener(_playerListener);

      if (mounted) {
        setState(() {
          _duration = _controller!.value.duration;
          _isInitialized = true;
          _isLoading = false;
        });

        // Auto-play on load
        _controller!.play();
        _startControlsTimer();
      }
    } catch (e) {
      debugPrint("Error initializing video player: $e");
      if (mounted) {
        setState(() {
          _errorMessage = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  void _playerListener() {
    if (!mounted) return;
    setState(() {
      _position = _controller!.value.position;

      // Automatically show controls when video ends
      if (_controller!.value.position >= _controller!.value.duration) {
        _showControls = true;
      }
    });
  }

  void _toggleControlsVisibility() {
    setState(() {
      _showControls = !_showControls;
    });
    if (_showControls) {
      _startControlsTimer();
    } else {
      _controlsTimer?.cancel();
    }
  }

  void _startControlsTimer() {
    _controlsTimer?.cancel();
    _controlsTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && _controller != null && _controller!.value.isPlaying) {
        setState(() {
          _showControls = false;
        });
      }
    });
  }

  void _userInteraction() {
    if (_showControls) {
      _startControlsTimer();
    }
  }

  void _seekRelative(Duration offset) {
    if (_controller == null || !_isInitialized) return;
    _userInteraction();
    final newPos = _controller!.value.position + offset;
    final duration = _controller!.value.duration;
    final targetPos = newPos < Duration.zero
        ? Duration.zero
        : (newPos > duration ? duration : newPos);
    _controller!.seekTo(targetPos);

    if (offset.inSeconds < 0) {
      setState(() => _showLeftSeekOverlay = true);
      Timer(const Duration(milliseconds: 600), () {
        if (mounted) setState(() => _showLeftSeekOverlay = false);
      });
    } else {
      setState(() => _showRightSeekOverlay = true);
      Timer(const Duration(milliseconds: 600), () {
        if (mounted) setState(() => _showRightSeekOverlay = false);
      });
    }
  }

  void _togglePlayPause() {
    if (_controller == null || !_isInitialized) return;
    _userInteraction();
    setState(() {
      if (_controller!.value.isPlaying) {
        _controller!.pause();
        _showControls = true;
        _controlsTimer?.cancel();
      } else {
        _controller!.play();
        _startControlsTimer();
      }
    });
  }

  void _toggleMute() {
    if (_controller == null || !_isInitialized) return;
    _userInteraction();
    setState(() {
      _isMuted = !_isMuted;
      _controller!.setVolume(_isMuted ? 0.0 : 1.0);
    });
  }

  void _toggleOrientation() {
    _userInteraction();
    setState(() {
      _isLandscape = !_isLandscape;
      if (_isLandscape) {
        SystemChrome.setPreferredOrientations([
          DeviceOrientation.landscapeLeft,
          DeviceOrientation.landscapeRight,
        ]);
      } else {
        SystemChrome.setPreferredOrientations([
          DeviceOrientation.portraitUp,
        ]);
      }
    });
  }

  String _formatDuration(Duration duration) {
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    final minutes = twoDigits(duration.inMinutes.remainder(60));
    final seconds = twoDigits(duration.inSeconds.remainder(60));
    return '$minutes:$seconds';
  }

  @override
  void dispose() {
    _controlsTimer?.cancel();
    if (_controller != null) {
      _controller!.removeListener(_playerListener);
      _controller!.dispose();
    }
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
    ]);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;
    
    return Scaffold(
      backgroundColor: Colors.black,
      body: RepaintBoundary(
        child: SafeArea(
          top: !_isLandscape,
          bottom: !_isLandscape,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // ── 1. Pure Video Layer ──
              if (_isInitialized && _controller != null)
                RepaintBoundary(
                  child: Center(
                    child: AspectRatio(
                      aspectRatio: _controller!.value.aspectRatio,
                      child: VideoPlayer(_controller!),
                    ),
                  ),
                ),

              // ── 2. Invisible Gesture Layer (Double tap to seek, Tap to toggle controls) ──
              Positioned.fill(
                child: Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onDoubleTap: () => _seekRelative(const Duration(seconds: -10)),
                        onTap: _toggleControlsVisibility,
                      ),
                    ),
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onDoubleTap: () => _seekRelative(const Duration(seconds: 10)),
                        onTap: _toggleControlsVisibility,
                      ),
                    ),
                  ],
                ),
              ),

              // ── 3. High-Tech Seek Animations Overlay ──
              if (_showLeftSeekOverlay)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.only(right: 140.0),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(24),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                        child: Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: primaryColor.withValues(alpha: 0.12),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: primaryColor.withValues(alpha: 0.35),
                              width: 1.5,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: primaryColor.withValues(alpha: 0.15),
                                blurRadius: 16,
                                spreadRadius: 2,
                              ),
                            ],
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.fast_rewind_rounded, color: primaryColor, size: 42),
                            const SizedBox(height: 6),
                            Text(
                              "-10s",
                              style: TextStyle(
                                color: primaryColor,
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            if (_showRightSeekOverlay)
              Center(
                child: Padding(
                  padding: const EdgeInsets.only(left: 140.0),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                      child: Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: primaryColor.withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: primaryColor.withValues(alpha: 0.35),
                            width: 1.5,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: primaryColor.withValues(alpha: 0.15),
                              blurRadius: 16,
                              spreadRadius: 2,
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.fast_forward_rounded, color: primaryColor, size: 42),
                            const SizedBox(height: 6),
                            Text(
                              "+10s",
                              style: TextStyle(
                                color: primaryColor,
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),

            // ── 4. Floating HUD Loading & Buffering Indicator ──
            if (_isLoading || (_isInitialized && _controller!.value.isBuffering))
              Center(
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    // Outer rotating cyber ring visual
                    SizedBox(
                      width: 76,
                      height: 76,
                      child: CircularProgressIndicator(
                        valueColor: AlwaysStoppedAnimation<Color>(
                          primaryColor.withValues(alpha: 0.2),
                        ),
                        strokeWidth: 2,
                      ),
                    ),
                    // Inner glowing buffering spinner
                    SizedBox(
                      width: 56,
                      height: 56,
                      child: CircularProgressIndicator(
                        color: primaryColor,
                        strokeWidth: 3,
                      ),
                    ),
                  ],
                ),
              ),

            // ── 5. Cybernetic Error Console ──
            if (_errorMessage != null)
              Center(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                    child: Container(
                      padding: const EdgeInsets.all(28),
                      margin: const EdgeInsets.symmetric(horizontal: 24),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.75),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: Colors.redAccent.withValues(alpha: 0.4),
                          width: 1.5,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.redAccent.withValues(alpha: 0.12),
                            blurRadius: 24,
                            spreadRadius: 2,
                          ),
                        ],
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.redAccent.withValues(alpha: 0.12),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.terminal_rounded,
                              color: Colors.redAccent,
                              size: 40,
                            ),
                          ),
                          const SizedBox(height: 18),
                          const Text(
                            "SYSTEM ERROR: CANNOT PLAY VIDEO",
                            style: TextStyle(
                              color: Colors.redAccent,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 1.0,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _errorMessage!,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 13,
                              fontFamily: 'Courier',
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 24),
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.redAccent.withValues(alpha: 0.2),
                              foregroundColor: Colors.white,
                              side: const BorderSide(color: Colors.redAccent, width: 1),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                            ),
                            onPressed: () {
                              setState(() {
                                _isLoading = true;
                                _errorMessage = null;
                              });
                              _initializePlayer();
                            },
                            icon: const Icon(Icons.refresh_rounded, color: Colors.white),
                            label: const Text(
                              "RETRY SYSTEM",
                              style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 0.5),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

            // ── 6. Floating Glassmorphic Top Action Bar ──
            Positioned(
              top: 16,
              left: 16,
              right: 16,
              child: RepaintBoundary(
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 300),
                  opacity: _showControls ? 1.0 : 0.0,
                  child: IgnorePointer(
                    ignoring: !_showControls,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.4),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.12),
                              width: 1,
                            ),
                          ),
                          child: Row(
                            children: [
                              // Back Button
                              GestureDetector(
                                onTap: () => Navigator.pop(context),
                                child: Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.06),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: Colors.white.withValues(alpha: 0.15),
                                      width: 1,
                                    ),
                                  ),
                                  child: const Icon(
                                    Icons.arrow_back_ios_new_rounded,
                                    color: Colors.white,
                                    size: 16,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 14),
                              
                              // Video Title
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      widget.file.name,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 15,
                                        fontWeight: FontWeight.bold,
                                        letterSpacing: 0.3,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      widget.file.size,
                                      style: TextStyle(
                                        color: Colors.white.withValues(alpha: 0.5),
                                        fontSize: 11,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 14),

                              // Download Button
                              GestureDetector(
                                onTap: _isSaving ? null : _downloadVideo,
                                child: Container(
                                  width: 36,
                                  height: 36,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: primaryColor.withValues(alpha: _isSaving ? 0.2 : 0.1),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: primaryColor.withValues(alpha: _isSaving ? 0.6 : 0.35),
                                      width: 1,
                                    ),
                                  ),
                                  child: _isSaving
                                      ? SizedBox(
                                          width: 16,
                                          height: 16,
                                          child: CircularProgressIndicator(
                                            value: _downloadProgress > 0 ? _downloadProgress : null,
                                            strokeWidth: 2,
                                            valueColor: AlwaysStoppedAnimation<Color>(primaryColor),
                                          ),
                                        )
                                      : Icon(
                                          Icons.download_rounded,
                                          color: primaryColor,
                                          size: 16,
                                        ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // ── 7. Floating Glassmorphic Center Controls ──
            if (_isInitialized && _controller != null)
              Center(
                child: RepaintBoundary(
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 300),
                    opacity: _showControls ? 1.0 : 0.0,
                    child: IgnorePointer(
                      ignoring: !_showControls,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          // Seek Backward 10s
                          ClipOval(
                            child: BackdropFilter(
                              filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                              child: GestureDetector(
                                onTap: () => _seekRelative(const Duration(seconds: -10)),
                                child: Container(
                                  width: 50,
                                  height: 50,
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.06),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: Colors.white.withValues(alpha: 0.12),
                                      width: 1.0,
                                    ),
                                  ),
                                  child: const Icon(
                                    Icons.replay_10_rounded,
                                    color: Colors.white,
                                    size: 26,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 32),

                          // Center Play / Pause with Cyber Ring Glow
                          GestureDetector(
                            onTap: _togglePlayPause,
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              width: 80,
                              height: 80,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.black.withValues(alpha: 0.55),
                                border: Border.all(
                                  color: primaryColor,
                                  width: 2,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: primaryColor.withValues(alpha: 0.4),
                                    blurRadius: 20,
                                    spreadRadius: 2,
                                  ),
                                ],
                              ),
                              child: ClipOval(
                                child: BackdropFilter(
                                  filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                                  child: Center(
                                    child: Icon(
                                      _controller!.value.isPlaying
                                          ? Icons.pause_rounded
                                          : Icons.play_arrow_rounded,
                                      color: primaryColor,
                                      size: 46,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 32),

                          // Seek Forward 10s
                          ClipOval(
                            child: BackdropFilter(
                              filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                              child: GestureDetector(
                                onTap: () => _seekRelative(const Duration(seconds: 10)),
                                child: Container(
                                  width: 50,
                                  height: 50,
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.06),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: Colors.white.withValues(alpha: 0.12),
                                      width: 1.0,
                                    ),
                                  ),
                                  child: const Icon(
                                    Icons.forward_10_rounded,
                                    color: Colors.white,
                                    size: 26,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

            // ── 8. Floating Glassmorphic Bottom Control Panel ──
            if (_isInitialized && _controller != null)
              Positioned(
                bottom: 16,
                left: 16,
                right: 16,
                child: RepaintBoundary(
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 300),
                    opacity: _showControls ? 1.0 : 0.0,
                    child: IgnorePointer(
                      ignoring: !_showControls,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: BackdropFilter(
                          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.4),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.12),
                                width: 1,
                              ),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                // Elegant Custom Seek Slider
                                SliderTheme(
                                  data: SliderTheme.of(context).copyWith(
                                    trackHeight: 3,
                                    thumbShape: const RoundSliderThumbShape(
                                      enabledThumbRadius: 6,
                                    ),
                                    overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
                                    activeTrackColor: primaryColor,
                                    inactiveTrackColor: Colors.white.withValues(alpha: 0.15),
                                    thumbColor: Colors.white,
                                    overlayColor: primaryColor.withValues(alpha: 0.2),
                                    trackShape: const RoundedRectSliderTrackShape(),
                                  ),
                                  child: Slider(
                                    value: _position.inSeconds.toDouble(),
                                    max: _duration.inSeconds.toDouble() > 0
                                        ? _duration.inSeconds.toDouble()
                                        : 1.0,
                                    onChanged: (val) {
                                      _userInteraction();
                                      _controller?.seekTo(Duration(seconds: val.toInt()));
                                    },
                                  ),
                                ),

                                const SizedBox(height: 4),

                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    // Time Display
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(alpha: 0.06),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: Colors.white.withValues(alpha: 0.1),
                                          width: 0.75,
                                        ),
                                      ),
                                      child: Text(
                                        "${_formatDuration(_position)} / ${_formatDuration(_duration)}",
                                        style: const TextStyle(
                                          color: Colors.white70,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.bold,
                                          fontFamily: 'Courier',
                                        ),
                                      ),
                                    ),

                                    Row(
                                      children: [
                                        // Mute / Unmute Button
                                        GestureDetector(
                                          onTap: _toggleMute,
                                          child: Container(
                                            margin: const EdgeInsets.only(right: 10),
                                            padding: const EdgeInsets.all(8),
                                            decoration: BoxDecoration(
                                              color: _isMuted 
                                                  ? primaryColor.withValues(alpha: 0.1) 
                                                  : Colors.white.withValues(alpha: 0.04),
                                              shape: BoxShape.circle,
                                              border: Border.all(
                                                color: _isMuted 
                                                    ? primaryColor.withValues(alpha: 0.3) 
                                                    : Colors.white.withValues(alpha: 0.08),
                                              ),
                                            ),
                                            child: Icon(
                                              _isMuted
                                                  ? Icons.volume_off_rounded
                                                  : Icons.volume_up_rounded,
                                              color: _isMuted ? primaryColor : Colors.white,
                                              size: 18,
                                            ),
                                          ),
                                        ),
                                        // Orientation Toggle Button
                                        GestureDetector(
                                          onTap: _toggleOrientation,
                                          child: Container(
                                            padding: const EdgeInsets.all(8),
                                            decoration: BoxDecoration(
                                              color: Colors.white.withValues(alpha: 0.04),
                                              shape: BoxShape.circle,
                                              border: Border.all(
                                                color: Colors.white.withValues(alpha: 0.08),
                                              ),
                                            ),
                                            child: Icon(
                                              _isLandscape
                                                  ? Icons.fullscreen_exit_rounded
                                                  : Icons.fullscreen_rounded,
                                              color: Colors.white,
                                              size: 18,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}