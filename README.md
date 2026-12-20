# Open OBS Mobile

Open OBS Mobile adalah studio live streaming dan perekaman seluler open-source yang dirancang untuk membawa pengalaman dan kemudahan OBS Studio ke perangkat Android (didukung Flutter + RootEncoder).

## Fitur Utama

- **Streaming Fleksibel**: Mendukung RTMP, RTMPS, SRT, RTSP, dan UDP ke YouTube, TikTok, MediaMTX, dan server kustom.
- **Dual Capture Modes**: Siaran langsung atau rekam menggunakan kamera (depan/belakang, flip, mirror preview) atau tangkapan layar perangkat (Screen Capture) dengan audio internal (Android 10+).
- **Video Filter & Chroma Key**: Lebih dari 12 filter efek real-time (Sepia, Grayscale, Cartoon, Blur, Kecerahan, Kontras, dll.) dan dukungan Chroma Key (Green Screen) berbasis OpenGL ES.
- **Manajemen Rekaman Lengkap**: Perekaman paralel ke file lokal dengan pilihan format (`mp4`, `webm`, `flv`, `ts`), tombol Pause/Resume, rename, share, play, dan hapus klip.
- **Dynamic / Adaptive Bitrate**: Penyesuaian bitrate otomatis on-the-fly saat koneksi tidak stabil, dengan auto-reconnect (3x percobaan).
- **Scene / Preset Manager**: Simpan konfigurasi scene (url, filter, overlay, orientasi, audio) dan terapkan secara instan tanpa memutus siaran.
- **Hotkey & Shortcut Hardware**: Shortcut keyboard (Space = Mulai/Stop, M = Mute, R = Rekam, F = Flip, 1-9 = Scene N).
- **Mixer Audio Lanjutan**: Meter VU dBFS (-60 hingga 0 dB), peak hold, tombol mute mikrofon khusus, dan kontrol volume presisi.
- **Tema & Aksesibilitas**: Pilihan tema Gelap/Terang/Sistem, 5 warna aksen (Merah, Biru, Hijau, Ungu, Oranye), mode buta warna kontras tinggi, dan skala teks dapat disesuaikan.
- **Stats Dock & Pengaturan Terstruktur**: Kartu statistik real-time (durasi, bitrate aktual, FPS, dropped frames, level audio) dan pengaturan bergaya OBS yang dikelompokkan rapi.

---

## Matriks Fitur: OBS Studio vs Open OBS Mobile

| Area Fitur OBS Studio | Status Open OBS Mobile | Alasan / Catatan Arsitektur |
| --- | --- | --- |
| Video Capture / Camera / Screen | **Didukung** | CameraX (kamera depan/belakang, flip, mirror) & MediaProjection (screen capture) |
| Streaming RTMP / RTMPS / SRT / RTSP / UDP | **Didukung** | RootEncoder RTMP/SRT/RTSP/Generic sinks |
| Rekaman Lokal (MP4/WebM/FLV/TS) + Pause | **Didukung** | AndroidMuxerRecordController / WebM / FLV / TS, pause/resume |
| Filter Video (Color Correction, Blur, Chroma Key) | **Didukung** | OpenGL ES fragment shaders (`stream.getGlInterface()`) |
| Scene Manager (Preset & Multi-config) | **Sebagian** | Single video source pipeline; scene menyimpan preset konfig & filter |
| Audio Mixer (dB VU, Peak, Mute, Volume) | **Didukung** | RMS audio meter dengan konversi linear ke dBFS |
| Adaptive Bitrate & Auto-Reconnect | **Didukung** | Penyesuaian bitrate on-the-fly (`setVideoBitrateOnFly`) |
| Hotkeys / Keyboard Shortcuts | **Didukung** | Flutter `Focus` & `KeyEventHandler` |
| Themes & Accessibility | **Didukung** | Material 3 custom seed, color-blind mode, text scale |
| **Studio Mode / Multiview / Projector** | **Tidak Didukung** | Arsitektur single preview mobile, tidak ada multi-canvas desktop |
| **Virtual Camera** | **Tidak Didukung** | Batasan OS Android (memerlukan driver kernel V4L2/UVC host) |
| **Replay Buffer** | **Tidak Didukung** | Memerlukan ring buffer video memori persisten di luar scope mobile ringan |
| **Browser Source (CEF / HTML)** | **Tidak Didukung** | Memerlukan Chromium Embedded Framework (terlalu besar untuk APK mobile) |
| **Plugin & Script System (Lua / Python)** | **Tidak Didukung** | Runtime plugin desktop (libobs DLL/SO) tidak didukung di Android |
| **NDI Streaming** | **Tidak Didukung** | Tidak ada library NDI SDK stabil untuk arm64 Android dalam batasan ini |
| **WebSocket API / Remote Control** | **Tidak Didukung** | Belum diimplementasikan untuk remote control OBS desktop |
| **Multi-source Compositor / Scene Transitions** | **Tidak Didukung** | RootEncoder hanya satu video source aktif (kamera atau layar) + overlay/filter stack |
| **Multi-destination Simulcast** | **Tidak Didukung** | Memerlukan multi-instance encoder / server splitter tambahan |
| **Professional Audio Filters (Noise Gate, VST)** | **Tidak Didukung** | Belum ada plugin DSP VST desktop; baru DSP bawaan dasar (echo/noise suppressor) *(pending M1/M2)* |

> Catatan verifikasi: fitur native diverifikasi lewat inspeksi AAR RootEncoder 2.8.2 dan kompilasi CI. Belum diuji di HP/emulator fisik di lingkungan pengembangan ini.

---

## Panduan Singkat Penggunaan

1. **Destinasi RTMP**: Masukkan URL server dan stream key Anda di bagian **Output**, atau gunakan tombol preset (YouTube, TikTok, MediaMTX).
2. **Kamera & Layar**: Pilih apakah ingin menggunakan kamera perangkat atau mengaktifkan **Rekam Layar (Screen Capture)** di pengaturan **Video**.
3. **Filter Video**: Saat siaran atau rekaman berjalan, buka bagian **Overlay & Filter** untuk menambahkan efek visual (Sepia, Kartun, Blur, dll.) atau Chroma Key.
4. **Scene**: Atur konfigurasi siaran Anda, lalu tekan **Simpan Scene** untuk merekamnya sebagai preset yang dapat dipanggil kapan saja.
5. **Rekaman**: Aktifkan **Simpan Rekaman ke File** dan pilih format (`mp4`, `webm`, `flv`, `ts`). Gunakan tombol **Pause/Resume** saat merekam.
6. **Statistik**: Pantau FPS, bitrate, dropped frames, dan level audio secara real-time melalui kartu **Statistik** saat siaran aktif.
