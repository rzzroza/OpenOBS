# OpenOBS Mobile — Design

Tanggal: 2026-12-19
Status: draft, menunggu approval

## Intent & Why

OBS Studio tidak pernah hadir resmi di Android. OpenOBS Mobile menghadirkan studio
live streaming di HP: multi-scene, multi-source, audio mixer, transisi, stream RTMP
dan rekam MP4 sekaligus.

Pemakai: kreator yang live dari HP, guru yang merekam materi, gamer yang capture
layar HP + kamera + komentar.

## Goals

- Stream RTMP ke YouTube/TikTok dengan kamera depan/belakang + mic + overlay.
- Rekam layar + kamera + komentar ke MP4.
- Studio penuh: scene, sources, mixer audio, transisi, stream dan rekam bersamaan.
- Android lebih dulu; arsitektur core tetap portabel agar iOS menyusul.
- UI mulus (Flutter) dengan core pipeline di Rust.

## Non-Goals (v1)

- iOS.
- Kompatibilitas plugin/source OBS desktop (ekosistem libobs).
- Remote control OBS desktop.
- NDI, virtual camera, output 4K60.
- Multi-camera input lebih dari 1 kamera + 1 layar.

## Anti-Goals (gagal walau teknis jalan)

- Aplikasi yang hanya bisa live di device flagship.
- Latensi/drift audio-video yang bikin live tidak bisa dipakai.
- UI studio yang bikin scene setup lebih lama dari live-nya.

## Constraints

- Android minSdk 26, target SDK terbaru (foreground service type `mediaProjection`,
  `camera`, `microphone`; notifikasi persist saat live).
- **Device floor**: Android 10 (API 29), arm64, 4 GB RAM, mid-range 2021
  (contoh Snapdragon 695 / Helio G88 ke atas). 720p30 wajib di floor; 1080p30
  target mid; 1080p60 stretch flagship.
- **Internal audio** (AudioPlaybackCapture, Android 10+): source v1 dengan
  consent per app (Android 14 minta consent terpisah); banyak game/app menolak,
  jadi ada fallback jelas. Feasibility-nya dibuktikan di M0/M1, bukan M3.
- MediaProjection wajib user-consent per sesi + foreground service.
- Hardware encoder bervariasi per device → wajib capability detection + fallback.
- GStreamer Android resmi (LGPL) di-link dinamis; plugin non-perlu di-strip (ukuran APK).
- flutter_rust_bridge versi di-pin.
- Budget output: 720p30 / 1080p30 / 1080p60, H.264 video + AAC audio.

## Approaches yang Dipertimbangkan

**A. Port libobs ke Android.** Studio OBS asli. Ditolak: OBS tidak pernah dirilis
untuk Android; port renderer + plugin system = proyek bertahun-tahun.

**B. Core native Kotlin (CameraX + MediaProjection + FFmpeg).** Realistis, cepat.
Ditolak saat pemilihan: pipeline compose/encode/mux manual di FFmpeg lebih rapuh
untuk scene graph + mixer + transisi dibanding graph engine yang sudah ada.

**C. Core Rust + GStreamer, UI Flutter, bridge flutter_rust_bridge. DIPILIH.**
- GStreamer = graph engine matang: `compositor`, `audiomixer`, `tee`, `rtmp2sink`,
  `mp4mux`, `androidmedia` (hardware encode/decode), `ahcsrc` (kamera), `opensles` (audio).
- Rust = ownership jelas untuk state pipeline, error handling FFI, dan cross-platform
  ke iOS nanti.
- Flutter = UI studio cepat dibangun.
- Trade-off: toolchain GStreamer Android + FFI lebih berat; dimitigasi lewat prebuilt
  binaries dan spike awal.

## Arsitektur

```
┌─────────────── Flutter UI (Dart) ────────────────┐
│ Scene editor · Mixer · Overlay editor · Settings │
│ Preview & stats · Persistence config JSON         │
└───────────────────────┬──────────────────────────┘
                        │ flutter_rust_bridge (v2)
┌───────────────────────▼──────────────────────────┐
│  Rust core (crate `openobs_core`)                 │
│  Scene graph model · Pipeline builder            │
│  GStreamer pipeline runtime · Mixer state         │
│  Output: RTMP sink + MP4 mux (tee)                │
└───────────────────────┬──────────────────────────┘
                        │ appsrc / appsink
┌───────────────────────▼──────────────────────────┐
│  Kotlin capture layer (plugin Android)            │
│  CameraX (kamera depan/belakang)                  │
│  MediaProjection (layar) · AudioRecord (mic)      │
│  Foreground service · Permission flow            │
└──────────────────────────────────────────────────┘
```

### Keputusan Per Bagian (call saya, bisa dikoreksi)

- **Capture di Kotlin, bukan GStreamer.** CameraX + MediaProjection + AudioRecord
  memberi kontrol device & permission yang natural; frame dikirim ke Rust via
  `appsrc`. GStreamer `ahcsrc` cadangan bila lebih ringan di device tertentu.
- **Runtime pipeline di Rust.** Satu `Pipeline` GStreamer per sesi live/rekam.
  Scene = `compositor` dengan pad per source; audio = `audiomixer` dengan `volume`
  per channel; output = `tee` ke `flvmux!rtmp2sink` dan `mp4mux!filesink`.
- **Overlay v1 = textoverlay GStreamer** (nama, judul). v2 = PNG transparan
  dirender Flutter → `appsrc` di layer atas. Rich overlay editor masuk v2.
