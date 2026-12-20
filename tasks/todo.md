# Todo

## Selesai — OBS-parity Open OBS Mobile
- [x] Filter video berlapis (12 efek) + Chroma Key, dikelola dari UI
- [x] Kontrol rekaman lengkap: pause/resume, format MP4/WebM/FLV/TS, rename, kelola klip
- [x] Bitrate adaptif + auto-reconnect
- [x] Scene/preset manager (chips, simpan/rename/hapus/terapkan, persist JSON)
- [x] Hotkey keyboard: Space, M, R, F, 1-9
- [x] Mixer audio dBFS + peak hold + mute mic + VU meter
- [x] Tema (Gelap/Terang/Sistem), aksen, mode buta warna, skala teks
- [x] Pengaturan bergaya OBS + stats dock (durasi, bitrate, FPS, dropped, dB, rekaman)
- [x] README + matriks fitur + panduan pengguna
- [x] Mockup UI 1080x2340 (SVG + PNG) diperbarui

## Batasan Arsitektur (tidak didukung sekarang)
- [ ] Studio mode / multiview / projector, virtual camera, replay buffer
- [ ] Browser source, plugin/script system, NDI, WebSocket API
- [ ] Multi-source compositor + transisi, simulcast multi-destinasi
- [ ] Filter audio profesional (noise gate, compressor, VST) — menunggu M1

## Berikutnya
- [ ] Uji di perangkat fisik / build APK via CI (belum ada HP/emulator di lingkungan ini)
- [ ] Push branch `openobs-mobile-plan` (menunggu persetujuan user)
