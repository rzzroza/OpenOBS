# PHASE 1 — Evaluasi Encoder, Output Management, API Kebutuhan

Date: 2026-12-21
Status: evaluation only. No code changes.

## 1. Encoder existing

- Engine video: AndroidMediaStream/encoder berasal dari `com.pedro.common` (GenericStream). Codec: H.264 default, H.265 bila `hevc` = true (`s.setVideoCodec(VideoCodec.H265)`). Resolution preset: 854x480 / 1280x720 / 1920x1080, fps dari setting.
- Audio: RmsAudioSource (VU/level event ke Flutter), optional internal audio, AEC/NS via `prepareAudio` flags (setelah filter mic diterapkan).
- Adaptive bitrate: flag `setAdaptiveBitrate` memicu adaptive reset + adjuster di engine (runtime state `adaptiveBitrate`, lock `adaptiveLock`).
- Encoding hardware/software ditentukan oleh engine internal (`prepared` gate: bila `prepareVideo`/`prepareAudio` gagal → `PREPARE_FAILED`).

## 2. Output management

- Saat ini output = 1 stream RTMP/SRT/rtsp/udp (satu URL dari settings/stream key). Tidak ada multi-destination di engine.
- `start()` menolak URL gres di luar whitelist (`rtmp://`, `rtmps://`, `srt://`, `rtsp://`, `udp://`) → jadi SRT bisa dipakai langsung dari Android bila plugin mendukung.

## 3. Keputusan arsitektur (Phase 1)

- **Pilihan**: external relay server (datarhei Restreamer/Core) — Android kirim 1 stream; server fan-out ke platform. Kontrasisi kecil untuk Kotlin, konsisten dengan arsitektur existing, fallback langsung RTMP tetap bekerja.
- **Multi-output lokal (multi RTMP dari Android) ditunda**: perlu multi-client RTMP di Kotlin + risiko resource/CPU tinggi.
- **Protokol SRT/HLS/WHIP/WebRTC**: SRT boleh dipakai sebagai output via relay; WHIP/WebRTC ditunda (tanpa backend).
- **API server**: Core memakai kredensial server (username/password), client Go/Python tersedia; OpenOBS harus menyimpan kredensial via secure storage (keamanan) dan tetap berfungsi tanpa server.

## 4. Kebutuhan UI backend (tanpa mock)

- Destinations (jika nanti diimplementasikan): perlu method channel baru di Kotlin untuk connect/status per destination — untuk sekarang ditunda karena memerlukan perubahan Kotlin.
- Tampilan konektivitas/bitrate per destination: hanya boleh dari status event yang sudah ada (`connected`/`disconnected`, `stats:`, `bitrate:`); tidak boleh dummy.

## 5. Risiko

- Perubahan Kotlin di luar scope Phase 1 (multi-destination bridge) — ditunda sampai desain dipersetujui.
- Adaptive bitrate reset harus tidak menghentikan stream.
