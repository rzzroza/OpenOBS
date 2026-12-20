# OpenOBS Stage 5 Design: Enhanced Live Telemetry HUD

## Intent
Extend the Stage 4 Telemetry HUD with a comprehensive live broadcasting stats card showing encoder performance metrics and connection health, visible only during active streams.

## Features
1. **Enhanced Telemetry HUD Card**:
   - Real-time encoder FPS (frames per second)
   - Dropped frames count (how many frames were lost)
   - Actual bitrate in kbps
   - Connection health indicator (● Green ● Amber ● Red)
   - Stream status label (Connecting / Live / Disconnected)
   - Auto-hide when stream stops
   - Configurable auto-dismiss timer

2. **HUD Appearance Customization** (in Settings -> Advanced):
   - Position: top-left, top-right, bottom-left, bottom-right
   - Always-on-top toggle
   - Transparency slider (0-100%)
   - Font size scaling (small/medium/large)
   - Color theme: Dark auto-adjust with amber accent

3. **Connection Health Metrics**:
   - Calculated from dropped frames / total frames ratio
   - Green: < 3% drop rate
   - Amber: 3-10% drop rate  
   - Red: > 10% drop rate
   - Real-time updates (~4x/second during live)

4. **Verification**:
   - Widget tests covering HUD visibility, stats updates, position changes
   - CI release APK build
   - Manual test: HUD appears/disappears with stream start/stop, position changes persist

## Technical Design
- HUD built as independent widget with `RepaintBoundary` for performance
- Statistics pumped from native side via platform channel (`/com.openobs.stream/control`)
- Health ratio calculated: `droppedFrames / (_videoFps * sessionDurationSeconds)` 
- Mock statistics in tests when not live
- HUD state persists across app restarts (SharedPreferences)
- Visible only during `_live == true` state
- Connection health auto-resets when stream stops