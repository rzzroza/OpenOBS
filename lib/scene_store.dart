import 'dart:convert';

/// OBS-style scene preset: a snapshot of the studio configuration that can
/// be re-applied without restarting the stream.
class Scene {
  Scene({
    required this.name,
    required this.url,
    this.overlayText = '',
    this.overlayScale = 18,
    this.overlayPosition = 'topRight',
    this.overlayTextSize = 24,
    this.overlayTextColor = 0xFFFFFFFF,
    this.overlayTextBgColor = 0x8C000000,
    this.overlayRotation = 0,
    this.overlayOpacity = 1.0,
    this.mirror = false,
    this.chromaSensitivity = 0.8,
    this.volume = 100,
    this.mute = false,
    this.bitrateKbps = 2500,
    this.record = true,
    this.landscape = false,
    this.filters = const [],
  });

  /// Mutable so a rename updates the scene in place.
  String name;
  final String url;
  final String overlayText;
  final int overlayScale;
  final String overlayPosition;
  final int overlayTextSize;
  final int overlayTextColor;
  final int overlayTextBgColor;
  final int overlayRotation;
  final double overlayOpacity;
  final bool mirror;
  final double chromaSensitivity;
  final int volume;
  final bool mute;
  final int bitrateKbps;
  final bool record;
  final bool landscape;
  final List<String> filters;

  Map<String, Object?> toJson() => {
        'name': name,
        'url': url,
        'overlayText': overlayText,
        'overlayScale': overlayScale,
        'overlayPosition': overlayPosition,
        'textSize': overlayTextSize,
        'textColor': overlayTextColor,
        'textBgColor': overlayTextBgColor,
        'rotation': overlayRotation,
        'opacity': overlayOpacity,
        'mirror': mirror,
        'chroma': chromaSensitivity,
        'volume': volume,
        'mute': mute,
        'bitrate': bitrateKbps,
        'record': record,
        'landscape': landscape,
        'filters': filters,
      };

  factory Scene.fromJson(Map<String, Object?> json) => Scene(
        name: json['name'] as String? ?? 'Scene',
        url: json['url'] as String? ?? '',
        overlayText: json['overlayText'] as String? ?? '',
        overlayScale: (json['overlayScale'] as num?)?.toInt() ?? 18,
        overlayPosition: json['overlayPosition'] as String? ?? 'topRight',
        overlayTextSize: (json['textSize'] as num?)?.toInt() ?? 24,
        overlayTextColor: (json['textColor'] as num?)?.toInt() ?? 0xFFFFFFFF,
        overlayTextBgColor: (json['textBgColor'] as num?)?.toInt() ?? 0x8C000000,
        overlayRotation: (json['rotation'] as num?)?.toInt() ?? 0,
        overlayOpacity: (json['opacity'] as num?)?.toDouble() ?? 1.0,
        mirror: json['mirror'] as bool? ?? false,
        chromaSensitivity: (json['chroma'] as num?)?.toDouble() ?? 0.8,
        volume: (json['volume'] as num?)?.toInt() ?? 100,
        mute: json['mute'] as bool? ?? false,
        bitrateKbps: (json['bitrate'] as num?)?.toInt() ?? 2500,
        record: json['record'] as bool? ?? true,
        landscape: json['landscape'] as bool? ?? false,
        filters: [...((json['filters'] as List?) ?? const []).map((f) => f.toString())],
      );

  /// Parses the persisted scene list. Missing or invalid JSON yields [].
  static List<Scene> decodeList(String? raw) {
    if (raw == null || raw.isEmpty) return [];
    try {
      final data = jsonDecode(raw);
      if (data is! List) return [];
      return [
        for (final e in data)
          if (e is Map) Scene.fromJson(e.cast<String, Object?>()),
      ];
    } on FormatException {
      return [];
    }
  }

  static String encodeList(List<Scene> scenes) =>
      jsonEncode([for (final s in scenes) s.toJson()]);
}
