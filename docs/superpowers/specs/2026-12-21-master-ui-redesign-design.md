# Design: OpenOBS Android — MASTER UI/UX REDESIGN

Date: 2026-12-21
Status: proposed

## Intent

Ubah OpenOBS Mobile (Flutter frontend + native Kotlin engine, Android-only) menjadi "premium mobile streaming studio": dark obsidian theme, top bar, dashboard preview (16:9/9:16/1:1), stream status (FPS/bitrate/dropped), prominent controls, scene management, audio mixer, filters/overlays, live telemetry HUD, settings berbentuk 10 section, portrait-first responsif, performance rules. Semua fungsi existing (RTMP, MP4, simult, FGS, Keystore-secure, adaptive bitrate, NS/AEC, scenes, hotkeys, theme/accent, color-blind, text scale) HARUS dipreservasi. Kotlin untouched kecuali perubahan kecil yang perlu.

## Audit findings (recon)

- `lib/main.dart` 4126 baris, satu monolith (`StudioScreen` memegang preview, status, mode selector, action bar, quick row, scenes, quick filters, VU meter, stats, settings).
- Sudah ada: AppBar (brand OpenOBS, update, help), aspect chips 16:9/9:16/1:1, status bar (koneksi + stats), VU meter realtime, stats card (durasi sesi, bitrate, FPS, dropped, level dB, durasi/ukuran rekaman), mode selector (Rekam | Live | Live + Rekam), scene chips + long-press menu (rename/delete/apply), overlay sliders/colors, filter chips, telemetry HUD, hotkeys.
- Gap yang ditemukan:
  1. Tema: warna hardcoded (#181818/#0F0F0F/#232323/#383838) belum sesuai token spec (#090D16 bg, #1E293B cards, #38BDF8 accent).
  2. `_stop()` tanpa konfirmasi — aksi stop berisiko menghentikan siaran/rekaman.
  3. Settings pakai 5 tab (Video/Output/Audio/Overlay/Lainnya), bukan 10 section (General, Video Quality, Audio, Streaming/RTMP, Recording, Video Filters, Scene Management, Appearance, Performance, Advanced).
  4. Statistik rekaman belum menampilkan format (mis. MP4/H.265).
  5. Tidak ada indikator koneksi di top bar (status tertulis di status bar).

## Approaches

A. Phase-gated incremental di dalam struktur existing (Rekomendasi).
   - Phase 2: token + tema default; Phase 3: top bar/connection indicator, dashboard; Phase 4: konfirmasi stop, settings 10 section, format rekaman; Phase 5: responsivitas/perf (RepaintBoundary sudah ada).
   - Pilih A karena monolith + banyak test existing; perubahan kecil per fase; Kotlin tidak disentuh.
B. Pecah monolith dulu ke lib/ui/* (layar/pengaturan/updater/controller).
   - Ditunda: besar, butuh refactor test, berisiko.
C. Rewrite main.dart dari nol.
   - Ditolak: kontradiksi "jangan rewrite buta".

## Decisions (diambil)

- Token spec menjadi default tema gelap; user accent / light / dark tetap override (konflik antara instruksi dan "respect existing theme" diatasi: default spec, override user).
- Scope: semua surface (dashboard, controls, scenes, audio, filters, HUD, settings).
- Verifikasi: CI only (host aarch64, tidak ada Flutter SDK lokal).
- Konfirmasi stop: dialog "Hentikan siaran?" sebelum `_stop()` dari tombol stop (hotkey tetap langsung).
- Settings: 10 section dengan sub-page existing dipindah ke dalam section; tab lama dihapus.
- Statistik rekaman: tambah bar "Format".
- Top bar: tambah indikator koneksi (titik merah/ hijau/abu) di samping brand.

## Constraints (user directives)

- Jangan sampai redesign membuat tombol streaming dan recording kehilangan fungsinya: semua tombol (Mulai/Hentikan Siaran, Mulai/Hentikan Rekaman, Pause, flip, logo, filter, scene) harus tetap berfungsi dan teruji.
- Jangan mengorbankan performa HP Android kelas menengah: jangan rebuild seluruh widget tiap detik; audio meter pakai ValueListenableBuilder; preview pakai RepaintBoundary; polling minimal.
- Jangan mengubah engine Kotlin tanpa kebutuhan teknis.
- Semua komponen UI baru harus terhubung ke backend (method channel / event channel), bukan pajangan.

## Non-goals / anti-goals

- Tidak mengganti logika native Kotlin.
- Tidak menambahkan fitur tanpa backend (widget UI fungsional kosong ditolak).
- Tidak gradient/glass berlebihan; transisi ringan.

## Open questions

- Konfirmasi user sebelum implement (proses brainstorming: design harus disetujui).
