import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Control channel for the native RTMP stream (camera + mic).
class OpenObsStream {
  static const previewViewType = 'com.openobs.stream/preview';
  static const _channel = MethodChannel('com.openobs.stream/control');

  /// Receives native connection events: connecting, connected, failed: ...,
  /// disconnected, auth error, auth success.
  static void onStatus(ValueChanged<String> handler) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'status') handler(call.arguments as String);
      return null;
    });
  }

  static Future<bool> start(
    String url, {
    bool record = false,
    bool filters = true,
  }) async {
    final ok = await _channel.invokeMethod<bool>('start', {
      'url': url,
      'record': record,
      'filters': filters,
    });
    return ok ?? false;
  }

  /// Streams the screen (with microphone audio) instead of the camera.
  /// Android shows the MediaProjection consent dialog.
  static Future<bool> startScreen(
    String url, {
    bool record = false,
    bool filters = true,
  }) async {
    final ok = await _channel.invokeMethod<bool>('startScreen', {
      'url': url,
      'record': record,
      'filters': filters,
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

  static Future<bool> stop() async {
    final ok = await _channel.invokeMethod<bool>('stop');
    return ok ?? false;
  }
}
