# Plan OBS-Parity: Open OBS Mobile (5 jam, eksekusi otonom)

Tujuan: mendekatkan Open OBS ke OBS Studio untuk fitur yang benar-benar bisa
dijalankan di arsitektur sekarang (Flutter + RootEncoder 2.8.2), dengan bukti
verifikasi, bukan janji. Paritas penuh OBS desktop (Qt/libobs, plugin, studio
mode multi-preview, virtual camera, browser source, scripting) tidak mungkin
dalam 5 jam dan dicatat sebagai batasan.

## Global Constraints
- Jangan push/PR tanpa persetujuan user. Commit lokal boleh (ledger SDD butuh).
- Tanpa dependency baru. Tanpa perubahan package name.
- Semua teks UI berbahasa Indonesia.
- API method channel lama tetap kompatibel.
- Verifikasi wajib: `flutter analyze` bersih dan `flutter test` hijau.
  Flutter 3.50.3 ada di `/tmp/opencode/flutter` (setelah download selesai).
- Native: sebelum memakai class/method RootEncoder, cek AAR di
  `/tmp/opencode/rootenc` (`javap -classpath ...`). Jangan menebak API.
- Tidak ada HP/emulator: fitur native diverifikasi lewat kompilasi CI nanti +
  inspeksi AAR; jangan mengklaim sudah jalan di perangkat.
- Pertahankan pola widget test viewport 400x4000 dan radius `_rCard = 16`,
  `_rCtl = 12`.
- Setiap task diakhiri commit lokal di branch `openobs-mobile-plan`.

## Bukti Kapabilitas (hasil inspeksi AAR 2.8.2)
- `stream.getGlInterface()`: `addFilter/removeFilter/setFilter/clearFilters`.
- Filter tersedia: Chroma, Image, Text, Brightness, Contrast, Saturation,
  Exposure, Gamma, Sepia, GreyScale, Negative, Cartoon, Pixelated, Blur,
  Sharpness, Duotone, HalftoneLines, Rainbow, Snow, Noise, EdgeDetection,
  AnalogTV, Glitch, Fire, Money, Zebra, Ripple, Swirl, Rotation, Crop, Circle,
  BasicDeformation, Beauty, EarlyBird, Lamoish, Image70s, ChromaticAberration,
  Black, Polygonization (dan lainnya).
- `stream.pauseRecord()`, `stream.resumeRecord()`, `stream.setRecordController(...)`.
- Muxer rekaman: `AndroidMuxerRecordController` (MP4), `AndroidMuxerWebmRecordController`,
  `FlvMuxerRecordController`, `Mpeg2TsMuxerRecordController`.
- `stream.setVideoBitrateOnFly(int)`, `stream.changeAudioSource(AudioSource)`.

---

## Task 1: Filter Stack Video (native + Dart + UI)
Konteks: OBS punya panel Filters berlapis. Sekarang plugin hanya punya
chroma/logo/teks yang dibangun ulang di `applyOverlay()`.

Files: `packages/openobs_stream/android/src/main/kotlin/com/openobs/stream/OpenObsStreamPlugin.kt`,
`packages/openobs_stream/lib/openobs_stream.dart`, `lib/main.dart`,
`test/widget_test.dart`.

Requirements:
- Generalisasi rantai filter: urutan tetap efek -> chroma -> logo -> teks.
  Overlay rebuild tidak boleh menghapus filter efek.
- Method channel baru: `addVideoFilter` (arg `name`), `removeVideoFilter`
  (arg `name`), `clearVideoFilters`, `listVideoFilters` (mengembalikan nama aktif).
- Minimal 12 filter efek yang aman: brightness, contrast, saturation,
  exposure, gamma, sepia, grayscale, negative, cartoon, pixelated, blur,
  sharpness. Cek setter tiap class di AAR sebelum memakai parameter.
