# OpenOBS Mobile Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build OpenOBS Mobile (Android) — a mobile live streaming and recording studio with multi-source compositing (Camera, Screen, Mic), audio mixer, and RTMP stream / MP4 record output, powered by a Rust GStreamer core and Flutter UI.

**Architecture:** Flutter UI communicates via `flutter_rust_bridge` with a Rust core (`openobs_core`). The Rust core manages a GStreamer pipeline (`compositor`, `audiomixer`, `tee`, hardware H.264 encode via Android MediaCodec, RTMP sink, MP4 mux). Native Kotlin plugins handle OS-level permissions, CameraX preview/frame capture, MediaProjection screen capture, and AudioRecord microphone capture, feeding frames/audio into Rust via `appsrc`.

**Tech Stack:** Flutter 3.x, Rust (GStreamer 1.24+ / `gst-plugins-rs`), flutter_rust_bridge v2, Kotlin (CameraX, MediaProjection, AudioRecord), Android NDK / SDK 34.

**Spec:** `docs/superpowers/specs/2026-12-19-openobs-mobile-design.md`

## Global Constraints

- Android minSdk 26, targetSdk 34 (foreground service types `mediaProjection`, `camera`, `microphone`).
- Rust FFI boundary protected by `catch_unwind` returning Result types.
- Single encoder v1 (`tee` after encoder; MP4 quality matches stream).
- Fixed canvas orientation per scene collection (9:16 portrait default TikTok/Shorts, 16:9 landscape YouTube), chosen at creation; no mid-stream rotation.
- Manual RTMP ingest URL + stream key input.
- Device floor: Android 10 (API 29), arm64, 4 GB RAM, mid-range 2021. 720p30 required on floor.
- M0 gate success criteria: A/V drift ≤ 50 ms over 10 min, glass-to-glass latency ≤ 3s on Wi-Fi 5 GHz, 720p30 stable without dropped frames on floor device.
- Repo belum ada: Task 0 dimulai dengan `git init` di `openobs-mobile/`.
- **Granularitas**: Task M0–M1 dirinci langkah-per-langkah (M0 = gate arsitektur). Task M2–M5 sengaja level milestone dan dirinci menjadi task kecil tepat sebelum dieksekusi, karena hasil M0 bisa mengubah desain.

## Review Focus

1. **Background suspension / Doze mode:** Foreground service wake lock and keepalive when user switches apps during live. (Covered in M0 / M4).
2. **Encoder crash / MediaCodec release error:** What happens if hardware encoder throws an exception mid-stream? (Covered in M0 error boundary).
3. **MediaProjection permission denial:** Graceful fallback and clear UX when user denies screen capture. (Covered in M2).
4. **Audio routing / Bluetooth headset disconnect:** AudioRecord handling when Bluetooth SCO or wired headset unplugs. (Covered in M1).
5. **Low memory / OOM killer:** GStreamer buffer allocation limit and native heap management on low-RAM devices. (Covered in M0/M5).

---

### Task 0: Project Scaffolding & M0 Spike Prep

**Files:**
- Create: `openobs-mobile/pubspec.yaml`
- Create: `openobs-mobile/rust/Cargo.toml`
- Create: `openobs-mobile/android/build.gradle`
- Test: `openobs-mobile/rust/tests/pipeline_smoke.rs`

**Interfaces:**
- Consumes: None
- Produces: Base directory tree, Gradle config linking Rust via cargo-ndk, and initial Rust pipeline test harness.

- [ ] **Step 1: Create Flutter project structure and Rust workspace**

Create `pubspec.yaml`, `rust/Cargo.toml`, and basic folder layout. Initialize repo: `git init` in `openobs-mobile/`.

- [ ] **Step 2: Implement Rust GStreamer initialization and basic pipeline test**

Write a test in `rust/tests/pipeline_smoke.rs` initializing GStreamer and creating a test pipeline.

- [ ] **Step 3: Run pipeline smoke test**

Run: `cargo test --manifest-path openobs-mobile/rust/Cargo.toml`
Expected: PASS

- [ ] **Step 4: Commit**

```bash
git add openobs-mobile/pubspec.yaml openobs-mobile/rust/
git commit -m "chore: scaffold openobs-mobile Flutter + Rust workspace"
```

---

### Task 1: M0 Spike — Native Camera to Hardware H.264 & RTMP Live

