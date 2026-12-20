# OpenOBS Stage 8 Design: Auto-Detect Hardware & Profile Calibration

## Intent
Automatically calibrate OpenOBS streaming and recording profiles based on detected device hardware (RAM & Processor tier) to guarantee smooth 60–90Hz gaming performance without thermal throttling.

## Features
1. **Auto-Detect Hardware on First Launch**:
   - Checks available RAM and device model info via platform channel or system properties.
   - Mid-range / Budget tier (RAM <= 8GB or standard MediaTek/Snapdragon): Automatically applies **720p @ 30fps, 2000 kbps** profile.
   - Flagship tier (RAM > 8GB & high-end processor): Unlocks **1080p @ 60fps, 5000 kbps** profile.
2. **Settings Override**:
   - Users can still manually override in Settings if desired, but auto-calibration provides the safest optimal default out-of-the-box.

## Files
- `lib/main.dart`: Auto-detection logic during `_loadSettings()` on first launch.
- `docs/2026-12-20-stage8-design.md`: Design doc.
