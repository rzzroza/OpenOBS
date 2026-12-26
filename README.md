# OpenOBS Mobile

![OpenOBS Logo](docs/logo.svg)

[![CI](https://github.com/rzzroza/OpenOBS/actions/workflows/ci.yml/badge.svg)](https://github.com/rzzroza/OpenOBS/actions/workflows/ci.yml)
[![Latest APK](https://img.shields.io/github/v/release/rzzroza/OpenOBS?label=latest%20APK&color=blue)](https://github.com/rzzroza/OpenOBS/releases/tag/latest-apk)
[![License: MIT](https://img.shields.io/badge/license-MIT-green)](https://github.com/rzzroza/OpenOBS)

Mobile live streaming and recording studio for Android, built with Flutter and a native Kotlin encoder (`packages/openobs_stream`). OpenOBS brings desktop-class streaming concepts to a mobile-first, one-handed workflow.

## Features

- **Live streaming (RTMP/RTMPS/SRT/RTSP/UDP)** and **local MP4 recording** (stream-only, record-only, or both).
- **True background streaming/recording** via Android foreground services (`camera|microphone`, `mediaProjection`) — keeps running when the app is minimized or the screen is locked.
- **Secure stream storage** — server URLs and stream keys encrypted with AES-GCM backed by the Android Keystore, not plaintext `SharedPreferences`.
- **Adaptive bitrate** — steps down on network instability and restores quality when the connection recovers.
- **Pro audio controls** — audio bitrate (`64–192 kbps`), noise suppression, acoustic echo cancellation (AEC).
- **Configurable video** — 720p/1080p, `24`/`30`/`60 FPS`, HEVC on supported hardware.
- **Scenes, overlay styling, video filters, VU meter, encode settings (quality/FPS/codec/bitrate)** and theme/accent customization.
- **On-Air Console theme** — warm rack-black panels, hairline borders, VU-lamp amber accent and monospace telemetry, designed for quick one-handed adjustments during a broadcast.

## Pros & Cons

**Pros**
- Background streaming that survives screen lock and app switching (foreground service).
- Stream keys encrypted at rest with Android Keystore instead of plaintext prefs.
- Pro audio chain: noise suppression, echo cancellation and adjustable bitrate.
- Adaptive bitrate keeps the stream alive on unstable mobile networks.
- Free, open source and built automatically by CI into a ready-to-install APK.

**Cons**
- Android only — the native encoder is Android-optimized; iOS is not supported.
- 60 FPS and HEVC depend on the device's hardware encoder.
- Scenes are stored locally; there is no cloud sync between devices.
- The published APK is a release build signed with a debug key, not a Play Store release.

## Download

Grab the latest APK from the [`latest-apk`](https://github.com/rzzroza/OpenOBS/releases/tag/latest-apk) release.

## Getting started

1. Open **OpenOBS**.
2. Go to **Pengaturan** and paste your **server URL / stream key** (RTMP/RTMPS/SRT/RTSP/UDP, e.g. YouTube Live, TikTok Live, Twitch).
3. Pick resolution (720p/1080p), FPS (30/60) and audio bitrate.
4. Return to the main screen and tap **Mulai Siaran** — or enable *Rekam MP4* to record locally at the same time.

Platform-specific RTMP setup (YouTube, TikTok): see [`docs/rtmp-setup-guide.md`](docs/rtmp-setup-guide.md).

## Requirements

- Android device (iOS is not supported; the native encoder is Android-optimized).
- Hardware encoding capability for 60 FPS / HEVC (modern Snapdragon/MediaTek recommended).

## Build from source

```bash
git clone https://github.com/rzzroza/OpenOBS.git
cd OpenOBS

flutter pub get
flutter test
flutter build apk --debug
```

The `android/` host project is generated in CI with `flutter create --org com.openobs --project-name openobs_mobile --platforms=android .` so Gradle/AGP versions always match the installed Flutter SDK; the native code lives in `packages/openobs_stream`.

## Project structure

```
lib/                      Flutter app (screens, scene store, main UI)
packages/openobs_stream/  Native encoder plugin (Kotlin/Android)
test/                     Unit and widget tests
docs/                     Panduan penggunaan & setup server siaran
scripts/                  A/V drift self-test utilities
.github/workflows/ci.yml  CI: test → APK → publish latest-apk release
```

## CI / Releases

Every push runs [`ci.yml`](.github/workflows/ci.yml): `flutter test`, build an APK, then publish it to the `latest-apk` release.

## License

MIT.
