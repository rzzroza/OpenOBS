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
      title: 'Open OBS',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorSchemeSeed: _accent,
        scaffoldBackgroundColor: _bg,
        splashFactory: InkSparkle.splashFactory,
        pageTransitionsTheme: PageTransitionsTheme(
          builders: {TargetPlatform.android: CupertinoPageTransitionsBuilder()},
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF151515),
          elevation: 0,
          scrolledUnderElevation: 0,
          titleSpacing: 16,
          titleTextStyle: TextStyle(
            color: Colors.white,
            fontSize: 17,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.4,
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFF1A1A1A),
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide.none,
          ),
        ),
        sliderTheme: const SliderThemeData(
          trackHeight: 3,
          thumbShape: RoundSliderThumbShape(enabledThumbRadius: 7),
          overlayShape: RoundSliderOverlayShape(overlayRadius: 16),
        ),
        dividerTheme: const DividerThemeData(color: Color(0xFF333333), thickness: 1, space: 1),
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
  final _textOverlay = TextEditingController();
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
  String _overlayText = '';
  int _bitrateKbps = 2500;
  bool _hevc = false;
  bool _internalAudio = false;
  bool _mirror = false;
  bool _reconnect = true;
  bool _countdown = false;
  bool _lockLandscape = false;
  bool _starting = false;
  bool _streamingSession = false;
  int _countdownLeft = 0;
  String _recordPath = '';
  double _chromaSensitivity = 0.8;
  int _startToken = 0;
  final _level = ValueNotifier<int>(0);
  SharedPreferences? _prefs;

  @override
  void initState() {
    super.initState();
    _loadSettings();
    OpenObsStream.onStatus((status) {
      if (!mounted) return;
      if (status.startsWith('level:')) {
        _level.value = int.tryParse(status.substring(6).trim()) ?? 0;
        return;
      }
      setState(() {
        if (status.startsWith('stats:')) {
          final fps = RegExp(r'fps=(\d+)').firstMatch(status);
          final dropped = RegExp(r'dropped=(\d+)').firstMatch(status);
          _fps = int.tryParse(fps?.group(1) ?? '') ?? 0;
          _dropped = int.tryParse(dropped?.group(1) ?? '') ?? 0;
        } else if (status.startsWith('record:')) {
          final msg = status.substring(7).trim();
          if (msg.endsWith('.mp4')) {
            _recordPath = msg;
            _stats = 'Rekaman tersimpan';
          } else {
            _stats = status;
          }
        } else if (status.startsWith('bitrate:')) {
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
      _overlayText = prefs.getString('overlayText') ?? _overlayText;
      _textOverlay.text = _overlayText;
      _bitrateKbps = prefs.getInt('bitrateKbps') ?? _bitrateKbps;
      _hevc = prefs.getBool('hevc') ?? _hevc;
      _internalAudio = prefs.getBool('internalAudio') ?? _internalAudio;
      _mirror = prefs.getBool('mirror') ?? _mirror;
      _reconnect = prefs.getBool('reconnect') ?? _reconnect;
      _countdown = prefs.getBool('countdown') ?? _countdown;
      _lockLandscape = prefs.getBool('lockLandscape') ?? _lockLandscape;
      _chromaSensitivity = prefs.getDouble('chroma') ?? _chromaSensitivity;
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
    prefs.setString('overlayText', _overlayText);
    prefs.setInt('bitrateKbps', _bitrateKbps);
    prefs.setBool('hevc', _hevc);
    prefs.setBool('internalAudio', _internalAudio);
    prefs.setBool('mirror', _mirror);
    prefs.setBool('reconnect', _reconnect);
    prefs.setBool('countdown', _countdown);
    prefs.setBool('lockLandscape', _lockLandscape);
    prefs.setDouble('chroma', _chromaSensitivity);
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
    _textOverlay.dispose();
    _level.dispose();
    super.dispose();
  }

  /// URL dianggap kosong bila belum ada host (mis. hanya "rtmp://").
  String get _target {
    final raw = _url.text.trim();
    final uri = Uri.tryParse(raw);
    return (uri != null && uri.host.isNotEmpty) ? raw : '';
  }

  Future<void> _start() async {
    if (_starting || _live) return;
    final url = _target;
    if (url.isEmpty && !_record) {
      setState(() => _status = 'isi URL atau aktifkan rekam MP4');
      return;
    }
    final token = ++_startToken;
    setState(() {
      _starting = true;
      _recordPath = '';
    });
    try {
      if (_countdown) {
        for (var i = 3; i > 0; i--) {
          if (!mounted || token != _startToken) return;
          setState(() => _countdownLeft = i);
          await Future<void>.delayed(const Duration(seconds: 1));
        }
        if (mounted) setState(() => _countdownLeft = 0);
        if (!mounted || token != _startToken) return;
      }
      _overlayText = _textOverlay.text.trim();
      _saveSettings();
      final ok = _screen
          ? await OpenObsStream.startScreen(
              url,
              record: _record,
              filters: _filters,
              resolution: _quality.index,
              bitrate: _bitrateKbps * 1024,
              retries: _reconnect ? 3 : 0,
              hevc: _hevc,
              internalAudio: _internalAudio,
            )
          : await OpenObsStream.start(
              url,
              record: _record,
              filters: _filters,
              resolution: _quality.index,
              bitrate: _bitrateKbps * 1024,
              retries: _reconnect ? 3 : 0,
              hevc: _hevc,
              internalAudio: _internalAudio,
            );
      if (ok && mounted) {
        setState(() {
          _live = true;
          _streamingSession = url.isNotEmpty;
        });
        _startTicker();
        if (_lockLandscape) {
          SystemChrome.setPreferredOrientations(const [
            DeviceOrientation.landscapeLeft,
            DeviceOrientation.landscapeRight,
          ]);
        }
        OpenObsStream.setMirror(_mirror);
        OpenObsStream.setTextOverlay(_overlayText);
        OpenObsStream.setChromaSensitivity(_chromaSensitivity);
        OpenObsStream.setAudioVolume(_volume);
        OpenObsStream.setAudioMute(_muted);
      }
    } on PlatformException catch (e) {
      setState(() => _status = 'error: ${e.message}');
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  Future<void> _stop() async {
    _startToken++;
    try {
      await OpenObsStream.stop();
    } on PlatformException catch (e) {
      if (mounted) setState(() => _status = 'error: ${e.message}');
    } finally {
      _ticker?.cancel();
      _ticker = null;
      SystemChrome.setPreferredOrientations(const []);
      if (mounted) {
        setState(() {
          _live = false;
          _streamingSession = false;
          _starting = false;
          _countdownLeft = 0;
        });
      }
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
            const Text('Open OBS'),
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
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF232323), Color(0xFF141414)],
          ),
        ),
        child: SingleChildScrollView(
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
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeOut,
                decoration: BoxDecoration(
                  color: Colors.black,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _live ? _liveRed : const Color(0xFF3A3A3A),
                    width: _live ? 2 : 1,
                  ),
                  boxShadow: _live
                      ? [
                          BoxShadow(
                            color: _liveRed.withAlpha(60),
                            blurRadius: 18,
                            spreadRadius: 1,
                          ),
                        ]
                      : null,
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
        child: _LiveBadge(
                          text: _fmt(_liveFor),
                          label: _streamingSession ? 'LIVE' : 'REC',
                        ),
                      ),
                    if (_countdownLeft > 0)
                      Center(
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 250),
                          transitionBuilder: (child, anim) => ScaleTransition(
                            scale: anim,
                            child: FadeTransition(opacity: anim, child: child),
                          ),
                          child: Text(
                            '$_countdownLeft',
                            key: ValueKey(_countdownLeft),
                            style: const TextStyle(
                              fontSize: 72,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ),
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
                  onChanged: (_) => setState(() {}),
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
                  decoration: InputDecoration(
                    hintText: 'rtmp://host/app/key',
                    helperText: 'RTMP/RTMPS, SRT, RTSP. Kosongkan URL untuk rekam MP4 saja.',
                    helperMaxLines: 2,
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
                if (_recordPath.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Text(
                      'File: $_recordPath',
                      style: const TextStyle(fontSize: 10, color: Colors.white54),
                    ),
                  ),
                SwitchListTile(
                  dense: true,
                  title: const Text('HEVC (H.265)', style: TextStyle(fontSize: 14)),
                  subtitle: const Text('Lebih hemat bitrate; belum semua platform menerima', style: TextStyle(fontSize: 11)),
                  value: _hevc,
                  onChanged: (v) => setState(() {
                    _hevc = v;
                    _saveSettings();
                  }),
                ),
                if (_screen)
                  SwitchListTile(
                    dense: true,
                    title: const Text('Audio internal + mic', style: TextStyle(fontSize: 14)),
                    subtitle: const Text('Menangkap suara aplikasi lain (Android 10+)', style: TextStyle(fontSize: 11)),
                    value: _internalAudio,
                    onChanged: (v) => setState(() {
                      _internalAudio = v;
                      _saveSettings();
                    }),
                  ),
                SwitchListTile(
                  dense: true,
                  title: const Text('Mirror preview', style: TextStyle(fontSize: 14)),
                  subtitle: const Text('Hanya tampilan, hasil stream tidak dibalik', style: TextStyle(fontSize: 11)),
                  value: _mirror,
                  onChanged: (v) {
                    setState(() => _mirror = v);
                    OpenObsStream.setMirror(v);
                    _saveSettings();
                  },
                ),
                SwitchListTile(
                  dense: true,
                  title: const Text('Auto-reconnect', style: TextStyle(fontSize: 14)),
                  subtitle: const Text('Coba 3x ulang, jeda 2 detik', style: TextStyle(fontSize: 11)),
                  value: _reconnect,
                  onChanged: (v) => setState(() {
                    _reconnect = v;
                    _saveSettings();
                  }),
                ),
                SwitchListTile(
                  dense: true,
                  title: const Text('Countdown 3 detik', style: TextStyle(fontSize: 14)),
                  subtitle: const Text('Sebelum mulai live/rekam', style: TextStyle(fontSize: 11)),
                  value: _countdown,
                  onChanged: (v) => setState(() {
                    _countdown = v;
                    _saveSettings();
                  }),
                ),
                SwitchListTile(
                  dense: true,
                  title: const Text('Kunci landscape saat live', style: TextStyle(fontSize: 14)),
                  value: _lockLandscape,
                  onChanged: (v) => setState(() {
                    _lockLandscape = v;
                    _saveSettings();
                  }),
                ),
                ListTile(
                  dense: true,
                  title: const Text('Kualitas video', style: TextStyle(fontSize: 14)),
                  subtitle: Text(
                    '${_quality.label} · $_bitrateKbps kbps · butuh upload ≥ ${(_bitrateKbps / 1024 * 1.5).toStringAsFixed(1)} Mbps',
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
                        setState(() {
                          _quality = q;
                          _bitrateKbps = q.bitrate ~/ 1024;
                        });
                        _saveSettings();
                      }
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      const Text('Bitrate', style: TextStyle(fontSize: 13)),
                      Expanded(
                        child: Slider(
                          value: _bitrateKbps.toDouble().clamp(500, 8000).toDouble(),
                          min: 500,
                          max: 8000,
                          divisions: 30,
                          onChanged: (v) {
                            setState(() => _bitrateKbps = v.round());
                            _saveSettings();
                          },
                        ),
                      ),
                      SizedBox(
                        width: 64,
                        child: Text('$_bitrateKbps k', style: const TextStyle(fontSize: 12)),
                      ),
                    ],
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
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Row(
                    children: [
                      Icon(
                        _muted ? Icons.mic_off : Icons.graphic_eq,
                        size: 16,
                        color: Colors.white38,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ValueListenableBuilder<int>(
                          valueListenable: _level,
                          builder: (context, level, _) => TweenAnimationBuilder<double>(
                            tween: Tween<double>(begin: 0, end: level / 100),
                            duration: const Duration(milliseconds: 140),
                            curve: Curves.easeOut,
                            builder: (context, value, _) => ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: value.clamp(0.0, 1.0),
                                minHeight: 6,
                                backgroundColor: _panelHigh,
                                valueColor: AlwaysStoppedAnimation(
                                  value > 0.85
                                      ? _liveRed
                                      : value > 0.6
                                          ? Colors.amber
                                          : _accent,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Text('level', style: TextStyle(fontSize: 10, color: Colors.white38)),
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
                        tooltip: 'Hapus semua overlay',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () {
                          setState(() => _overlayText = '');
                          _textOverlay.clear();
                          OpenObsStream.clearOverlay();
                          _saveSettings();
                        },
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _textOverlay,
                          style: const TextStyle(fontSize: 13),
                          decoration: const InputDecoration(
                            hintText: 'Teks overlay…',
                            isDense: true,
                          ),
                          onSubmitted: (t) {
                            setState(() => _overlayText = t);
                            OpenObsStream.setTextOverlay(t);
                            _saveSettings();
                          },
                        ),
                      ),
                      IconButton(
                        tooltip: 'Pasang teks',
                        icon: const Icon(Icons.title),
                        onPressed: () {
                          final t = _textOverlay.text.trim();
                          setState(() => _overlayText = t);
                          OpenObsStream.setTextOverlay(t);
                          _saveSettings();
                        },
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      OutlinedButton.icon(
                        onPressed: () async {
                          final ok = await OpenObsStream.pickChroma();
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(ok ? 'Background green screen dipilih' : 'Batal / gagal')),
                            );
                          }
                        },
                        icon: const Icon(Icons.wallpaper, size: 18),
                        label: const Text('Green screen'),
                      ),
                      Expanded(
                        child: Slider(
                          value: _chromaSensitivity,
                          min: 0.1,
                          max: 1,
                          divisions: 9,
                          onChanged: (v) {
                            setState(() => _chromaSensitivity = v);
                            OpenObsStream.setChromaSensitivity(v);
                            _saveSettings();
                          },
                        ),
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
                  onPressed: _starting ? null : _start,
                  icon: Icon(Icons.fiber_manual_record, size: 16, color: _liveRed),
                  label: Text(_url.text.trim().isEmpty ? 'Rekam' : 'Start'),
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
  const _LiveBadge({required this.text, this.label = 'LIVE'});

  final String text;
  final String label;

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
            Text(
              label,
              style: const TextStyle(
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
