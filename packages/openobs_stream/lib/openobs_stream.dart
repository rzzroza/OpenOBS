import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Control channel for the native RTMP stream (camera + mic).
class OpenObsStream {
  static const previewViewType = 'com.openobs.stream/preview';
  static const _channel = MethodChannel('com.openobs.stream/control');

  /// Receives native connection events: connecting, connected, failed: ...,
  /// disconnected, auth error, auth success.
  static Future<void> onStatus(ValueChanged<String> handler) {
    return _channel.setMethodCallHandler((call) async {
      if (call.method == 'status') handler(call.arguments as String);
      return null;
    });
  }

  static Future<bool> start(String url) async {
    final ok = await _channel.invokeMethod<bool>('start', {'url': url});
    return ok ?? false;
  }

  static Future<bool> stop() async {
    final ok = await _channel.invokeMethod<bool>('stop');
    return ok ?? false;
  }

  static Future<bool> switchCamera() async {
    final ok = await _channel.invokeMethod<bool>('switchCamera');
    return ok ?? false;
  }
}
