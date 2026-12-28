import 'package:flutter/services.dart';

/// Video quality presets: index 0 = 480p, 1 = 720p, 2 = 1080p.
class QualityPreset {
  const QualityPreset(this.index, this.label, this.bitrate);

  final int index;
  final String label;
  final int bitrate;

  static const all = [
    QualityPreset(0, '480p', 1200 * 1024),
    QualityPreset(1, '720p', 2500 * 1024),
    QualityPreset(2, '1080p', 4500 * 1024),
  ];
}

/// Control channel for the native RTMP stream (camera + mic).
class OpenObsStream {
  static const previewViewType = 'com.openobs.stream/preview';
  static const _channel = MethodChannel('com.openobs.stream/control');

  static ValueChanged<int>? _updateProgress;

  /// Receives native connection events: connecting, connected, failed: ...,
  /// disconnected, auth error, auth success.
  static void onStatus(ValueChanged<String> handler) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'status') handler(call.arguments as String);
      if (call.method == 'updateProgress') {
        _updateProgress?.call((call.arguments as num).toInt());
      }
      return null;
    });
  }

  /// Receives APK download progress in percent (-1 when size is unknown).
  static void onUpdateProgress(ValueChanged<int> handler) {
    _updateProgress = handler;
  }

  static Future<bool> start(
    String url, {
    bool record = false,
    bool filters = true,
    int resolution = 1,
    int bitrate = 2500 * 1024,
    int retries = 3,
    bool hevc = false,
    bool internalAudio = false,
    bool noiseSuppressor = true,
    bool echoCanceler = true,
    int audioBitrate = 128 * 1024,
    int fps = 30,
    int autoSplitMinutes = 0,
    bool gameBoosterDnd = false,
  }) async {
    final ok = await _channel.invokeMethod<bool>('start', {
      'url': url,
      'record': record,
      'filters': filters,
      'resolution': resolution,
      'bitrate': bitrate,
      'retries': retries,
      'hevc': hevc,
      'internalAudio': internalAudio,
      'noiseSuppressor': noiseSuppressor,
      'echoCanceler': echoCanceler,
      'audioBitrate': audioBitrate,
      'fps': fps,
      'autoSplitMinutes': autoSplitMinutes,
      'gameBoosterDnd': gameBoosterDnd,
    });
    return ok ?? false;
  }

  /// Streams the screen (with microphone audio) instead of the camera.
  /// Android shows the MediaProjection consent dialog.
  static Future<bool> startScreen(
    String url, {
    bool record = false,
    bool filters = true,
    int resolution = 1,
    int bitrate = 2500 * 1024,
    int retries = 3,
    bool hevc = false,
    bool internalAudio = false,
    bool noiseSuppressor = true,
    bool echoCanceler = true,
    int audioBitrate = 128 * 1024,
    int fps = 30,
    int autoSplitMinutes = 0,
    bool gameBoosterDnd = false,
  }) async {
    final ok = await _channel.invokeMethod<bool>('startScreen', {
      'url': url,
      'record': record,
      'filters': filters,
      'resolution': resolution,
      'bitrate': bitrate,
      'retries': retries,
      'hevc': hevc,
      'internalAudio': internalAudio,
      'noiseSuppressor': noiseSuppressor,
      'echoCanceler': echoCanceler,
      'audioBitrate': audioBitrate,
      'fps': fps,
      'autoSplitMinutes': autoSplitMinutes,
      'gameBoosterDnd': gameBoosterDnd,
    });
    return ok ?? false;
  }

  /// Switches between front and back camera while streaming.
  /// Returns false when no camera stream is running (e.g. screen mode).
  static Future<bool> flipCamera() async {
    final ok = await _channel.invokeMethod<bool>('flipCamera');
    return ok ?? false;
  }

  /// Opens the image picker and uses the chosen image as a logo overlay.
  static Future<bool> pickOverlay() async {
    final ok = await _channel.invokeMethod<bool>('pickOverlay');
    return ok ?? false;
  }

  static Future<bool> setOverlayPosition(String corner) async {
    final ok = await _channel.invokeMethod<bool>('setOverlayPosition', {'corner': corner});
    return ok ?? false;
  }

  static Future<bool> setOverlayScale(int scale) async {
    final ok = await _channel.invokeMethod<bool>('setOverlayScale', {'scale': scale});
    return ok ?? false;
  }

  static Future<bool> clearOverlay() async {
    final ok = await _channel.invokeMethod<bool>('clearOverlay');
    return ok ?? false;
  }

  /// Draws a text overlay on the stream. Empty text removes it.
  /// Optional [size] (12-72), [color] and [bgColor] (ARGB ints); when
  /// omitted the native defaults (size 24, white text, dark background) apply.
  static Future<bool> setTextOverlay(
    String text, {
    int? size,
    int? color,
    int? bgColor,
  }) async {
    final ok = await _channel.invokeMethod<bool>('setTextOverlay', {
      'text': text,
      if (size != null) 'size': size.clamp(12, 72),
      if (color != null) 'color': color,
      if (bgColor != null) 'bgColor': bgColor,
    });
    return ok ?? false;
  }

  /// Rotates (-180..180 degrees) and fades (0.2..1.0) the logo and text
  /// overlays together. Applies live.
  static Future<bool> setOverlayTransform({int rotation = 0, double opacity = 1.0}) async {
    final ok = await _channel.invokeMethod<bool>('setOverlayTransform', {
      'rotation': rotation.clamp(-180, 180),
      'opacity': opacity.clamp(0.2, 1.0),
    });
    return ok ?? false;
  }

  /// Mirrors only the on-screen preview (not the streamed video).
  static Future<bool> setMirror(bool mirror) async {
    final ok = await _channel.invokeMethod<bool>('setMirror', {'mirror': mirror});
    return ok ?? false;
  }

  /// OBS-style adaptive bitrate. When enabled the native side lowers the
  /// video bitrate (20% steps, 300 kbps floor) on connection failures,
  /// disconnects or high dropped frames, and steps back up toward the
  /// initial bitrate after 30 seconds stable. Applies live.
  static Future<bool> setAdaptiveBitrate(bool enabled) async {
    final ok = await _channel.invokeMethod<bool>('setAdaptiveBitrate', {'enabled': enabled});
    return ok ?? false;
  }

  /// Changes the video bitrate of the running session. Also becomes the
  /// starting bitrate for the next session and for adaptive bitrate.
  static Future<bool> setVideoBitrate(int bitrate) async {
    final ok = await _channel.invokeMethod<bool>('setVideoBitrate', {'bitrate': bitrate});
    return ok ?? false;
  }

  /// Opens the image picker and uses the chosen image as the chroma-key background.
  static Future<bool> pickChroma() async {
    final ok = await _channel.invokeMethod<bool>('pickChroma');
    return ok ?? false;
  }

  /// Chroma-key sensitivity, 0.1-1.0 (higher keys more colors).
  static Future<bool> setChromaSensitivity(double sensitivity) async {
    final ok = await _channel.invokeMethod<bool>('setChromaSensitivity', {
      'sensitivity': sensitivity.clamp(0.1, 1.0),
    });
    return ok ?? false;
  }

  /// Adds a video effect filter by [name] (e.g. "sepia"). Requires an
  /// active stream; returns false when nothing is running.
  static Future<bool> addVideoFilter(String name) async {
    final ok = await _channel.invokeMethod<bool>('addVideoFilter', {'name': name});
    return ok ?? false;
  }

  /// Removes an active video effect filter by [name].
  static Future<bool> removeVideoFilter(String name) async {
    final ok = await _channel.invokeMethod<bool>('removeVideoFilter', {'name': name});
    return ok ?? false;
  }

  /// Removes every video effect filter. Overlays are left untouched.
  static Future<bool> clearVideoFilters() async {
    final ok = await _channel.invokeMethod<bool>('clearVideoFilters');
    return ok ?? false;
  }

  /// Names of the active video effect filters, in chain order.
  static Future<List<String>> listVideoFilters() async {
    final res = await _channel.invokeMethod<List<dynamic>>('listVideoFilters') ?? const [];
    return res.map((e) => e.toString()).toList();
  }

  /// Microphone volume, 0-100. Applies live.
  static Future<bool> setAudioVolume(int volume) async {
    final ok = await _channel.invokeMethod<bool>('setAudioVolume', {
      'volume': volume.clamp(0, 100),
    });
    return ok ?? false;
  }

  /// Mutes or unmutes the microphone. Applies live.
  static Future<bool> setAudioMute(bool muted) async {
    final ok = await _channel.invokeMethod<bool>('setAudioMute', {'muted': muted});
    return ok ?? false;
  }

  /// Encrypts [value] with an AES-GCM key held in the Android Keystore and
  /// stores it under [name]. Returns false when the device cannot do it.
  static Future<bool> secureSave(String name, String value) async {
    try {
      final ok = await _channel.invokeMethod<bool>('secureSave', {'name': name, 'value': value});
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Reads a value written by [secureSave]. Null when missing or unreadable.
  static Future<String?> secureLoad(String name) async {
    try {
      final value = await _channel.invokeMethod<Object?>('secureLoad', {'name': name});
      return value is String ? value : null;
    } catch (_) {
      return null;
    }
  }

  /// Removes a [secureSave] entry.
  static Future<void> secureDelete(String name) async {
    try {
      await _channel.invokeMethod<bool>('secureDelete', {'name': name});
    } catch (_) {
      // Best effort: nothing to do when the platform side is unavailable.
    }
  }

  static Future<bool> stop() async {
    final ok = await _channel.invokeMethod<bool>('stop');
    return ok ?? false;
  }

  /// Lists saved MP4 recordings (newest first) as maps with
  /// name, path, size (bytes) and modified (ms since epoch).
  static Future<List<Map<String, Object?>>> listRecordings() async {
    final res = await _channel.invokeMethod<List<dynamic>>('listRecordings') ?? const [];
    return res.map((e) => (e as Map).cast<String, Object?>()).toList();
  }

  /// Opens a recording in the system video player.
  static Future<bool> openRecording(String path) async {
    final ok = await _channel.invokeMethod<bool>('openRecording', {'path': path});
    return ok ?? false;
  }

  /// Shares a recording via the system share sheet.
  static Future<bool> shareRecording(String path) async {
    final ok = await _channel.invokeMethod<bool>('shareRecording', {'path': path});
    return ok ?? false;
  }

  /// Captures the current stream frame as a PNG in the app's Pictures
  /// folder. Returns the saved path, or null when nothing is running.
  static Future<String?> takeScreenshot() async {
    return _channel.invokeMethod<String>('takeScreenshot');
  }

  /// Deletes a recording file. Only files inside the app's recordings
  /// directory are accepted by the native side.
  static Future<bool> deleteRecording(String path) async {
    final ok = await _channel.invokeMethod<bool>('deleteRecording', {'path': path});
    return ok ?? false;
  }

  /// Pauses the active recording. False when nothing is recording.
  static Future<bool> pauseRecording() async {
    final ok = await _channel.invokeMethod<bool>('pauseRecording');
    return ok ?? false;
  }

  /// Resumes a paused recording. False when nothing is recording.
  static Future<bool> resumeRecording() async {
    final ok = await _channel.invokeMethod<bool>('resumeRecording');
    return ok ?? false;
  }

  /// Renames a recording inside the app's recordings folder. Returns the
  /// new absolute path, or null when the name/path is rejected.
  static Future<String?> renameRecording(String path, String newName) async {
    return _channel.invokeMethod<String>('renameRecording', {
      'path': path,
      'newName': newName,
    });
  }

  /// Duration of a recording in milliseconds, or 0 when unreadable.
  static Future<int> recordingDuration(String path) async {
    final ms = await _channel.invokeMethod<int>('recordingDuration', {'path': path});
    return ms ?? 0;
  }

  /// Cuts [startMs]..[endMs] out of a recording into a new MP4 file.
  /// Returns the new file path; throws [PlatformException] when rejected.
  static Future<String> trimRecording(String path, int startMs, int endMs) async {
    final out = await _channel.invokeMethod<String>('trimRecording', {
      'path': path,
      'startMs': startMs,
      'endMs': endMs,
    });
    if (out == null || out.isEmpty) {
      throw PlatformException(code: 'TRIM_FAILED', message: 'Potongan gagal dibuat');
    }
    return out;
  }

  /// Downloads an APK to app storage. Returns the saved path, or null on
  /// failure.
  static Future<String?> downloadApk(String url, String fileName) async {
    final path = await _channel.invokeMethod<String>('downloadApk', {
      'url': url,
      'fileName': fileName,
    });
    return (path == null || path == 'false') ? null : path;
  }

  /// Launches the Android package installer for a downloaded APK.
  static Future<bool> installApk(String path) async {
    final ok = await _channel.invokeMethod<bool>('installApk', {'path': path});
    return ok ?? false;
  }

  /// SHA-256 (lowercase hex) of a downloaded APK, or null when the file
  /// is outside the app's downloads directory or unreadable.
  static Future<String?> sha256File(String path) async {
    try {
      return await _channel.invokeMethod<String>('sha256File', {'path': path});
    } catch (_) {
      return null;
    }
  }

  /// Hardware info for auto-tuning: ramGb, hardware, model, socModel,
  /// socManufacturer. Null when unavailable.
  static Future<Map<String, dynamic>?> deviceInfo() async {
    final info = await _channel.invokeMethod<Map<Object?, Object?>>('deviceInfo');
    return info?.map((k, v) => MapEntry(k.toString(), v));
  }
}
