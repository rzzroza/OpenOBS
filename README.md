# OpenOBS Mobile

A professional, high-performance mobile live streaming and recording studio for Android built with Flutter and native Kotlin/PedroEncoder. **OpenOBS** bridges desktop-class streaming power (OBS Studio parity concepts) into a mobile-first environment.

---

## 📱 Professional UI & Architecture Highlights

- **Obsidian Dark Theme & Ergonomic Layout**: Clean, distraction-free interface designed for mobile creators, optimized for quick one-handed adjustments during live broadcasts.
- **Pro Audio & Video Controls**: 
  - Audio Bitrate configuration (`64`, `96`, `128`, `160`, `192 kbps`).
  - Native **Noise Suppressor** and **Acoustic Echo Canceler (AEC)**.
  - Configurable Framerate (`24`, `30`, `60 FPS`).
- **Background Foreground Service**: Keeps camera streaming and local recording active even when the app is minimized or the screen is locked.
- **Secure Keystore Stream Storage**: Stream URLs and private keys are encrypted using AES-GCM backed by the **Android Keystore**, protecting credentials against unauthorized access.
- **OBS-Style Adaptive Bitrate**: Automatically scales down bitrate on network instability and restores quality once the connection stabilizes.

---

## 📊 Keunggulan & Keterbatasan (Pros & Cons)

### Keunggulan (Pros)
1. **True Background Live Streaming**: Didukung oleh Android Foreground Service (`camera|microphone` & `mediaProjection`), siaran tetap berjalan mulus meskipun layar HP dikunci atau Anda membuka aplikasi lain.
2. **Keamanan Data (Secure Keystore)**: Tidak seperti aplikasi open-source lain yang menyimpan RTMP URL / Stream Key dalam file `SharedPreferences` plaintext, OpenOBS mengenkripsinya di level perangkat keras menggunakan **Android Keystore**.
3. **Kontrol Audio Pro**: Dukungan Noise Suppression & Echo Cancellation bawaan meminimalkan distorsi suara saat live di tempat bising.
4. **Zero-Cost Automated Build**: Dibangun di atas Flutter & CI/CD GitHub Actions untuk menghasilkan APK debug siap unduh secara otomatis di setiap rilis.

### Keterbatasan (Cons)
1. **Platform Eksklusif Android**: Saat ini arsitektur native encoder (PedroEncoder) berfokus penuh pada optimasi Android. Versi iOS belum didukung.
2. **Ketergantungan Hardware**: Fitur 60 FPS dan HEVC encoding sangat bergantung pada kapabilitas hardware encoder perangkat Anda (chipset Snapdragon/MediaTek modern sangat direkomendasikan).
3. **Manajemen Scene Lokal**: Scene disimpan secara lokal di perangkat; belum ada sinkronisasi cloud lintas perangkat (menjaga privasi penuh).

---

## 📸 Contoh Tampilan (UI Mockups)

```
+-----------------------------------+
+ [● LIVE] 00:12:45    2500 kbps    +
+ [ OBS Studio Preview & Camera ]   +
+                                   +
+  [ Mulai Siaran ]  [ Rekam MP4 ]  +
+-----------------------------------+
+ Audio: [ 128 kbps ] [ NS ] [ AEC] +
+ Video: [ 720p 30FPS ] [ HEVC: Off ] +
+ Scene: [ Utama ] [ Wawancara ]    +
+-----------------------------------+
```

---

## 🛠️ Cara Pakai & Instalasi (How to Use)

### 1. Mengunduh Aplikasi (APK)
Anda dapat mengunduh file APK debug terbaru secara langsung dari halaman **Releases** repository GitHub ini di bagian tag `latest-apk`.

### 2. Memulai Siaran (Live Streaming)
1. Buka aplikasi **OpenOBS**.
2. Masuk ke menu **Pengaturan** (ikon roda gigi/tab bawah).
3. Masukkan **URL RTMP / Stream Key** dari platform pilihan Anda (YouTube Live, TikTok Live, Twitch, dll.).
4. Pilih resolusi (720p / 1080p), FPS (30/60), dan bitrate audio sesuai kebutuhan.
5. Kembali ke layar utama dan ketuk **Mulai Siaran** (atau centang *Rekam MP4* untuk merekam secara lokal bersamaan).

### 3. Panduan Platform (YouTube & TikTok)
- **YouTube**: Salin *Stream URL* dan *Stream Key* dari YouTube Studio, gabungkan dengan format `rtmp://a.rtmp.youtube.com/live2/STREAM_KEY`.
- **TikTok**: Gunakan URL RTMP dan Server URL yang disediakan oleh TikTok Live Studio / Creator Center.

---

## 🚀 Panduan Developer & Build Mandiri

Jika Anda ingin merakit APK sendiri melalui mesin lokal atau CI:

```bash
# Clone repository
git clone https://github.com/rzzroza/OpenOBS.git
cd OpenOBS

# Install dependencies
flutter pub get

# Jalankan test suite
flutter test

# Build debug APK
flutter build apk --debug
```

---

## 📄 Lisensi
Distribusi terbuka di bawah lisensi MIT. Silakan kembangkan dan modifikasi sesuai kebutuhan penyiaran Anda.
