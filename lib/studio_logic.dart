/// Pure studio logic kept out of the widget tree so it can be unit-tested.

/// Streaming URL schemes accepted by the native encoder.
const streamSchemes = ['rtmp://', 'rtmps://', 'srt://', 'rtsp://', 'udp://'];

/// Recording containers offered by the native plugin.
const recordingExtensions = ['.mp4'];

/// Returns [raw] trimmed when it parses with a host, else an empty string.
String streamTarget(String raw) {
  final url = raw.trim();
  final uri = Uri.tryParse(url);
  return (uri != null && uri.host.isNotEmpty) ? url : '';
}

/// Returns a user-facing message when [url] has an unsupported scheme.
///
/// An empty URL is fine: it means local recording only.
String? streamUrlError(String url) {
  if (url.isEmpty) return null;
  final lower = url.toLowerCase();
  if (!streamSchemes.any(lower.startsWith)) {
    return 'Skema tidak didukung. Pakai RTMP, RTMPS, SRT, RTSP, atau UDP.';
  }
  return null;
}

/// Expands the OBS filename tokens in [pattern] and removes forbidden path
/// characters. A typed recording extension is dropped: the format selector
/// owns it.
String recordingBaseName(String pattern, DateTime time) {
  var name = pattern
      .replaceAll('%CCYY', time.year.toString().padLeft(4, '0'))
      .replaceAll('%MM', time.month.toString().padLeft(2, '0'))
      .replaceAll('%DD', time.day.toString().padLeft(2, '0'))
      .replaceAll('%HH', time.hour.toString().padLeft(2, '0'))
      .replaceAll('%mm', time.minute.toString().padLeft(2, '0'))
      .replaceAll('%ss', time.second.toString().padLeft(2, '0'));
  final lower = name.toLowerCase();
  for (final ext in recordingExtensions) {
    if (lower.endsWith(ext)) {
      name = name.substring(0, name.length - ext.length);
      break;
    }
  }
  name = name
      .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), '_')
      .trim()
      .replaceAll(RegExp(r'^\.+|\.+$'), '')
      .trim();
  return name.isEmpty ? 'openobs' : name;
}

/// Returns a user-facing error when an update download must be rejected,
/// or null when it may be installed. [expected] comes from the remote
/// manifest, so it is toString-ed, never cast. A manifest without sha256
/// is rejected in release builds and skipped elsewhere, so local builds
/// stay convenient while releases stay fail-closed.
String? updateShaError(String? expected, String? actual, {required bool release}) {
  final exp = expected?.trim().toLowerCase();
  if (exp == null || exp.isEmpty) {
    return release ? 'Manifest pembaruan tidak membawa sha256.' : null;
  }
  final act = actual?.trim().toLowerCase();
  if (act == null || act.isEmpty) return 'Berkas APK tidak dapat diverifikasi.';
  if (act != exp) return 'Berkas APK tidak cocok dengan sha256 manifest.';
  return null;
}

/// Returns a user-facing error when a trim of [startS]..[endS] seconds on a
/// recording of [durationMs] milliseconds cannot be valid; null when it can.
String? trimRangeError(double startS, double endS, double durationMs) {
  if (durationMs <= 0) return 'Durasi rekaman tidak dapat dibaca.';
  if (startS >= endS) return 'Waktu mulai harus sebelum waktu selesai.';
  if (startS < 0) return 'Waktu mulai tidak boleh negatif.';
  if (endS > durationMs / 1000 + 0.5) return 'Rentang melewati durasi rekaman.';
  if (endS - startS < 1) return 'Potongan minimal 1 detik.';
  return null;
}