**Files:**
- Create: `openobs-mobile/android/app/src/main/kotlin/com/openobs/mobile/CameraCapturePlugin.kt`
- Create: `openobs-mobile/rust/src/pipeline.rs`
- Create: `openobs-mobile/rust/src/bridge.rs`
- Test: `openobs-mobile/rust/tests/encoder_spike.rs`

**Interfaces:**
- Consumes: GStreamer pipeline runner
- Produces: `OpenObsCore.startLive(rtmpUrl: String)` and `pushVideoFrame(...)` FFI bindings.

- [ ] **Step 1: Write Rust test for pipeline graph creation (Camera -> AppSrc -> Queue -> H264 (MediaCodec) -> FLVMux -> RTMP Sink)**

Write `rust/tests/encoder_spike.rs` asserting pipeline string constructs correctly.

- [ ] **Step 2: Implement Rust pipeline builder in `rust/src/pipeline.rs`**

Implement GStreamer pipeline string builder for RTMP streaming.

- [ ] **Step 3: Implement Kotlin CameraX frame producer in `CameraCapturePlugin.kt`**

Capture frames from CameraX `ImageAnalysis` or `PreviewView` surface and push to Rust.

- [ ] **Step 4: Wire flutter_rust_bridge v2 in `bridge.rs`**

Expose `start_live`, `stop_live`, and frame push functions to Dart.

- [ ] **Step 5: Run M0 verification test (local RTMP loopback or test stream)**

Run integration smoke test on Android emulator / physical device.
Expected: Live stream active, A/V sync measured ≤ 50 ms drift, latency ≤ 3s.

- [ ] **Step 6: Commit**

```bash
git add openobs-mobile/android/app/src/main/kotlin/ openobs-mobile/rust/src/
git commit -m "feat(m0): implement camera capture, GStreamer hardware encoder, and RTMP sink"
```

---

### Task 2: M1 Output Ganda & Audio Mixer

**Files:**
- Create: `openobs-mobile/android/app/src/main/kotlin/com/openobs/mobile/AudioRecordPlugin.kt`
- Create: `openobs-mobile/rust/src/audio_mixer.rs`
- Modify: `openobs-mobile/rust/src/pipeline.rs`
- Test: `openobs-mobile/rust/tests/audio_mixer_test.rs`

**Interfaces:**
- Consumes: Camera/Mic raw streams from Kotlin
- Produces: `audiomixer` node in GStreamer pipeline, `tee` output to RTMP + MP4 file.

- [ ] **Step 1: Write unit test for audio mixer graph construction**

Test `rust/tests/audio_mixer_test.rs` verifying `audiomixer` links mic and optional background audio.

- [ ] **Step 2: Implement Android AudioRecord plugin in Kotlin**

Capture PCM 16kHz/44.1kHz audio and push to Rust `appsrc`.

- [ ] **Step 2b: Implement internal audio source (AudioPlaybackCapture)**

Android 10+: capture app/game audio via MediaProjection + AudioPlaybackCapture, consent per app (terpisah di Android 14), fallback jelas ke mic-only bila ditolak. Push ke `appsrc` mixer. Uji di device floor.

- [ ] **Step 3: Add `tee` and `mp4mux` for simultaneous MP4 recording**

Modify `pipeline.rs` to split encoded stream into RTMP sink and local file sink.

- [ ] **Step 4: Run audio mixer & dual output test**

