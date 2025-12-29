import 'package:flutter/foundation.dart';
import 'package:personalcloud/services/audio_handler_service.dart';

// Global audio handler notifier
final ValueNotifier<AudioPlayerHandler?> _audioHandlerNotifier = ValueNotifier(
  null,
);

// Get the notifier
ValueNotifier<AudioPlayerHandler?> get audioHandlerNotifier =>
    _audioHandlerNotifier;

// Get or create the audio handler instance
AudioPlayerHandler? get audioHandler => _audioHandlerNotifier.value;

// Set the audio handler instance
void setAudioHandler(AudioPlayerHandler handler) {
  _audioHandlerNotifier.value = handler;
}

// Check if audio handler is initialized
bool get isAudioHandlerInitialized => _audioHandlerNotifier.value != null;
