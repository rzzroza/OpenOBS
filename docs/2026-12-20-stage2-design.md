# OpenOBS Stage 2 Design: Modern OBS Industrial Theme, Performance & Pro Features

## Intent
Make OpenOBS blazing fast, responsive, visually striking (OBS Industrial Dark Theme), and packed with pro features (Audio VU Meter, Quick Aspect Switcher, Platform Presets, Quick Filters) while keeping 60 FPS smoothness.

## Aesthetic & UX Direction (Frontend Design)
- **Tone**: Industrial / Pro Broadcast Studio (OBS desktop meets mobile precision).
- **Color Palette**: Deep void background (`#090D16`), structured card surfaces (`#1E293B`), electric cyan primary accent (`#38BDF8`), and pulse live red (`#EF4444`).
- **Layout**: Thumb-friendly mobile streaming deck, instant aspect ratio switcher (16:9, 9:16, 1:1), collapsible clean settings cards, and live telemetry status bar.

## Pro Features
1. **Realtime Audio VU Meter**: Animated level bar showing mic input strength directly on the main deck.
2. **Quick Aspect Switcher**: 1-tap toggle between Landscape (16:9), Portrait (9:16 TikTok/Shorts), and Square (1:1).
3. **Platform Quick Presets**: 1-tap select for YouTube Live, TikTok Live, Twitch, and Custom RTMP.
4. **Quick Filters Bar**: Instant video filter presets (Normal, Cinematic, Vintage, Warm).

## Performance
- Zero unnecessary whole-screen rebuilds (leveraging `ValueNotifier` + `ValueListenableBuilder`).
- `RepaintBoundary` on preview and audio meter.
- Clean widget decomposition for snappy response times.
