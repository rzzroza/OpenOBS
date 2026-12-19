# M0 Spike Setup — OpenOBS Mobile

Panduan menjalankan gate M0 di mesin dev + device fisik: kamera → H.264 hardware →
RTMP live, lalu ukur tiga angka gate. **M0 harus lolos sebelum M1 dikerjakan.**

Gate (dari design doc):
- Drift A/V ≤ 50 ms selama live 10 menit
- Glass-to-glass latency ≤ 3 detik di Wi-Fi 5 GHz
- 720p30 tanpa dropped frame berarti di device floor (Android 10+, arm64, 4 GB, mid-range 2021)

## 1. Prasyarat mesin

- Flutter SDK (stable, x64): https://docs.flutter.dev/get-started/install
- Android SDK: cmdline-tools, platform-tools, `platforms;android-34`, `build-tools;34.0.0`, `ndk;27.0.12077973`
- Rust: `rustup target add aarch64-linux-android`
- `cargo install cargo-ndk flutter_rust_bridge_codegen`
- GStreamer Android prebuilt (arm64): unduh dari https://gstreamer.freedesktop.org/download/ (Android, arm64), taruh `.so` di `android/app/src/main/jniLibs/arm64-v8a/` dan header untuk build Rust.

Plugin GStreamer yang wajib ada di bundle: `coreelements`, `app`, `videoconvertscale`, `compositor`, `audiomixer`, `audioconvert`, `audioresample`, `androidmedia`, `opensles`, `h264parse`, `flvmux`, `mp4mux`, `rtmp2`, `videoparsersbad` (opsional), `playback` (untuk preview appsink).

## 2. Verifikasi toolchain

```bash
flutter doctor -v
adb devices            # device fisik harus muncul, authorize RSA key
rustup target list --installed | grep android
gst-inspect-1.0 --version  # di mesin, bukan device
```

Expected: `flutter doctor` Android toolchain OK; device terlihat; target android terpasang.

## 3. Build & jalankan spike

```bash
flutter pub get
cargo ndk -t arm64-v8a build --release
flutter run -d <device-id>
```

Buka app → izin kamera + mikrofon → masukkan URL RTMP + stream key → Start.

Endpoint RTMP untuk tes lokal (tanpa upload): jalankan MediaMTX di laptop:
`mediamtx` lalu URL `rtmp://<ip-laptop>:1935/live` dan key apa saja.
Atau unlisted YouTube stream dari YouTube Studio (ingest URL + key).

## 4. Ukur gate

**A/V drift (≤ 50 ms / 10 menit)**
1. App M0 butuh test mode: layar gelap + 1 frame putih besar bersamaan dengan beep pendek, tiap detik.
2. Live 10 menit dengan test mode, rekam stream di endpoint: `ffmpeg -i rtmp://<host>/live/<key> -c copy test.flv`
3. Jalankan: `scripts/av-drift.sh test.flv 50` → exit 0 = lolos gate, 1 = gagal, 2 = tidak terukur.
4. Drift = offset pasangan beep/flash terakhir − pertama. Expected: ≤ 50 ms.
   Self-check skrip: `scripts/av-drift-selftest.sh`.

**Glass-to-glass latency (≤ 3 s)**
1. Kamera merekam layar monitor yang menampilkan stream (loop) + stopwatch HP yang sama terlihat di frame.
2. Screenshot satu frame: selisih waktu HP vs waktu stream yang tampil = latency.
3. Ulangi 5×, ambil median di Wi-Fi 5 GHz. Expected: ≤ 3 s.

**720p30 stabil (10 menit)**
1. Live 720p30 selama 10 menit, catat dropped frames dari stats pipeline (probe di appsink / notifikasi stats).
2. Expected: dropped frame < 1% dan tidak menumpuk.

## 5. Catat hasil

Isi tabel ini dan lampirkan ke `progress.md` ledger:

| Gate | Target | Hasil | Lolos |
|---|---|---|---|
| Drift A/V 10 menit | ≤ 50 ms | | |
| Latency median | ≤ 3 s | | |
| Dropped frame 720p30 | < 1% / 10 menit | | |
| Device floor | Android 10+, arm64, 4 GB | | |

Jika ada gate gagal: **stop**, catat device & penyebab, dan tinjau ulang arsitektur sebelum lanjut (sesuai design doc).
