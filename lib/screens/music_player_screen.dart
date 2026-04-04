import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:personalcloud/models/file_model.dart';
import 'package:just_audio/just_audio.dart';
import 'package:audio_session/audio_session.dart';
import 'package:audio_service/audio_service.dart';
import 'package:personalcloud/services/audio_handler_service.dart';
import 'package:personalcloud/services/audio_handler_manager.dart';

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
      duration: const Duration(seconds: 10),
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
          config: const AudioServiceConfig(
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

      // Connect callbacks for notification controls
      if (_audioHandler is AudioPlayerHandler) {
        final handler = _audioHandler as AudioPlayerHandler;
        handler.onSkipNext = _playNext;
        handler.onSkipPrevious = _playPrevious;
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
      await session.configure(const AudioSessionConfiguration.music());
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
    if (currentFile.downloadUrl == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No download URL available')),
        );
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
        currentFile.downloadUrl!,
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error playing music: ${e.toString()}')),
        );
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

    setState(() {
      _currentIndex = (_currentIndex + 1) % widget.playlist.length;
    });

    await _audioHandler!.stop();
    await _loadAndPlay();
  }

  Future<void> _playPrevious() async {
    if (widget.playlist.isEmpty || _audioHandler == null) return;

    setState(() {
      _currentIndex =
          (_currentIndex - 1 + widget.playlist.length) % widget.playlist.length;
    });

    await _audioHandler!.stop();
    await _loadAndPlay();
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

  @override
  void dispose() {
    // Only dispose the rotation controller, not the audio handler
    _rotationController.dispose();
    super.dispose();
  }

  Widget _buildPlaceholder() {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.blueGrey.shade700, Colors.blueGrey.shade900],
        ),
      ),
      child: const Center(
        child: Icon(Icons.music_note_rounded, size: 120, color: Colors.white24),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentFile = _getCurrentFile();
    final hasPlaylist = widget.playlist.length > 1;

    return Scaffold(
      backgroundColor: const Color(0xFF1a1a2e),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(
            Icons.keyboard_arrow_down,
            color: Theme.of(context).cardColor,
            size: 32,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Now Playing',
          style: TextStyle(color: Colors.white70, fontSize: 14),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: Icon(Icons.more_vert, color: Theme.of(context).cardColor),
            onPressed: () {},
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
                const SizedBox(height: 20),

                // Album Art / Music Icon
                Expanded(
                  flex: 3,
                  child: StreamBuilder<MediaItem?>(
                    stream: _audioHandler?.mediaItem,
                    builder: (context, snapshot) {
                      final mediaItem = snapshot.data;
                      final artUri = mediaItem?.artUri;

                      return Center(
                        child: Container(
                          width: 300,
                          height: 300,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(20),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.white.withOpacity(0.3),
                                blurRadius: 20,
                                offset: const Offset(0, 10),
                              ),
                            ],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(20),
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
                      );
                    },
                  ),
                ),

                // Song Info
                Expanded(
                  flex: 2,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 30),
                    child: Column(
                      children: [
                        const SizedBox(height: 30),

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
                            color: Colors.white,
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                          ),
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),

                        const SizedBox(height: 8),

                        // File Size
                        Text(
                          currentFile.size,
                          style: TextStyle(
                            color: Theme.of(context).cardColor.withOpacity(0.6),
                            fontSize: 14,
                          ),
                        ),

                        const SizedBox(height: 40),

                        // Progress Bar
                        Column(
                          children: [
                            SliderTheme(
                              data: SliderTheme.of(context).copyWith(
                                trackHeight: 4,
                                thumbShape: const RoundSliderThumbShape(
                                  enabledThumbRadius: 6,
                                ),
                                overlayShape: const RoundSliderOverlayShape(
                                  overlayRadius: 16,
                                ),
                                activeTrackColor: Colors.purple.shade400,
                                inactiveTrackColor: Colors.white.withOpacity(
                                  0.2,
                                ),
                                thumbColor: Colors.white,
                                overlayColor: Colors.purple.withOpacity(0.2),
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
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    _formatDuration(_position),
                                    style: TextStyle(
                                      color: Theme.of(
                                        context,
                                      ).cardColor.withOpacity(0.6),
                                      fontSize: 12,
                                    ),
                                  ),
                                  Text(
                                    _formatDuration(_duration),
                                    style: TextStyle(
                                      color: Theme.of(
                                        context,
                                      ).cardColor.withOpacity(0.6),
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 30),

                        // Controls
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            // Previous Button
                            IconButton(
                              icon: Icon(
                                Icons.skip_previous_rounded,
                                color: hasPlaylist
                                    ? Colors.white
                                    : Colors.white.withOpacity(0.3),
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
                                    Colors.purple.shade400,
                                    Colors.pink.shade400,
                                  ],
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.purple.withOpacity(0.4),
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
                                          color: Theme.of(context).cardColor,
                                          strokeWidth: 3,
                                        ),
                                      )
                                    : Icon(
                                        _isPlaying
                                            ? Icons.pause_rounded
                                            : Icons.play_arrow_rounded,
                                        color: Theme.of(context).cardColor,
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
                                    ? Colors.white
                                    : Colors.white.withOpacity(0.3),
                                size: 40,
                              ),
                              onPressed: hasPlaylist ? _playNext : null,
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),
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
}
