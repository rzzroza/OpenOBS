import 'dart:convert';

/// OBS-style scene preset: a snapshot of the studio configuration that can
/// be re-applied without restarting the stream.
class Scene {
  Scene({
    required this.name,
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
    this.qualityIndex = 1,
    this.fps = 30,
    this.hevc = false,
    this.audioBitrateKbps = 128,
    this.internalAudio = false,
    this.echoCanceler = true,
    this.noiseSuppressor = true,
    this.filters = const [],
  });

  /// Mutable so a rename updates the scene in place.
  String name;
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
  final int qualityIndex;
  final int fps;
  final bool hevc;
  final int audioBitrateKbps;
  final bool internalAudio;
  final bool echoCanceler;
  final bool noiseSuppressor;
  final List<String> filters;

  Map<String, Object?> toJson() => {
        'name': name,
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
        'quality': qualityIndex,
        'fps': fps,
        'hevc': hevc,
        'audioBitrate': audioBitrateKbps,
        'internalAudio': internalAudio,
        'echoCanceler': echoCanceler,
        'noiseSuppressor': noiseSuppressor,
        'filters': filters,
      };

  static const _corners = {'topLeft', 'topRight', 'bottomLeft', 'bottomRight'};

  factory Scene.fromJson(Map<String, Object?> json) => Scene(
        name: json['name'] as String? ?? 'Scene',
        overlayText: json['overlayText'] as String? ?? '',
        overlayScale: ((json['overlayScale'] as num?)?.toInt() ?? 18).clamp(5, 50).toInt(),
        overlayPosition: _corners.contains(json['overlayPosition'])
            ? json['overlayPosition'] as String
            : 'topRight',
        overlayTextSize: ((json['textSize'] as num?)?.toInt() ?? 24).clamp(12, 72).toInt(),
        overlayTextColor: (json['textColor'] as num?)?.toInt() ?? 0xFFFFFFFF,
        overlayTextBgColor: (json['textBgColor'] as num?)?.toInt() ?? 0x8C000000,
        overlayRotation: ((json['rotation'] as num?)?.toInt() ?? 0).clamp(-180, 180).toInt(),
        overlayOpacity: ((json['opacity'] as num?)?.toDouble() ?? 1.0).clamp(0.2, 1.0).toDouble(),
        mirror: json['mirror'] as bool? ?? false,
        chromaSensitivity: ((json['chroma'] as num?)?.toDouble() ?? 0.8).clamp(0.1, 1.0).toDouble(),
        volume: ((json['volume'] as num?)?.toInt() ?? 100).clamp(0, 100).toInt(),
        mute: json['mute'] as bool? ?? false,
        bitrateKbps: ((json['bitrate'] as num?)?.toInt() ?? 2500).clamp(500, 8000).toInt(),
        record: json['record'] as bool? ?? true,
        landscape: json['landscape'] as bool? ?? false,
        qualityIndex: ((json['quality'] as num?)?.toInt() ?? 1).clamp(0, 2).toInt(),
        fps: ((json['fps'] as num?)?.toInt() ?? 30).clamp(15, 60).toInt(),
        hevc: json['hevc'] as bool? ?? false,
        audioBitrateKbps: ((json['audioBitrate'] as num?)?.toInt() ?? 128).clamp(64, 192).toInt(),
        internalAudio: json['internalAudio'] as bool? ?? false,
        echoCanceler: json['echoCanceler'] as bool? ?? true,
        noiseSuppressor: json['noiseSuppressor'] as bool? ?? true,
        filters: [...((json['filters'] as List?) ?? const []).map((f) => f.toString())],
      );

  /// Parses the persisted scene list. Missing, invalid JSON or entries with
  /// wrong value types are skipped instead of crashing the app at startup.
  static List<Scene> decodeList(String? raw) {
    if (raw == null || raw.isEmpty) return [];
    try {
      final data = jsonDecode(raw);
      if (data is! List) return [];
      final scenes = <Scene>[];
      for (final e in data) {
        if (e is! Map) continue;
        try {
          scenes.add(Scene.fromJson(e.cast<String, Object?>()));
        } catch (_) {
          // Satu scene rusak tidak boleh membuang scene lainnya.
        }
      }
      return scenes;
    } on FormatException {
      return [];
    }
  }

  static String encodeList(List<Scene> scenes) =>
      jsonEncode([for (final s in scenes) s.toJson()]);
}