- UI kartu "Filter Video": chips filter aktif (bisa dihapus), tombol tambah
  dari daftar, tombol hapus semua. Hanya tampil/aktif saat ada stream.
- Test widget: buka Pengaturan, pastikan kartu filter ada; mock method channel
  untuk menambah/menghapus filter dan verifikasi panggilan.

Verifikasi: `flutter analyze`, `flutter test`, cek AAR untuk setiap class.

## Task 2: Kontrol Rekaman Lengkap (pause/resume, format, rename)
Konteks: OBS mendukung pause rekaman, format file, dan pengelolaan klip.

Files: plugin Kotlin, `openobs_stream.dart`, `lib/main.dart`, `test/widget_test.dart`.

Requirements:
- Native: `pauseRecording`, `resumeRecording` (pakai `stream.pauseRecord()/resumeRecord()`).
- Native: `setRecordingFormat` (`mp4` default, `webm`, `flv`, `ts`). Saat
  `startRecord`, pilih `RecordController` sesuai format via `setRecordController`.
  Ekstensi file mengikuti format.
- Native: `renameRecording` (arg `path`, `newName`) hanya untuk file .mp4/.webm/.flv/.ts
  di folder rekaman aplikasi; sanitasi nama; tetap di folder yang sama.
- Dart API + UI: tombol pause/resume saat merekam; dropdown format di
  Pengaturan; menu rename (dialog) di bottom sheet rekaman.
- `listRecordings` tetap mengembalikan `path/name/size/modified`.
- Test widget: mock channel, verifikasi tombol pause/resume dan rename.

Verifikasi: `flutter analyze`, `flutter test`, AAR untuk signature RecordController.

## Task 3: Dynamic/Adaptive Bitrate
Konteks: OBS punya Dynamic Bitrate untuk koneksi tidak stabil.

Files: plugin Kotlin, `openobs_stream.dart`, `lib/main.dart`, `test/widget_test.dart`.

Requirements:
- Native: flag `adaptiveBitrate` (default false) via `setAdaptiveBitrate`.
- Saat aktif: jika `onConnectionFailed`/`onDisconnect`/dropped tinggi,
  turunkan bitrate 20% (floor 300 kbps) dengan `setVideoBitrateOnFly`.
  Setelah 30 detik stabil, naikkan bertahap maksimal ke bitrate awal.
  Thread-safe; hentikan saat stop.
- Notifikasi status `bitrate` tetap mengalir agar UI menampilkan nilai saat ini.
- UI: switch "Bitrate Adaptif" di kartu Output, simpan di SharedPreferences.
- Test widget: switch tersimpan dan memanggil channel.

Verifikasi: `flutter analyze`, `flutter test`, cek AAR `setVideoBitrateOnFly`.

## Task 4: Scene/Preset Manager
Konteks: OBS punya Scenes. Arsitektur satu video source, jadi scene diterapkan
sebagai preset konfigurasi tanpa memutus stream.

Files: `lib/main.dart`, `test/widget_test.dart` (+ file baru `lib/scene_store.dart`
bila membantu).

Requirements:
- Model scene: nama + url, overlayText, overlayScale, overlayPosition,
  mirror, chromaSensitivity, volume, mute, bitrate, record, orientation,
  daftar filter aktif (dari Task 1).
- Simpan/rename/hapus/terapkan ke 1..n scene, persist JSON di SharedPreferences.
- Terapkan tanpa restart stream: panggil setter native yang ada; bila stream
  belum jalan, cukup update state UI.
- UI: baris chips scene horizontal + tombol simpan scene saat ini, long-press
  untuk rename/hapus, konfirmasi hapus.
- Test widget: simpan scene, ubah nilai, terapkan scene, verifikasi nilai kembali.

Verifikasi: `flutter analyze`, `flutter test`.

## Task 5: Hotkey/Shortcut
Konteks: OBS punya panel Hotkeys.

Files: `lib/main.dart`, `test/widget_test.dart`.