Run tests and verify simultaneous stream + record on device.
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add openobs-mobile/android/app/src/main/kotlin/ openobs-mobile/rust/src/
git commit -m "feat(m1): add audio mixer, AudioRecord plugin, and simultaneous MP4 recording"
```

---

### Task 3: M2 Sources & Scene Compositor

**Files:**
- Create: `openobs-mobile/android/app/src/main/kotlin/com/openobs/mobile/ScreenCapturePlugin.kt`
- Create: `openobs-mobile/rust/src/compositor.rs`
- Modify: `openobs-mobile/rust/src/pipeline.rs`
- Test: `openobs-mobile/rust/tests/compositor_test.rs`

**Interfaces:**
- Consumes: Screen capture via MediaProjection (`ScreenCapturePlugin.kt`)
- Produces: Multi-source `compositor` pad management in Rust pipeline.

- [ ] **Step 1: Write compositor test verifying multi-pad layout**

Test `rust/tests/compositor_test.rs` verifying z-order and positioning of camera + screen layers.

- [ ] **Step 2: Implement MediaProjection screen capture in Kotlin**

Handle screen capture permission request, VirtualDisplay, and frame ingestion.

- [ ] **Step 3: Implement GStreamer compositor layer management in `compositor.rs`**

Dynamic addition/removal of video pads (Camera, Screen, Text overlay) to compositor.

- [ ] **Step 4: Run compositor integration test**

Expected: Screen capture + camera PIP rendered and streamed successfully.

- [ ] **Step 5: Commit**

```bash
git add openobs-mobile/android/app/src/main/kotlin/ openobs-mobile/rust/src/
git commit -m "feat(m2): add MediaProjection screen capture and GStreamer multi-source compositor"
```

---

### Task 4: M3 Flutter Studio UI & Preview

**Files:**
- Create: `openobs-mobile/lib/main.dart`
- Create: `openobs-mobile/lib/ui/studio_screen.dart`
- Create: `openobs-mobile/lib/ui/scene_editor.dart`
- Create: `openobs-mobile/lib/ui/audio_mixer_widget.dart`
- Test: `openobs-mobile/test/studio_ui_test.dart`

**Interfaces:**
- Consumes: Rust FFI bridge (`openobs_core`)
- Produces: Interactive Flutter studio UI with live preview texture, scene list, and audio sliders.

- [ ] **Step 1: Write widget test for studio screen layout and mixer sliders**

Test `openobs-mobile/test/studio_ui_test.dart`.

- [ ] **Step 2: Implement Flutter studio UI (`studio_screen.dart`, `scene_editor.dart`)**

Build preview widget (using GStreamer `appsink` texture stream), scene selector, and source layer list.

- [ ] **Step 3: Implement Audio Mixer widget (`audio_mixer_widget.dart`)**

Volume sliders communicating with Rust audio mixer pad volumes.

- [ ] **Step 4: Run widget tests**

Run: `flutter test openobs-mobile/test/studio_ui_test.dart`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add openobs-mobile/lib/
git commit -m "feat(m3): implement Flutter studio UI, preview texture, and audio mixer widgets"
```

---

### Task 5: M4 Scene Collection Persistence & Live Controls

**Files:**
- Create: `openobs-mobile/lib/models/scene_collection.dart`
- Create: `openobs-mobile/lib/services/storage_service.dart`
- Modify: `openobs-mobile/lib/ui/studio_screen.dart`
- Test: `openobs-mobile/test/scene_collection_test.dart`

**Interfaces:**
- Consumes: Scene configuration JSON
- Produces: Persistent scene collections loaded into Rust core on startup.

- [ ] **Step 1: Write test for JSON serialization and parsing of scene collections**

Test `openobs-mobile/test/scene_collection_test.dart`.

- [ ] **Step 2: Implement scene collection data models and local storage**

JSON schema for scenes, sources (camera, screen, text), transforms, and audio settings.

- [ ] **Step 3: Wire Start/Stop Live & Record buttons with Foreground Service notification**

Ensure Android foreground service keeps streaming alive when app goes to background.

- [ ] **Step 4: Run tests**

Run: `flutter test`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add openobs-mobile/lib/ openobs-mobile/test/
git commit -m "feat(m4): add scene collection JSON persistence and background foreground-service controls"
```

---

### Task 6: M5 Polish, QA Matrix & Release Build

**Files:**
- Create: `openobs-mobile/android/app/proguard-rules.pro`
- Create: `openobs-mobile/README.md`
- Modify: `openobs-mobile/android/app/build.gradle`

**Interfaces:**
- Consumes: Complete OpenOBS Mobile application
- Produces: Signed release APK/AAB with ProGuard rules and architecture documentation.

- [ ] **Step 1: Configure ProGuard rules and NDK release stripping for APK size reduction**

Update `build.gradle` and `proguard-rules.pro`.

- [ ] **Step 2: Build release APK and verify clean startup and pipeline linkage**

Run: `flutter build apk --release`
Expected: Successful build without missing FFI symbols or ProGuard stripping errors.

- [ ] **Step 3: Write user & developer documentation in `README.md`**

- [ ] **Step 4: Final commit**

```bash
git add openobs-mobile/android/ openobs-mobile/README.md
git commit -m "chore(m5): configure release build, ProGuard rules, and documentation"
```
