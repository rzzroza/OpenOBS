# Panduan Penggunaan & Setup Open OBS Mobile

Dokumen ini mencakup panduan konfigurasi RTMP serta penggunaan fitur-fitur baru di Open OBS Mobile (Filter, Scene, Hotkey, Rekaman & Pause, Tema & Aksesibilitas, serta Stats Dock).

---

## 1. Panduan RTMP URL

RTMP URL = alamat server + stream key, digabung jadi satu:
```
<server url>/<stream key>
```

### YouTube
1. Buka YouTube Studio → **Create** → **Go Live**.
2. Pilih mode **Stream** (bukan webcam).
3. Salin **Stream URL** dan **Stream key**.
4. Gabungkan: `rtmp://a.rtmp.youtube.com/live2/<stream-key>`.
5. Tempel di kolom RTMP URL app, tekan **Start**.
6. Tips: Set visibilitas video ke **unlisted/private** saat melakukan uji coba.

### TikTok
1. Butuh akses LIVE (menu Live di app TikTok atau TikTok LIVE Studio).
2. Mulai sesi live, salin **Server URL** dan **Stream key**.
3. Gabungkan keduanya menjadi satu URL RTMP.
4. Tempel di app, tekan **Start**.

### Tes Lokal (MediaMTX)
Aman untuk pengujian tanpa publik:
```bash
mediamtx
# Di app gunakan: rtmp://<ip-laptop>:1935/live/test
ffplay rtmp://<ip-laptop>:1935/live/test   # Tonton hasil siaran
```
*Catatan: HP dan laptop harus berada dalam satu jaringan Wi-Fi.*

---

## 2. Fitur-Fitur Utama & Cara Penggunaan

### A. Filter Video & Chroma Key
- **Aktivasi**: Filter video memerlukan sesi live atau rekaman yang sedang aktif.
- **Tambah Filter**: Buka kartu **Overlay & Filter**, lalu pilih filter dari tombol *Tambah Filter* (tersedia Sepia, Grayscale, Cartoon, Blur, Kecerahan, Kontras, dll.).
- **Chroma Key**: Gunakan tombol *Chroma Key* untuk memilih latar belakang warna hijau (green screen) dan sesuaikan slider sensitivitasnya.

### B. Scene / Preset Manager
- Atur tata letak, filter, overlay, dan volume sesuai kebutuhan.
- Tekan **Simpan Scene** pada baris scene untuk merekamnya sebagai preset.
- Ketuk chip scene untuk menerapkannya secara instan tanpa memutus siaran.
- Tekan lama (long-press) pada chip scene untuk mengubah nama atau menghapus scene.

### C. Kontrol Rekaman & Format
- Aktifkan **Simpan Rekaman ke File** di kartu **Output**.
- Pilih format wadah perekaman: **MP4**, **WebM**, **FLV**, atau **TS**.
- Saat merekam, tombol **Pause** / **Resume** tersedia di panel kontrol utama untuk menjeda atau melanjutkan rekaman tanpa menghentikan siaran.
- Kelola hasil rekaman melalui tombol *Rekaman* (buka, rename, share, hapus).

### D. Hotkey / Shortcut Hardware
- Jika menggunakan keyboard eksternal (Bluetooth/OTG), aktifkan **Aktifkan Hotkey** di Pengaturan:
  - `Space`: Mulai / Stop siaran atau rekaman
  - `M`: Mute / Unmute mikrofon
  - `R`: Mulai / Pause rekaman
  - `F`: Flip kamera
  - `1 - 9`: Terapkan scene 1 sampai 9

### E. Mixer Audio & Stats Dock
- **Mixer Audio**: Perhatikan meter VU berbasis dBFS (-60 hingga 0 dB) dengan peak hold. Gunakan tombol mute mikrofon atau slider volume.
- **Stats Dock**: Saat siaran aktif, kartu **Statistik** menampilkan durasi sesi, bitrate aktual, FPS, dropped frames, level audio dB, serta durasi dan ukuran file rekaman.

### F. Tema & Aksesibilitas
- Pilih **Mode Tema** (Gelap, Terang, Sistem) dan **Warna Aksen** (Merah, Biru, Hijau, Ungu, Oranye) di bagian Aksesibilitas.
- Aktifkan **Mode Buta Warna** untuk mengubah warna status hijau/merah menjadi biru/oranye kontras tinggi.
- Sesuaikan **Skala Teks** (0.9x - 1.3x) sesuai kenyamanan membaca.

---

## Keamanan
Stream key bersifat rahasia seperti password. Jangan bagikan kepada orang lain dan lakukan reset pada platform streaming jika kunci siaran Anda bocor.
