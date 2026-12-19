import 'dart:async';
import 'dart:io';
import 'dart:ui' show FontFeature;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:openobs_stream/openobs_stream.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'guide_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Color(0xFF151515),
    statusBarIconBrightness: Brightness.light,
  ));
  runApp(const OpenObsApp());
}

/// OBS-style dark palette.
const _bg = Color(0xFF1E1E1E);
const _panel = Color(0xFF252525);
const _panelHigh = Color(0xFF2E2E2E);
const _accent = Color(0xFF63C6FF);
const _liveRed = Color(0xFFE53935);

class OpenObsApp extends StatelessWidget {
  const OpenObsApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'OpenOBS Mobile',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorSchemeSeed: _accent,
        scaffoldBackgroundColor: _bg,
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF151515),
          elevation: 0,
          titleTextStyle: TextStyle(
            color: Colors.white,
            fontSize: 17,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.4,
          ),
        ),
        switchTheme: SwitchThemeData(
          thumbColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? _accent : Colors.grey,
          ),
          trackColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? _accent.withAlpha(80) : _panelHigh,
          ),
        ),
      ),
      home: const StudioScreen(),
    );
  }
}

class StudioScreen extends StatefulWidget {
  const StudioScreen({super.key});

  @override
  State<StudioScreen> createState() => _StudioScreenState();
}

class _StudioScreenState extends State<StudioScreen> {
  final _url = TextEditingController(text: 'rtmp://');
  String _status = 'idle';
  bool _screen = false;
  bool _record = true;
  bool _filters = true;
  String _stats = '';
  bool _live = false;
  QualityPreset _quality = QualityPreset.all[1];
  int _volume = 100;
  bool _muted = false;
  Duration _liveFor = Duration.zero;
  Timer? _ticker;
  int _fps = 0;
  int _dropped = 0;
  String _corner = 'topRight';
  int _overlayScale = 18;
  SharedPreferences? _prefs;

