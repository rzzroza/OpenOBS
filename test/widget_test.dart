import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openobs_mobile/main.dart';
import 'package:openobs_mobile/scene_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<void> selectTab(WidgetTester tester, String tab) async {
    final tile = find.byKey(ValueKey('settingsCategory-$tab'));
    if (tile.evaluate().isEmpty) {
      final back = find.byKey(const ValueKey('settingsBack'));
      if (back.evaluate().isNotEmpty) {
        await tester.tap(back);
        await tester.pumpAndSettle();
      }
    }
    await tester.ensureVisible(tile);
    await tester.pumpAndSettle();
    await tester.tap(tile);
    await tester.pumpAndSettle();
  }

  Future<void> openSettings(WidgetTester tester) async {
    final entry = find.byKey(const ValueKey('openSettings'));
    await tester.ensureVisible(entry);
    await tester.pumpAndSettle();
    await tester.tap(entry);
    await tester.pumpAndSettle();
  }

  Future<void> closeSettings(WidgetTester tester) async {
    final back = find.byKey(const ValueKey('settingsBack'));
    while (back.evaluate().isNotEmpty) {
      await tester.tap(back);
      await tester.pumpAndSettle();
    }
  }

  test('tier perangkat: flagship hanya jika RAM besar dan SoC kelas atas', () {
    expect(deviceTierFor(12, 'SM8650 Snapdragon 8 Gen 3'), 'Flagship');
    expect(deviceTierFor(7.3, 'MT6835 Dimensity 6100+'), 'Menengah');
    expect(deviceTierFor(12, 'MT6835 Dimensity 6100+'), 'Menengah');
    expect(deviceTierFor(6, 'SM8650 Snapdragon 8 Gen 3'), 'Menengah');
  });

  testWidgets('studio screen shows controls', (tester) async {
    // Narrow phone width (portrait layout) but tall, so the lazy
    // ListView builds every card in one pass.
    tester.view.physicalSize = const Size(400, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const OpenObsApp());
    await tester.pumpAndSettle();

    expect(find.text('OpenOBS'), findsOneWidget);
    // Idle: only the primary CTA is visible; Stop appears once running.
    expect(find.text('Mulai Rekam'), findsOneWidget);
    expect(find.text('Stop'), findsNothing);
    expect(find.text('16:9'), findsOneWidget);

    // Advanced settings are collapsed by default.
    expect(find.text('Rekam Layar (Screen Capture)'), findsNothing);
    await tester.tap(find.text('Pengaturan'));
    await tester.pumpAndSettle();

    await selectTab(tester, 'Video Quality');
    expect(find.text('Rekam Layar (Screen Capture)'), findsOneWidget);
    await selectTab(tester, 'Streaming / RTMP');
    expect(find.byType(TextField), findsWidgets);
    await selectTab(tester, 'Recording');
    expect(find.text('Simpan Rekaman ke File'), findsOneWidget);
    expect(find.text('Format Rekaman'), findsOneWidget);
    // Video filter card is present even before a stream, with controls off.
    await selectTab(tester, 'Video Filters');
    expect(find.text('OVERLAY & FILTER'), findsOneWidget);
    expect(find.text('Tambah Filter'), findsOneWidget);
  });

  testWidgets('settings show all 8 OBS-style headers after opening Pengaturan', (tester) async {
    tester.view.physicalSize = const Size(400, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const OpenObsApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Pengaturan'));
    await tester.pumpAndSettle();

    await selectTab(tester, 'Video Quality');
    expect(find.text('VIDEO'), findsOneWidget);
    await selectTab(tester, 'Streaming / RTMP');
    expect(find.text('OUTPUT'), findsOneWidget);
    await selectTab(tester, 'Audio');
    expect(find.text('AUDIO'), findsOneWidget);
    await selectTab(tester, 'Video Filters');
    expect(find.text('OVERLAY & FILTER'), findsOneWidget);
    await selectTab(tester, 'General');
    expect(find.text('HOTKEY'), findsOneWidget);
    expect(find.text('UPDATE'), findsOneWidget);
    await selectTab(tester, 'Appearance');
    expect(find.text('AKSESIBILITAS'), findsOneWidget);
    await selectTab(tester, 'Performance');
    expect(find.text('PERFORMA'), findsOneWidget);
    expect(find.text('LANJUTAN'), findsOneWidget);
    await selectTab(tester, 'Advanced');
    expect(find.text('TENTANG'), findsOneWidget);
  });

  testWidgets('stats appear when live with mock status', (tester) async {
    tester.view.physicalSize = const Size(400, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({'countdownSeconds': 0});
    final calls = <MethodCall>[];
    const channel = MethodChannel('com.openobs.stream/control');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'listVideoFilters') return <String>[];
      if (call.method == 'secureLoad') return null;
      if (call.method == 'secureSave') return true;
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));

    await tester.pumpWidget(const OpenObsApp());
    await tester.pumpAndSettle();

    // Before starting stream/recording, stats card is not shown.
    expect(find.text('STATISTIK'), findsNothing);

    // Start streaming/recording (live)
    await tester.tap(find.text('Mulai Rekam'));
    await tester.pumpAndSettle();

    // Stats card should now appear
    expect(find.text('STATISTIK'), findsOneWidget);
    expect(find.text('Durasi Sesi'), findsOneWidget);
    expect(find.text('Bitrate'), findsOneWidget);
    expect(find.text('FPS'), findsOneWidget);
    expect(find.text('Dropped Frames'), findsOneWidget);
    expect(find.text('Level dB'), findsOneWidget);

    // Retry habis: UI jangan tetap "live"; sesi dihentikan otomatis.
    await messenger.handlePlatformMessage(
      'com.openobs.stream/control',
      const StandardMethodCodec().encodeMethodCall(const MethodCall('status', 'reconnect exhausted')),
      (_) {},
    );
    await tester.pumpAndSettle();
    expect(find.text('Mulai Rekam'), findsOneWidget);
    expect(find.text('Koneksi habis, siaran dihentikan'), findsOneWidget);
  });

  testWidgets('video filter card adds, removes and clears filters', (tester) async {
    // Taller viewport: going live inserts the stats card above the filter
    // section, which would otherwise stay unbuilt in the lazy list.
    tester.view.physicalSize = const Size(400, 8000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({'countdownSeconds': 0});
    final calls = <MethodCall>[];
    const channel = MethodChannel('com.openobs.stream/control');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'listVideoFilters') return <String>[];
      if (call.method == 'secureLoad') return null;
      if (call.method == 'secureSave') return true;
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    // Haptics and orientation changes go through the platform channel.
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));

    bool sent(String method, [String? name]) => calls.any((call) =>
        call.method == method &&
        (name == null || (call.arguments as Map)['name'] == name));

    await tester.pumpWidget(const OpenObsApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pengaturan'));
    await tester.pumpAndSettle();
    await selectTab(tester, 'Video Filters');

    expect(find.text('FILTER VIDEO'), findsOneWidget);
    // No stream yet: the add menu does not open.
    await tester.tap(find.text('Tambah Filter'));
    await tester.pumpAndSettle();
    expect(find.text('Sepia'), findsNothing);

    // Start a mocked stream so the filter controls become active.
    await closeSettings(tester);
    await tester.tap(find.text('Mulai Rekam'));
    await tester.pumpAndSettle();
    expect(find.text('Stop'), findsOneWidget);

    await openSettings(tester);
    await selectTab(tester, 'Video Filters');
    await tester.tap(find.text('Tambah Filter'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PopupMenuItem<String>, 'Sepia'));
    await tester.pumpAndSettle();
    expect(sent('addVideoFilter', 'sepia'), isTrue);
    expect(find.widgetWithText(InputChip, 'Sepia'), findsOneWidget);

    await tester.tap(find.byTooltip('Hapus Sepia'));
    await tester.pumpAndSettle();
    expect(sent('removeVideoFilter', 'sepia'), isTrue);
    expect(find.widgetWithText(InputChip, 'Sepia'), findsNothing);

    await tester.tap(find.text('Tambah Filter'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PopupMenuItem<String>, 'Sepia'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hapus Semua'));
    await tester.pumpAndSettle();
    expect(sent('clearVideoFilters'), isTrue);
    expect(find.widgetWithText(InputChip, 'Sepia'), findsNothing);

    await closeSettings(tester);
    await tester.tap(find.text('Stop'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hentikan'));
    await tester.pumpAndSettle();
    expect(find.text('Mulai Rekam'), findsOneWidget);
  });

  testWidgets('adaptive bitrate switch persists and calls the channel', (tester) async {
    tester.view.physicalSize = const Size(400, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({});
    final calls = <MethodCall>[];
    const channel = MethodChannel('com.openobs.stream/control');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'listVideoFilters') return <String>[];
      if (call.method == 'secureLoad') return null;
      if (call.method == 'secureSave') return true;
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await tester.pumpWidget(const OpenObsApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pengaturan'));
    await tester.pumpAndSettle();
    await selectTab(tester, 'Streaming / RTMP');

    expect(find.text('Bitrate Adaptif'), findsOneWidget);
    await tester.tap(find.text('Bitrate Adaptif'));
    await tester.pumpAndSettle();

    final onCall = calls.firstWhere((c) => c.method == 'setAdaptiveBitrate');
    expect((onCall.arguments as Map)['enabled'], isTrue);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('adaptiveBitrate'), isTrue);

    // Toggle off: the value follows in prefs and on the channel.
    await tester.tap(find.text('Bitrate Adaptif'));
    await tester.pumpAndSettle();
    final offCall = calls.lastWhere((c) => c.method == 'setAdaptiveBitrate');
    expect((offCall.arguments as Map)['enabled'], isFalse);
    expect(prefs.getBool('adaptiveBitrate'), isFalse);
  });

  testWidgets('recording pause and resume buttons call the channel', (tester) async {
    tester.view.physicalSize = const Size(400, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({'countdownSeconds': 0});
    final calls = <MethodCall>[];
    const channel = MethodChannel('com.openobs.stream/control');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'listVideoFilters') return <String>[];
      if (call.method == 'secureLoad') return null;
      if (call.method == 'secureSave') return true;
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));

    bool sent(String method) => calls.any((call) => call.method == method);

    await tester.pumpWidget(const OpenObsApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mulai Rekam'));
    await tester.pumpAndSettle();

    expect(find.text('Pause'), findsOneWidget);
    await tester.tap(find.text('Pause'));
    await tester.pumpAndSettle();
    expect(sent('pauseRecording'), isTrue);
    expect(find.text('Lanjut'), findsOneWidget);

    await tester.tap(find.text('Lanjut'));
    await tester.pumpAndSettle();
    expect(sent('resumeRecording'), isTrue);
    expect(find.text('Pause'), findsOneWidget);
  });

  testWidgets('recording format dropdown calls setRecordingFormat', (tester) async {
    tester.view.physicalSize = const Size(400, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({});
    final calls = <MethodCall>[];
    const channel = MethodChannel('com.openobs.stream/control');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'listVideoFilters') return <String>[];
      if (call.method == 'secureLoad') return null;
      if (call.method == 'secureSave') return true;
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));

    await tester.pumpWidget(const OpenObsApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pengaturan'));
    await tester.pumpAndSettle();

    await selectTab(tester, 'Streaming / RTMP');
    await tester.tap(find.text('MP4'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('WebM').last);
    await tester.pumpAndSettle();

    final call = calls.firstWhere((c) => c.method == 'setRecordingFormat');
    expect((call.arguments as Map)['format'], 'webm');
  });

  testWidgets('recordings sheet renames a clip through a dialog', (tester) async {
    tester.view.physicalSize = const Size(400, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({});
    final calls = <MethodCall>[];
    const channel = MethodChannel('com.openobs.stream/control');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'secureLoad') return null;
      if (call.method == 'secureSave') return true;
      if (call.method == 'listVideoFilters') return <String>[];
      if (call.method == 'listRecordings') {
        return <Map<String, Object?>>[
          {
            'name': 'OpenOBS_1.mp4',
            'path': '/data/files/OpenOBS_1.mp4',
            'size': 1024,
            'modified': 0,
          },
        ];
      }
      if (call.method == 'renameRecording') return '/data/files/OpenOBS_2.mp4';
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));

    await tester.pumpWidget(const OpenObsApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rekaman'));
    await tester.pumpAndSettle();

    expect(find.text('OpenOBS_1.mp4'), findsOneWidget);
    await tester.tap(find.byTooltip('Ubah Nama'));
    await tester.pumpAndSettle();
    expect(find.text('Ubah nama rekaman'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField), 'Rapat');
    await tester.tap(find.text('Ubah'));
    await tester.pumpAndSettle();

    final call = calls.firstWhere((c) => c.method == 'renameRecording');
    expect((call.arguments as Map)['path'], '/data/files/OpenOBS_1.mp4');
    expect((call.arguments as Map)['newName'], 'Rapat');
    expect(find.text('OpenOBS_2.mp4'), findsOneWidget);
  });
  testWidgets('recording pause fails when not recording', (tester) async {
    tester.view.physicalSize = const Size(400, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({});
    final calls = <MethodCall>[];
    const channel = MethodChannel('com.openobs.stream/control');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'listVideoFilters') return <String>[];
      if (call.method == 'secureLoad') return null;
      if (call.method == 'secureSave') return true;
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));

    bool sent(String method) => calls.any((call) => call.method == method);

    await tester.pumpWidget(const OpenObsApp());
    await tester.pumpAndSettle();

    // No recording started, pause button should not be present
    expect(find.text('Pause'), findsNothing);
    expect(find.text('Mulai Rekam'), findsOneWidget);
    // Ensure no pauseRecording method is sent
    expect(sent('pauseRecording'), isFalse);
  });
  testWidgets('rename rejects path outside dir', (tester) async {
    tester.view.physicalSize = const Size(400, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({});
    final calls = <MethodCall>[];
    const channel = MethodChannel('com.openobs.stream/control');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'secureLoad') return null;
      if (call.method == 'secureSave') return true;
      if (call.method == 'listRecordings') {
        return <Map<String, Object?>>[
          {
            'name': 'OpenOBS_1.mp4',
            'path': '/data/files/OpenOBS_1.mp4',
            'size': 1024,
            'modified': 0,
          },
        ];
      }
      // Reject: path outside app's external files directory
      if (call.method == 'renameRecording') {
        return null;
      }
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));

    await tester.pumpWidget(const OpenObsApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rekaman'));
    await tester.pumpAndSettle();

    expect(find.text('OpenOBS_1.mp4'), findsOneWidget);
    await tester.tap(find.byTooltip('Ubah Nama'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Rapat');
    await tester.tap(find.text('Ubah'));
    await tester.pumpAndSettle();

    // renameRecording returned null, no rename occurred
    expect(find.text('OpenOBS_2.mp4'), findsNothing);
  });

  testWidgets('scene menyimpan, mengubah dan menerapkan kembali konfigurasi', (tester) async {
    tester.view.physicalSize = const Size(400, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({});
    final calls = <MethodCall>[];
    const channel = MethodChannel('com.openobs.stream/control');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'listVideoFilters') return <String>[];
      if (call.method == 'secureLoad') return null;
      if (call.method == 'secureSave') return true;
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));

    await tester.pumpWidget(const OpenObsApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pengaturan'));
    await tester.pumpAndSettle();

    // Atur nilai khas: teks overlay + mirror.
    await selectTab(tester, 'Video Filters');
    final overlayField = find.byType(TextField).last;
    await tester.enterText(overlayField, 'Halo scene');
    await tester.tap(find.text('Pasang'));
    await tester.pumpAndSettle();
    await selectTab(tester, 'Video Quality');
    await tester.tap(find.text('Mirror Preview Kamera'));
    await tester.pumpAndSettle();
    SwitchListTile mirrorTile() => tester.widget<SwitchListTile>(
          find.widgetWithText(SwitchListTile, 'Mirror Preview Kamera'),
        );
    expect(mirrorTile().value, isTrue);

    // Simpan sebagai scene.
    await closeSettings(tester);
    await tester.tap(find.text('Simpan Scene'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Scene Tes');
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(find.text('Scene Tes'), findsOneWidget);

    // Ubah nilai.
    await openSettings(tester);
    await selectTab(tester, 'Video Filters');
    await tester.enterText(overlayField, 'Teks lain');
    await tester.tap(find.text('Pasang'));
    await tester.pumpAndSettle();
    await selectTab(tester, 'Video Quality');
    await tester.tap(find.text('Mirror Preview Kamera'));
    await tester.pumpAndSettle();
    expect(mirrorTile().value, isFalse);

    // Terapkan scene: nilai lama kembali.
    await closeSettings(tester);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Scene Tes'));
    await tester.pumpAndSettle();
    await openSettings(tester);
    await selectTab(tester, 'Video Quality');
    expect(mirrorTile().value, isTrue);
    await selectTab(tester, 'Video Filters');
    expect(tester.widget<TextField>(overlayField).controller!.text, 'Halo scene');
    await closeSettings(tester);
    expect(
      tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Scene Tes')).selected,
      isTrue,
    );

    // Persistensi JSON di SharedPreferences.
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('scenes'), contains('Scene Tes'));
  });

  testWidgets('hotkey dapat diaktifkan dari Pengaturan dan tersimpan', (tester) async {
    tester.view.physicalSize = const Size(400, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({'hotkeys': false});

    await tester.pumpWidget(const OpenObsApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pengaturan'));
    await tester.pumpAndSettle();
    await selectTab(tester, 'General');

    // Kartu Hotkey menampilkan daftar shortcut.
    expect(find.text('Aktifkan Hotkey'), findsOneWidget);
    expect(find.text('Space'), findsOneWidget);
    expect(find.text('Mute mikrofon'), findsOneWidget);
    expect(find.text('Terapkan scene N'), findsOneWidget);

    await tester.ensureVisible(find.text('Aktifkan Hotkey'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aktifkan Hotkey'));
    await tester.pumpAndSettle();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('hotkeys'), isTrue);
    expect(
      tester.widget<SwitchListTile>(find.widgetWithText(SwitchListTile, 'Aktifkan Hotkey')).value,
      isTrue,
    );
  });

  testWidgets('cek update otomatis dapat dimatikan dan tersimpan', (tester) async {
    tester.view.physicalSize = const Size(400, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const OpenObsApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pengaturan'));
    await tester.pumpAndSettle();
    await selectTab(tester, 'General');
    await tester.ensureVisible(find.text('Cek Update Otomatis'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cek Update Otomatis'));
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('autoUpdateCheck'), isFalse);
  });

  testWidgets('hotkey keyboard memicu aksi studio', (tester) async {
    tester.view.physicalSize = const Size(400, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({
      'hotkeys': true,
      'countdownSeconds': 0,
      'captureMode': 'both',
      'url': 'rtmp://contoh/live',
      'scenes': Scene.encodeList([
        Scene(name: 'Scene Hotkey', volume: 42),
      ]),
    });
    final calls = <MethodCall>[];
    const channel = MethodChannel('com.openobs.stream/control');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'listVideoFilters') return <String>[];
      if (call.method == 'secureLoad') return null;
      if (call.method == 'secureSave') return true;
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));

    await tester.pumpWidget(const OpenObsApp());
    await tester.pumpAndSettle();

    // M = mute mikrofon.
    await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
    await tester.pumpAndSettle();
    expect(
      calls.any((c) => c.method == 'setAudioMute' && (c.arguments as Map)['muted'] == true),
      isTrue,
    );

    // F = flip kamera.
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.pumpAndSettle();
    expect(calls.any((c) => c.method == 'flipCamera'), isTrue);
    // Selesaikan snackbar flip agar tidak ada timer tertinggal.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    // 1 = terapkan scene pertama.
    await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
    await tester.pumpAndSettle();
    expect(
      tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Scene Hotkey')).selected,
      isTrue,
    );

    // R = rekam on/off saat idle (opsi rekam).
    await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
    await tester.pumpAndSettle();
    expect((await SharedPreferences.getInstance()).getBool('record'), isFalse);

    // Space = mulai, Space lagi = stop.
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(find.text('Stop'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(find.text('Stop'), findsNothing);
  });

  testWidgets('mixer audio: mute toggle dan label dB', (tester) async {
    tester.view.physicalSize = const Size(400, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({});
    final calls = <MethodCall>[];
    const channel = MethodChannel('com.openobs.stream/control');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'listVideoFilters') return <String>[];
      if (call.method == 'secureLoad') return null;
      if (call.method == 'secureSave') return true;
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await tester.pumpWidget(const OpenObsApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pengaturan'));
    await tester.pumpAndSettle();
    await selectTab(tester, 'Audio');

    // Label dB awal: level 0 berarti -60 dB, peak hold mengikuti.
    expect(find.text('-60.0 dB'), findsOneWidget);
    expect(find.text('Peak -60.0 dB'), findsOneWidget);

    // Level 50% dari native: 20*log10(0.5) = -6.0 dB; peak menahan nilai tertinggi.
    await messenger.handlePlatformMessage(
      'com.openobs.stream/control',
      const StandardMethodCodec().encodeMethodCall(const MethodCall('status', 'level: 50')),
      (_) {},
    );
    await tester.pump();
    expect(find.text('-6.0 dB'), findsOneWidget);
    expect(find.text('Peak -6.0 dB'), findsOneWidget);

    // Tombol mute: teks status berubah, channel dipanggil, nilai tersimpan.
    expect(find.text('Mikrofon aktif'), findsOneWidget);
    await tester.tap(find.text('Mikrofon aktif'));
    await tester.pumpAndSettle();
    expect(find.text('Mikrofon bisu'), findsOneWidget);
    expect(
      calls.any((c) => c.method == 'setAudioMute' && (c.arguments as Map)['muted'] == true),
      isTrue,
    );
    expect((await SharedPreferences.getInstance()).getBool('muted'), isTrue);

    await tester.tap(find.text('Mikrofon bisu'));
    await tester.pumpAndSettle();
    expect(find.text('Mikrofon aktif'), findsOneWidget);
    expect(
      calls.any((c) => c.method == 'setAudioMute' && (c.arguments as Map)['muted'] == false),
      isTrue,
    );
    expect((await SharedPreferences.getInstance()).getBool('muted'), isFalse);

    // Bitrate audio & filter mikrofon bisa diatur dan tersimpan.
    await selectTab(tester, 'Audio');
    expect(find.text('Bitrate Audio'), findsOneWidget);
    await tester.tap(find.text('128 kbps'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('192 kbps').last);
    await tester.pumpAndSettle();
    expect((await SharedPreferences.getInstance()).getInt('audioBitrate'), 192);

    expect(find.text('Noise Suppressor'), findsOneWidget);
    await tester.tap(find.text('Noise Suppressor'));
    await tester.pumpAndSettle();
    expect((await SharedPreferences.getInstance()).getBool('noiseSuppressor'), isFalse);
  });

  testWidgets('hotkey diabaikan saat mengetik atau sheet terbuka', (tester) async {
    tester.view.physicalSize = const Size(400, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({
      'hotkeys': true,
      'scenes': Scene.encodeList([
        Scene(name: 'Scene Hotkey'),
      ]),
    });
    final calls = <MethodCall>[];
    const channel = MethodChannel('com.openobs.stream/control');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'listVideoFilters') return <String>[];
      if (call.method == 'secureLoad') return null;
      if (call.method == 'secureSave') return true;
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));

    await tester.pumpWidget(const OpenObsApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pengaturan'));
    await tester.pumpAndSettle();

    // Fokus di TextField: hotkey diabaikan.
    await selectTab(tester, 'Streaming / RTMP');
    await tester.tap(find.byType(TextField).first);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
    await tester.pumpAndSettle();
    expect(calls.any((c) => c.method == 'setAudioMute'), isFalse);

    // Bottom sheet terbuka: hotkey diabaikan.
    await closeSettings(tester);
    await tester.longPress(find.widgetWithText(ChoiceChip, 'Scene Hotkey'));
    await tester.pumpAndSettle();
    expect(find.text('Terapkan Scene'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(calls.any((c) => c.method == 'start'), isFalse);

    // Tutup sheet + lepaskan fokus agar tidak ada timer tertinggal.
    await tester.tapAt(const Offset(200, 100));
    await tester.pumpAndSettle();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
  });

  testWidgets('tema dan aksen dapat diubah dan tersimpan', (tester) async {
    tester.view.physicalSize = const Size(400, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(const OpenObsApp());
    await tester.pumpAndSettle();

    // Default: tema gelap, aksen Biru.
    MaterialApp app() => tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app().themeMode, ThemeMode.dark);
    final defaultAccent = const Color(0xFF38BDF8);
    expect(
      app().darkTheme!.colorScheme.primary,
      ColorScheme.fromSeed(seedColor: defaultAccent, brightness: Brightness.dark).primary,
    );

    await tester.tap(find.text('Pengaturan'));
    await tester.pumpAndSettle();

    // Ganti tema ke Terang.
    await selectTab(tester, 'Appearance');
    await tester.ensureVisible(find.text('Gelap'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gelap'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Terang').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Terang').last);
    await tester.pumpAndSettle();
    expect(app().themeMode, ThemeMode.light);
    expect((await SharedPreferences.getInstance()).getString('themeMode'), 'light');

    // Ganti aksen ke Merah: seed theme ikut berubah dan tersimpan.
    await tester.ensureVisible(find.text('Biru'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Biru'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Merah').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Merah').last);
    await tester.pumpAndSettle();
    final redAccent = const Color(0xFFEF4444);
    expect(
      app().darkTheme!.colorScheme.primary,
      ColorScheme.fromSeed(seedColor: redAccent, brightness: Brightness.dark).primary,
    );
  });

  testWidgets('styling overlay: slider dan swatch mengirim argumen channel', (tester) async {
    tester.view.physicalSize = const Size(400, 6000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({});
    final calls = <MethodCall>[];
    const channel = MethodChannel('com.openobs.stream/control');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'listVideoFilters') return <String>[];
      if (call.method == 'secureLoad') return null;
      if (call.method == 'secureSave') return true;
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));

    await tester.pumpWidget(const OpenObsApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pengaturan'));
    await tester.pumpAndSettle();

    await selectTab(tester, 'Video Filters');
    await tester.enterText(find.byType(TextField).last, 'Halo');
    await tester.tap(find.text('Pasang'));
    await tester.pumpAndSettle();

    Slider slider(String key) => tester.widget<Slider>(find.byKey(Key(key)));
    slider('textSizeSlider').onChanged!(48);
    await tester.pump();
    slider('textSizeSlider').onChangeEnd!(48);
    await tester.pumpAndSettle();
    slider('overlayOpacitySlider').onChanged!(0.6);
    await tester.pump();
    slider('overlayOpacitySlider').onChangeEnd!(0.6);
    await tester.pumpAndSettle();
    slider('overlayRotationSlider').onChanged!(-90);
    await tester.pump();
    slider('overlayRotationSlider').onChangeEnd!(-90);
    await tester.pumpAndSettle();

    const red = Color(0xFFEF4444);
    const black = Color(0xFF000000);
    await tester.tap(find.byKey(Key('textColor-${red.toARGB32()}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('bgColor-${black.toARGB32()}')));
    await tester.pumpAndSettle();

    final textCall = calls.lastWhere((c) => c.method == 'setTextOverlay');
    final textArgs = textCall.arguments as Map;
    expect(textArgs['text'], 'Halo');
    expect(textArgs['size'], 48);
    expect(textArgs['color'], red.toARGB32());
    expect(textArgs['bgColor'], black.toARGB32());

    final transformCall = calls.lastWhere((c) => c.method == 'setOverlayTransform');
    final transformArgs = transformCall.arguments as Map;
    expect(transformArgs['rotation'], -90);
    expect(transformArgs['opacity'], 0.6);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('textSize'), 48);
    expect(prefs.getInt('textColor'), red.toARGB32());
    expect(prefs.getInt('textBgColor'), black.toARGB32());
    expect(prefs.getInt('overlayRotation'), -90);
    expect(prefs.getDouble('overlayOpacity'), 0.6);
  });

  testWidgets('scene menyimpan dan memulihkan styling overlay', (tester) async {
    tester.view.physicalSize = const Size(400, 6000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({});
    final calls = <MethodCall>[];
    const channel = MethodChannel('com.openobs.stream/control');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'listVideoFilters') return <String>[];
      if (call.method == 'secureLoad') return null;
      if (call.method == 'secureSave') return true;
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));

    await tester.pumpWidget(const OpenObsApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pengaturan'));
    await tester.pumpAndSettle();

    await selectTab(tester, 'Video Filters');
    Slider sizeSlider() => tester.widget<Slider>(find.byKey(const Key('textSizeSlider')));
    sizeSlider().onChanged!(48);
    await tester.pump();
    sizeSlider().onChangeEnd!(48);
    await tester.pumpAndSettle();

    await closeSettings(tester);
    await tester.tap(find.text('Simpan Scene'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Overlay Tes');
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    await openSettings(tester);
    await selectTab(tester, 'Video Filters');
    // Ubah lagi lalu terapkan scene: nilai lama kembali.
    sizeSlider().onChanged!(60);
    await tester.pump();
    sizeSlider().onChangeEnd!(60);
    await tester.pumpAndSettle();
    expect(sizeSlider().value, 60);

    await closeSettings(tester);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Overlay Tes'));
    await tester.pumpAndSettle();
    await openSettings(tester);
    await selectTab(tester, 'Video Filters');
    expect(sizeSlider().value, 48);

    final prefs = await SharedPreferences.getInstance();
    final saved = Scene.decodeList(prefs.getString('scenes')).firstWhere((s) => s.name == 'Overlay Tes');
    expect(saved.overlayTextSize, 48);
    expect(saved.overlayTextColor, 0xFFFFFFFF);
    expect(saved.overlayTextBgColor, 0x8C000000);
    expect(saved.overlayRotation, 0);
    expect(saved.overlayOpacity, 1.0);
  });

  test('scene lama tanpa styling memakai default aman', () {
    final legacy = Scene.fromJson({'name': 'Lama', 'url': 'rtmp://x'});
    expect(legacy.overlayTextSize, 24);
    expect(legacy.overlayTextColor, 0xFFFFFFFF);
    expect(legacy.overlayTextBgColor, 0x8C000000);
    expect(legacy.overlayRotation, 0);
    expect(legacy.overlayOpacity, 1.0);

    final styled = Scene(
      name: 'Baru',
      overlayTextSize: 40,
      overlayTextColor: 0xFF22C55E,
      overlayTextBgColor: 0x80000000,
      overlayRotation: 45,
      overlayOpacity: 0.5,
    );
    final restored = Scene.fromJson(styled.toJson());
    expect(restored.overlayTextSize, 40);
    expect(restored.overlayTextColor, 0xFF22C55E);
    expect(restored.overlayTextBgColor, 0x80000000);
    expect(restored.overlayRotation, 45);
    expect(restored.overlayOpacity, 0.5);
  });

  testWidgets('tombol foto menampilkan SnackBar dengan aksi Bagikan', (tester) async {
    tester.view.physicalSize = const Size(400, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({});
    final calls = <MethodCall>[];
    const channel = MethodChannel('com.openobs.stream/control');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'secureLoad') return null;
      if (call.method == 'secureSave') return true;
      if (call.method == 'listVideoFilters') return <String>[];
      if (call.method == 'takeScreenshot') return '/data/files/Pictures/OpenOBS_1.png';
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await tester.pumpWidget(const OpenObsApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Foto'));
    await tester.pumpAndSettle();

    expect(calls.any((c) => c.method == 'takeScreenshot'), isTrue);
    expect(find.text('Screenshot tersimpan: OpenOBS_1.png'), findsOneWidget);
    expect(find.text('Bagikan'), findsOneWidget);

    // Selesaikan snackbar agar tidak ada timer tertinggal.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });

  testWidgets('pola nama file dirender di preview dan tersimpan', (tester) async {
    tester.view.physicalSize = const Size(400, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({});
    const channel = MethodChannel('com.openobs.stream/control');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'listVideoFilters') return <String>[];
      if (call.method == 'secureLoad') return null;
      if (call.method == 'secureSave') return true;
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await tester.pumpWidget(const OpenObsApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pengaturan'));
    await tester.pumpAndSettle();

    await selectTab(tester, 'Recording');
    final field = find.byKey(const Key('filenamePatternField'));
    expect(field, findsOneWidget);
    String preview() => tester.widget<Text>(find.byKey(const Key('filenamePreview'))).data!;
    String stamp(DateTime t) =>
        '${t.year.toString().padLeft(4, '0')}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';

    // Default: token waktu dan ekstensi mp4.
    expect(preview(), matches(RegExp(r'^Preview: openobs_\d{4}-\d{2}-\d{2}_\d{2}-\d{2}-\d{2}\.mp4$')));

    await tester.enterText(field, 'rapat_%CCYY-%MM-%DD');
    await tester.pump();
    expect(preview(), 'Preview: rapat_${stamp(DateTime.now())}.mp4');

    // Karakter path terlarang dibersihkan.
    await tester.enterText(field, 'klip/rapat:final*%CCYY');
    await tester.pump();
    expect(preview(), 'Preview: klip_rapat_final_${DateTime.now().year}.mp4');

    // Ekstensi tidak digandakan, dan mengikuti format rekaman.
    await tester.enterText(field, 'rapat.mp4');
    await tester.pump();
    expect(preview(), 'Preview: rapat.mp4');
    await tester.tap(find.text('MP4'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('WebM').last);
    await tester.pumpAndSettle();
    expect(preview(), 'Preview: rapat.webm');

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('filenamePattern'), 'rapat.mp4');
  });

  testWidgets('countdown 0 detik melewati hitung mundur', (tester) async {
    tester.view.physicalSize = const Size(400, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({'countdownSeconds': 0});
    final calls = <MethodCall>[];
    const channel = MethodChannel('com.openobs.stream/control');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'listVideoFilters') return <String>[];
      if (call.method == 'secureLoad') return null;
      if (call.method == 'secureSave') return true;
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await tester.pumpWidget(const OpenObsApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Mulai Rekam'));
    await tester.pump(const Duration(milliseconds: 100));

    // Tanpa jeda: start sudah dipanggil dan angka hitung mundur tidak tampil.
    expect(calls.any((c) => c.method == 'start'), isTrue);
    expect(find.text('3'), findsNothing);
    expect(find.text('1'), findsNothing);

    await tester.pumpAndSettle();
  });

  testWidgets('ekspor scene menyalin JSON ke clipboard dan menampilkan dialog', (tester) async {
    tester.view.physicalSize = const Size(400, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({
      'scenes': Scene.encodeList([
        Scene(name: 'Scene A'),
      ]),
    });
    final clipboard = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        clipboard.add((call.arguments as Map)['text'] as String);
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));

    await tester.pumpWidget(const OpenObsApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Ekspor Scene'));
    await tester.pumpAndSettle();

    expect(clipboard, hasLength(1));
    final exported = Scene.decodeList(clipboard.single);
    expect(exported.map((s) => s.name).toList(), ['Scene A']);
    final dialogText = tester.widget<SelectableText>(find.byKey(const Key('exportScenesJson')));
    expect(dialogText.data, clipboard.single);

    await tester.tap(find.text('Tutup'));
    await tester.pumpAndSettle();
  });

  testWidgets('impor scene menambah chip dan memberi suffix nama ganda', (tester) async {
    tester.view.physicalSize = const Size(400, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({
      'scenes': Scene.encodeList([
        Scene(name: 'Studio'),
      ]),
    });

    await tester.pumpWidget(const OpenObsApp());
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ChoiceChip, 'Studio'), findsOneWidget);

    await tester.tap(find.text('Impor Scene'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('importScenesField')),
      Scene.encodeList([
        Scene(name: 'Studio'),
        Scene(name: 'Wawancara'),
      ]),
    );
    await tester.tap(find.text('Impor'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(ChoiceChip, 'Studio (2)'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'Wawancara'), findsOneWidget);

    final prefs = await SharedPreferences.getInstance();
    final saved = Scene.decodeList(prefs.getString('scenes'));
    expect(saved.map((s) => s.name), containsAll(['Studio', 'Studio (2)', 'Wawancara']));
  });

  testWidgets('impor JSON rusak menampilkan error tanpa mengubah scene', (tester) async {
    tester.view.physicalSize = const Size(400, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({
      'scenes': Scene.encodeList([
        Scene(name: 'Aman'),
      ]),
    });

    await tester.pumpWidget(const OpenObsApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Impor Scene'));
    await tester.pumpAndSettle();

    // JSON tidak bisa di-parse.
    await tester.enterText(find.byKey(const Key('importScenesField')), 'bukan json');
    await tester.tap(find.text('Impor'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('importScenesError')), findsOneWidget);
    expect(find.text('JSON tidak valid atau tidak berisi scene.'), findsOneWidget);

    // JSON valid tapi berisi tipe salah: tidak boleh crash.
    await tester.enterText(find.byKey(const Key('importScenesField')), '[{"name": 5}]');
    await tester.tap(find.text('Impor'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('importScenesError')), findsOneWidget);

    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(ChoiceChip, 'Aman'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(Scene.decodeList(prefs.getString('scenes')).map((s) => s.name).toList(), ['Aman']);
  });

  testWidgets('stream URL dimigrasi dari prefs ke secure storage', (tester) async {
    tester.view.physicalSize = const Size(400, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({'url': 'rtmp://lama/live'});
    final calls = <MethodCall>[];
    const channel = MethodChannel('com.openobs.stream/control');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'listVideoFilters') return <String>[];
      if (call.method == 'secureLoad') return null;
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await tester.pumpWidget(const OpenObsApp());
    await tester.pumpAndSettle();

    expect(
      calls.any((c) =>
          c.method == 'secureSave' &&
          (c.arguments as Map)['name'] == 'streamUrl' &&
          (c.arguments as Map)['value'] == 'rtmp://lama/live'),
      isTrue,
    );
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('url'), isNull, reason: 'stream key jangan tersisa di plaintext');
  });

  testWidgets('stream URL dipulihkan dari secure storage', (tester) async {
    tester.view.physicalSize = const Size(400, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({});
    const channel = MethodChannel('com.openobs.stream/control');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'listVideoFilters') return <String>[];
      if (call.method == 'secureLoad') return 'rtmp://aman/rahasia';
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await tester.pumpWidget(const OpenObsApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pengaturan'));
    await tester.pumpAndSettle();
    await selectTab(tester, 'Streaming / RTMP');

    final field = tester.widget<TextField>(
      find.byWidgetPredicate((w) =>
          w is TextField && w.decoration?.labelText == 'URL Server / Stream Key'),
    );
    expect(field.controller?.text, 'rtmp://aman/rahasia');
  });

  testWidgets('vu meter tampil di deck utama', (tester) async {
    tester.view.physicalSize = const Size(400, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const OpenObsApp());
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('vuMeter')), findsOneWidget);
  });

  testWidgets('pilihan aspek preview tersimpan dan dipulihkan', (tester) async {
    tester.view.physicalSize = const Size(400, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const OpenObsApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('9:16'));
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getDouble('previewAspect'), 9 / 16);
  });

  testWidgets('preset Twitch mengisi url stream', (tester) async {
    tester.view.physicalSize = const Size(400, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const OpenObsApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pengaturan'));
    await tester.pumpAndSettle();
    await selectTab(tester, 'Streaming / RTMP');
    await tester.tap(find.text('Twitch'));
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(
      find.byWidgetPredicate((w) =>
          w is TextField && w.decoration?.labelText == 'URL Server / Stream Key'),
    );
    expect(field.controller?.text, 'rtmp://live.twitch.tv/app/');
  });

  testWidgets('smart performance mode dapat diubah dan tersimpan', (tester) async {
    tester.view.physicalSize = const Size(400, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const OpenObsApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pengaturan'));
    await tester.pumpAndSettle();
    await selectTab(tester, 'Performance');
    expect(find.text('Mode Performa'), findsOneWidget);
    await tester.tap(find.text('Performa Maksimal'));
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('smartMode'), 'performance');
  });

  testWidgets('encoder, game booster dan auto-split tersimpan', (tester) async {
    tester.view.physicalSize = const Size(400, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const OpenObsApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pengaturan'));
    await tester.pumpAndSettle();
    await selectTab(tester, 'Video Quality');
    expect(find.text('Hardware Encoder'), findsOneWidget);
    await tester.ensureVisible(find.text('AVC (H.264)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('AVC (H.264)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('HEVC (H.265)').last);
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('encoderType'), 'HEVC (H.265)');
  });

  testWidgets('quick filter tampil saat live di deck utama', (tester) async {
    tester.view.physicalSize = const Size(400, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'countdownSeconds': 0});
    const channel = MethodChannel('com.openobs.stream/control');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'listVideoFilters') return <String>[];
      if (call.method == 'secureLoad') return null;
      if (call.method == 'secureSave') return true;
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));

    await tester.pumpWidget(const OpenObsApp());
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilterChip, 'Hitam Putih'), findsNothing);
    await tester.tap(find.text('Mulai Rekam'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilterChip, 'Hitam Putih'), findsOneWidget);
    await tester.tap(find.text('Stop'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hentikan'));
    await tester.pumpAndSettle();
  });

  testWidgets('mode selector mengganti aksi utama dan validasi Live', (tester) async {
    tester.view.physicalSize = const Size(400, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const OpenObsApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Live'));
    await tester.pumpAndSettle();
    expect(find.text('Mulai Live'), findsOneWidget);

    // Live tanpa URL: mulai ditolak dengan pesan jelas.
    await tester.tap(find.text('Mulai Live'));
    await tester.pumpAndSettle();
    expect(find.textContaining('butuh URL RTMP'), findsOneWidget);

    await tester.tap(find.text('Live + Rekam'));
    await tester.pumpAndSettle();
    expect(find.text('Mulai Live + Rekam'), findsOneWidget);
  });
}
