# PHASE 0 — Audit Report: OpenOBS Mobile

Date: 2026-12-21
Status: read-only audit. No code changes.

## 1. Audit checklist

| Item | Hasil |
|---|---|
| Struktur repo | Flutter app (`lib/`), native plugin (`packages/openobs_stream/`), tests (`test/`), CI (`.github/workflows/ci.yml`), docs |
| README / pubspec | Fitur RTMP + MP4, FGS, Keystore-secure, adaptive bitrate, NS/AEC, scenes/hotkeys, theme/accent; Android only |
| Konfigurasi Android | Root `android/` digenerate di CI (`flutter create --platforms=android`); plugin manifest di `packages/openobs_stream/android/src/main/AndroidManifest.xml` |
| Source Dart | `lib/main.dart` (4126 baris, satu monolith `StudioScreen`), `lib/scene_store.dart`, `lib/guide_screen.dart`, `packages/openobs_stream/lib/openobs_stream.dart` |
| Source Kotlin | `OpenObsStreamPlugin.kt`, `ScreenCaptureService.kt`, `StreamForegroundService.kt`, `SecurePrefs.kt`, `InternalAudioSource.kt`, `RmsAudioSource.kt` |
| Tests | `test/widget_test.dart` (36 test), `test/guide_test.dart` (1) |
| CI | `flutter analyze` → `flutter test` → build APK; version `0.1.<run_number>`; publish `latest-apk` + `version.json` di `main` |

## 2. Fitur existing (terverifikasi dari kode)

- Streaming RTMP via native `ConnectChecker`; status event: `connecting`, `connected`, `disconnected`, `auth ok/error`, `stats: fps=… dropped=…`, `bitrate: …`, `level: …`.
- Reconnect (reTry + fallback stop/start) dan adaptive bitrate (`setAdaptiveBitrate`).
- Rekam MP4 bersamaan dengan live (`mode` record/live/both; `record` flag di `start`).
- Rekaman: `openRecording`, `listRecordings`, `pauseRecording`, `resumeRecording`, `deleteRecording`, `shareRecording`, `renameRecording`, `setRecordingFormat`, auto-split (`autoSplitMinutes`, default 30), DND restore (`gameBoosterDnd`).
- Screen capture streaming (`startScreen`) — FGS tipe `mediaProjection|microphone`, mic hanya bila `RECORD_AUDIO` di-grant.
- Stream URL/key tersimpan via Keystore (AES-GCM), bukan plaintext prefs.
- Scenes: simpan/rename/delete/apply, JSON export/import (`lib/scene_store.dart`).
- Filter video: grayscale, sepia, cartoon, blur, pixelated (add/remove/clear/list).
- Overlay: posisi (4 sudut), scale, transform (rotation/opacity), teks custom, mirror, logo (pick), chroma (pick + sensitivity).
- Audio: volume, mute, VU meter (level event), noiseSuppressor, echoCanceler, audioBitrate.
- Hotkeys: Space, M, R, F, 1-9, dstokong; countdown; preview aspect (16:9/9:16/1:1); themeMode, accent, colorBlind, textScale; HUD prefs; update check.

## 3. Arsitektur existing

Flutter (Dart) — UI/state, prefs, scene store, update check.
→ MethodChannel `com.openobs.stream/control` (paket `openobs_stream` Dart wrapper).
→ Kotlin `OpenObsStreamPlugin` (control + status events), `StreamForegroundService`, `ScreenCaptureService`, `SecurePrefs` (Keystore), `InternalAudioSource`, `RmsAudioSource`, native encoder (MediaCodec/FFmpeg via engine code di plugin).

## 4. Surface method channel (Dart wrapper)

start, startScreen, flipCamera, pickOverlay, setOverlayPosition, setOverlayScale, clearOverlay, setTextOverlay, setOverlayTransform, setMirror, setAdaptiveBitrate, pickChroma, setChromaSensitivity, addVideoFilter, removeVideoFilter, clearVideoFilters, listVideoFilters, setAudioVolume, setAudioMute, secureSave, secureLoad, secureDelete, stop, listRecordings, openRecording, shareRecording, takeScreenshot, deleteRecording, pauseRecording, resumeRecording, setRecordingFormat, renameRecording, downloadApk, installApk, deviceInfo.

## 5. Persistensi & keamanan

