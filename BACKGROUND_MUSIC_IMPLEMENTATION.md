# Background Music Playback Implementation

## Overview
This document explains the background music playback feature with notification controls implemented in the Personal Cloud app.

## Features Implemented

### 1. Background Audio Playback
- Music continues playing when you navigate to other screens
- Music continues playing when the app is minimized
- Music continues playing when the phone screen is locked

### 2. Media Notification Controls
- **Notification displays:**
  - Song title
  - Artist name (defaults to "Personal Cloud")
  - Album art (music note icon)
  
- **Notification controls:**
  - Play/Pause button
  - Previous track button (when playlist available)
  - Next track button (when playlist available)
  - Stop button

### 3. Mini Player Widget
- Appears at the bottom of the home screen when music is playing
- Shows current song title and artist
- Provides quick play/pause and close controls
- Automatically hides when no music is playing

## Architecture

### Files Created/Modified

#### New Files:
1. **`lib/services/audio_handler_service.dart`**
   - Implements `AudioPlayerHandler` extending `BaseAudioHandler`
   - Manages audio playback and media session
   - Handles notification controls

2. **`lib/services/audio_handler_manager.dart`**
   - Global audio handler instance manager
   - Provides access to audio handler from anywhere in the app

3. **`lib/widgets/mini_player.dart`**
   - Mini player widget for home screen
   - Displays current playback status
   - Provides playback controls

#### Modified Files:
1. **`lib/screens/music_player_screen.dart`**
   - Integrated with audio_service
   - Initializes background audio handler
   - Sets global audio handler instance

2. **`lib/screens/home_screen.dart`**
   - Added mini player widget at bottom

3. **`pubspec.yaml`**
   - Added `audio_service: ^0.18.12` dependency

4. **`android/app/src/main/AndroidManifest.xml`**
   - Added required permissions:
     - `FOREGROUND_SERVICE_MEDIA_PLAYBACK`
     - `POST_NOTIFICATIONS`
     - `READ_MEDIA_AUDIO`

## How It Works

### Initialization Flow:
```
1. User opens music file
   ↓
2. MusicPlayerScreen initializes
   ↓
3. AudioService.init() creates AudioPlayerHandler
   ↓
4. Global handler is set via setAudioHandler()
   ↓
5. Audio starts playing with notification
```

### Playback Flow:
```
Music Playing
   ↓
User navigates away → Music continues in background
   ↓
Notification shows controls
   ↓
Mini player appears on home screen
```

## Usage

### Playing Music:
1. Navigate to a category containing audio files
2. Tap on an audio file
3. Music player screen opens and starts playback
4. Notification appears with media controls

### Background Playback:
1. While music is playing, press back button
2. Music continues playing
3. Mini player appears at bottom of home screen
4. Notification remains visible with controls

### Controlling Playback:
- **From Notification:**
  - Tap play/pause to control playback
  - Tap previous/next to change tracks (if playlist)
  - Swipe away or tap stop to stop playback

- **From Mini Player:**
  - Tap play/pause icon
  - Tap close icon to stop playback

## Technical Details

### Audio Service Configuration:
```dart
AudioServiceConfig(
  androidNotificationChannelId: 'com.shell.cloud.audio',
  androidNotificationChannelName: 'Music Playback',
  androidStopForegroundOnPause: true,
)
```

### Media Session:
- Uses Android's MediaSession API
- Provides lock screen controls
- Integrates with system media controls
- Supports Bluetooth/headphone controls

### Permissions:
- **FOREGROUND_SERVICE_MEDIA_PLAYBACK**: Required for Android 14+ to run foreground service for media
- **POST_NOTIFICATIONS**: Required for Android 13+ to show notifications
- **READ_MEDIA_AUDIO**: Required for Android 13+ to access audio files
- **WAKE_LOCK**: Keeps device awake during playback

## Supported Audio Formats:
- MP3
- WAV
- FLAC
- M4A
- AAC
- OGG
- WMA
- OPUS

## Benefits

1. **Better User Experience:**
   - Users can browse files while listening to music
   - No interruption when switching screens
   - Standard Android media controls

2. **System Integration:**
   - Works with Bluetooth devices
   - Works with headphone controls
   - Shows on lock screen
   - Integrates with Android Auto (if supported)

3. **Battery Efficient:**
   - Uses Android's optimized media playback
   - Properly manages wake locks
   - Stops foreground service when paused

## Future Enhancements (Optional)

1. **Playlist Management:**
   - Create and save playlists
   - Shuffle and repeat modes
   - Queue management

2. **Enhanced Notifications:**
   - Album art from metadata
   - Progress bar in notification
   - Seek controls

3. **Audio Features:**
   - Equalizer
   - Sleep timer
   - Playback speed control

4. **Lock Screen:**
   - Custom lock screen player
   - Rich media controls

## Troubleshooting

### Music stops when navigating away:
- Ensure audio_service is properly initialized
- Check that permissions are granted
- Verify AndroidManifest.xml has correct service declaration

### Notification not showing:
- Grant notification permission on Android 13+
- Check notification channel settings
- Ensure foreground service permission is granted

### Controls not working:
- Verify AudioPlayerHandler methods are implemented
- Check that global handler is set correctly
- Ensure media session is active

## Testing Checklist

- [ ] Music plays in full screen player
- [ ] Music continues when navigating to home screen
- [ ] Mini player appears on home screen
- [ ] Notification shows with correct song info
- [ ] Play/pause works from notification
- [ ] Play/pause works from mini player
- [ ] Music continues when app is minimized
- [ ] Music continues when screen is locked
- [ ] Lock screen shows media controls
- [ ] Bluetooth controls work (if available)
- [ ] Next/Previous work with playlist
- [ ] Stop button stops playback
- [ ] Notification disappears when stopped

## Conclusion

The background music playback feature is now fully implemented and follows Android's best practices for media playback. Users can enjoy uninterrupted music while using other features of the app, with full control through notifications and the mini player widget.
