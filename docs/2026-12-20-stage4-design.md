# OpenOBS Stage 4 Design: Live Telemetry HUD

## Intent
Add a distinct Live Telemetry HUD overlay showing real-time encoder statistics during a broadcast, complementing the Smart Performance Mode from Stage 3.

## Features
1. **Live Telemetry HUD**: 
   - Real-time overlay card showing: encoder FPS, dropped frames count, actual bitrate (kbps), connection health indicator (green/amber/red)
   - Visible only when live/recording (auto-hides when idle)
   - Configurable position: top-left, top-right, bottom-left, bottom-right
   - Optional always-on-top toggle
   - Auto-dismiss when stream stops

2. **HUD Configuration** (in Settings -> Advanced):
   - Position selector (4 quadrants)
   - Always-on-top toggle
   - Color theme: Light/Dark auto-adjust
   - Transparency slider (0-100%)
   - Font size scaling

3. **Verification**:
   - Widget tests covering HUD visibility when live
   - CI release APK build
   - Manual test: HUD appears/disappears with stream start/stop

## Technical Design
- HUD built as independent `StatefulWidget` with `RepaintBoundary` for performance
- Statistics pumped from native side via platform channel (`/com.openobs.stream/control`)
- Mock statistics in tests when not live
- HUD state persists across app restarts (SharedPreferences)
- Visible only during `_live == true` state