  @override
  void initState() {
    super.initState();
    _loadSettings();
    OpenObsStream.onStatus((status) {
      if (!mounted) return;
      setState(() {
        if (status.startsWith('stats:')) {
          final fps = RegExp(r'fps=(\d+)').firstMatch(status);
          final dropped = RegExp(r'dropped=(\d+)').firstMatch(status);
          _fps = int.tryParse(fps?.group(1) ?? '') ?? 0;
          _dropped = int.tryParse(dropped?.group(1) ?? '') ?? 0;
        } else if (status.startsWith('bitrate:') || status.startsWith('record')) {
          _stats = status;
        } else {
          _status = status;
          if (status == 'connected') _live = true;
        }
      });
    });
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _prefs = prefs;
      _url.text = prefs.getString('url') ?? _url.text;
      _quality = QualityPreset.all[(prefs.getInt('quality') ?? 1).clamp(0, QualityPreset.all.length - 1)];
      _filters = prefs.getBool('filters') ?? _filters;
      _record = prefs.getBool('record') ?? _record;
      _screen = prefs.getBool('screen') ?? _screen;
      _volume = prefs.getInt('volume') ?? _volume;
      _muted = prefs.getBool('muted') ?? _muted;
      _corner = prefs.getString('corner') ?? _corner;
      _overlayScale = prefs.getInt('overlayScale') ?? _overlayScale;
    });
  }

  void _saveSettings() {
    final prefs = _prefs;
    if (prefs == null) return;
    prefs.setString('url', _url.text.trim());
    prefs.setInt('quality', _quality.index);
    prefs.setBool('filters', _filters);
    prefs.setBool('record', _record);
    prefs.setBool('screen', _screen);
    prefs.setInt('volume', _volume);
    prefs.setBool('muted', _muted);
    prefs.setString('corner', _corner);
    prefs.setInt('overlayScale', _overlayScale);
  }

  void _startTicker() {
    _ticker?.cancel();
    _liveFor = Duration.zero;
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _liveFor += const Duration(seconds: 1));
    });
  }

  static String _fmt(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _url.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    try {
      final url = _url.text.trim();
      _saveSettings();
      final ok = _screen
          ? await OpenObsStream.startScreen(
              url,
              record: _record,
              filters: _filters,
              resolution: _quality.index,
              bitrate: _quality.bitrate,
            )
          : await OpenObsStream.start(
              url,
              record: _record,
              filters: _filters,
              resolution: _quality.index,
              bitrate: _quality.bitrate,
            );
      if (ok && mounted) {
        setState(() => _live = true);
        _startTicker();
        OpenObsStream.setAudioVolume(_volume);
        OpenObsStream.setAudioMute(_muted);
      }
    } on PlatformException catch (e) {
      setState(() => _status = 'error: ${e.message}');
    }
  }

  Future<void> _stop() async {
    try {
      await OpenObsStream.stop();
      _ticker?.cancel();
      _ticker = null;
      if (mounted) setState(() => _live = false);
    } on PlatformException catch (e) {
      setState(() => _status = 'error: ${e.message}');
    }
  }

  Widget get _preview => _screen
      ? const ColoredBox(
          color: Colors.black,
          child: Center(
            child: Text(
              'Mode layar: konten layar sedang dikirim',
              style: TextStyle(color: Colors.white70),
            ),
          ),
        )
      : !kIsWeb && Platform.isAndroid
          ? const AndroidView(viewType: OpenObsStream.previewViewType)
          : const ColoredBox(color: Colors.black);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: const BoxDecoration(color: _accent, shape: BoxShape.circle),
            ),
            const SizedBox(width: 8),
            const Text('OpenOBS Mobile'),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Panduan RTMP',
            icon: const Icon(Icons.help_outline),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const GuideScreen()),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
          // Preview + LIVE badge, OBS style.
          AspectRatio(
            aspectRatio: 16 / 9,
            child: GestureDetector(
              onTap: _screen
                  ? null
                  : () => showDialog<void>(
                        context: context,
                        builder: (dialogContext) => Dialog.fullscreen(
                          backgroundColor: Colors.black,
                          child: Stack(
                            children: [
                              Center(child: AspectRatio(aspectRatio: 16 / 9, child: _preview)),
                              Positioned(
                                top: 8,
                                right: 8,
                                child: IconButton(
                                  icon: const Icon(Icons.close, color: Colors.white),
                                  onPressed: () => Navigator.of(dialogContext).pop(),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.black,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: _live ? _liveRed : const Color(0xFF3A3A3A),
                    width: _live ? 2 : 1,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _preview,
                    if (_live)
                      Positioned(
                        top: 8,
                        left: 8,
                        child: _LiveBadge(text: _fmt(_liveFor)),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          // Status strip.
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: _panel,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Icon(
                  _live ? Icons.sensors : Icons.sensors_off,
                  size: 16,
                  color: _live ? _liveRed : Colors.grey,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _status,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: Colors.white70),
                  ),
                ),
                if (_stats.isNotEmpty)
                  Text(
                    _stats,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: _accent,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                if (_live) ...[
                  const SizedBox(width: 8),
                  Text(
                    '${_fps}fps ${_dropped}d',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Colors.white54,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          // Stream target.
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _panel,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _SectionTitle('Stream Target'),
                const SizedBox(height: 8),
                TextField(
                  controller: _url,
                  keyboardType: TextInputType.url,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
                  decoration: InputDecoration(
                    hintText: 'rtmp://host/app/key',
                    filled: true,
                    fillColor: const Color(0xFF1A1A1A),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(6),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          // Sources / settings.
          Material(
            color: _panel,
            borderRadius: BorderRadius.circular(8),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(12, 12, 12, 0),
                  child: Align(alignment: Alignment.centerLeft, child: _SectionTitle('Sumber & Pengaturan')),
                ),
                SwitchListTile(
                  dense: true,
                  title: const Text('Rekam layar (bukan kamera)', style: TextStyle(fontSize: 14)),
                  subtitle: const Text('Butuh izin berbagi layar dari Android', style: TextStyle(fontSize: 11)),
                  value: _screen,
                  onChanged: (v) => setState(() {
                    _screen = v;
                    _saveSettings();
                  }),
                ),
                SwitchListTile(
                  dense: true,
                  title: const Text('Rekam juga ke MP4', style: TextStyle(fontSize: 14)),
                  subtitle: const Text('File disimpan di folder app (Android/data)', style: TextStyle(fontSize: 11)),
                  value: _record,
                  onChanged: (v) => setState(() {
                    _record = v;
                    _saveSettings();
                  }),
                ),
                SwitchListTile(
                  dense: true,
                  title: const Text('Filter mic', style: TextStyle(fontSize: 14)),
                  subtitle: const Text('Peredam noise + echo cancel', style: TextStyle(fontSize: 11)),
                  value: _filters,
                  onChanged: (v) => setState(() {
                    _filters = v;
                    _saveSettings();
                  }),
                ),
                ListTile(
                  dense: true,
                  title: const Text('Kualitas video', style: TextStyle(fontSize: 14)),
                  subtitle: Text(
                    '${_quality.label} · ${(_quality.bitrate / 1024).round()} kbps · butuh upload ≥ ${(_quality.bitrate / 1024 / 1024 * 1.5).toStringAsFixed(1)} Mbps',
                    style: const TextStyle(fontSize: 11),
                  ),
                  trailing: DropdownButton<QualityPreset>(
                    value: _quality,
                    underline: const SizedBox.shrink(),
                    items: [
                      for (final q in QualityPreset.all)
                        DropdownMenuItem(value: q, child: Text(q.label)),
                    ],
                    onChanged: (q) {
                      if (q != null) {
                        setState(() => _quality = q);
                        _saveSettings();
                      }
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Row(
                    children: [
                      IconButton(
                        icon: Icon(_muted ? Icons.mic_off : Icons.mic),
                        color: _muted ? _liveRed : null,
                        tooltip: 'Mute mic',
                        onPressed: () {
                          setState(() => _muted = !_muted);
                          OpenObsStream.setAudioMute(_muted);
                          _saveSettings();
                        },
                      ),
                      Expanded(
                        child: Slider(
                          value: _volume.toDouble(),
                          min: 0,
                          max: 100,
                          divisions: 20,
                          onChanged: (v) {
                            setState(() => _volume = v.round());
                            OpenObsStream.setAudioVolume(_volume);
                            _saveSettings();
                          },
                        ),
                      ),
                      SizedBox(
                        width: 44,
                        child: Text('$_volume%', style: const TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                ),
                ListTile(
                  dense: true,
                  title: const Text('Posisi logo', style: TextStyle(fontSize: 14)),
                  trailing: DropdownButton<String>(
                    value: _corner,
                    underline: const SizedBox.shrink(),
                    items: const [
                      DropdownMenuItem(value: 'topLeft', child: Text('Kiri atas')),
                      DropdownMenuItem(value: 'topRight', child: Text('Kanan atas')),
                      DropdownMenuItem(value: 'bottomLeft', child: Text('Kiri bawah')),
                      DropdownMenuItem(value: 'bottomRight', child: Text('Kanan bawah')),
                    ],
                    onChanged: (c) {
                      if (c != null) {
                        setState(() => _corner = c);
                        OpenObsStream.setOverlayPosition(c);
                        _saveSettings();
                      }
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      const Text('Ukuran logo', style: TextStyle(fontSize: 13)),
                      Expanded(
                        child: Slider(
                          value: _overlayScale.toDouble(),
                          min: 5,
                          max: 50,
                          divisions: 9,
                          onChanged: (v) {
                            setState(() => _overlayScale = v.round());
                            OpenObsStream.setOverlayScale(_overlayScale);
                            _saveSettings();
                          },
                        ),
                      ),
                      IconButton(
                        tooltip: 'Hapus logo',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => OpenObsStream.clearOverlay(),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          // Controls.
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _start,
                  icon: Icon(Icons.fiber_manual_record, size: 16, color: _liveRed),
                  label: const Text('Start'),
                  style: FilledButton.styleFrom(
                    backgroundColor: _panelHigh,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.icon(
                  onPressed: _stop,
                  icon: const Icon(Icons.stop, size: 16),
                  label: const Text('Stop'),
                  style: FilledButton.styleFrom(
                    backgroundColor: _panelHigh,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final ok = await OpenObsStream.flipCamera();
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(ok ? 'Kamera dibalik' : 'Gagal / hanya aktif saat kamera live')),
                      );
                    }
                  },
                  icon: const Icon(Icons.cameraswitch, size: 18),
                  label: const Text('Flip'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final ok = await OpenObsStream.pickOverlay();
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(ok ? 'Overlay logo dipilih' : 'Batal / gagal')),
                      );
                    }
                  },
                  icon: const Icon(Icons.image, size: 18),
                  label: const Text('Logo'),
                ),
              ),
            ],
          ),
        ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
        text.toUpperCase(),
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.2,
          color: Colors.white54,
        ),
      );
}

class _LiveBadge extends StatelessWidget {
  const _LiveBadge({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: _liveRed,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'LIVE',
              style: TextStyle(
                color: Colors.white,
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: 1,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              text,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 10,
                fontWeight: FontWeight.w600,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      );
}
