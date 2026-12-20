# OpenOBS Stage 6 Design: Ultimate Mobile Gaming & Streaming Upgrade

## Intent
Transform OpenOBS into a powerhouse Android gaming studio by adding the top requested professional features:
1. **Audio Internal Capture (AudioPlaybackCapture API)**: Clean in-game audio recording without external mic noise (Android 10+).
2. **Game Booster & DND Mode**: Auto-block notifications and suppress ringers when streaming/recording starts.
3. **Advanced Hardware Encoder Selector**: Choose between AVC (H.264), HEVC (H.265), and AV1 with adaptive bitrate.
4. **Custom Image/Text Overlay Drag & Drop**: Add transparent PNG logos and custom text badges directly on mobile preview.
5. **Auto-Split Recording**: Prevent file corruption on long gameplay sessions by splitting MP4 files every 30 minutes / 4GB.

## Implementation Plan
- **Task 1: Advanced Hardware Encoder & Bitrate Selector** (lib/main.dart + settings UI)
- **Task 2: Audio Internal Capture Toggle** (lib/main.dart + platform channel)
- **Task 3: Do Not Disturb (DND) Auto-Toggle** (Android native integration + Flutter switch)
- **Task 4: Custom Image Overlay Picker** (Gallery picker for watermark logo)
- **Task 5: Auto-Split Recording Timer** (Periodic split check during long record sessions)

## Verification
- Widget tests covering all new toggles and settings persistence
- CI workflow green and APK successfully built