Requirements:
- Shortcut keyboard hardware (Focus/KeyboardListener): Space = mulai/stop,
  M = mute mic, R = rekam on/off, F = flip kamera, 1..9 = terapkan scene N.
- Abaikan hotkey saat fokus di TextField atau saat dialog/bottom sheet terbuka.
- Bisa diaktifkan/dinonaktifkan di Pengaturan, persist.
- Kartu "Hotkey" menampilkan daftar shortcut.
- Test widget: aktifkan hotkey, kirim key event, verifikasi aksi terjadi.

Verifikasi: `flutter analyze`, `flutter test`.

## Task 6: Mixer Audio Lanjutan
Konteks: OBS punya mixer dengan dB, mute, peak.

Files: `lib/main.dart`, `packages/openobs_stream/lib/openobs_stream.dart`,
plugin Kotlin bila perlu, `test/widget_test.dart`.

Requirements:
- Tampilkan level VU sebagai dB (-60..0) + peak hold dengan angka dB.
- Tombol mute mic yang jelas (ikon berubah, teks status), volume slider tetap.
- Sumber audio: mic kamera. Bila `changeAudioSource` tersedia untuk audio
  internal layar, tambahkan opsi hanya jika AAR mendukung dan tidak berisiko;
  jika tidak, catat sebagai batasan.
- Persist mute/volume.
- Test widget: mute toggle dan label dB.

Verifikasi: `flutter analyze`, `flutter test`, AAR untuk AudioSource.

## Task 7: Tema & Aksesibilitas
Konteks: OBS punya tema dan opsi aksesibilitas.

Files: `lib/main.dart`, mungkin `lib/app_theme.dart`, `test/widget_test.dart`.

Requirements:
- ThemeMode: System/Dark/Light (default Dark), persist.
- Aksen: Merah (default), Biru, Hijau, Ungu, Oranye.
- Mode ramah buta warna untuk warna status (hijau/merah diganti biru/oranye
  kontras tinggi), persist.
- Slider skala teks (0.9..1.3) via MediaQuery textScaler, persist.
- Kontras teks tetap WCAG AA pada kedua tema.
- Test widget: ganti tema dan aksen, verifikasi MaterialApp themeMode/seed.

Verifikasi: `flutter analyze`, `flutter test`.

## Task 8: Pengaturan Gaya OBS + Stats Dock
Konteks: OBS mengelompokkan Settings (General, Stream, Output, Audio, Video,
Hotkeys, Accessibility, Advanced) dan punya dock Stats.

Files: `lib/main.dart`, `test/widget_test.dart`.

Requirements:
- Kelompokkan kartu pengaturan dengan header: Video, Output, Audio,
  Overlay & Filter, Hotkey, Aksesibilitas, Lanjutan, Tentang.
- Tambahkan kartu Stats: durasi sesi, bitrate, fps, dropped, level dB,
  durasi & ukuran rekaman berjalan.
- Ringkas agar tidak ada duplikasi kontrol; semua kontrol lama tetap ada.
- Test widget: setiap header muncul setelah Pengaturan dibuka; stats muncul
  saat live (mock status).

Verifikasi: `flutter analyze`, `flutter test`.

## Task 9: Dokumen, Mockup, Batasan
Konteks: bukti dan transparansi.

Files: `README.md`, `docs/rtmp-setup-guide.md` bila perlu,
`docs/ui-mockup.svg`, `docs/ui-mockup.png`, `tasks/todo.md`.

Requirements:
- Tabel fitur OBS vs status Open OBS: Didukung / Sebagian / Tidak didukung
  (alasan arsitektur/Android).
- Update panduan pengguna singkat untuk fitur baru.
- Regenerasi mockup SVG + PNG (1080x2340) via ImageMagick.
- `tasks/todo.md` diperbarui sesuai hasil.

Verifikasi: `flutter analyze`, `flutter test`, file mockup ada dan valid.

---

## Wave 2

