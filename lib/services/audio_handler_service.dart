import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:personalcloud/models/file_model.dart';
import 'package:personalcloud/services/metadata_service.dart';
import 'package:personalcloud/services/r2_service.dart';

class AudioPlayerHandler extends BaseAudioHandler with SeekHandler {
  final AudioPlayer _audioPlayer = AudioPlayer();
  VoidCallback? onSkipNext;
  VoidCallback? onSkipPrevious;

  // Store current file and playlist for navigation
  FileModel? currentFile;
  List<FileModel> currentPlaylist = [];
  int currentIndex = 0;

  AudioPlayerHandler() {
    _init();
  }

  void _init() {
    // Listen to playback state changes
    _audioPlayer.playbackEventStream.listen(
      (event) {
        playbackState.add(
          playbackState.value.copyWith(
            controls: [
              MediaControl.skipToPrevious,
              if (_audioPlayer.playing)
                MediaControl.pause
              else
                MediaControl.play,
              MediaControl.skipToNext,
              MediaControl.stop,
            ],
            systemActions: const {
              MediaAction.seek,
              MediaAction.seekForward,
              MediaAction.seekBackward,
            },
            androidCompactActionIndices: const [0, 1, 2],
            processingState: const {
              ProcessingState.idle: AudioProcessingState.idle,
              ProcessingState.loading: AudioProcessingState.loading,
              ProcessingState.buffering: AudioProcessingState.buffering,
              ProcessingState.ready: AudioProcessingState.ready,
              ProcessingState.completed: AudioProcessingState.completed,
            }[_audioPlayer.processingState] ?? AudioProcessingState.idle,
            playing: _audioPlayer.playing,
            updatePosition: _audioPlayer.position,
            bufferedPosition: _audioPlayer.bufferedPosition,
            speed: _audioPlayer.speed,
            queueIndex: currentIndex,
          ),
        );
      },
      onError: (Object e, StackTrace stackTrace) {
        debugPrint('Audio playback error: $e');
      },
    );

    // Auto-advance track on song complete
    _audioPlayer.playerStateStream.listen((state) {
      if (state.processingState == ProcessingState.completed) {
        skipToNext();
      }
    });

    // Listen to position changes
    _audioPlayer.positionStream.listen((position) {
      playbackState.add(playbackState.value.copyWith(updatePosition: position));
    });

    // Listen to duration changes
    _audioPlayer.durationStream.listen((duration) {
      if (duration != null && mediaItem.value != null) {
        mediaItem.add(mediaItem.value!.copyWith(duration: duration));
      }
    });
  }

  // Play audio from URL
  Future<void> playFromUrl(
    String url,
    String title, {
    String? artist,
    String? artUri,
    FileModel? file,
    List<FileModel>? playlist,
    int? index,
  }) async {
    try {
      // Store file and playlist info
      if (file != null) currentFile = file;
      if (playlist != null) currentPlaylist = playlist;
      if (index != null) currentIndex = index;

      // Set initial media item (without art if not provided)
      mediaItem.add(
        MediaItem(
          id: url,
          album: "Personal Cloud",
          title: title,
          artist: artist ?? "Unknown Artist",
          artUri: artUri != null ? Uri.parse(artUri) : null,
        ),
      );

      // Load and play
      await _audioPlayer.setUrl(url);
      await _audioPlayer.play();

      // Try to extract artwork from ID3 tags in background if not provided
      if (artUri == null && file != null) {
        _extractAndSetArtwork(url, file.id);
      }
    } catch (e) {
      print('Error playing audio: $e');
      rethrow;
    }
  }

  Future<void> _extractAndSetArtwork(String url, String fileId) async {
    try {
      final MetadataService metaService = MetadataService();
      final artPath = await metaService.extractArtworkIterative(url, fileId);

      if (artPath != null) {
        final currentMediaItem = mediaItem.value;
        if (currentMediaItem != null && currentMediaItem.id == url) {
          mediaItem.add(currentMediaItem.copyWith(artUri: Uri.file(artPath)));
        }
      }
    } catch (e) {
      print('Background artwork extraction failed: $e');
    }
  }

  @override
  Future<void> play() => _audioPlayer.play();

  @override
  Future<void> pause() => _audioPlayer.pause();

  @override
  Future<void> stop() async {
    await _audioPlayer.stop();
    mediaItem.add(null);
    await super.stop();
  }

  @override
  Future<void> seek(Duration position) => _audioPlayer.seek(position);

  Future<void> _playCurrentIndex() async {
    if (currentPlaylist.isEmpty || currentIndex < 0 || currentIndex >= currentPlaylist.length) return;
    final file = currentPlaylist[currentIndex];
    currentFile = file;

    String? mediaUrl = file.downloadUrl;
    if (file.path.isNotEmpty && !file.path.startsWith('http')) {
      try {
        final freshUrl = await CloudflareR2Service().getPresignedUrl(file.path);
        if (freshUrl.isNotEmpty) mediaUrl = freshUrl;
      } catch (e) {
        debugPrint('AudioHandler: Failed to refresh presigned URL: $e');
      }
    }
    if (mediaUrl == null || mediaUrl.isEmpty) return;

    final fileName = file.name.replaceAll(
      RegExp(r'\.(mp3|wav|flac|m4a|aac|ogg|wma|opus)$', caseSensitive: false),
      '',
    );
    await playFromUrl(
      mediaUrl,
      fileName,
      file: file,
      playlist: currentPlaylist,
      index: currentIndex,
    );
  }

  @override
  Future<void> skipToNext() async {
    if (currentPlaylist.isNotEmpty) {
      currentIndex = (currentIndex + 1) % currentPlaylist.length;
      await _playCurrentIndex();
    }
    onSkipNext?.call();
  }

  @override
  Future<void> skipToPrevious() async {
    if (currentPlaylist.isNotEmpty) {
      currentIndex = (currentIndex - 1 + currentPlaylist.length) % currentPlaylist.length;
      await _playCurrentIndex();
    }
    onSkipPrevious?.call();
  }

  // Getters for streams
  Stream<Duration> get positionStream => _audioPlayer.positionStream;
  Stream<Duration?> get durationStream => _audioPlayer.durationStream;
  Stream<PlayerState> get playerStateStream => _audioPlayer.playerStateStream;
  Stream<ProcessingState> get processingStateStream =>
      _audioPlayer.processingStateStream;

  // Dispose
  Future<void> dispose() async {
    await _audioPlayer.dispose();
  }
}
