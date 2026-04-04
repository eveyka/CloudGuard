import 'dart:io';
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

class _MiniPlayerState extends State<MiniPlayer> {
  bool _isVisible = true;
  String? _lastMediaId;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AudioPlayerHandler?>(
      valueListenable: audioHandlerNotifier,
      builder: (context, handler, child) {
        if (handler == null) {
          return const SizedBox.shrink();
        }

        return StreamBuilder<MediaItem?>(
          stream: handler.mediaItem,
          builder: (context, mediaSnapshot) {
            final mediaItem = mediaSnapshot.data;
            if (mediaItem == null) {
              return const SizedBox.shrink();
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
              duration: const Duration(milliseconds: 300),
              height: _isVisible ? 70.0 : 0.0,
              child: SingleChildScrollView(
                physics: const NeverScrollableScrollPhysics(),
                child: StreamBuilder<PlaybackState>(
                  stream: handler.playbackState,
                  builder: (context, playbackSnapshot) {
                    final playbackState = playbackSnapshot.data;
                    final isPlaying = playbackState?.playing ?? false;

                    return GestureDetector(
                      onTap: () {
                        // Navigate to full music player screen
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
                      child: Container(
                        height: 70,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              Colors.purple.shade700,
                              Colors.purple.shade900,
                            ],
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.white.withOpacity(0.3),
                              blurRadius: 10,
                              offset: const Offset(0, -2),
                            ),
                          ],
                        ),
                        child: Material(
                          color: Colors.transparent,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 8,
                            ),
                            child: Row(
                              children: [
                                // Album art
                                Container(
                                  width: 50,
                                  height: 50,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(8),
                                    gradient: LinearGradient(
                                      colors: [
                                        Colors.purple.shade400,
                                        Colors.blue.shade600,
                                      ],
                                    ),
                                  ),
                                  child: mediaItem.artUri != null
                                      ? ClipRRect(
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                          child:
                                              mediaItem.artUri!.scheme == 'file'
                                              ? Image.file(
                                                  File(
                                                    mediaItem.artUri!
                                                        .toFilePath(),
                                                  ),
                                                  fit: BoxFit.cover,
                                                  errorBuilder: (_, __, ___) =>
                                                      Icon(
                                                        Icons.music_note,
                                                        color: Theme.of(
                                                          context,
                                                        ).cardColor,
                                                        size: 24,
                                                      ),
                                                )
                                              : CachedNetworkImage(
                                                  imageUrl: mediaItem.artUri!
                                                      .toString(),
                                                  fit: BoxFit.cover,
                                                  placeholder: (context, url) =>
                                                      const Center(
                                                        child:
                                                            CircularProgressIndicator(
                                                              strokeWidth: 2,
                                                            ),
                                                      ),
                                                  errorWidget:
                                                      (context, url, error) =>
                                                          Icon(
                                                            Icons.music_note,
                                                            color: Theme.of(
                                                              context,
                                                            ).cardColor,
                                                            size: 24,
                                                          ),
                                                ),
                                        )
                                      : Icon(
                                          Icons.music_note,
                                          color: Theme.of(context).cardColor,
                                          size: 24,
                                        ),
                                ),
                                const SizedBox(width: 12),

                                // Song info
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Text(
                                        mediaItem.title,
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        mediaItem.artist ?? 'Unknown Artist',
                                        style: TextStyle(
                                          color: Theme.of(
                                            context,
                                          ).cardColor.withOpacity(0.7),
                                          fontSize: 12,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),

                                // Play/Pause button
                                IconButton(
                                  icon: Icon(
                                    isPlaying
                                        ? Icons.pause_rounded
                                        : Icons.play_arrow_rounded,
                                    color: Theme.of(context).cardColor,
                                    size: 32,
                                  ),
                                  onPressed: () {
                                    if (isPlaying) {
                                      handler.pause();
                                    } else {
                                      handler.play();
                                    }
                                  },
                                ),

                                // Hide button (Changed from Stop)
                                IconButton(
                                  icon: Icon(
                                    Icons.keyboard_arrow_down_rounded,
                                    color: Theme.of(context).cardColor,
                                    size: 28,
                                  ),
                                  onPressed: () {
                                    setState(() => _isVisible = false);
                                  },
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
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
