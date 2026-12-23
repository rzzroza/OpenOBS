import 'package:flutter_test/flutter_test.dart';
import 'package:openobs_mobile/scene_store.dart';

void main() {
  test('fromJson applies defaults for missing fields', () {
    final scene = Scene.fromJson(const {});

    expect(scene.name, 'Scene');
    expect(scene.overlayPosition, 'topRight');
    expect(scene.overlayScale, 18);
    expect(scene.volume, 100);
    expect(scene.bitrateKbps, 2500);
    expect(scene.filters, isEmpty);
  });

  test('fromJson clamps out-of-range values', () {
    final scene = Scene.fromJson(const {
      'overlayScale': 999,
      'textSize': 1,
      'rotation': 720,
      'opacity': 5.0,
      'chroma': 0.0,
      'volume': -3,
      'bitrate': 99999,
      'overlayPosition': 'tengah',
      'quality': 5,
      'fps': 99,
      'audioBitrate': 999,
    });

    expect(scene.overlayScale, 50);
    expect(scene.overlayTextSize, 12);
    expect(scene.overlayRotation, 180);
    expect(scene.overlayOpacity, 1.0);
    expect(scene.chromaSensitivity, 0.1);
    expect(scene.volume, 0);
    expect(scene.bitrateKbps, 8000);
    expect(scene.overlayPosition, 'topRight');
    expect(scene.qualityIndex, 2);
    expect(scene.fps, 60);
    expect(scene.audioBitrateKbps, 192);
  });

  test('encodeList and decodeList round-trip every field', () {
    final original = Scene(
      name: 'Wawancara',
      overlayText: 'LIVE',
      overlayScale: 30,
      overlayPosition: 'bottomLeft',
      overlayTextSize: 40,
      overlayTextColor: 0xFF112233,
      overlayTextBgColor: 0x88112233,
      overlayRotation: -45,
      overlayOpacity: 0.5,
      mirror: true,
      chromaSensitivity: 0.4,
      volume: 42,
      mute: true,
      bitrateKbps: 3200,
      record: false,
      landscape: true,
      qualityIndex: 2,
      fps: 60,
      hevc: true,
      audioBitrateKbps: 192,
      internalAudio: true,
      echoCanceler: false,
      noiseSuppressor: false,
      filters: const ['blur', 'contrast'],
    );

    final restored = Scene.decodeList(Scene.encodeList([original])).single;

    expect(restored.name, original.name);
    expect(restored.overlayText, original.overlayText);
    expect(restored.overlayScale, original.overlayScale);
    expect(restored.overlayPosition, original.overlayPosition);
    expect(restored.overlayTextSize, original.overlayTextSize);
    expect(restored.overlayTextColor, original.overlayTextColor);
    expect(restored.overlayTextBgColor, original.overlayTextBgColor);
    expect(restored.overlayRotation, original.overlayRotation);
    expect(restored.overlayOpacity, original.overlayOpacity);
    expect(restored.mirror, original.mirror);
    expect(restored.chromaSensitivity, original.chromaSensitivity);
    expect(restored.volume, original.volume);
    expect(restored.mute, original.mute);
    expect(restored.bitrateKbps, original.bitrateKbps);
    expect(restored.record, original.record);
    expect(restored.landscape, original.landscape);
    expect(restored.qualityIndex, original.qualityIndex);
    expect(restored.fps, original.fps);
    expect(restored.hevc, original.hevc);
    expect(restored.audioBitrateKbps, original.audioBitrateKbps);
    expect(restored.internalAudio, original.internalAudio);
    expect(restored.echoCanceler, original.echoCanceler);
    expect(restored.noiseSuppressor, original.noiseSuppressor);
    expect(restored.filters, original.filters);
  });

  test('decodeList skips corrupt entries but keeps valid scenes', () {
    final scenes = Scene.decodeList(
      '[{"name":"A"},{"mirror":"not-a-bool"},42,{"name":"B"}]',
    );

    expect(scenes.map((s) => s.name), ['A', 'B']);
  });

  test('decodeList tolerates missing, invalid JSON and non-list data', () {
    expect(Scene.decodeList(null), isEmpty);
    expect(Scene.decodeList(''), isEmpty);
    expect(Scene.decodeList('{bukan json'), isEmpty);
    expect(Scene.decodeList('{"name":"bukan list"}'), isEmpty);
  });
}
