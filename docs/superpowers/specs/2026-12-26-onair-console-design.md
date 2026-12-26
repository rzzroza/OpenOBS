# Design: OpenOBS — "On-Air Console" Redesign

Date: 2026-12-26
Status: approved for implementation (user: "ROMBAK SEMUA DESAIN DAN TAMPILAN")
Supersedes: 2026-12-21-master-ui-redesign-design.md (visual identity only; its
functional constraints — no fake controls, no heavy gradient/glass, mid-range
performance, Indonesian copy, preserve all features — remain in force).

## Intent

Ganti identitas visual "obsidian slate" (biru-abu generik) dengan bahasa visual
ruang kontrol siaran: panel rak hitam hangat, garis rambut (hairline), lampu VU
amber, dan telemetri monospace. Satu elemen berani (tally strip + timecode mono),
sisanya tenang dan terdisiplin.

## Token (lib/theme.dart)

| Token | Hex | Peran |
|---|---|---|
| kConsoleInk | #0B0D10 | latar rak (hangat, bukan biru) |
| kConsolePanel | #15181D | muka panel: kartu, app bar |
| kConsoleRaised | #1D2127 | kontrol terangkat: input, switch off |
| kConsoleLine | #2C313A | garis rambut / border |
| kConsoleAmber | #FFB020 | aksen default (lampu VU) |
| kConsoleText / kConsoleMuted | #E9ECEF / #9AA3AC | teks utama / redup |
| kDayPaper/Panel/Raised/Line/Ink/Muted | netral abu | tema terang (tanpa rona biru) |

- `kTextMono`: fontFamily `monospace` + tabular figures — untuk semua telemetri.
- Skala tipe tetap (24/16/14/12); title letterSpacing -0.3.

## Keputusan

1. **Default aksen pindah Biru → Oranye (#FFB020).** Pilihan aksen user
   (Biru/Hijau/Ungu/Oranye/Merah) tidak dihapus; hanya nilai Oranye diretune.
2. **Flat, bukan kartu bayangan:** gradien body dihapus; bayangan kartu preview
   dihapus (live tetap glow merah = tally); HUD Card elevation 0 + hairline;
   radius 18/12 → 14/10.
3. **Tally strip:** lampu status di `_statusBar` jadi titik padat yang glow
   hanya saat on-air; stats di kanan pakai `kTextMono`.
4. **Timecode block:** `_LiveBadge` jadi blok datar mono tanpa glow.
5. **HUD:** fps/dropped/kbps monospace; kbps amber; dot hijau tetap semantik.
6. Warna semantik (live #EF4444, success #22C55E, warna color-blind) TIDAK
   diubah — fungsional dan sudah diuji.

## Approaches dipertimbangkan

- A. Retune token + surface yang ada di tempat (dipilih): aman untuk 36+ tes,
  satu commit, Kotlin tidak disentuh.
- B. Pecah monolith `lib/main.dart` sambil redesign: ditunda — refactor besar
  di lingkungan tanpa compiler lokal terlalu berisiko.
- C. Rewrite UI dari nol: ditolak.

## Verifikasi

CI-only (host tanpa Flutter SDK): `flutter analyze` → `flutter test` → build
APK. Tes default aksen diperbarui ke #FFB020.

## Non-goals

- Font kustom (tanpa aset/dependensi baru — pakai monospace bawaan Android).
- Animasi entrance/exit baru.
- Perubahan Kotlin untuk keperluan visual.