Prefs: adaptiveBitrate, autoSplitRecording, autoUpdateCheck, colorBlind, echoCanceler, filters, gameBoosterDND, hevc, hotkeys, hudAlwaysOnTop, internalAudio, lockLandscape, mirror, noiseSuppressor, reconnect, record, screen, chroma*, hudFontSize, hudTransparency, hudPosition, textScale, audioBitrate, bitrateKbps, countdownSeconds, fps, overlayOpacity, overlayRotation, overlayScale, textBgColor, textColor, textSize, accent, captureMode, corner, deviceTier, encoderType, filenamePattern, recordFormat, scenes, smartMode, themeMode, url (legacy, di-migrasi).

URL/key via secureSave/secureLoad (Keystore AES-GCM).

## 6. Test & CI

36 widget/unit test (channel mock), 1 guide test. CI: analyze → test → build APK → publish `latest-apk` + `version.json` di `main`.

## 7. Risiko

- Host aarch64, tanpa Flutter SDK lokal → verifikasi hanya via CI.
- `main.dart` monolith (4126 baris) → perubahan UI berisiko menyebabkan regresi test.
- Kotlin perlu perangkat/emulator untuk validasi lifecycle (FGS, encoder, audio).
- Multi-output / relay belum ada; perlu desain arsitektur sebelum kode.
- Sinkron data monitoring (fps/bitrate/level) memakai event channel status — perlu penambahan event per destination.
- Server opsional (Restreamer/Core) harus tetap bisa berjalan tanpa server.

## 8. Evaluasi target

Multi-streaming:
- Pendekatan A (multi RTMP output langsung dari Android): perlu multi-client RTMP di Kotlin; besar, berisiko resource.
- Pendekatan B (external relay server, mis. datarhei Restreamer/Core): Android kirim 1 stream (RTMP/SRT) ke server; server fan-out ke banyak platform. Lebih kecil perubahan Kotlin (URL tujuan diganti), konsisten dengan arsitektur existing. **Pilih B.**

Restreamer integration:
- Restreamer = Docker; Core = Go FFmpeg process manager dengan REST/GraphQL API (Swagger), client tersedia (core-client-go, core-client-python). API: login (username/password), proses/endpoint, metrics. Auth via kredensial server; simpan tidak plaintext.

Advanced protocols:
- SRT: Core mendukung SRT server; output SRT via relay; caller/listener dari Android belum ada — tunda kecuali via relay.
- HLS: Core bisa ingest HLS (diskfs); output HLS via relay publication; web playback via publication website.
- WHIP/WebRTC: belum ada bukti dukungan; tunda (harus backend + dependency baru).

Monitoring:
- Video (fps, dropped, bitrate) sudah ada via status event; tambah per destination.
- Audio (level, bitrate) ada; sample rate/NS/AEC status belum dipaparkan — bisa dari status event/nilai tersedia.
- Network (upload speed, reconnect count, latency, packet loss) belum ada — perlu event dari Kotlin.
- System (CPU, RAM, battery, suhu) — `deviceInfo` sudah memberi RAM/SoC; sisanya butuh sumber data baru (ActivityManager/PowerManager) tanpa dependency baru.

Recording: format sudah bisa di-set (`setRecordingFormat`) dan test sudah ada; gap: tampilkan format di statistik UI.
Audio: sudah cukup; routing multi-source belum ada.

Network resilience: adaptive bitrate + reconnect ada; perlu exponential backoff eksplisit + status per output.

## 9. Rencana implementasi (utama)

Fase 1 — multi-streaming + server integration (pilihan B): model destination (platform, URL, key), UI pengaturan, koneksi per destination, status/error, reconnect per destination; server config opsional (URL, kredensial) tersimpan via secure storage; fallback ke RTMP langsung bila server tidak diaktifkan.
Fase 2 — advanced protocols via relay (SRT/HLS) + defer WHIP/WebRTC.
Fase 3 — monitoring: per-destination stats + system telemetry dari event/status baru (Kotlin bridge, tanpa dependency baru).
Fase 4 — recording format info di UI; audio routing multi-source (tunda).
Phase 5 — regression: flutter analyze/test/build via CI.

Prioritas: jangan mengubah Kotlin tanpa kebutuhan teknis; setiap UI harus terhubung backend; semua test existing harus lolos.
