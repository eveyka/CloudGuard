import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:personalcloud/models/file_model.dart';
import 'package:just_audio/just_audio.dart';
import 'package:audio_session/audio_session.dart';
import 'package:audio_service/audio_service.dart';
import 'package:personalcloud/services/audio_handler_service.dart';
import 'package:personalcloud/services/audio_handler_manager.dart';
import 'package:personalcloud/services/r2_service.dart';
import 'package:personalcloud/services/download_service.dart';
import 'package:personalcloud/widgets/enhanced_dialogs.dart';

class MusicPlayerScreen extends StatefulWidget {
  final FileModel file;
  final List<FileModel> playlist;
  final int initialIndex;

  const MusicPlayerScreen({
    super.key,
    required this.file,
    this.playlist = const [],
    this.initialIndex = 0,
  });

  @override
  State<MusicPlayerScreen> createState() => _MusicPlayerScreenState();
}

class _MusicPlayerScreenState extends State<MusicPlayerScreen>
    with SingleTickerProviderStateMixin {
  AudioPlayerHandler? _audioHandler;
  late int _currentIndex;

  Duration _duration = Duration.zero;
  Duration _position = Duration.zero;
  bool _isPlaying = false;
  bool _isLoading = true;

  late AnimationController _rotationController;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;

    _rotationController = AnimationController(
      duration: Duration(seconds: 10),
      vsync: this,
    )..repeat();

    _initAudioService();
  }

  Future<void> _initAudioService() async {
    try {
      // Check if global handler is already initialized
      if (audioHandler != null) {
        _audioHandler = audioHandler;
      } else {
        _audioHandler = await AudioService.init(
          builder: () => AudioPlayerHandler(),
          config: AudioServiceConfig(
            androidNotificationChannelId: 'com.shell.cloud.audio',
            androidNotificationChannelName: 'Music Playback',
            androidStopForegroundOnPause: true,
          ),
        );
        // Set the global audio handler
        if (_audioHandler != null) {
          setAudioHandler(_audioHandler!);
        }
      }

      // Connect callbacks for notification controls with mounted guard
      if (_audioHandler is AudioPlayerHandler) {
        final handler = _audioHandler as AudioPlayerHandler;
        handler.onSkipNext = () {
          if (mounted) {
            setState(() {
              _currentIndex = handler.currentIndex;
            });
          }
        };
        handler.onSkipPrevious = () {
          if (mounted) {
            setState(() {
              _currentIndex = handler.currentIndex;
            });
          }
        };
      }

      _setupAudioPlayer();

      // Only load and play if the current file is different from what's already playing
      final currentFile = _getCurrentFile();
      final isAlreadyPlaying = _audioHandler?.currentFile?.id == currentFile.id;

      if (!isAlreadyPlaying) {
        _loadAndPlay();
      } else {
        // Just sync the state if already playing the same file
        setState(() => _isLoading = false);
      }
    } catch (e) {
      print('Error initializing audio service: $e');
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _setupAudioPlayer() async {
    try {
      // Configure audio session for media playback
      final session = await AudioSession.instance;
      await session.configure(AudioSessionConfiguration.music());
    } catch (e) {
      print('Audio session config error: $e');
    }

    if (_audioHandler == null) return;

    try {
      _audioHandler!.durationStream.listen((duration) {
        if (duration != null && mounted) {
          setState(() => _duration = duration);
        }
      });

      _audioHandler!.positionStream.listen((position) {
        if (mounted) {
          setState(() => _position = position);
        }
      });

      _audioHandler!.playerStateStream.listen((state) {
        if (mounted) {
          setState(() {
            _isPlaying = state.playing;
            _isLoading =
                state.processingState == ProcessingState.loading ||
                state.processingState == ProcessingState.buffering;
          });

          if (_isPlaying) {
            _rotationController.repeat();
          } else {
            _rotationController.stop();
          }
        }
      });

      _audioHandler!.processingStateStream.listen((state) {
        if (state == ProcessingState.completed && mounted) {
          _playNext();
        }
      });
    } catch (e) {
      print('Error setting up audio player: $e');
    }
  }

  Future<void> _loadAndPlay() async {
    final currentFile = _getCurrentFile();
    String? mediaUrl;
    if (currentFile.path.isNotEmpty && !currentFile.path.startsWith('http')) {
      try {
        mediaUrl = await CloudflareR2Service().getPresignedUrl(currentFile.path);
      } catch (e) {
        debugPrint('Failed to get fresh presigned URL for audio: $e');
      }
    }
    mediaUrl ??= currentFile.downloadUrl;

    if (mediaUrl == null || mediaUrl.isEmpty) {
      if (mounted) {
        EnhancedDialog.showErrorSnackbar(context, 'No download URL available');
      }
      return;
    }

    setState(() => _isLoading = true);

    try {
      final fileName = currentFile.name.replaceAll(
        RegExp(r'\.(mp3|wav|flac|m4a|aac|ogg|wma|opus)$', caseSensitive: false),
        '',
      );
      await _audioHandler?.playFromUrl(
        mediaUrl,
        fileName,
        artist: 'Personal Cloud',
        file: currentFile,
        playlist: widget.playlist.isNotEmpty ? widget.playlist : [currentFile],
        index: _currentIndex,
      );
    } catch (e) {
      print('Error playing audio: $e');
      if (mounted) {
        setState(() => _isLoading = false);
        EnhancedDialog.showErrorSnackbar(context, 'Error playing music: ${e.toString()}');
      }
    }
  }

  FileModel _getCurrentFile() {
    if (widget.playlist.isEmpty) return widget.file;
    return widget.playlist[_currentIndex];
  }

  Future<void> _playPause() async {
    if (_audioHandler == null) return;
    if (_isPlaying) {
      await _audioHandler!.pause();
    } else {
      await _audioHandler!.play();
    }
  }

  Future<void> _playNext() async {
    if (widget.playlist.isEmpty || _audioHandler == null) return;
    await _audioHandler!.skipToNext();
  }

  Future<void> _playPrevious() async {
    if (widget.playlist.isEmpty || _audioHandler == null) return;
    await _audioHandler!.skipToPrevious();
  }

  void _seekTo(double value) {
    if (_audioHandler == null) return;
    final position = Duration(seconds: value.toInt());
    _audioHandler!.seek(position);
  }

  String _formatDuration(Duration duration) {
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    final minutes = twoDigits(duration.inMinutes.remainder(60));
    final seconds = twoDigits(duration.inSeconds.remainder(60));
    return '$minutes:$seconds';
  }

  Future<void> _downloadCurrentSong() async {
    final currentFile = _getCurrentFile();
    try {
      final message = await DownloadService().downloadFile(file: currentFile);
      if (mounted) {
        EnhancedDialog.showSuccessSnackbar(context, message);
      }
    } catch (e) {
      if (mounted) {
        EnhancedDialog.showErrorSnackbar(context, 'Download failed: $e');
      }
    }
  }

  Widget _buildPlaceholder() {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Theme.of(context).cardColor, Color(0xFF070714)],
        ),
      ),
      child: Center(
        child: Icon(Icons.music_note_rounded, size: 100, color: Theme.of(context).colorScheme.primary),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentFile = _getCurrentFile();
    final hasPlaylist = widget.playlist.length > 1;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor, // Ultra-deep cyber background
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(
            Icons.keyboard_arrow_down_rounded,
            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
            size: 32,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Now Playing',
          style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87), fontSize: 15, fontWeight: FontWeight.bold, letterSpacing: 1),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: Icon(
              Icons.download_rounded,
              color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
            ),
            tooltip: 'Download song',
            onPressed: _downloadCurrentSong,
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          child: SizedBox(
            height:
                MediaQuery.of(context).size.height -
                MediaQuery.of(context).padding.top -
                kToolbarHeight,
            child: Column(
              children: [
                SizedBox(height: 20),

                // Album Art / Rotating Vinyl Disc
                Expanded(
                  flex: 3,
                  child: StreamBuilder<MediaItem?>(
                    stream: _audioHandler?.mediaItem,
                    builder: (context, snapshot) {
                      final mediaItem = snapshot.data;
                      final artUri = mediaItem?.artUri;

                      return Center(
                        child: RotationTransition(
                          turns: _rotationController,
                          child: Container(
                            width: 260,
                            height: 260,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.25),
                                  blurRadius: 28,
                                  spreadRadius: 2,
                                ),
                              ],
                              border: Border.all(
                                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.08),
                                width: 8,
                              ),
                            ),
                            child: ClipOval(
                              child: artUri != null
                                  ? (artUri.scheme == 'file'
                                        ? Image.file(
                                            File(artUri.toFilePath()),
                                            fit: BoxFit.cover,
                                            errorBuilder:
                                                (context, error, stackTrace) {
                                                  return _buildPlaceholder();
                                                },
                                          )
                                        : Image.network(
                                            artUri.toString(),
                                            fit: BoxFit.cover,
                                            errorBuilder:
                                                (context, error, stackTrace) {
                                                  return _buildPlaceholder();
                                                },
                                          ))
                                  : _buildPlaceholder(),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),

                // Song Info & Controls
                Expanded(
                  flex: 2,
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 30),
                    child: Column(
                      children: [
                        SizedBox(height: 20),

                        // Song Title
                        Text(
                          currentFile.name.replaceAll(
                            RegExp(
                              r'\.(mp3|wav|flac|m4a|aac|ogg|wma|opus)$',
                              caseSensitive: false,
                            ),
                            '',
                          ),
                          style: TextStyle(
                            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.2,
                          ),
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),

                        SizedBox(height: 6),

                        // File Size
                        Text(
                          currentFile.size,
                          style: TextStyle(
                            color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.5),
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),

                        SizedBox(height: 30),

                        // Progress Bar
                        Column(
                          children: [
                            SliderTheme(
                              data: SliderTheme.of(context).copyWith(
                                trackHeight: 4,
                                thumbShape: RoundSliderThumbShape(
                                  enabledThumbRadius: 6,
                                ),
                                overlayShape: RoundSliderOverlayShape(
                                  overlayRadius: 16,
                                ),
                                activeTrackColor: Theme.of(context).colorScheme.primary,
                                inactiveTrackColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.15),
                                thumbColor: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                                overlayColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.15),
                              ),
                              child: Slider(
                                value: _position.inSeconds.toDouble(),
                                max: _duration.inSeconds.toDouble() > 0
                                    ? _duration.inSeconds.toDouble()
                                    : 1.0,
                                onChanged: _seekTo,
                              ),
                            ),

                            Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    _formatDuration(_position),
                                    style: TextStyle(
                                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.5),
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  Text(
                                    _formatDuration(_duration),
                                    style: TextStyle(
                                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.5),
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),

                        SizedBox(height: 24),

                        // Controls
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            // Previous Button
                            IconButton(
                              icon: Icon(
                                Icons.skip_previous_rounded,
                                color: hasPlaylist
                                    ? (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87)
                                    : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.3),
                                size: 40,
                              ),
                              onPressed: hasPlaylist ? _playPrevious : null,
                            ),

                            // Play/Pause Button
                            Container(
                              width: 70,
                              height: 70,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: LinearGradient(
                                  colors: [
                                    Theme.of(context).colorScheme.primary,
                                    Theme.of(context).colorScheme.secondary,
                                  ],
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.3),
                                    blurRadius: 20,
                                    spreadRadius: 2,
                                  ),
                                ],
                              ),
                              child: IconButton(
                                icon: _isLoading
                                    ? SizedBox(
                                        width: 30,
                                        height: 30,
                                        child: CircularProgressIndicator(
                                          color: ThemeData.estimateBrightnessForColor(Theme.of(context).colorScheme.primary) == Brightness.dark
                                              ? Colors.white
                                              : const Color(0xFF1F1B00),
                                          strokeWidth: 3,
                                        ),
                                      )
                                    : Icon(
                                        _isPlaying
                                            ? Icons.pause_rounded
                                            : Icons.play_arrow_rounded,
                                        color: ThemeData.estimateBrightnessForColor(Theme.of(context).colorScheme.primary) == Brightness.dark
                                            ? Colors.white
                                            : const Color(0xFF1F1B00),
                                        size: 40,
                                      ),
                                onPressed: _isLoading ? null : _playPause,
                              ),
                            ),

                            // Next Button
                            IconButton(
                              icon: Icon(
                                Icons.skip_next_rounded,
                                color: hasPlaylist
                                    ? (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87)
                                    : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.3),
                                size: 40,
                              ),
                              onPressed: hasPlaylist ? _playNext : null,
                            ),
                          ],
                        ),
                        SizedBox(height: 20),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _rotationController.dispose();
    if (_audioHandler is AudioPlayerHandler) {
      final handler = _audioHandler as AudioPlayerHandler;
      handler.onSkipNext = null;
      handler.onSkipPrevious = null;
    }
    super.dispose();
  }
}
