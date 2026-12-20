# OpenOBS Stage 7 Design: In-App Auto Update

## Intent
Setiap kali source di GitHub berubah dan CI membuild APK baru, aplikasi di HP mendeteksi versi baru dan menawarkan tombol "Update Sekarang" (seperti game online), tanpa perlu buka browser.

## How it works
1. CI membuild APK dengan `--build-number=$GITHUB_RUN_NUMBER` dan `--dart-define=APP_BUILD_NUMBER`.
2. CI menulis `version.json` (`{"build": N, "apk": "<url>"}`) ke release `latest-apk`.
3. Aplikasi mengecek `version.json` saat dibuka (jika "Cek Update Otomatis" aktif) atau saat tombol update ditekan.
4. Jika build remote > build terpasang → dialog update → unduh APK ke storage aplikasi → buka installer Android (`ACTION_VIEW` + FileProvider).
5. "Izinkan instal dari sumber ini" (REQUEST_INSTALL_PACKAGES) diperlukan sekali di HP.

## Files
- `.github/workflows/ci.yml`: build number + version.json
- `packages/openobs_stream/android/.../OpenObsStreamPlugin.kt`: `downloadApk`, `installApk`
- `packages/openobs_stream/lib/openobs_stream.dart`: Dart wrappers
- `lib/main.dart`: update check, dialog, AppBar button, settings switch + build display
- `test/widget_test.dart`: persistence test for the auto-check toggle