## Task 10: Styling Overlay Lanjutan (ukuran, warna, opacity, rotasi)
Konteks: OBS punya properti teks dan transform penuh. Sekarang teks overlay
memakai ukuran 24 dan warna putih tetap.

Files: plugin Kotlin, `openobs_stream.dart`, `lib/main.dart`,
`lib/scene_store.dart`, `test/widget_test.dart`.

Requirements:
- Native `setTextOverlay` menerima arg opsional `size` (12..72), `color`
  (ARGB int), `bgColor` (ARGB int). Backward compatible: tanpa arg = perilaku
  lama. Pakai `TextFilterRender.setText(text, size, color, bgColor, null)`.
- Native `setOverlayTransform` {rotation (-180..180), opacity (0.2..1.0)}
  berlaku untuk logo dan teks via `BaseObjectFilterRender.setRotation/setAlpha`.
- UI di kartu Overlay: slider ukuran teks, opacity, rotasi; swatch warna teks
  dan latar (hitam transparan default).
- Persist semua nilai dan masukkan ke model Scene (JSON dengan default aman
  untuk data lama).
- Test widget: ubah slider/ warna, mock channel menerima argumen benar,
  scene menyimpan/memulihkan nilai.

Verifikasi: AAR cek `TextFilterRender.setText` dan
`BaseObjectFilterRender.setRotation/setAlpha`; `flutter analyze`, `flutter test`.

## Task 11: Tangkap Screenshot (OBS Screenshot)
Konteks: OBS punya screenshot source/output.

Files: plugin Kotlin, `openobs_stream.dart`, `lib/main.dart`,
`test/widget_test.dart`.

Requirements:
- Native `takeScreenshot`: pakai `stream.getGlInterface().takePhoto(callback)`
  (cek AAR), simpan PNG ke folder Pictures aplikasi, kembalikan path.
- UI: tombol kamera di quick actions; tampilkan SnackBar dengan aksi
  "Bagikan" memakai FileProvider (add path Pictures ke `openobs_file_paths.xml`
  dan method `shareRecording`/baru dengan MIME image/png).
- Test widget: mock channel mengembalikan path, SnackBar muncul.

Verifikasi: AAR `GlInterface.takePhoto`, `TakePhotoCallback`; `flutter analyze`,
`flutter test`.

## Task 12: Pola Nama File Rekaman + Countdown Konfigurasi
Konteks: OBS punya pola nama file dan delay mulai.

Files: `lib/main.dart`, `test/widget_test.dart`.

Requirements:
- Pola nama file dengan token `%CCYY %MM %DD %HH %mm %ss` dan teks bebas,
  default `openobs_%CCYY-%MM-%DD_%HH-%mm-%ss`. Validasi: ekstensi ditambahkan
  otomatis sesuai format rekaman, karakter path terlarang dibersihkan.
- Preview nama file di Pengaturan.
- Countdown detik bisa diatur 0..10 (default 3) dan dipakai `_start()`.
- Persist keduanya. Test widget: pola dirender benar, countdown 0 melewati
  dialog.

Verifikasi: `flutter analyze`, `flutter test`.

## Task 13: Ekspor/Impor Scene Collection
Konteks: OBS punya Profile/Scene Collection import-export. Tanpa file picker
native, pakai clipboard.

Files: `lib/main.dart`, `test/widget_test.dart`.

Requirements:
- Tombol "Ekspor Scene" menyalin JSON semua scene ke clipboard dan membuka
  dialog teks yang bisa dipilih.
- Tombol "Impor Scene" membuka dialog tempel JSON, validasi lewat
  `Scene.decodeList`, gabungkan dengan nama unik (suffix " (2)") dan simpan.
- Error JSON rusak ditampilkan jelas, tidak crash.
- Test widget: ekspor ke clipboard berisi scene; impor JSON baru menambah chip.

Verifikasi: `flutter analyze`, `flutter test`.
