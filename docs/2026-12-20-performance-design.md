# Stage 1 performance design (OpenOBS)

## Intent
Make the UI feel smooth (stable 60 FPS, able to use 90/120 Hz displays) without
changing features. Stage 1 of the agreed roadmap: performance, then features,
then look.

## Why
- `lib/main.dart` is one `_StudioScreenState`: the 1-second live ticker calls
  `setState`, rebuilding the whole tree (including the `AndroidView` camera
  preview) every second.
- Native status/bitrate messages also `setState` the whole screen.
- The settings `ExpansionTile` uses `maintainState: true`, so every settings
  widget is built even while collapsed.
- No `RepaintBoundary` isolates the preview from unrelated repaints.

## Goals
- Remove per-second whole-screen rebuilds while live.
- Keep the camera preview from repainting when unrelated state changes.
- Build settings only when opened.
- All existing behavior and tests unchanged.

## Non-goals
- New features, visual redesign, Smart Mode/HUD (stage 2).
- Native encoder changes.

## Approaches
1. **Full rewrite into small widgets with ChangeNotifier per section.**
   Best long-term, but large and risky without a local Flutter SDK.
2. **Targeted hot-spot fixes (chosen).** Small, verifiable edits:
   - durations/recording bytes in `ValueNotifier`s; ticker updates them and
     only the badge/stats widgets listen via `ValueListenableBuilder`;
   - `RepaintBoundary` around the preview (`AndroidView`);
   - `maintainState: false` for the settings tile;
   - throttle native status-driven `setState` to a short interval.

## Constraints
- No Flutter/Android SDK in this environment: compile, tests and APK are
  verified in GitHub Actions CI.
- `ponytail:` mark any deliberate ceiling left for stage 2.

## Verification
- `flutter test` (existing suite) in CI.
- CI release APK builds successfully.
