import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:audio_service/audio_service.dart';
import 'package:personalcloud/services/audio_handler_manager.dart';
import 'package:personalcloud/services/audio_handler_service.dart';
import 'package:personalcloud/screens/music_player_screen.dart';
import 'package:cached_network_image/cached_network_image.dart';

class MiniPlayer extends StatefulWidget {
  const MiniPlayer({super.key});

  @override
  State<MiniPlayer> createState() => _MiniPlayerState();
}

class _MiniPlayerState extends State<MiniPlayer> with TickerProviderStateMixin {
  bool _isVisible = true;
  String? _lastMediaId;
  late AnimationController _pulseController;
  late AnimationController _rotationController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      duration: Duration(seconds: 2),
      vsync: this,
    )..repeat(reverse: true);

    _rotationController = AnimationController(
      duration: Duration(seconds: 12),
      vsync: this,
    );
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _rotationController.dispose();
    super.dispose();
  }

  Widget _buildPlaceholderIcon() {
    return Container(
      color: Theme.of(context).cardColor,
      child: Icon(
        Icons.music_note_rounded,
        color: Color(0xFF2196F3),
        size: 20,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AudioPlayerHandler?>(
      valueListenable: audioHandlerNotifier,
      builder: (context, handler, child) {
        if (handler == null) {
          return SizedBox.shrink();
        }

        return StreamBuilder<MediaItem?>(
          stream: handler.mediaItem,
          builder: (context, mediaSnapshot) {
            final mediaItem = mediaSnapshot.data;
            if (mediaItem == null) {
              return SizedBox.shrink();
            }

            // Auto-show when song changes
            if (mediaItem.id != _lastMediaId) {
              _lastMediaId = mediaItem.id;
              if (!_isVisible) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) setState(() => _isVisible = true);
                });
              }
            }

            return AnimatedContainer(
              duration: Duration(milliseconds: 300),
              height: _isVisible ? 84.0 : 0.0,
              color: Colors.transparent,
              child: SingleChildScrollView(
                physics: NeverScrollableScrollPhysics(),
                child: StreamBuilder<PlaybackState>(
                  stream: handler.playbackState,
                  builder: (context, playbackSnapshot) {
                    final playbackState = playbackSnapshot.data;
                    final isPlaying = playbackState?.playing ?? false;

                    if (isPlaying) {
                      if (!_rotationController.isAnimating) {
                        _rotationController.repeat();
                      }
                    } else {
                      if (_rotationController.isAnimating) {
                        _rotationController.stop();
                      }
                    }

                    return StreamBuilder<Duration>(
                      stream: handler.positionStream,
                      builder: (context, positionSnapshot) {
                        final position = positionSnapshot.data ?? Duration.zero;
                        final duration = mediaItem.duration ?? Duration.zero;
                        final progress = duration.inMilliseconds > 0
                            ? (position.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0)
                            : 0.0;

                        return Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                          child: GestureDetector(
                            onTap: () {
                              if (handler.currentFile != null) {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) => MusicPlayerScreen(
                                      file: handler.currentFile!,
                                      playlist: handler.currentPlaylist,
                                      initialIndex: handler.currentIndex,
                                    ),
                                  ),
                                );
                              }
                            },
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(20),
                              child: BackdropFilter(
                                filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                                child: AnimatedBuilder(
                                  animation: _pulseController,
                                  builder: (context, child) {
                                    final glowVal = _pulseController.value;
                                    return Container(
                                      height: 68,
                                      decoration: BoxDecoration(
                                        color: Theme.of(context).scaffoldBackgroundColor.withValues(alpha: 0.65),
                                        borderRadius: BorderRadius.circular(20),
                                        border: Border.all(
                                          color: Color(0xFF2196F3).withValues(
                                            alpha: 0.15 + (glowVal * 0.15),
                                          ),
                                          width: 1.2,
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: Color(0xFF2196F3).withValues(
                                              alpha: 0.08 + (glowVal * 0.08),
                                            ),
                                            blurRadius: 8 + (glowVal * 8),
                                            spreadRadius: 0.5 + (glowVal * 0.5),
                                          ),
                                          BoxShadow(
                                            color: Color(0xFF1976D2).withValues(
                                              alpha: 0.04 + ((1.0 - glowVal) * 0.06),
                                            ),
                                            blurRadius: 10,
                                            spreadRadius: 0.5,
                                          ),
                                        ],
                                      ),
                                      child: child,
                                    );
                                  },
                                  child: Stack(
                                    children: [
                                      // Top content
                                      Padding(
                                        padding: EdgeInsets.fromLTRB(12, 10, 12, 12),
                                        child: Row(
                                          children: [
                                            // Rotating Album Art
                                            RotationTransition(
                                              turns: _rotationController,
                                              child: Container(
                                                width: 44,
                                                height: 44,
                                                decoration: BoxDecoration(
                                                  shape: BoxShape.circle,
                                                  border: Border.all(
                                                    color: Color(0xFF2196F3).withValues(
                                                      alpha: 0.35,
                                                    ),
                                                    width: 1.5,
                                                  ),
                                                  boxShadow: [
                                                    BoxShadow(
                                                      color: Color(0xFF2196F3).withValues(
                                                        alpha: 0.2,
                                                      ),
                                                      blurRadius: 6,
                                                      spreadRadius: 0.5,
                                                    ),
                                                  ],
                                                ),
                                                child: ClipOval(
                                                  child: mediaItem.artUri != null
                                                      ? (mediaItem.artUri!.scheme == 'file'
                                                          ? Image.file(
                                                              File(mediaItem.artUri!.toFilePath()),
                                                              fit: BoxFit.cover,
                                                              errorBuilder: (_, _, _) =>
                                                                  _buildPlaceholderIcon(),
                                                            )
                                                          : CachedNetworkImage(
                                                              imageUrl: mediaItem.artUri!.toString(),
                                                              fit: BoxFit.cover,
                                                              placeholder: (context, url) =>
                                                                  Center(
                                                                    child: SizedBox(
                                                                      width: 16,
                                                                      height: 16,
                                                                      child: CircularProgressIndicator(
                                                                        strokeWidth: 2,
                                                                        color: Color(0xFF2196F3),
                                                                      ),
                                                                    ),
                                                                  ),
                                                              errorWidget: (context, url, error) =>
                                                                  _buildPlaceholderIcon(),
                                                            ))
                                                      : _buildPlaceholderIcon(),
                                                ),
                                              ),
                                            ),
                                            SizedBox(width: 12),

                                            // Song Metadata
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                mainAxisAlignment: MainAxisAlignment.center,
                                                children: [
                                                  Text(
                                                    mediaItem.title,
                                                    style: TextStyle(
                                                      color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                                                      fontSize: 14,
                                                      fontWeight: FontWeight.w700,
                                                      letterSpacing: 0.2,
                                                    ),
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                  ),
                                                  SizedBox(height: 2),
                                                  Text(
                                                    mediaItem.artist ?? 'Personal Cloud',
                                                    style: TextStyle(
                                                      color: Color(0xFF2196F3).withValues(
                                                        alpha: 0.7,
                                                      ),
                                                      fontSize: 11,
                                                      fontWeight: FontWeight.w500,
                                                    ),
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                  ),
                                                ],
                                              ),
                                            ),

                                            // Play/Pause circular button
                                            Container(
                                              width: 38,
                                              height: 38,
                                              decoration: BoxDecoration(
                                                shape: BoxShape.circle,
                                                gradient: LinearGradient(
                                                  colors: [
                                                    Color(0xFF2196F3),
                                                    Color(0xFF1976D2),
                                                  ],
                                                ),
                                                boxShadow: [
                                                  BoxShadow(
                                                    color: Color(0xFF2196F3).withValues(
                                                      alpha: 0.3,
                                                    ),
                                                    blurRadius: 8,
                                                    spreadRadius: 0.5,
                                                  ),
                                                ],
                                              ),
                                              child: Center(
                                                child: IconButton(
                                                  padding: EdgeInsets.zero,
                                                  icon: Icon(
                                                    isPlaying
                                                        ? Icons.pause_rounded
                                                        : Icons.play_arrow_rounded,
                                                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87),
                                                    size: 22,
                                                  ),
                                                  onPressed: () {
                                                    if (isPlaying) {
                                                      handler.pause();
                                                    } else {
                                                      handler.play();
                                                    }
                                                  },
                                                ),
                                              ),
                                            ),
                                            SizedBox(width: 8),

                                            // Hide player (keyboard arrow down)
                                            IconButton(
                                              padding: EdgeInsets.zero,
                                              constraints: BoxConstraints(),
                                              icon: Icon(
                                                Icons.keyboard_arrow_down_rounded,
                                                color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : Colors.black54),
                                                size: 28,
                                              ),
                                              onPressed: () {
                                                setState(() => _isVisible = false);
                                              },
                                            ),
                                          ],
                                        ),
                                      ),

                                      // Glowing Progress Laser Line at the bottom edge
                                      Positioned(
                                        left: 0,
                                        right: 0,
                                        bottom: 0,
                                        child: Container(
                                          height: 3,
                                          width: double.infinity,
                                          color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87).withValues(alpha: 0.05),
                                          child: FractionallySizedBox(
                                            alignment: Alignment.centerLeft,
                                            widthFactor: progress,
                                            child: Container(
                                              decoration: BoxDecoration(
                                                gradient: LinearGradient(
                                                  colors: [
                                                    Color(0xFF2196F3),
                                                    Color(0xFF1976D2),
                                                  ],
                                                ),
                                                boxShadow: [
                                                  BoxShadow(
                                                    color: Color(0xFF2196F3).withValues(
                                                      alpha: 0.65,
                                                    ),
                                                    blurRadius: 4,
                                                    spreadRadius: 0.5,
                                                  ),
                                                ],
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
                        );
                      },
                    );
                  },
                ),
              ),
            );
          },
        );
      },
    );
  }
}