- **Transisi v1 = cut + crossfade** (animasi alpha pad compositor). Wipe/slide v2.
- **Persistence di Flutter**: scene collection sebagai JSON (sources, transform,
  filter, setting output). Rust memegang state runtime saja; JSON dikirim saat load.
- **Preview**: `appsink` dari pipeline → texture Flutter (`texture` widget).
  Preview turun FPS, bukan frame yang dikirim ke output.
- **Error boundary FFI**: semua entry point Rust `catch_unwind`; error dikirim ke
  Dart sebagai result type, bukan panic.
- **Satu encoder, tee setelah encode (v1)**: MP4 hasil rekam = kualitas stream.
  Setting rekam independen ditunda ke v2 karena banyak hardware encoder Android
  tidak bisa dua sesi encode bersamaan (`tee` sebelum encoder = risiko device).
- **Kanvas tetap per scene collection**: 9:16 (portrait, default TikTok/Shorts)
  atau 16:9 (landscape, YouTube), dipilih saat koleksi dibuat. Rotasi device
  tidak mengubah kanvas; metadata rotasi kamera dinormalisasi ke kanvas.
  Rotasi mid-stream = non-goal v1.
- **RTMP entry manual (v1)**: user paste URL ingest + stream key. Integrasi
  OAuth YouTube/TikTok go-live = v2 (menambah app review, token storage, alur
  go-live API; scope berminggu-minggu).
- **Gate M0 numerik**: lolos jika (a) drift A/V ≤ 50 ms selama live 10 menit,
  (b) glass-to-glass latency ≤ 3 detik di Wi-Fi 5 GHz, (c) 720p30 tanpa dropped
  frame berarti di device floor. Gagal salah satu → arsitektur ditinjau ulang.

## Risiko & Antisipasi (jalur C dan umum)

| # | Risiko | Dampak | Antisipasi |
|---|--------|--------|------------|
| 1 | Toolchain GStreamer Android rumit | Blocker awal | Pakai prebuilt GStreamer Android resmi; spike M0 membuktikannya dulu |
| 2 | Hardware encoder beda per device / ada yang rusak | Stream gagal/artefak | Capability probe, fallback software encoder (OpenH264/x264), daftar device teruji |
| 3 | MediaProjection + foreground service ditolak OS | Rekam layar mati | Service type `mediaProjection`, consent per sesi, desain permission UX sejak M0 |
| 4 | flutter_rust_bridge churn versi | Build rusak | Pin versi; API bridge kecil (≤ ~15 fungsi); codegen masuk CI |
| 5 | Panic Rust menembus FFI | App crash | `catch_unwind` di semua entry; test FFI |
| 6 | Latensi / drift A/V | Live tidak layak | Timestamp dari source, `queue` tuning, ukur A/V sync di M0 |
| 7 | Kamera via appsrc terlalu berat di HP murah | Drop frame | Buffer pooling, format YUV/NV12 langsung, uji di device low-end |
| 8 | Ukuran APK besar (GStreamer + Rust) | Adopsi turun | Strip plugin tak terpakai, `--release` LTO, split ABI |
| 9 | Lisensi (GStreamer LGPL, encoder GPL) | Legal | Link dinamis LGPL, hindari x264 GPL kecuali opt-in, notice file |
| 10 | Background streaming dibunuh OS | Live terputus | Foreground service + wake lock + notifikasi kontrol |
| 11 | State scene kompleks bikin UI lambat | UX buruk | State Flutter terpisah dari pipeline; throttle preview stats |

## Milestones

- **M0 Spike (buktikan dulu, 1–2 minggu):** kamera → H.264 hardware → RTMP live ke
  YouTube dari Rust core di device fisik. Termasuk: bridge jalan, permission flow,
  foreground service, ukur latensi & A/V sync. **Gate: jika M0 gagal, arsitektur
  ditinjau ulang sebelum lanjut.**
- **M1 Output ganda:** rekam MP4 + stream RTMP bersamaan, mixer audio, mic + kamera.
- **M2 Sumber & scene:** kamera depan/belakang, screen capture, text overlay, image
  source, compositor multi-layer, cut/crossfade.
- **M3 UI studio Flutter:** scene list, source editor (transform, layer), mixer,
  preview texture, stats (fps, bitrate, dropped frames).
- **M4 Studio lengkap:** scene collection persistence, setting output (bitrate,
  resolusi, encoder), transisi, kontrol live (mulai/stop, notifikasi).
- **M5 Polish & rilis:** device matrix QA, crash-free, Play Store internal testing,
  dokumentasi.

Setiap milestone punya satu runnable check (test Rust pipeline builder / widget
golden / script device smoke) dan demo manual di device.

## Testing Strategy

- Rust: unit test untuk scene graph → graph description (tanpa GStreamer runtime),
  `gst-validate` opsional untuk pipeline.
- Bridge: test error path (hasil error, bukan panic).
- Flutter: widget test editor scene & mixer; golden test layout utama.
- Device: smoke script manual per milestone (live 10 menit, rekam 10 menit,
  sembunyikan layar saat rekam).

## Yang Diserahkan ke Builder

- Struktur folder proyek & nama paket Android.
- Detail widget UI (tata letak editor, ikon).
- Pilihan plugin GStreamer spesifik per source.
- Format JSON scene collection.
- CI detail.
