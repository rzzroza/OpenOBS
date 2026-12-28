import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:openobs_stream/openobs_stream.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'guide_screen.dart';
import 'scene_store.dart';
import 'studio_logic.dart';
import 'theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: kConsoleInk,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: kConsoleInk,
    systemNavigationBarIconBrightness: Brightness.light,
  ));
  runApp(const OpenObsApp());
}

/// Hardware tier from RAM and SoC string: 'Flagship' or 'Menengah'.
/// Flaghsip only when both RAM > 8 GB and a high-end SoC name is detected.
String deviceTierFor(double ramGb, String soc) {
  final s = soc.toLowerCase();
  final flagshipSoc = s.contains('sm8') ||
      s.contains('mt69') ||
      s.contains('dimensity 9') ||
      s.contains('snapdragon 8');
  return ramGb > 8 && flagshipSoc ? 'Flagship' : 'Menengah';
}

/// Build number injected by CI (`--dart-define=APP_BUILD_NUMBER=...`).
const int _appBuildNumber = int.fromEnvironment('APP_BUILD_NUMBER', defaultValue: 0);
const String _appVersion = String.fromEnvironment('APP_VERSION', defaultValue: '0.1.0');

/// Manifest written by CI to the latest-apk release:
/// {"build": N, "apk": url, "sha256": hex}. The "apk" URL is deliberately
/// ignored — updates always download the pinned official asset.
const String _updateManifestUrl =
    'https://github.com/rzzroza/OpenOBS/releases/download/latest-apk/version.json';

Color _getAccent(String name) {
  switch (name) {
    case 'Biru':
      return const Color(0xFF38BDF8);
    case 'Hijau':
      return const Color(0xFF22C55E);
    case 'Ungu':
      return const Color(0xFFA855F7);
    case 'Oranye':
      return const Color(0xFFFFB020);
    case 'Merah':
    default:
      return const Color(0xFFEF4444);
  }
}

/// Warna cepat untuk teks dan latar overlay (ARGB). Hitam transparan adalah
/// default latar dari sisi native.
const _overlayPalette = <Color>[
  Color(0xFFFFFFFF),
  Color(0xFF000000),
  Color(0x8C000000),
  Color(0xFFEF4444),
  Color(0xFFF97316),
  Color(0xFFFACC15),
  Color(0xFF22C55E),
  Color(0xFF3B82F6),
  Color(0xFFA855F7),
];

/// Card corner radius. Controls use 10 — machined, not pillowy.
const _rCard = 14.0;
const _rCtl = 10.0;

/// Native meter reports linear RMS percent (0..100); the mixer shows dBFS.
double _levelToDb(int level) {
  if (level <= 0) return -60;
  final db = 20 * math.log(level / 100) / math.ln10;
  return db.clamp(-60.0, 0.0).toDouble();
}

class OpenObsApp extends StatefulWidget {
  const OpenObsApp({super.key});

  @override
  State<OpenObsApp> createState() => OpenObsAppState();
}

class OpenObsAppState extends State<OpenObsApp> {
  ThemeMode _themeMode = ThemeMode.dark;
  String _accentName = 'Oranye';
  bool _colorBlind = false;
  double _textScale = 1.0;

  @override
  void initState() {
    super.initState();
    _loadPrefs();
  }

  Future<void> _loadPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _themeMode = switch (prefs.getString('themeMode') ?? 'dark') {
        'light' => ThemeMode.light,
        'system' => ThemeMode.system,
        _ => ThemeMode.dark,
      };
      _accentName = prefs.getString('accent') ?? 'Oranye';
      _colorBlind = prefs.getBool('colorBlind') ?? false;
      _textScale = prefs.getDouble('textScale') ?? 1.0;
    });
  }

  void _updateSettings({
    ThemeMode? themeMode,
    String? accentName,
    bool? colorBlind,
    double? textScale,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      if (themeMode != null) {
        _themeMode = themeMode;
        prefs.setString('themeMode', themeMode.name);
      }
      if (accentName != null) {
        _accentName = accentName;
        prefs.setString('accent', accentName);
      }
      if (colorBlind != null) {
        _colorBlind = colorBlind;
        prefs.setBool('colorBlind', colorBlind);
      }
      if (textScale != null) {
        _textScale = textScale;
        prefs.setDouble('textScale', textScale);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final accent = _getAccent(_accentName);
    return MaterialApp(
      title: 'OpenOBS',
      debugShowCheckedModeBanner: false,
      themeMode: _themeMode,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.light,
        colorSchemeSeed: accent,
        scaffoldBackgroundColor: kDayPaper,
        splashFactory: InkSparkle.splashFactory,
        appBarTheme: const AppBarTheme(
          backgroundColor: kDayPanel,
          elevation: 0,
          scrolledUnderElevation: 0,
          titleSpacing: 16,
          titleTextStyle: TextStyle(
            color: kDayInk,
            fontSize: 20,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: kDayRaised,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(_rCtl),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(_rCtl),
            borderSide: const BorderSide(color: kDayLine, width: 1),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(_rCtl),
            borderSide: BorderSide(color: accent, width: 1.5),
          ),
        ),
        sliderTheme: const SliderThemeData(
          trackHeight: 4,
          thumbShape: RoundSliderThumbShape(enabledThumbRadius: 8),
          overlayShape: RoundSliderOverlayShape(overlayRadius: 18),
        ),
        dividerTheme: const DividerThemeData(color: kDayLine, thickness: 1, space: 1),
        switchTheme: SwitchThemeData(
          thumbColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? Colors.white : Colors.grey,
          ),
          trackColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? accent : kDayLine,
          ),
        ),
        navigationBarTheme: NavigationBarThemeData(
          backgroundColor: kDayPaper,
          indicatorColor: accent.withAlpha(30),
          labelTextStyle: WidgetStateProperty.resolveWith(
            (states) => kTextDetail.copyWith(
              fontWeight: FontWeight.w600,
              color: states.contains(WidgetState.selected) ? kDayInk : kDayMuted,
            ),
          ),
        ),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorSchemeSeed: accent,
        scaffoldBackgroundColor: kConsoleInk,
        splashFactory: InkSparkle.splashFactory,
        appBarTheme: const AppBarTheme(
          backgroundColor: kConsolePanel,
          elevation: 0,
          scrolledUnderElevation: 0,
          titleSpacing: 16,
          titleTextStyle: TextStyle(
            color: kConsoleText,
            fontSize: 20,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: kConsolePanel,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(_rCtl),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(_rCtl),
            borderSide: const BorderSide(color: kConsoleLine, width: 1),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(_rCtl),
            borderSide: BorderSide(color: accent, width: 1.5),
          ),
        ),
        sliderTheme: const SliderThemeData(
          trackHeight: 4,
          thumbShape: RoundSliderThumbShape(enabledThumbRadius: 8),
          overlayShape: RoundSliderOverlayShape(overlayRadius: 18),
        ),
        dividerTheme: const DividerThemeData(color: kConsoleLine, thickness: 1, space: 1),
        switchTheme: SwitchThemeData(
          thumbColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? Colors.white : Colors.grey,
          ),
          trackColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? accent : kConsoleRaised,
          ),
        ),
        navigationBarTheme: NavigationBarThemeData(
          backgroundColor: kConsoleInk,
          indicatorColor: accent.withAlpha(40),
          labelTextStyle: WidgetStateProperty.resolveWith(
            (states) => kTextDetail.copyWith(
              fontWeight: FontWeight.w600,
              color: states.contains(WidgetState.selected) ? kConsoleText : kConsoleMuted,
            ),
          ),
          iconTheme: WidgetStateProperty.resolveWith(
            (states) => IconThemeData(
              color: states.contains(WidgetState.selected) ? accent : kConsoleMuted,
            ),
          ),
        ),
      ),
      builder: (context, child) {
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(_textScale),
          ),
          child: child!,
        );
      },
      home: StudioScreen(
        themeMode: _themeMode,
        accentName: _accentName,
        colorBlind: _colorBlind,
        textScale: _textScale,
        onSettingsChanged: _updateSettings,
      ),
    );
  }
}

class StudioScreen extends StatefulWidget {
  const StudioScreen({
    super.key,
    this.themeMode = ThemeMode.dark,
    this.accentName = 'Oranye',
    this.colorBlind = false,
    this.textScale = 1.0,
    this.onSettingsChanged,
  });

  final ThemeMode themeMode;
  final String accentName;
  final bool colorBlind;
  final double textScale;
  final void Function({
    ThemeMode? themeMode,
    String? accentName,
    bool? colorBlind,
    double? textScale,
  })? onSettingsChanged;

  @override
  State<StudioScreen> createState() => _StudioScreenState();
}

class _StudioScreenState extends State<StudioScreen> {
  final _url = TextEditingController(text: 'rtmp://');
  final _textOverlay = TextEditingController();
  final _filenamePattern = TextEditingController(text: _defaultFilenamePattern);
  String _status = 'idle';
  bool _screen = false;
  bool _record = true;
  bool _filters = true;
  String _stats = '';
  bool _live = false;
  QualityPreset _quality = QualityPreset.all[1];
  /// Format audio bitrate choices in kbps.
  static const _audioBitrateOptions = [64, 96, 128, 160, 192];

  int _audioBitrate = 128; // kbps
  bool _noiseSuppressor = true;
  bool _echoCanceler = true;
  int _volume = 100;
  bool _muted = false;
  Duration _liveFor = Duration.zero;
  Timer? _ticker;
  /// Detik sesi: badge LIVE dan kartu statistik mendengarkan ini, jadi ticker
  /// tidak perlu membangun ulang seluruh layar tiap detik.
  final ValueNotifier<int> _tick = ValueNotifier<int>(0);
  /// Update statistik/bitrate dari native: hanya subtree statistik yang
  /// dibangun ulang, bukan seluruh layar.
  final ValueNotifier<int> _statsTick = ValueNotifier<int>(0);
  int _fps = 0;
  int _dropped = 0;
  String _corner = 'topRight';
  int _overlayScale = 18;
  String _overlayText = '';
  int _textSize = 24;
  Color _textColor = Colors.white;
  Color _textBgColor = const Color(0x8C000000);
  int _overlayRotation = 0;
  double _overlayOpacity = 1.0;
  int _bitrateKbps = 2500;
  int _actualBitrateKbps = 0;
  Duration _recordFor = Duration.zero;
  int _recordingBytes = 0;
  bool _hevc = false;
  String _smartMode = 'balanced'; // balanced, performance, saver
  int _videoFps = 30;

  /// What the main button does: record only, stream only, or stream while recording.
  String _captureMode = 'record'; // record | live | both

  // Telemetry HUD state
  String _hudPosition = 'top-right'; // top-left, top-right, bottom-left, bottom-right
  bool _hudAlwaysOnTop = false;
  int _hudTransparency = 80; // 0-100 percent
  double _hudFontSize = 12.0;
  String _encoderType = 'AVC (H.264)'; // AVC (H.264), HEVC (H.265)
  bool _gameBoosterDND = true;
  bool _autoSplitRecording = true;
  bool _internalAudio = false;
  bool _mirror = false;
  bool _hideStreamKey = true;
  bool _adaptiveBitrate = false;
  bool _reconnect = true;
  int _countdownSeconds = 3;
  bool _lockLandscape = false;
  bool _autoUpdateCheck = true;
  bool _checkingUpdate = false;
  String _updateStatus = '';
  String _deviceTier = '';
  int _settingsTab = 0;
  int _settingsView = 0; // 0 = dashboard, 1 = daftar kategori, 2 = sub-halaman
  int _tab = 0; // 0 = Studio, 1 = Rekaman, 2 = Pengaturan
  bool _starting = false;
  bool _stopping = false;
  bool _streamingSession = false;
  int _countdownLeft = 0;
  String _recordPath = '';
  DateTime? _recordStartedAt;
  bool _paused = false;
  double _chromaSensitivity = 0.8;
  final Set<String> _videoFilters = <String>{};
  List<Scene> _scenes = [];
  String? _activeScene;
  int _startToken = 0;
  double _previewAspect = 16 / 9;
  bool _showGuides = false;
  final _level = ValueNotifier<int>(0);
  SharedPreferences? _prefs;
  /// Last stream URL successfully handed to Keystore storage.
  String? _savedUrl;

  Color get _effectiveAccent => Theme.of(context).colorScheme.primary;

  /// Status red, tonal-AA on the active surface in both themes.
  Color get _effectiveLiveRed {
    final dark = Theme.of(context).brightness == Brightness.dark;
    if (widget.colorBlind) return dark ? const Color(0xFFFB923C) : const Color(0xFFC2410C);
    return dark ? const Color(0xFFF87171) : const Color(0xFFDC2626);
  }

  /// Status green (or blue in color-blind mode), tonal-AA in both themes.
  Color get _effectiveOkGreen {
    final dark = Theme.of(context).brightness == Brightness.dark;
    if (widget.colorBlind) return dark ? const Color(0xFF60A5FA) : const Color(0xFF1D4ED8);
    return dark ? const Color(0xFF4ADE80) : const Color(0xFF15803D);
  }

  Color _cardBg(BuildContext context) => Theme.of(context).brightness == Brightness.dark
      ? kConsolePanel
      : kDayPanel;

  Color _cardBorder(BuildContext context) => Theme.of(context).brightness == Brightness.dark
      ? kConsoleLine
      : kDayLine;

  Color _hint(BuildContext context) => Theme.of(context).brightness == Brightness.dark
      ? kConsoleMuted
      : kDayMuted;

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
      if (status.startsWith('stats:')) {
        final fps = RegExp(r'fps=(\d+)').firstMatch(status);
        final dropped = RegExp(r'dropped=(\d+)').firstMatch(status);
        _fps = int.tryParse(fps?.group(1) ?? '') ?? 0;
        _dropped = int.tryParse(dropped?.group(1) ?? '') ?? 0;
        _statsTick.value++;
        return;
      }
      if (status.startsWith('bitrate:')) {
        final kbps = RegExp(r'bitrate:\s*(\d+)').firstMatch(status);
        _actualBitrateKbps = int.tryParse(kbps?.group(1) ?? '') ?? _actualBitrateKbps;
        _stats = status;
        _statsTick.value++;
        return;
      }
      setState(() {
        if (status.startsWith('record:')) {
          final msg = status.substring(7).trim();
          if (recordingExtensions.any(msg.toLowerCase().endsWith)) {
            _recordPath = msg;
            _stats = 'Rekaman tersimpan';
          } else {
            _stats = status;
          }
        } else {
          _status = status;
          if (status == 'connected') _live = true;
          // Retry habis: siaran benar-benar mati. Jangan biarkan UI
          // menampilkan "live" padahal tidak ada koneksi.
          if (status == 'reconnect exhausted' && (_live || _starting)) {
            _status = 'Koneksi habis';
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && (_live || _starting)) {
                _stop(reason: 'Koneksi habis, siaran dihentikan');
              }
            });
          }
          // Dihentikan dari notifikasi layanan: samakan state aplikasi.
          if (status == 'stopped' && (_live || _starting)) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && (_live || _starting)) _stop();
            });
          }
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
      _previewAspect = prefs.getDouble('previewAspect') ?? _previewAspect;
      _quality = QualityPreset.all[(prefs.getInt('quality') ?? 1).clamp(0, QualityPreset.all.length - 1)];
      _filters = prefs.getBool('filters') ?? _filters;
      _record = prefs.getBool('record') ?? _record;
      _screen = prefs.getBool('screen') ?? _screen;
      _volume = prefs.getInt('volume') ?? _volume;
      _muted = prefs.getBool('muted') ?? _muted;
      _audioBitrate = prefs.getInt('audioBitrate') ?? _audioBitrate;
      _noiseSuppressor = prefs.getBool('noiseSuppressor') ?? _noiseSuppressor;
      _echoCanceler = prefs.getBool('echoCanceler') ?? _echoCanceler;
      _smartMode = prefs.getString('smartMode') ?? _smartMode;
      _corner = const {'topLeft', 'topRight', 'bottomLeft', 'bottomRight'}.contains(prefs.getString('corner'))
          ? prefs.getString('corner')!
          : _corner;
      _overlayScale = prefs.getInt('overlayScale') ?? _overlayScale;
      _overlayText = prefs.getString('overlayText') ?? _overlayText;
      _textSize = prefs.getInt('textSize') ?? _textSize;
      _textColor = Color(prefs.getInt('textColor') ?? _textColor.toARGB32());
      _textBgColor = Color(prefs.getInt('textBgColor') ?? _textBgColor.toARGB32());
      _overlayRotation = prefs.getInt('overlayRotation') ?? _overlayRotation;
      _overlayOpacity = prefs.getDouble('overlayOpacity') ?? _overlayOpacity;
      _textOverlay.text = _overlayText;
      _bitrateKbps = prefs.getInt('bitrateKbps') ?? _bitrateKbps;
      _hevc = prefs.getBool('hevc') ?? _hevc;
      final savedFps = prefs.getInt('fps');
      if (savedFps != null && const {24, 30, 60}.contains(savedFps)) _videoFps = savedFps;
      final savedEncoder = prefs.getString('encoderType');
      _encoderType = savedEncoder == 'AVC (H.264)' || savedEncoder == 'HEVC (H.265)'
          ? savedEncoder!
          : (_hevc ? 'HEVC (H.265)' : 'AVC (H.264)');
      _gameBoosterDND = prefs.getBool('gameBoosterDND') ?? _gameBoosterDND;
      _autoSplitRecording = prefs.getBool('autoSplitRecording') ?? _autoSplitRecording;
      _internalAudio = prefs.getBool('internalAudio') ?? _internalAudio;
      _mirror = prefs.getBool('mirror') ?? _mirror;
      _adaptiveBitrate = prefs.getBool('adaptiveBitrate') ?? _adaptiveBitrate;
      _reconnect = prefs.getBool('reconnect') ?? _reconnect;
      _countdownSeconds = (prefs.getInt('countdownSeconds') ?? _countdownSeconds).clamp(0, 10);
      _filenamePattern.text = prefs.getString('filenamePattern') ?? _defaultFilenamePattern;
      _lockLandscape = prefs.getBool('lockLandscape') ?? _lockLandscape;
      _autoUpdateCheck = prefs.getBool('autoUpdateCheck') ?? _autoUpdateCheck;
      _deviceTier = prefs.getString('deviceTier') ?? _deviceTier;
      _chromaSensitivity = prefs.getDouble('chroma') ?? _chromaSensitivity;
      final rawScenes = prefs.getString('scenes');
      _scenes = Scene.decodeList(rawScenes);
      // Scene lama menyimpan URL stream (berisi kunci) di prefs biasa: buang.
      if (rawScenes != null && rawScenes.contains('"url"')) {
        prefs.setString('scenes', Scene.encodeList(_scenes));
      }
      _smartMode = prefs.getString('smartMode') ?? _smartMode;
      _hudPosition = prefs.getString('hudPosition') ?? _hudPosition;
      _hudAlwaysOnTop = prefs.getBool('hudAlwaysOnTop') ?? _hudAlwaysOnTop;
      _hudTransparency = prefs.getInt('hudTransparency') ?? _hudTransparency;
      _hudFontSize = prefs.getDouble('hudFontSize') ?? _hudFontSize;
      final savedMode = prefs.getString('captureMode');
      if (savedMode != null && const {'record', 'live', 'both'}.contains(savedMode)) {
        _captureMode = savedMode;
      }
      // Bersihkan AV1 dari pengaturan lama (belum didukung native).
      if (_encoderType == 'AV1') {
        _encoderType = 'HEVC (H.265)';
        _hevc = true;
      }
    });
    // Stream URL/key lives in Keystore-backed storage, not plaintext prefs.
    final legacyPrefsUrl = prefs.getString('url');
    final storedUrl = await OpenObsStream.secureLoad('streamUrl');
    if (!mounted) return;
    var resolvedUrl = (storedUrl != null && storedUrl.isNotEmpty) ? storedUrl : '';
    if (resolvedUrl.isEmpty && legacyPrefsUrl != null && legacyPrefsUrl.trim().isNotEmpty) {
      resolvedUrl = legacyPrefsUrl.trim();
      final migrated = await OpenObsStream.secureSave('streamUrl', resolvedUrl);
      if (migrated) await prefs.remove('url');
    } else if (legacyPrefsUrl != null) {
      await prefs.remove('url');
    }
    if (resolvedUrl.isNotEmpty) {
      _savedUrl = resolvedUrl;
      setState(() => _url.text = resolvedUrl);
    }
    // Migrasi mode setelah URL final diketahui (pengguna lama).
    if (_captureMode != 'record' && _captureMode != 'live' && _captureMode != 'both') {
      // unreachable; guard
    }
    final savedMode2 = prefs.getString('captureMode');
    if (savedMode2 == null || !const {'record', 'live', 'both'}.contains(savedMode2)) {
      final migratedMode = resolvedUrl.isNotEmpty ? (_record ? 'both' : 'live') : 'record';
      if (mounted) setState(() => _captureMode = migratedMode);
    }
    await _autoTuneToDevice(prefs);
    if (_autoUpdateCheck) _checkForUpdate(silent: true);
  }

  void _saveSettings() {
    final prefs = _prefs;
    if (prefs == null) return;
    // Never write the stream URL/key to plaintext prefs. Only rewrite when it
    // changed; on failure clear the cache so the next save retries.
    final url = _url.text.trim();
    if (url != _savedUrl) {
      _savedUrl = url;
      OpenObsStream.secureSave('streamUrl', url).then((ok) {
        if (!ok) _savedUrl = null;
      });
    }
    prefs.setInt('quality', _quality.index);
    prefs.setBool('filters', _filters);
    prefs.setBool('record', _record);
    prefs.setBool('screen', _screen);
    prefs.setInt('volume', _volume);
    prefs.setBool('muted', _muted);
    prefs.setInt('audioBitrate', _audioBitrate);
    prefs.setBool('noiseSuppressor', _noiseSuppressor);
    prefs.setBool('echoCanceler', _echoCanceler);
    prefs.setString('corner', _corner);
    prefs.setInt('overlayScale', _overlayScale);
    prefs.setString('overlayText', _overlayText);
    prefs.setInt('textSize', _textSize);
    prefs.setInt('textColor', _textColor.toARGB32());
    prefs.setInt('textBgColor', _textBgColor.toARGB32());
    prefs.setInt('overlayRotation', _overlayRotation);
    prefs.setDouble('overlayOpacity', _overlayOpacity);
    prefs.setInt('bitrateKbps', _bitrateKbps);
    prefs.setBool('hevc', _hevc);
    prefs.setInt('fps', _videoFps);
    prefs.setBool('internalAudio', _internalAudio);
    prefs.setString('encoderType', _encoderType);
    prefs.setBool('gameBoosterDND', _gameBoosterDND);
    prefs.setBool('autoSplitRecording', _autoSplitRecording);
    prefs.setBool('mirror', _mirror);
    prefs.setBool('adaptiveBitrate', _adaptiveBitrate);
    prefs.setBool('reconnect', _reconnect);
    prefs.setInt('countdownSeconds', _countdownSeconds);
    prefs.setString('filenamePattern', _filenamePattern.text);
    prefs.setBool('lockLandscape', _lockLandscape);
    prefs.setBool('autoUpdateCheck', _autoUpdateCheck);
    prefs.setString('deviceTier', _deviceTier);
    prefs.setDouble('chroma', _chromaSensitivity);
    prefs.setString('scenes', Scene.encodeList(_scenes));
    prefs.setString('smartMode', _smartMode);
    prefs.setString('hudPosition', _hudPosition);
    prefs.setBool('hudAlwaysOnTop', _hudAlwaysOnTop);
    prefs.setInt('hudTransparency', _hudTransparency);
    prefs.setDouble('hudFontSize', _hudFontSize);
    prefs.setString('captureMode', _captureMode);
  }

  /// First-launch calibration: pick a safe profile from RAM + SoC.
  /// Mid-range devices get 720p30/2000kbps; flagships unlock 1080p60/5000kbps.
  Future<void> _autoTuneToDevice(SharedPreferences prefs) async {
    if (prefs.getBool('hardwareAutoTuned') == true) return;
    if (!kIsWeb && Platform.environment['FLUTTER_TEST'] == 'true') return;
    Map<String, dynamic>? info;
    try {
      info = await OpenObsStream.deviceInfo();
    } catch (_) {
      return;
    }
    if (info == null || !mounted) return;
    final ram = (info['ramGb'] as num?)?.toDouble() ?? 4;
    final soc = '${info['socModel'] ?? ''} ${info['socManufacturer'] ?? ''} ${info['hardware'] ?? ''}';
    final tier = deviceTierFor(ram, soc);
    setState(() {
      _deviceTier = tier;
      if (tier == 'Flagship') {
        _quality = QualityPreset.all[2]; // 1080p
        _videoFps = 60;
        _bitrateKbps = 5000;
        _smartMode = 'performance';
      } else {
        _quality = QualityPreset.all[1]; // 720p
        _videoFps = 30;
        _bitrateKbps = 2000;
        _smartMode = 'balanced';
      }
    });
    await prefs.setBool('hardwareAutoTuned', true);
    _saveSettings();
  }

  /// Checks the latest-apk release manifest and offers an in-app update.
  /// Silent mode only reacts when a newer build exists.
  Future<void> _checkForUpdate({bool silent = false}) async {
    if (_checkingUpdate) return;
    if (silent && !kReleaseMode) return;
    if (!kIsWeb && Platform.environment['FLUTTER_TEST'] == 'true') return;
    if (!mounted) return;
    setState(() {
      _checkingUpdate = true;
      _updateStatus = 'Memeriksa pembaruan dari server...';
    });
    if (!silent && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Row(
            children: [
              SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)),
              SizedBox(width: 12),
              Text('Memeriksa pembaruan dari server...'),
            ],
          ),
          duration: Duration(seconds: 10),
        ),
      );
    }
    Map<String, dynamic>? info;
    try {
      final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
      try {
        final uri = Uri.parse(_updateManifestUrl).replace(
          queryParameters: {'t': DateTime.now().millisecondsSinceEpoch.toString()},
        );
        final req = await client.getUrl(uri);
        req.headers.set('Cache-Control', 'no-cache');
        final res = await req.close().timeout(const Duration(seconds: 12));
        if (res.statusCode == 200) {
          final body = await res.transform(utf8.decoder).join().timeout(const Duration(seconds: 12));
          info = jsonDecode(body) as Map<String, dynamic>;
        }
      } finally {
        client.close(force: true);
      }
    } catch (_) {
      info = null;
    }
    if (!mounted) return;
    final remote = (info?['build'] as num?)?.toInt() ?? 0;
    final status = info == null
        ? 'Gagal memeriksa pembaruan: tidak bisa menghubungi server. Periksa koneksi internet.'
        : remote <= 0
            ? 'Manifest pembaruan tidak valid (server build: $remote).'
            : remote > _appBuildNumber
                ? 'Pembaruan tersedia: server build $remote, terpasang build $_appBuildNumber.'
                : 'Sudah versi terbaru: build $_appBuildNumber (server build $remote).';
    setState(() {
      _checkingUpdate = false;
      _updateStatus = status;
    });
    if (!silent) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
    }
    if (remote > _appBuildNumber && info != null) {
      await _showUpdateDialog(info, remote);
    } else if (!silent) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(status)),
      );
    }
  }

  Future<void> _showUpdateDialog(Map<String, dynamic> info, int build) async {
    // URL APK dikunci ke rilis resmi; field "apk" dari manifest remote
    // diabaikan agar manifest yang dimanipulasi tidak bisa mengarahkan
    // unduhan ke server lain.
    const apkUrl = 'https://github.com/rzzroza/OpenOBS/releases/download/latest-apk/app-release.apk';
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Pembaruan Tersedia (Build $build)'),
        content: Text(
          'Versi terbaru OpenOBS ditemukan di server.\n\n'
          'Terpasang: Build $_appBuildNumber\n'
          'Terbaru: Build $build\n'
          'Sumber: GitHub release latest-apk\n'
          'Berkas: openobs-$build.apk\n\n'
          'Tekan "Unduh Sekarang" untuk mulai mengunduh. Progress akan ditampilkan.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Nanti')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Unduh Sekarang')),
        ],
      ),
    );
    if (go != true || !mounted) {
      if (go == false) setState(() => _updateStatus = 'Pembaruan build $build tersedia. Pengguna memilih menunda.');
      return;
    }
    setState(() => _updateStatus = 'Mulai mengunduh pembaruan build $build...');

    // Show progress dialog
    final progress = ValueNotifier<int>(-1);
    final stage = ValueNotifier<String>('Menghubungkan ke server GitHub...');
    OpenObsStream.onUpdateProgress((percent) {
      progress.value = percent;
      stage.value = percent < 0
          ? 'Mengunduh openobs-$build.apk... (ukuran tidak diketahui)'
          : 'Mengunduh openobs-$build.apk... $percent%';
    });
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: Text('Mengunduh Pembaruan (Build $build)'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ValueListenableBuilder<int>(
                valueListenable: progress,
                builder: (_, p, __) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    LinearProgressIndicator(
                      value: p < 0 ? null : p / 100,
                      minHeight: 8,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      p < 0 ? 'Progres: menunggu data...' : 'Progres: $p%',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              ValueListenableBuilder<String>(
                valueListenable: stage,
                builder: (_, s, __) => Text(s, style: const TextStyle(fontSize: 13)),
              ),
              const SizedBox(height: 8),
              Text(
                'Sumber: GitHub latest-apk\nBerkas: openobs-$build.apk',
                style: TextStyle(fontSize: 11, color: _hint(context)),
              ),
              const SizedBox(height: 8),
              const Text(
                'Jangan tutup aplikasi selama proses ini. Setelah unduhan selesai, dialog pemasangan Android akan muncul.',
                style: TextStyle(fontSize: 11),
              ),
            ],
          ),
        ),
      ),
    );

    final nav = Navigator.of(context, rootNavigator: true);
    String? path;
    try {
      path = await OpenObsStream.downloadApk(apkUrl, 'openobs-$build.apk');
    } on PlatformException catch (e) {
      path = null;
      stage.value = 'Gagal: ${e.message ?? e.code}';
    } catch (e) {
      path = null;
      stage.value = 'Gagal: $e';
    }
    // Release the dialog closures; late progress events are ignored.
    OpenObsStream.onUpdateProgress((_) {});
    if (path != null && mounted) {
      progress.value = 100;
      stage.value = 'Unduhan selesai (100%). Membuka pemasang Android...';
      await Future<void>.delayed(const Duration(milliseconds: 400));
    }
    if (nav.mounted) nav.pop(); // dismiss progress dialog
    if (!mounted) return;

    if (path == null) {
      setState(() => _updateStatus = 'Unduhan gagal: ${stage.value}');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal mengunduh pembaruan. ${stage.value}')),
      );
      return;
    }

    // Verifikasi integritas: manifest membawa sha256 APK; file yang tidak
    // cocok jangan dipasang (unduhan rusak atau manifest dimanipulasi).
    final actualSha = await OpenObsStream.sha256File(path);
    if (!mounted) return;
    final shaError = updateShaError(
      info['sha256']?.toString(),
      actualSha,
      release: kReleaseMode,
    );
    if (shaError != null) {
      // Berkas ditolak: buang, jangan menumpuk di folder unduhan.
      try {
        File(path).deleteSync();
      } catch (_) {}
      setState(() => _updateStatus = 'Verifikasi kegagalan: $shaError');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$shaError Unduhan dibatalkan.')),
      );
      return;
    }

    setState(() => _updateStatus = 'Unduhan selesai: $path. Membuka installer...');
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Unduhan selesai. Membuka pemasang APK (build $build)...')),
    );

    final ok = await OpenObsStream.installApk(path);
    if (!mounted) return;
    setState(() => _updateStatus = ok
        ? 'APK build $build berhasil diunduh. Ikuti dialog pemasangan Android untuk menyelesaikan update.'
        : 'APK sudah diunduh ($path), tetapi pemasang tidak bisa dibuka. Aktifkan izin "Instal aplikasi tidak dikenal" untuk OpenOBS, lalu coba lagi.');
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Pemasang gagal dibuka. APK tersimpan di: $path. Aktifkan izin instal dari sumber ini.'),
          duration: const Duration(seconds: 6),
        ),
      );
    }
  }

  /// Sends the current text style and overlay transform to the native side.
  void _pushOverlay() {
    OpenObsStream.setTextOverlay(
      _overlayText,
      size: _textSize,
      color: _textColor.toARGB32(),
      bgColor: _textBgColor.toARGB32(),
    );
    OpenObsStream.setOverlayTransform(rotation: _overlayRotation, opacity: _overlayOpacity);
    _saveSettings();
  }

  Widget _overlaySlider({
    required String label,
    required Key sliderKey,
    required double value,
    required double min,
    required double max,
    int? divisions,
    required String display,
    required ValueChanged<double> onChanged,
    required VoidCallback onChangeEnd,
  }) {
    return Row(
      children: [
        SizedBox(
          width: 92,
          child: Text(label, style: TextStyle(fontSize: 13, color: _hint(context))),
        ),
        Expanded(
          child: Slider(
            key: sliderKey,
            value: value,
            min: min,
            max: max,
            divisions: divisions,
            label: display,
            onChanged: onChanged,
            onChangeEnd: (_) => onChangeEnd(),
          ),
        ),
        SizedBox(
          width: 40,
          child: Text(display, textAlign: TextAlign.end, style: const TextStyle(fontSize: 12)),
        ),
      ],
    );
  }

  Widget _overlayColorRow(String label, Color selected, String keyPrefix, ValueChanged<Color> onPick) {
    final selectedArgb = selected.toARGB32();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 92,
            child: Text(label, style: TextStyle(fontSize: 13, color: _hint(context))),
          ),
          Expanded(
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final c in _overlayPalette)
                  Semantics(
                    button: true,
                    selected: c.toARGB32() == selectedArgb,
                    label: 'Warna #${c.toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}',
                    onTap: () => onPick(c),
                    excludeSemantics: true,
                    child: GestureDetector(
                      key: Key('$keyPrefix-${c.toARGB32()}'),
                      onTap: () => onPick(c),
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          color: c,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: c.toARGB32() == selectedArgb ? _effectiveAccent : _cardBorder(context),
                            width: c.toARGB32() == selectedArgb ? 2.5 : 1,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _updateThemeSettings({
    ThemeMode? themeMode,
    String? accentName,
    bool? colorBlind,
    double? textScale,
  }) {
    final prefs = _prefs;
    if (prefs != null) {
      if (themeMode != null) prefs.setString('themeMode', themeMode.name);
      if (accentName != null) prefs.setString('accent', accentName);
      if (colorBlind != null) prefs.setBool('colorBlind', colorBlind);
      if (textScale != null) prefs.setDouble('textScale', textScale);
    }
    if (widget.onSettingsChanged != null) {
      widget.onSettingsChanged!(
        themeMode: themeMode,
        accentName: accentName,
        colorBlind: colorBlind,
        textScale: textScale,
      );
    } else {
      setState(() {});
    }
  }

  void _startTicker() {
    _ticker?.cancel();
    _liveFor = Duration.zero;
    _recordFor = Duration.zero;
    _recordingBytes = 0;
    _tick.value++;
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      _liveFor += const Duration(seconds: 1);
      if (_record && !_paused) _recordFor += const Duration(seconds: 1);
      if (_record && _recordPath.isNotEmpty) {
        try {
          final file = File(_recordPath);
          if (file.existsSync()) _recordingBytes = file.lengthSync();
        } catch (_) {
          // File can rotate or vanish mid-session; keep the last known size.
        }
      }
      _tick.value++;
    });
  }

  static String _fmtBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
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
    _tick.dispose();
    _statsTick.dispose();
    _url.dispose();
    _textOverlay.dispose();
    _filenamePattern.dispose();
    _level.dispose();
    super.dispose();
  }

  String get _target => streamTarget(_url.text);

  static const _presets = {
    'YouTube': 'rtmp://a.rtmp.youtube.com/live2/',
    'TikTok': 'rtmp://push-rtmp-f5.tiktok.com/live/',
    'Twitch': 'rtmp://live.twitch.tv/app/',
    'MediaMTX': 'rtmp://192.168.1.10:1935/live/test',
  };

  void _applyPreset(String prefix) {
    HapticFeedback.selectionClick();
    _url.text = prefix;
    _url.selection = TextSelection.collapsed(offset: prefix.length);
    setState(() {});
  }

  void _applySmartMode(String mode) {
    if (mode == 'performance') {
      setState(() {
        _quality = QualityPreset.all[2]; // 1080p
        _videoFps = 60;
        _bitrateKbps = 5000;
      });
    } else if (mode == 'saver') {
      setState(() {
        _quality = QualityPreset.all[0]; // 480p
        _videoFps = 30;
        _bitrateKbps = 1500;
      });
    } else {
      // balanced: 720p profile (overwrites manual quality/fps/bitrate)
      setState(() {
        _quality = QualityPreset.all[1]; // 720p
        _videoFps = 30;
        _bitrateKbps = 2500;
      });
    }
    _saveSettings();
  }

  Color _statusColor(BuildContext context) {
    final s = _status;
    if (s.startsWith('error') ||
        s.startsWith('failed') ||
        s.startsWith('auth error') ||
        s == 'disconnected' ||
        s == 'reconnect exhausted') {
      return _effectiveLiveRed;
    }
    if (s == 'connected') return _effectiveOkGreen;
    if (s == 'connecting' || s.startsWith('reconnecting')) return Colors.amber;
    return _hint(context);
  }

  static const _defaultFilenamePattern = 'openobs_%CCYY-%MM-%DD_%HH-%mm-%ss';

  /// File name shown in the preview; MP4 is the only supported container.
  String _recordingFileName(String pattern, DateTime time) =>
      '${recordingBaseName(pattern, time)}.mp4';

  /// Video effect filters offered by the native plugin, with Indonesian labels.
  static const _filterLabels = <String, String>{
    'brightness': 'Kecerahan',
    'contrast': 'Kontras',
    'saturation': 'Saturasi',
    'exposure': 'Eksposur',
    'gamma': 'Gamma',
    'sepia': 'Sepia',
    'grayscale': 'Hitam Putih',
    'negative': 'Negatif',
    'cartoon': 'Kartun',
    'pixelated': 'Piksel',
    'blur': 'Buram',
    'sharpness': 'Ketajaman',
  };

  Future<void> _start() async {
    if (_starting || _live) return;
    final wantLive = _captureMode != 'record';
    final url = wantLive ? _target : '';
    if (wantLive && url.isEmpty) {
      setState(() => _status = 'Mode siaran butuh URL RTMP yang valid');
      return;
    }
    final urlError = streamUrlError(url);
    if (urlError != null) {
      setState(() => _status = 'error: $urlError');
      return;
    }
    HapticFeedback.mediumImpact();
    final token = ++_startToken;
    setState(() {
      _starting = true;
      _record = _captureMode != 'live';
      _recordPath = '';
      _paused = false;
    });
    try {
      if (_countdownSeconds > 0) {
        for (var i = _countdownSeconds; i > 0; i--) {
          if (!mounted || token != _startToken) return;
          setState(() => _countdownLeft = i);
          await Future<void>.delayed(const Duration(seconds: 1));
        }
        if (mounted) setState(() => _countdownLeft = 0);
        if (!mounted || token != _startToken) return;
      }
      _overlayText = _textOverlay.text.trim();
      _saveSettings();
      final autoSplitMinutes = _autoSplitRecording ? (_prefs?.getInt('autoSplitMinutes') ?? 30) : 0;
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
              audioBitrate: _audioBitrate * 1024,
              noiseSuppressor: _noiseSuppressor,
              echoCanceler: _echoCanceler,
              fps: _videoFps,
              autoSplitMinutes: autoSplitMinutes,
              gameBoosterDnd: _gameBoosterDND,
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
              audioBitrate: _audioBitrate * 1024,
              noiseSuppressor: _noiseSuppressor,
              echoCanceler: _echoCanceler,
              fps: _videoFps,
              autoSplitMinutes: autoSplitMinutes,
              gameBoosterDnd: _gameBoosterDND,
            );
      if (ok && mounted && token == _startToken) {
        _recordStartedAt = DateTime.now();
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
        OpenObsStream.setAdaptiveBitrate(_adaptiveBitrate);
        _pushOverlay();
        OpenObsStream.setChromaSensitivity(_chromaSensitivity);
        OpenObsStream.setAudioVolume(_volume);
        OpenObsStream.setAudioMute(_muted);
        try {
          final activeFilters = await OpenObsStream.listVideoFilters();
          if (mounted && token == _startToken) {
            setState(() {
              _videoFilters
                ..clear()
                ..addAll(activeFilters);
            });
          }
        } catch (_) {
          // Non-fatal
        }
      }
    } on PlatformException catch (e) {
      if (mounted && token == _startToken) {
        setState(() => _status = 'error: ${e.message}');
      }
    } finally {
      if (mounted && token == _startToken) {
        setState(() => _starting = false);
      }
    }
  }

  /// Konfirmasi sebelum mengeksekusi stop dari tombol.
  Future<void> _confirmStop() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hentikan siaran?'),
        content: const Text('Siaran dan rekaman akan berhenti.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Ya, Hentikan'),
          ),
        ],
      ),
    );
    if (confirmed == true) _stop();
  }

  Future<void> _stop({String? reason}) async {
    if (_stopping) return;
    HapticFeedback.heavyImpact();
    _startToken++;
    final recordPath = _recordPath;
    _stopping = true;
    try {
      await OpenObsStream.stop();
      if (recordPath.isNotEmpty) {
        // Native names the file; rename it to the configured pattern once the
        // muxer is closed (the native side rejects renames while recording).
        try {
          await OpenObsStream.renameRecording(
            recordPath,
            recordingBaseName(_filenamePattern.text, _recordStartedAt ?? DateTime.now()),
          );
        } catch (_) {
          // Keep the native name when the rename is rejected.
        }
      }
      if (reason != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(reason)));
      }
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
          _stopping = false;
          _countdownLeft = 0;
          _status = 'idle';
          _stats = '';
          _recordPath = '';
          _recordStartedAt = null;
          _paused = false;
          _fps = 0;
          _dropped = 0;
          _actualBitrateKbps = 0;
          _recordFor = Duration.zero;
          _recordingBytes = 0;
          _tick.value++;
          _videoFilters.clear();
        });
      }
    }
  }

  Future<void> _togglePause() async {
    final ok = _paused ? await OpenObsStream.resumeRecording() : await OpenObsStream.pauseRecording();
    if (!mounted) return;
    if (ok) {
      setState(() => _paused = !_paused);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Rekaman tidak aktif')),
      );
    }
  }

  Future<void> _flip() async {
    final ok = await OpenObsStream.flipCamera();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ok ? 'Kamera dibalik' : 'Gagal / hanya aktif saat kamera menyala')),
      );
    }
  }

  Future<void> _screenshot() async {
    final path = await OpenObsStream.takeScreenshot();
    if (!mounted) return;
    if (path == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Gagal menangkap layar / belum ada siaran')),
      );
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Tangkapan layar tersimpan: ${path.split('/').last}'),
        action: SnackBarAction(
          label: 'Bagikan',
          onPressed: () => OpenObsStream.shareRecording(path),
        ),
      ),
    );
  }

  void _toggleMute() {
    setState(() => _muted = !_muted);
    OpenObsStream.setAudioMute(_muted);
    _saveSettings();
  }

  /// Switches between record-only, live-only and live-while-recording.
  void _setCaptureMode(String mode) {
    if (_live || _starting || mode == _captureMode) return;
    HapticFeedback.selectionClick();
    setState(() {
      _captureMode = mode;
      _record = mode != 'live';
    });
    _saveSettings();
  }

  Future<void> _pickLogo() async {
    final ok = await OpenObsStream.pickOverlay();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ok ? 'Logo overlay dipilih' : 'Batal / gagal')),
      );
    }
  }

  Future<void> _addVideoFilter(String name) async {
    final ok = await OpenObsStream.addVideoFilter(name);
    if (!mounted) return;
    if (ok) {
      setState(() => _videoFilters.add(name));
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Gagal menambah filter video')),
      );
    }
  }

  Future<void> _removeVideoFilter(String name) async {
    final ok = await OpenObsStream.removeVideoFilter(name);
    if (!mounted) return;
    if (ok) {
      setState(() => _videoFilters.remove(name));
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Gagal menghapus filter video')),
      );
    }
  }

  Future<void> _clearVideoFilters() async {
    final ok = await OpenObsStream.clearVideoFilters();
    if (!mounted) return;
    if (ok) {
      setState(_videoFilters.clear);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Gagal menghapus filter video')),
      );
    }
  }

  Scene _currentScene(String name) => Scene(
        name: name,
        overlayText: _textOverlay.text.trim(),
        overlayScale: _overlayScale,
        overlayPosition: _corner,
        overlayTextSize: _textSize,
        overlayTextColor: _textColor.toARGB32(),
        overlayTextBgColor: _textBgColor.toARGB32(),
        overlayRotation: _overlayRotation,
        overlayOpacity: _overlayOpacity,
        mirror: _mirror,
        chromaSensitivity: _chromaSensitivity,
        volume: _volume,
        mute: _muted,
        bitrateKbps: _bitrateKbps,
        record: _record,
        landscape: _lockLandscape,
        qualityIndex: _quality.index,
        fps: _videoFps,
        hevc: _hevc,
        audioBitrateKbps: _audioBitrate,
        internalAudio: _internalAudio,
        echoCanceler: _echoCanceler,
        noiseSuppressor: _noiseSuppressor,
        filters: _videoFilters.toList(),
      );

  Future<bool> _saveScene() async {
    var typed = 'Scene ${_scenes.length + 1}';
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Simpan scene'),
        content: TextFormField(
          initialValue: typed,
          autofocus: true,
          onChanged: (v) => typed = v,
          decoration: const InputDecoration(labelText: 'Nama scene'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, typed.trim()),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    if (name == null || name.isEmpty || !mounted) return false;
    // Menimpa scene lama tanpa konfirmasi berarti kehilangan konfigurasi.
    if (_scenes.any((s) => s.name == name)) {
      final replace = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Timpa scene?'),
          content: Text('Scene "$name" sudah ada.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Timpa'),
            ),
          ],
        ),
      );
      if (replace != true || !mounted) return false;
    }
    final scene = _currentScene(name);
    setState(() {
      final i = _scenes.indexWhere((s) => s.name == name);
      if (i >= 0) {
        _scenes[i] = scene;
      } else {
        _scenes.add(scene);
      }
      _activeScene = name;
    });
    _saveSettings();
    return true;
  }

  Future<void> _applyScene(Scene scene) async {
    HapticFeedback.selectionClick();
    final previousFilters = _videoFilters.toList();
    final encodeChanged = _quality.index != scene.qualityIndex ||
        _videoFps != scene.fps ||
        _hevc != scene.hevc ||
        _audioBitrate != scene.audioBitrateKbps ||
        _internalAudio != scene.internalAudio ||
        _echoCanceler != scene.echoCanceler ||
        _noiseSuppressor != scene.noiseSuppressor;
    setState(() {
      _textOverlay.text = scene.overlayText;
      _overlayText = scene.overlayText;
      _overlayScale = scene.overlayScale;
      _corner = scene.overlayPosition;
      _textSize = scene.overlayTextSize;
      _textColor = Color(scene.overlayTextColor);
      _textBgColor = Color(scene.overlayTextBgColor);
      _overlayRotation = scene.overlayRotation;
      _overlayOpacity = scene.overlayOpacity;
      _mirror = scene.mirror;
      _chromaSensitivity = scene.chromaSensitivity;
      _volume = scene.volume;
      _muted = scene.mute;
      _bitrateKbps = scene.bitrateKbps;
      _lockLandscape = scene.landscape;
      _quality = QualityPreset.all[scene.qualityIndex.clamp(0, QualityPreset.all.length - 1)];
      _videoFps = scene.fps;
      _hevc = scene.hevc;
      _encoderType = scene.hevc ? 'HEVC (H.265)' : 'AVC (H.264)';
      _audioBitrate = scene.audioBitrateKbps;
      _internalAudio = scene.internalAudio;
      _echoCanceler = scene.echoCanceler;
      _noiseSuppressor = scene.noiseSuppressor;
      _activeScene = scene.name;
      if (!_live) {
        _record = scene.record;
        // Sinkronkan mode dengan setelan rekam scene (sumber kebenaran lama).
        if (_record) {
          _captureMode = _url.text.trim().isNotEmpty ? 'both' : 'record';
        } else {
          _captureMode = _url.text.trim().isNotEmpty ? 'live' : 'record';
        }
      }
    });
    if (encodeChanged) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Kualitas, FPS, codec, dan setelan audio scene berlaku pada sesi berikutnya.',
          ),
        ),
      );
    }
    if (!_live) {
      setState(() {
        _videoFilters
          ..clear()
          ..addAll(scene.filters);
      });
      if (_lockLandscape) {
        SystemChrome.setPreferredOrientations(const [
          DeviceOrientation.landscapeLeft,
          DeviceOrientation.landscapeRight,
        ]);
      } else {
        SystemChrome.setPreferredOrientations(const []);
      }
      _saveSettings();
      return;
    }
    await OpenObsStream.setTextOverlay(
      scene.overlayText,
      size: scene.overlayTextSize,
      color: scene.overlayTextColor,
      bgColor: scene.overlayTextBgColor,
    );
    await OpenObsStream.setOverlayTransform(
      rotation: scene.overlayRotation,
      opacity: scene.overlayOpacity,
    );
    await OpenObsStream.setOverlayScale(scene.overlayScale);
    await OpenObsStream.setOverlayPosition(scene.overlayPosition);
    await OpenObsStream.setMirror(scene.mirror);
    await OpenObsStream.setChromaSensitivity(scene.chromaSensitivity);
    await OpenObsStream.setAudioVolume(scene.volume);
    await OpenObsStream.setAudioMute(scene.mute);
    await OpenObsStream.setVideoBitrate(scene.bitrateKbps * 1024);
    for (final name in previousFilters) {
      if (!scene.filters.contains(name)) await _removeVideoFilter(name);
    }
    for (final name in scene.filters) {
      if (!_videoFilters.contains(name)) await _addVideoFilter(name);
    }
    if (_lockLandscape) {
      SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    } else {
      SystemChrome.setPreferredOrientations(const []);
    }
    _saveSettings();
  }

  Future<void> _renameScene(Scene scene) async {
    final oldName = scene.name;
    var typed = oldName;
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Ganti nama scene'),
        content: TextFormField(
          initialValue: oldName,
          autofocus: true,
          onChanged: (v) => typed = v,
          decoration: const InputDecoration(labelText: 'Nama scene'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, typed.trim()),
            child: const Text('Ubah'),
          ),
        ],
      ),
    );
    if (!mounted || name == null || name.isEmpty || name == oldName) return;
    if (_scenes.any((s) => s.name == name)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nama scene sudah dipakai')),
      );
      return;
    }
    setState(() {
      scene.name = name;
      if (_activeScene == oldName) _activeScene = name;
    });
    _saveSettings();
  }

  Future<void> _deleteScene(Scene scene) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hapus scene?'),
        content: Text(scene.name),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (!mounted || yes != true) return;
    setState(() {
      _scenes.remove(scene);
      if (_activeScene == scene.name) _activeScene = null;
    });
    _saveSettings();
  }

  Future<void> _exportScenes() async {
    final json = Scene.encodeList(_scenes);
    await Clipboard.setData(ClipboardData(text: json));
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Ekspor Scene'),
        content: SingleChildScrollView(
          child: SelectableText(
            json,
            key: const Key('exportScenesJson'),
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  Future<void> _importScenes() async {
    var pasted = '';
    String? error;
    final imported = await showDialog<List<Scene>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialog) => AlertDialog(
          title: const Text('Impor Scene'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                key: const Key('importScenesField'),
                autofocus: true,
                minLines: 3,
                maxLines: 6,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                onChanged: (v) => pasted = v,
                decoration: const InputDecoration(
                  labelText: 'JSON scene',
                  hintText: 'Tempel JSON hasil ekspor di sini',
                ),
              ),
              if (error != null) ...[
                const SizedBox(height: 8),
                Text(
                  error!,
                  key: const Key('importScenesError'),
                  style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.error),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () {
                List<Scene> scenes;
                try {
                  scenes = Scene.decodeList(pasted.trim());
                } catch (_) {
                  // Struktur JSON bisa lolos decode tapi berisi tipe salah.
                  scenes = const [];
                }
                if (scenes.isEmpty) {
                  setDialog(() {
                    error = 'JSON tidak valid atau tidak berisi scene.';
                  });
                  return;
                }
                Navigator.pop(dialogContext, scenes);
              },
              child: const Text('Impor'),
            ),
          ],
        ),
      ),
    );
    if (imported == null || !mounted) return;
    setState(() {
      for (final scene in imported) {
        var name = scene.name;
        var suffix = 1;
        while (_scenes.any((s) => s.name == name)) {
          suffix++;
          name = '${scene.name} ($suffix)';
        }
        scene.name = name;
        _scenes.add(scene);
      }
    });
    _saveSettings();
  }

  void _sceneMenu(Scene scene) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: _cardBg(context),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.play_arrow_rounded),
              title: const Text('Terapkan Scene'),
              onTap: () {
                Navigator.pop(sheetContext);
                _applyScene(scene);
              },
            ),
            ListTile(
              leading: const Icon(Icons.drive_file_rename_outline_rounded),
              title: const Text('Ganti Nama'),
              onTap: () {
                Navigator.pop(sheetContext);
                _renameScene(scene);
              },
            ),
            ListTile(
              leading: Icon(Icons.delete_outline_rounded, color: _effectiveLiveRed),
              title: const Text('Hapus Scene'),
              onTap: () {
                Navigator.pop(sheetContext);
                _deleteScene(scene);
              },
            ),
          ],
        ),
      ),
    );
  }

  /// Rekaman terakhir; null berarti sedang dimuat.
  List<Map<String, Object?>>? _recordings;

  Future<void> _loadRecordings() async {
    final list = await OpenObsStream.listRecordings();
    if (!mounted) return;
    setState(() => _recordings = list);
  }

  Widget _recordingsBody(BuildContext context) {
    final list = _recordings;
    if (list == null) {
      return const Center(child: CircularProgressIndicator());
    }
    void setSheet(VoidCallback fn) => setState(fn);
    if (list.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.video_library_outlined, size: 40, color: _hint(context)),
            const SizedBox(height: 8),
            Text('Belum ada rekaman', style: kTextSubtitle.copyWith(color: _hint(context))),
            const SizedBox(height: 4),
            Text(
              'Rekaman MP4 muncul di sini setelah direkam.',
              style: kTextDetail.copyWith(color: _hint(context)),
            ),
          ],
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            itemCount: list.length,
            separatorBuilder: (_, __) => const Divider(indent: 72),
            itemBuilder: (_, i) {
              final r = list[i];
              final path = r['path'] as String? ?? '';
              final sizeMb = ((r['size'] as num?)?.toDouble() ?? 0) / (1024 * 1024);
              final modified = DateTime.fromMillisecondsSinceEpoch(
                ((r['modified'] as num?)?.toInt() ?? 0),
              );
              return ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: _effectiveAccent.withAlpha(28),
                    borderRadius: BorderRadius.circular(_rCtl),
                  ),
                  child: Icon(Icons.play_arrow_rounded, size: 24, color: _effectiveAccent),
                ),
                title: Text(
                  r['name'] as String? ?? path,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  '${sizeMb.toStringAsFixed(1)} MB  •  ${modified.toString().substring(0, 16)}',
                  style: kTextDetail.copyWith(color: _hint(context)),
                ),
                onTap: () async {
                  final ok = await OpenObsStream.openRecording(path);
                  if (!ok && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Tidak ada aplikasi pemutar video')),
                    );
                  }
                },
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Ubah Nama',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.drive_file_rename_outline_rounded, size: 18),
                      onPressed: () async {
                        if (path == _recordPath) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Rekaman sedang berjalan')),
                          );
                          return;
                        }
                        final currentName = r['name'] as String? ?? path.split('/').last;
                        final dot = currentName.lastIndexOf('.');
                        final base = dot > 0 ? currentName.substring(0, dot) : currentName;
                        var typed = base;
                        final newName = await showDialog<String>(
                          context: context,
                          builder: (dialogContext) => AlertDialog(
                            title: const Text('Ubah nama rekaman'),
                            content: TextFormField(
                              initialValue: base,
                              autofocus: true,
                              onChanged: (v) => typed = v,
                              decoration: const InputDecoration(
                                labelText: 'Nama baru',
                                helperText: 'Ekstensi mengikuti format file',
                              ),
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(dialogContext),
                                child: const Text('Batal'),
                              ),
                              FilledButton(
                                onPressed: () => Navigator.pop(dialogContext, typed.trim()),
                                child: const Text('Ubah'),
                              ),
                            ],
                          ),
                        );
                        if (newName == null || newName.isEmpty) return;
                        final newPath = await OpenObsStream.renameRecording(path, newName);
                        if (!context.mounted) return;
                        if (newPath == null) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Gagal mengubah nama rekaman')),
                          );
                          return;
                        }
                        setSheet(() {
                          list[i] = {
                            ...r,
                            'name': newPath.split('/').last,
                            'path': newPath,
                          };
                        });
                      },
                    ),
                    IconButton(
                      tooltip: 'Potong',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.content_cut_rounded, size: 18),
                      onPressed: () async {
                        if (path == _recordPath) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Rekaman sedang berjalan')),
                          );
                          return;
                        }
                        final durationMs = await OpenObsStream.recordingDuration(path);
                        if (!context.mounted) return;
                        if (durationMs <= 0) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Durasi rekaman tidak dapat dibaca')),
                          );
                          return;
                        }
                        final durS = durationMs / 1000.0;
                        var range = RangeValues(0, durS);
                        String fmtS(double s) =>
                            _fmt(Duration(seconds: s.round()));
                        final cut = await showDialog<bool>(
                          context: context,
                          builder: (dialogContext) => StatefulBuilder(
                            builder: (dialogContext, setDialog) => AlertDialog(
                              title: const Text('Potong rekaman'),
                              content: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    '${fmtS(range.start)} — ${fmtS(range.end)} dari ${fmtS(durS)}',
                                    style: kTextDetail,
                                  ),
                                  const SizedBox(height: 8),
                                  RangeSlider(
                                    values: range,
                                    min: 0,
                                    max: durS,
                                    divisions:
                                        durS >= 2 && durS <= 3600 ? durS.round() : null,
                                    labels: RangeLabels(
                                      fmtS(range.start),
                                      fmtS(range.end),
                                    ),
                                    onChanged: (v) => setDialog(() => range = v),
                                  ),
                                  Text(
                                    'Hasil potongan disimpan sebagai file baru.',
                                    style: kTextDetail.copyWith(color: _hint(context)),
                                  ),
                                ],
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(dialogContext, false),
                                  child: const Text('Batal'),
                                ),
                                FilledButton(
                                  onPressed: () => Navigator.pop(dialogContext, true),
                                  child: const Text('Potong'),
                                ),
                              ],
                            ),
                          ),
                        );
                        if (cut != true || !context.mounted) return;
                        final err = trimRangeError(
                            range.start, range.end, durationMs.toDouble());
                        if (err != null) {
                          ScaffoldMessenger.of(context)
                              .showSnackBar(SnackBar(content: Text(err)));
                          return;
                        }
                        final nav = Navigator.of(context, rootNavigator: true);
                        showDialog(
                          context: context,
                          barrierDismissible: false,
                          builder: (_) => PopScope(
                            canPop: false,
                            child: const AlertDialog(
                              content: Row(
                                children: [
                                  SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  ),
                                  SizedBox(width: 12),
                                  Text('Memotong rekaman...'),
                                ],
                              ),
                            ),
                          ),
                        );
                        String? outPath;
                        String? fail;
                        try {
                          outPath = await OpenObsStream.trimRecording(
                            path,
                            (range.start * 1000).round(),
                            (range.end * 1000).round(),
                          );
                        } on PlatformException catch (e) {
                          fail = e.message ?? e.code;
                        } catch (e) {
                          fail = '$e';
                        }
                        if (nav.mounted) nav.pop();
                        if (!context.mounted) return;
                        if (fail != null) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Gagal memotong: $fail')),
                          );
                          return;
                        }
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Potongan tersimpan: ${outPath!.split('/').last}'),
                          ),
                        );
                        await _loadRecordings();
                      },
                    ),
                    IconButton(
                      tooltip: 'Bagikan',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.share_rounded, size: 18),
                      onPressed: () async {
                        final ok = await OpenObsStream.shareRecording(path);
                        if (!ok && context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Gagal membagikan rekaman')),
                          );
                        }
                      },
                    ),
                    IconButton(
                      tooltip: 'Hapus',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                      onPressed: () async {
                        final yes = await showDialog<bool>(
                          context: context,
                          builder: (dialogContext) => AlertDialog(
                            title: const Text('Hapus rekaman?'),
                            content: Text(
                              r['name'] as String? ?? path,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(dialogContext, false),
                                child: const Text('Batal'),
                              ),
                              FilledButton(
                                onPressed: () => Navigator.pop(dialogContext, true),
                                child: const Text('Hapus'),
                              ),
                            ],
                          ),
                        );
                        if (yes != true) return;
                        if (!context.mounted) return;
                        if (path == _recordPath) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Rekaman sedang berjalan')),
                          );
                          return;
                        }
                        final ok = await OpenObsStream.deleteRecording(path);
                        if (ok) {
                          if (context.mounted) setSheet(() => list.removeAt(i));
                        } else if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Gagal menghapus rekaman')),
                          );
                        }
                      },
                    ),
                  ],
                ),
              );
            },
          );
  }

  Widget get _preview => _screen
      ? Container(
          color: Colors.black,
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.screen_share, size: 40, color: _effectiveAccent),
                SizedBox(height: 8),
                Text(
                  'Mode Siaran Layar Aktif',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                ),
                SizedBox(height: 4),
                Text(
                  'Konten layar Anda sedang disiarkan/direkam',
                  style: TextStyle(color: Color(0x99FFFFFF), fontSize: 12),
                ),
              ],
            ),
          ),
        )
      : !kIsWeb && Platform.isAndroid
          ? const RepaintBoundary(child: AndroidView(viewType: OpenObsStream.previewViewType))
          : Container(color: Colors.black);

  @override
  Widget build(BuildContext context) {
    final settingsOpen = _tab == 2;
    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        setState(() {
          if (_tab == 2 && _settingsView == 2) {
            _settingsView = 1;
          } else {
            _tab = 0;
          }
        });
      },
      child: Scaffold(
      appBar: settingsOpen
          ? AppBar(
              automaticallyImplyLeading: false,
              leading: IconButton(
                key: const ValueKey('settingsBack'),
                tooltip: 'Kembali',
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: () => setState(() {
                  if (_settingsView == 2) {
                    _settingsView = 1;
                  } else {
                    _tab = 0;
                  }
                }),
              ),
              title: Text(_settingsView == 2 ? _settingsTabs[_settingsTab].$1 : 'Pengaturan'),
            )
          : AppBar(
        title: Text(_tab == 1 ? 'Rekaman Tersimpan' : 'OpenOBS'),
        actions: _tab == 1
            ? [
                IconButton(
                  tooltip: 'Muat Ulang',
                  icon: const Icon(Icons.refresh_rounded),
                  onPressed: _loadRecordings,
                ),
              ]
            : [
          _connectionIndicator(),
          const SizedBox(width: 10),
          IconButton(
            tooltip: 'Periksa Pembaruan',
            icon: _checkingUpdate
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.system_update_rounded),
            onPressed: _checkingUpdate ? null : () => _checkForUpdate(),
          ),
          IconButton(
            tooltip: 'Panduan Siaran',
            icon: const Icon(Icons.help_outline_rounded),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const GuideScreen()),
            ),
          ),
        ],
      ),
      body: switch (_tab) {
          1 => _recordingsBody(context),
          2 => _settingsBody(context),
          _ => DecoratedBox(
          // Flat rack surface — no gradient wash.
          decoration: BoxDecoration(
            color: Theme.of(context).brightness == Brightness.dark
                ? kConsoleInk
                : kDayPaper,
          ),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _previewCard(context),
              const SizedBox(height: 12),
              _statusBar(context),
              const SizedBox(height: 12),
              _controlDeck(context),
              const SizedBox(height: 10),
              _quickRow(),
              const SizedBox(height: 10),
              _scenesRow(context),
              const SizedBox(height: 10),
              _quickFilters(context),
              if (_live) ...[
                const SizedBox(height: 12),
                _statsCard(context),
              ],
            ],
          ),
        ),
        },
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        height: 68,
        onDestinationSelected: (i) {
          setState(() {
            _tab = i;
            if (i == 1) _recordings = null;
            if (i == 2) _settingsView = 1;
          });
          if (i == 1) _loadRecordings();
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.videocam_outlined),
            selectedIcon: Icon(Icons.videocam_rounded),
            label: 'Studio',
          ),
          NavigationDestination(
            icon: Icon(Icons.video_library_outlined),
            selectedIcon: Icon(Icons.video_library_rounded),
            label: 'Rekaman',
          ),
          NavigationDestination(
            key: ValueKey('openSettings'),
            icon: Icon(Icons.tune_rounded),
            label: 'Pengaturan',
          ),
        ],
      ),
      ),
    );
  }

  Widget _previewCard(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AspectRatio(
          aspectRatio: _previewAspect,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
            decoration: BoxDecoration(
              color: Colors.black,
              borderRadius: BorderRadius.circular(_rCard),
              border: Border.all(
                color: _live ? _effectiveLiveRed : _cardBorder(context),
                width: _live ? 2 : 1,
              ),
              boxShadow: _live
                  ? [
                      BoxShadow(
                        color: _effectiveLiveRed.withAlpha(45),
                        blurRadius: 16,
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
                if (_live && !_hudAlwaysOnTop) _telemetryHUD(context),
                if (_live)
                  Positioned(
                    top: 12,
                    left: 12,
                    child: ValueListenableBuilder<int>(
                      valueListenable: _tick,
                      builder: (context, _, __) => _LiveBadge(
                        text: _fmt(_liveFor),
                        label: _streamingSession ? 'SIARAN' : 'REKAM',
                        color: _effectiveLiveRed,
                      ),
                    ),
                  ),
                if (_showGuides)
                  IgnorePointer(
                    child: Center(
                      child: FractionallySizedBox(
                        widthFactor: 0.9,
                        heightFactor: 0.9,
                        child: Container(
                          decoration: BoxDecoration(
                            border: Border.all(color: Colors.white24),
                          ),
                        ),
                      ),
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
                if (_live && _hudAlwaysOnTop) _telemetryHUD(context),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            _aspectChip(16 / 9, '16:9'),
            _aspectChip(9 / 16, '9:16'),
            _aspectChip(1, '1:1'),
            const Spacer(),
            IconButton(
              tooltip: 'Panduan Area Aman',
              visualDensity: VisualDensity.compact,
              icon: Icon(
                _showGuides ? Icons.grid_on_rounded : Icons.grid_off_rounded,
                size: 18,
                color: _showGuides ? _effectiveAccent : _hint(context),
              ),
              onPressed: () => setState(() => _showGuides = !_showGuides),
            ),
          ],
        ),
      ],
    );
  }

  Widget _aspectChip(double value, String label) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label, style: const TextStyle(fontSize: 11)),
        selected: _previewAspect == value,
        visualDensity: VisualDensity.compact,
        onSelected: (_) {
          setState(() => _previewAspect = value);
          _prefs?.setDouble('previewAspect', value);
        },
      ),
    );
  }

  static const _quickFilterKeys = ['grayscale', 'sepia', 'cartoon', 'blur'];

  /// Filter paling umum, satu tap dari deck utama; sinkron dengan daftar
  /// filter di Pengaturan karena memakai state dan panggilan native yang sama.
  /// Hanya muncul saat live: rantai filter native baru ada dalam sesi.
  Widget _quickFilters(BuildContext context) {
    if (!_live) return const SizedBox.shrink();
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final key in _quickFilterKeys)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FilterChip(
                label: Text(_filterLabels[key]!, style: const TextStyle(fontSize: 11)),
                selected: _videoFilters.contains(key),
                visualDensity: VisualDensity.compact,
                onSelected: !_live
                    ? null
                    : (on) => on ? _addVideoFilter(key) : _removeVideoFilter(key),
              ),
            ),
        ],
      ),
    );
  }

  /// Telemetry HUD visible only when live; shows encoder FPS, dropped frames, bitrate, connection health.
  Widget _telemetryHUD(BuildContext context) {
    if (!_live) return const SizedBox.shrink();
    // Map position string to alignment
    Alignment align;
    switch (_hudPosition) {
      case 'top-left':
        align = Alignment.topLeft;
        break;
      case 'top-right':
        align = Alignment.topRight;
        break;
      case 'bottom-left':
        align = Alignment.bottomLeft;
        break;
      case 'bottom-right':
      default:
        align = Alignment.bottomRight;
    }
    return Positioned(
      key: const Key('telemetryHUD'),
      child: Align(
        alignment: align,
        child: Card(
          elevation: 0,
          color: kConsolePanel.withAlpha((255 * _hudTransparency / 100).round()),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(_rCtl),
            side: const BorderSide(color: kConsoleLine),
          ),
          child: Padding(
            padding: const EdgeInsets.all(8.0),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.circle, size: 12, color: Colors.green),
                const SizedBox(width: 4),
                Text('$_fps fps',
                    style: TextStyle(
                        fontSize: _hudFontSize,
                        color: Colors.green,
                        fontFamily: 'monospace')),
                const SizedBox(width: 6),
                Text('$_dropped hilang',
                    style: TextStyle(
                        fontSize: _hudFontSize,
                        color: Colors.white70,
                        fontFamily: 'monospace')),
                const SizedBox(width: 6),
                Text('${_actualBitrateKbps > 0 ? _actualBitrateKbps : _bitrateKbps} kbps',
                    style: TextStyle(
                        fontSize: _hudFontSize,
                        color: kConsoleAmber,
                        fontFamily: 'monospace')),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _statusBar(BuildContext context) {
    final stateColor = _live
        ? _effectiveLiveRed
        : _starting
            ? _effectiveAccent
            : _hint(context);
    final active = _live || _starting;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: active ? stateColor.withAlpha(18) : _cardBg(context),
        borderRadius: BorderRadius.circular(_rCtl),
        border: Border.all(color: active ? stateColor.withAlpha(110) : _cardBorder(context)),
      ),
      child: Row(
        children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: _starting
                ? SizedBox(
                    key: const ValueKey('starting'),
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2, color: stateColor),
                  )
                : Container(
                    // Tally lamp: solid, glows only while on air.
                    key: ValueKey(_live),
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: stateColor,
                      shape: BoxShape.circle,
                      boxShadow: _live
                          ? [BoxShadow(color: stateColor.withAlpha(170), blurRadius: 6)]
                          : null,
                    ),
                  ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: Text(
                _status,
                key: ValueKey(_status),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: kTextBody.copyWith(color: _statusColor(context), fontWeight: FontWeight.w500),
              ),
            ),
          ),
          ValueListenableBuilder<int>(
            valueListenable: _statsTick,
            builder: (context, _, __) => _stats.isEmpty
                ? const SizedBox.shrink()
                : Text(
                    _stats,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: kTextMono.copyWith(
                      color: _effectiveAccent,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  /// Bar level mikrofon realtime; hanya bar ini yang rebuild saat level berubah.
  Widget _vuMeter(BuildContext context) {
    return RepaintBoundary(
      key: const Key('vuMeter'),
      child: Semantics(
        // Bar berubah tiap frame; jangan umumkan ke pembaca layar.
        container: true,
        excludeSemantics: true,
        label: 'Level mikrofon',
        child: ValueListenableBuilder<int>(
        valueListenable: _level,
        builder: (context, level, _) {
          final pct = level.clamp(0, 100);
          final color = pct >= 85
              ? _effectiveLiveRed
              : pct >= 60
                  ? const Color(0xFFFACC15)
                  : const Color(0xFF22C55E);
          return ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: SizedBox(
              height: 6,
              child: LinearProgressIndicator(
                value: pct / 100,
                backgroundColor: _cardBorder(context),
                valueColor: AlwaysStoppedAnimation<Color>(color),
              ),
            ),
          );
        },
      ),
      ),
    );
  }

  Widget _statsCard(BuildContext context) {
    final recording = _record;
    return AnimatedBuilder(
      animation: Listenable.merge([_tick, _statsTick]),
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _SectionHeader(title: 'Statistik', icon: Icons.monitor_heart_rounded),
          const SizedBox(height: 8),
          _SettingsCard(
            children: [
              _statRow(context, 'Durasi Sesi', _fmt(_liveFor)),
              const Divider(),
              _statRow(context, 'Bitrate', '${_actualBitrateKbps > 0 ? _actualBitrateKbps : _bitrateKbps} kbps'),
              const Divider(),
              _statRow(context, 'FPS', '$_fps'),
              const Divider(),
              _statRow(context, 'Bingkai Hilang', '$_dropped'),
              const Divider(),
              ValueListenableBuilder<int>(
                valueListenable: _level,
                builder: (context, level, _) => _statRow(context, 'Level dB', '${_levelToDb(level).toStringAsFixed(1)} dB'),
              ),
              const Divider(),
              _statRow(context, 'Durasi Rekaman', recording ? _fmt(_recordFor) : '-'),
              const Divider(),
              _statRow(context, 'Ukuran Rekaman', recording ? _fmtBytes(_recordingBytes) : '-'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statRow(BuildContext context, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(label, style: TextStyle(fontSize: 13, color: _hint(context)))),
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              fontFamily: 'monospace',
              color: _effectiveAccent,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  /// Beginner-friendly capture mode: record, live, or both.
  Widget _modeSelector() {
    final disabled = _live || _starting;
    ChoiceChip chip(String value, String label) => ChoiceChip(
          label: Text(label, style: const TextStyle(fontSize: 12)),
          selected: _captureMode == value,
          onSelected: disabled ? null : (_) => _setCaptureMode(value),
        );
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        chip('record', 'Rekam'),
        chip('live', 'Siaran'),
        chip('both', 'Siaran + Rekam'),
      ],
    );
  }

  /// Titik koneksi di top bar: hijau saat terhubung, merah saat tidak.
  Widget _connectionIndicator() {
    final connected = _status == 'connected';
    return Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(
        color: connected ? _effectiveOkGreen : _effectiveLiveRed.withAlpha(160),
        shape: BoxShape.circle,
      ),
    );
  }

  Widget _actionBar() {
    final running = _live || _starting;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      child: running
          ? Row(
              key: const ValueKey('running-controls'),
              children: [
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    onPressed: _starting && !_live ? () => _stop() : () => _confirmStop(),
                    icon: const Icon(Icons.stop_rounded, size: 20),
                    label: Text(_starting && !_live ? 'Batal' : 'Hentikan'),
                    style: FilledButton.styleFrom(
                      backgroundColor: _effectiveLiveRed.withAlpha(30),
                      foregroundColor: _effectiveLiveRed,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(_rCtl)),
                    ),
                  ),
                ),
                if (_live && _record) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _togglePause,
                      icon: Icon(_paused ? Icons.play_arrow_rounded : Icons.pause_rounded, size: 18),
                      label: Text(_paused ? 'Lanjut' : 'Jeda'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(_rCtl)),
                      ),
                    ),
                  ),
                ],
              ],
            )
          : SizedBox(
              key: const ValueKey('go'),
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _start,
                icon: const Icon(Icons.fiber_manual_record, size: 18),
                label: Text(switch (_captureMode) {
                  'live' => 'Mulai Siaran',
                  'both' => 'Mulai Siaran + Rekam',
                  _ => 'Mulai Rekam',
                }),
                style: FilledButton.styleFrom(
                  backgroundColor: _effectiveLiveRed,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(_rCtl)),
                ),
              ),
            ),
    );
  }

  /// Mode, aksi utama dan level mic dalam satu kartu: kontrol siaran
  /// terbaca sebagai satu unit, bukan potongan yang ditempel.
  Widget _controlDeck(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
      decoration: BoxDecoration(
        color: _cardBg(context),
        borderRadius: BorderRadius.circular(_rCard),
        border: Border.all(color: _cardBorder(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _modeSelector(),
          const SizedBox(height: 10),
          _actionBar(),
          const SizedBox(height: 10),
          _vuMeter(context),
        ],
      ),
    );
  }

  Widget _quickRow() {
    return Row(
      children: [
        _quickAction(Icons.cameraswitch_rounded, 'Balik', _flip),
        const SizedBox(width: 8),
        _quickAction(Icons.photo_camera_rounded, 'Foto', _screenshot),
        const SizedBox(width: 8),
        _quickAction(Icons.image_rounded, 'Logo', _pickLogo),
      ],
    );
  }

  Widget _quickAction(IconData icon, String label, VoidCallback onTap) {
    return Expanded(
      child: OutlinedButton.icon(
        onPressed: onTap,
        icon: Icon(icon, size: 16),
        label: Text(label, style: const TextStyle(fontSize: 12)),
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(_rCtl)),
        ),
      ),
    );
  }

  Widget _scenesRow(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      decoration: BoxDecoration(
        color: _cardBg(context),
        borderRadius: BorderRadius.circular(_rCtl),
        border: Border.all(color: _cardBorder(context)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: _scenes.isEmpty
                    ? Text(
                        'Belum ada scene. Atur studio lalu simpan.',
                        style: TextStyle(fontSize: 11, color: _hint(context)),
                      )
                    : SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [for (final scene in _scenes) _sceneChip(scene)],
                        ),
                      ),
              ),
              const SizedBox(width: 8),
              TextButton.icon(
                onPressed: _saveScene,
                icon: const Icon(Icons.add_rounded, size: 16),
                label: const Text('Simpan Scene', style: TextStyle(fontSize: 12)),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(_rCtl)),
                ),
              ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: TextButton.icon(
                  onPressed: _exportScenes,
                  icon: const Icon(Icons.upload_rounded, size: 16),
                  label: const Text('Ekspor Scene', style: TextStyle(fontSize: 12)),
                ),
              ),
              Expanded(
                child: TextButton.icon(
                  onPressed: _importScenes,
                  icon: const Icon(Icons.download_rounded, size: 16),
                  label: const Text('Impor Scene', style: TextStyle(fontSize: 12)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _sceneChip(Scene scene) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: GestureDetector(
        onLongPress: () {
          HapticFeedback.mediumImpact();
          _sceneMenu(scene);
        },
        child: ChoiceChip(
          label: Text(scene.name, style: const TextStyle(fontSize: 11)),
          selected: scene.name == _activeScene,
          visualDensity: VisualDensity.compact,
          onSelected: (_) => _applyScene(scene),
        ),
      ),
    );
  }

  static final _settingsTabs = [
    ('Umum', Icons.folder_rounded),
    ('Kualitas Video', Icons.videocam_rounded),
    ('Audio', Icons.mic_rounded),
    ('Siaran / Server', Icons.output_rounded),
    ('Perekaman', Icons.insert_drive_file_rounded),
    ('Filter Video', Icons.layers_rounded),
    ('Manajemen Scene', Icons.folder_special_rounded),
    ('Tampilan', Icons.palette_rounded),
    ('Performa', Icons.settings_rounded),
    ('Lanjutan', Icons.more_rounded),
  ];

  static const _settingsSubtitles = [
    'Pembaruan aplikasi',
    'Kamera, resolusi, FPS, HUD',
    'Mikrofon, bitrate, noise, VU',
    'URL, bitrate adaptif, sambung ulang',
    'Format, nama file, direktori',
    'Overlay, filter, watermark',
    'Terapkan, ganti nama, hapus',
    'Tema, aksen, skala teks',
    'Mode performa, hitung mundur',
    'Tentang, panduan, bantuan',
  ];

  Widget _settingsBody(BuildContext context) {
    if (_settingsView == 1) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final columns = constraints.maxWidth >= 600 ? 3 : 2;
          const spacing = 10.0;
          final tileWidth =
              (constraints.maxWidth - 32 - spacing * (columns - 1)) / columns;
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            child: Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: [
                for (var i = 0; i < _settingsTabs.length; i++)
                  SizedBox(
                    width: tileWidth,
                    child: _settingsCategoryCard(context, i),
                  ),
              ],
            ),
          );
        },
      );
    }
    final section = switch (_settingsTab.clamp(0, _settingsTabs.length - 1)) {
      0 => _generalSettings(context),
      1 => _videoSettings(context),
      2 => _audioSettings(context),
      3 => _streamSettings(context),
      4 => _recordingSettings(context),
      5 => _overlaySettings(context),
      6 => _sceneSettings(context),
      7 => _appearanceSettings(context),
      8 => _performanceSettings(context),
      _ => _advancedSettings(context),
    };
    return ListView(
      padding: const EdgeInsets.all(16),
      children: section,
    );
  }

  Widget _settingsCategoryCard(BuildContext context, int i) {
    final accent = _effectiveAccent;
    return Container(
      decoration: BoxDecoration(
        color: _cardBg(context),
        borderRadius: BorderRadius.circular(_rCard),
        border: Border.all(color: _cardBorder(context)),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: ValueKey('settingsCategory-${_settingsTabs[i].$1}'),
          borderRadius: BorderRadius.circular(_rCard),
          onTap: () => setState(() {
            _settingsTab = i;
            _settingsView = 2;
          }),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: accent.withAlpha(28),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(_settingsTabs[i].$2, size: 18, color: accent),
                ),
                const SizedBox(height: 10),
                Text(
                  _settingsTabs[i].$1,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: kTextBody.copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 3),
                Text(
                  _settingsSubtitles[i],
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: kTextDetail.copyWith(color: _hint(context)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _sceneSettings(BuildContext context) {
    return [
      const _SectionHeader(title: 'Manajemen Scene', icon: Icons.folder_special_rounded),
      const SizedBox(height: 8),
      _SettingsCard(
        children: [
          ..._scenes.map((scene) => ListTile(
            title: Text(scene.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
            trailing: IconButton(
              tooltip: 'Hapus scene',
              icon: const Icon(Icons.delete_rounded, color: Colors.red),
              onPressed: () async {
                final confirmed = await showDialog<bool>(
                  context: context,
                  builder: (dialogContext) => AlertDialog(
                    title: Text('Hapus scene "${scene.name}"?'),
                    content: const Text('Tindakan ini tidak dapat dibatalkan.'),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.of(dialogContext).pop(false),
                        child: const Text('Batal'),
                      ),
                      TextButton(
                        onPressed: () => Navigator.of(dialogContext).pop(true),
                        child: const Text('Hapus'),
                      ),
                    ],
                  ),
                );
                if (confirmed == true) {
                  _deleteScene(scene);
                  if (mounted) setState(() {});
                }
              },
            ),
            onTap: () => _applyScene(scene),
          )),
          const Divider(),
          ListTile(
            title: const Text('Tambah Scene', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
            trailing: const Icon(Icons.add_rounded),
            onTap: () async {
              await _saveScene();
              if (mounted) setState(() {});
            },
          ),
        ],
      ),
    ];
  }

  List<Widget> _videoSettings(BuildContext context) {
    return [
      const _SectionHeader(title: 'Video', icon: Icons.videocam_rounded),
      const SizedBox(height: 8),
      _SettingsCard(
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Rekam Layar', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
            subtitle: Text('Siarkan layar HP alih-alih kamera depan/belakang', style: TextStyle(fontSize: 11, color: _hint(context))),
            value: _screen,
            onChanged: (v) => setState(() {
              _screen = v;
              _saveSettings();
            }),
          ),
          const Divider(),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Encoder HEVC (H.265)', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
            subtitle: Text('Kompresi tinggi, hemat bandwidth (opsional)', style: TextStyle(fontSize: 11, color: _hint(context))),
            value: _hevc,
            onChanged: (v) => setState(() {
              _hevc = v;
              _saveSettings();
            }),
          ),
          const Divider(),
          Row(
            children: [
              const Expanded(child: Text('Encoder Perangkat Keras', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500))),
              DropdownButton<String>(
                value: _encoderType,
                underline: const SizedBox.shrink(),
                dropdownColor: _cardBg(context),
                items: const [
                  DropdownMenuItem(value: 'AVC (H.264)', child: Text('AVC (H.264)', style: TextStyle(fontSize: 13))),
                  DropdownMenuItem(value: 'HEVC (H.265)', child: Text('HEVC (H.265)', style: TextStyle(fontSize: 13))),
                ],
                onChanged: _live
                    ? null
                    : (v) {
                        if (v == null) return;
                        setState(() {
                          _encoderType = v;
                          // Native hanya punya flag hevc; AV1 belum didukung.
                          _hevc = v != 'AVC (H.264)';
                        });
                        _saveSettings();
                      },
              ),
            ],
          ),
          if (_deviceTier.isNotEmpty) ...[
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Profil perangkat: $_deviceTier',
                    style: TextStyle(fontSize: 11, color: _hint(context)),
                  ),
                ),
                TextButton(
                  onPressed: () async {
                    final prefs = _prefs;
                    if (prefs == null) return;
                    await prefs.remove('hardwareAutoTuned');
                    await _autoTuneToDevice(prefs);
                  },
                  child: const Text('Deteksi Ulang', style: TextStyle(fontSize: 11)),
                ),
              ],
            ),
          ],
          const Divider(),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Penguat Game (Jangan Ganggu otomatis)', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
            subtitle: Text('Blokir notifikasi saat siaran/rekam game', style: TextStyle(fontSize: 11, color: _hint(context))),
            value: _gameBoosterDND,
            onChanged: (v) => setState(() {
              _gameBoosterDND = v;
              _saveSettings();
            }),
          ),
          const Divider(),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Pecah Rekaman Otomatis', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
            subtitle: Text('Pecah berkas tiap 30 menit agar tidak rusak', style: TextStyle(fontSize: 11, color: _hint(context))),
            value: _autoSplitRecording,
            onChanged: (v) => setState(() {
              _autoSplitRecording = v;
              _saveSettings();
            }),
          ),
          const Divider(),
          Row(
            children: [
              const Expanded(child: Text('Laju Bingkai (FPS)', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500))),
              DropdownButton<int>(
                value: _videoFps,
                underline: const SizedBox.shrink(),
                dropdownColor: _cardBg(context),
                items: const [
                  DropdownMenuItem(value: 24, child: Text('24 fps')),
                  DropdownMenuItem(value: 30, child: Text('30 fps')),
                  DropdownMenuItem(value: 60, child: Text('60 fps')),
                ],
                onChanged: _live
                    ? null
                    : (v) {
                        if (v != null) {
                          setState(() => _videoFps = v);
                          _saveSettings();
                        }
                      },
              ),
            ],
          ),
          const Divider(),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Cermin Pratinjau Kamera', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
            subtitle: Text('Cerminkan tampilan pratinjau (hasil akhir tetap normal)', style: TextStyle(fontSize: 11, color: _hint(context))),
            value: _mirror,
            onChanged: (v) {
              setState(() => _mirror = v);
              OpenObsStream.setMirror(v);
              _saveSettings();
            },
          ),
          const Divider(),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Kunci Posisi Lanskap', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
            value: _lockLandscape,
            onChanged: (v) => setState(() {
              _lockLandscape = v;
              _saveSettings();
            }),
          ),
          const SizedBox(height: 8),
          // HUD Settings card
          _SettingsCard(
            children: [
              const Text('HUD Telemetri', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
              const Divider(),
              Row(
                children: [
                  const Expanded(child: Text('Posisi', style: TextStyle(fontSize: 12))),
                  Expanded(
                    child: DropdownButton<String>(
                      value: _hudPosition,
                      underline: const SizedBox.shrink(),
                      dropdownColor: _cardBg(context),
                      items: const [
                        DropdownMenuItem(value: 'top-left', child: Text('Kiri Atas', style: TextStyle(fontSize: 11))),
                        DropdownMenuItem(value: 'top-right', child: Text('Atas Kanan', style: TextStyle(fontSize: 11))),
                        DropdownMenuItem(value: 'bottom-left', child: Text('Bawah Kiri', style: TextStyle(fontSize: 11))),
                        DropdownMenuItem(value: 'bottom-right', child: Text('Bawah Kanan', style: TextStyle(fontSize: 11))),
                      ],
                      onChanged: (v) {
                        if (v != null && !_live) {
                          setState(() => _hudPosition = v);
                          _saveSettings();
                        }
                      },
                    ),
                  ),
                ],
              ),
              const Divider(),
              Row(
                children: [
                  const Expanded(child: Text('Selalu di Atas', style: TextStyle(fontSize: 12))),
                  Switch(
                    value: _hudAlwaysOnTop,
                    onChanged: (v) {
                      if (!_live) {
                        setState(() => _hudAlwaysOnTop = v);
                        _saveSettings();
                      }
                    },
                  ),
                ],
              ),
              const Divider(),
              Row(
                children: [
                  const Expanded(child: Text('Kecerahan', style: TextStyle(fontSize: 12))),
                  Expanded(
                    child: Slider(
                      value: _hudTransparency.toDouble(),
                      min: 0,
                      max: 100,
                      divisions: 10,
                      label: _hudTransparency.round().toString(),
                      onChanged: (v) {
                        if (!_live) {
                          setState(() => _hudTransparency = v.round());
                          _saveSettings();
                        }
                      },
                    ),
                  ),
                ],
              ),
              const Divider(),
              Row(
                children: [
                  const Expanded(child: Text('Ukuran Teks', style: TextStyle(fontSize: 12))),
                  Expanded(
                    child: DropdownButton<double>(
                      value: _hudFontSize,
                      underline: const SizedBox.shrink(),
                      dropdownColor: _cardBg(context),
                      items: const [
                        DropdownMenuItem(value: 10.0, child: Text('Kecil', style: TextStyle(fontSize: 10))),
                        DropdownMenuItem(value: 12.0, child: Text('Sedang', style: TextStyle(fontSize: 12))),
                        DropdownMenuItem(value: 14.0, child: Text('Besar', style: TextStyle(fontSize: 14))),
                      ],
                      onChanged: (v) {
                        if (!_live && v != null) {
                          setState(() => _hudFontSize = v);
                          _saveSettings();
                        }
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Expanded(child: Text('Resolusi', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500))),
              DropdownButton<QualityPreset>(
                value: _quality,
                underline: const SizedBox.shrink(),
                dropdownColor: _cardBg(context),
                items: [
                  for (final q in QualityPreset.all)
                    DropdownMenuItem(value: q, child: Text(q.label, style: const TextStyle(fontSize: 13))),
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
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text('Bitrate', style: TextStyle(fontSize: 13, color: _hint(context))),
              const SizedBox(width: 12),
              Expanded(
                child: Slider(
                  value: _bitrateKbps.toDouble().clamp(500, 8000).toDouble(),
                  min: 500,
                  max: 8000,
                  divisions: 30,
                  onChanged: (v) => setState(() => _bitrateKbps = v.round()),
                  onChangeEnd: (_) {
                    if (_live) OpenObsStream.setVideoBitrate(_bitrateKbps * 1024);
                    _saveSettings();
                  },
                ),
              ),
              SizedBox(
                width: 54,
                child: Text('$_bitrateKbps k', style: TextStyle(fontSize: 12, fontFamily: 'monospace', color: _effectiveAccent)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Kualitas, FPS, dan codec berlaku pada sesi berikutnya; bitrate juga diterapkan saat siaran aktif.',
            style: TextStyle(fontSize: 11, color: _hint(context)),
          ),
        ],
      ),
    ];
  }

  List<Widget> _streamSettings(BuildContext context) {
    return [
      const _SectionHeader(title: 'Keluaran', icon: Icons.output_rounded),
      const SizedBox(height: 8),
      _SettingsCard(
        children: [
          TextField(
            controller: _url,
            keyboardType: TextInputType.url,
            obscureText: _hideStreamKey,
            onChanged: (_) => setState(() {}),
            style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
            decoration: InputDecoration(
              labelText: 'URL Server / Stream Key',
              hintText: 'rtmp://live.twitch.tv/app/...',
              helperText: 'Dukung RTMP, RTMPS, SRT, RTSP. Kosongkan untuk rekam lokal saja.',
              helperMaxLines: 2,
              suffixIcon: IconButton(
                tooltip: _hideStreamKey ? 'Tampilkan stream key' : 'Sembunyikan stream key',
                icon: Icon(_hideStreamKey ? Icons.visibility_off_rounded : Icons.visibility_rounded, size: 20),
                onPressed: () => setState(() => _hideStreamKey = !_hideStreamKey),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final p in _presets.entries)
                ActionChip(
                  label: Text(p.key, style: const TextStyle(fontSize: 12)),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _applyPreset(p.value),
                ),
            ],
          ),
          const Divider(),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Bitrate Adaptif', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
            subtitle: Text(
              'Turunkan bitrate otomatis saat koneksi tidak stabil, naik lagi setelah 30 detik stabil',
              style: TextStyle(fontSize: 11, color: _hint(context)),
            ),
            value: _adaptiveBitrate,
            onChanged: (v) {
              setState(() => _adaptiveBitrate = v);
              OpenObsStream.setAdaptiveBitrate(v);
              _saveSettings();
            },
          ),
          const Divider(),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Sambung Ulang Otomatis', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
            subtitle: Text('Otomatis coba sambung ulang 3x jika terputus', style: TextStyle(fontSize: 11, color: _hint(context))),
            value: _reconnect,
            onChanged: (v) => setState(() {
              _reconnect = v;
              _saveSettings();
            }),
          ),
        ],
      ),
    ];
  }

  List<Widget> _recordingSettings(BuildContext context) {
    return [
      const _SectionHeader(title: 'Rekaman', icon: Icons.insert_drive_file_rounded),
      const SizedBox(height: 8),
      _SettingsCard(
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Simpan Rekaman ke File', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
            subtitle: Text('Simpan salinan lokal bersamaan dengan siaran', style: TextStyle(fontSize: 11, color: _hint(context))),
            value: _record,
            // Saat live, rekaman berjalan di native: ubah setelah berhenti.
            onChanged: _live
                ? null
                : (v) => _setCaptureMode(
                      v ? (_captureMode == 'live' ? 'both' : _captureMode) : 'live',
                    ),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const Key('filenamePatternField'),
            controller: _filenamePattern,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
            decoration: InputDecoration(
              labelText: 'Pola Nama File',
              hintText: _defaultFilenamePattern,
              helperText: 'Token: %CCYY %MM %DD %HH %mm %ss',
            ),
            onChanged: (_) {
              setState(() {});
              _saveSettings();
            },
          ),
          const SizedBox(height: 6),
          Text(
            'Pratinjau: ${_recordingFileName(_filenamePattern.text, DateTime.now())}',
            key: const Key('filenamePreview'),
            style: TextStyle(fontSize: 11, fontFamily: 'monospace', color: _hint(context)),
          ),
          if (_recordPath.isNotEmpty) ...[
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.black26,
                borderRadius: BorderRadius.circular(_rCtl),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Lokasi: $_recordPath',
                      style: TextStyle(fontSize: 10, color: _hint(context), fontFamily: 'monospace'),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Salin Lokasi',
                    visualDensity: VisualDensity.compact,
                    icon: Icon(Icons.copy_rounded, size: 14, color: _hint(context)),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: _recordPath));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Lokasi disalin')),
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    ];
  }

  List<Widget> _audioSettings(BuildContext context) {
    return [
      const _SectionHeader(title: 'Audio', icon: Icons.mic_rounded),
      const SizedBox(height: 8),
      _SettingsCard(
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Peredam Bising & Gema (DSP)', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
            subtitle: Text('Pembersih suara mikrofon bawaan', style: TextStyle(fontSize: 11, color: _hint(context))),
            value: _filters,
            onChanged: (v) => setState(() {
              _filters = v;
              _saveSettings();
            }),
          ),
          if (_screen) ...[
            const Divider(),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Audio Internal (Android 10+)', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
              subtitle: Text('Tangkap suara game/aplikasi saat rekam layar', style: TextStyle(fontSize: 11, color: _hint(context))),
              value: _internalAudio,
              onChanged: (v) => setState(() {
                _internalAudio = v;
                _saveSettings();
              }),
            ),
          ],
          const Divider(),
          const SizedBox(height: 4),
          Row(
            children: [
              Icon(Icons.settings_voice_rounded, size: 14, color: _hint(context)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _screen && _internalAudio
                      ? 'Sumber audio: internal layar + mikrofon'
                      : 'Sumber audio: mikrofon kamera',
                  style: TextStyle(fontSize: 11, color: _hint(context)),
                ),
              ),
            ],
          ),
          if (!_screen)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Audio internal layar hanya tersedia di mode Rekam Layar (butuh izin proyeksi layar).',
                style: TextStyle(fontSize: 10, color: _hint(context)),
              ),
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              OutlinedButton.icon(
                onPressed: _toggleMute,
                icon: Icon(_muted ? Icons.mic_off_rounded : Icons.mic_rounded, size: 18),
                label: Text(
                  _muted ? 'Mikrofon bisu' : 'Mikrofon aktif',
                  style: const TextStyle(fontSize: 12),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _muted ? _effectiveLiveRed : _effectiveOkGreen,
                  side: BorderSide(color: _muted ? _effectiveLiveRed : _cardBorder(context)),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(_rCtl)),
                ),
              ),
              const Spacer(),
              Text(
                '$_volume%',
                style: TextStyle(fontSize: 12, fontFamily: 'monospace', color: _effectiveAccent),
              ),
            ],
          ),
          Slider(
            value: _volume.toDouble(),
            min: 0,
            max: 100,
            divisions: 20,
            label: 'Volume $_volume%',
            onChanged: (v) {
              setState(() => _volume = v.round());
            },
            onChangeEnd: (_) {
              OpenObsStream.setAudioVolume(_volume);
              _saveSettings();
            },
          ),
          _VuMeter(level: _level, effectiveLiveRed: _effectiveLiveRed, effectiveAccent: _effectiveAccent, hintColor: _hint(context)),
          const Divider(),
          Row(
            children: [
              const Expanded(child: Text('Bitrate Audio', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500))),
              DropdownButton<int>(
                value: _audioBitrate,
                underline: const SizedBox.shrink(),
                dropdownColor: _cardBg(context),
                items: [
                  for (final b in _audioBitrateOptions)
                    DropdownMenuItem(value: b, child: Text('$b kbps')),
                ],
                onChanged: _live
                    ? null
                    : (v) {
                        if (v != null) {
                          setState(() => _audioBitrate = v);
                          _saveSettings();
                        }
                      },
              ),
            ],
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Penekan Bising', style: TextStyle(fontSize: 14)),
            subtitle: Text('Kurangi suara latar', style: TextStyle(fontSize: 11, color: _hint(context))),
            value: _noiseSuppressor,
            onChanged: _live
                ? null
                : (v) => setState(() {
                      _noiseSuppressor = v;
                      _saveSettings();
                    }),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Penghapus Gema', style: TextStyle(fontSize: 14)),
            subtitle: Text('Kurangi gema dari speaker', style: TextStyle(fontSize: 11, color: _hint(context))),
            value: _echoCanceler,
            onChanged: _live
                ? null
                : (v) => setState(() {
                      _echoCanceler = v;
                      _saveSettings();
                    }),
          ),
        ],
      ),
    ];
  }

  List<Widget> _overlaySettings(BuildContext context) {
    return [
      const _SectionHeader(title: 'Overlay & Filter', icon: Icons.layers_rounded),
      const SizedBox(height: 8),
      _SettingsCard(
        children: [
          Row(
            children: [
              const Expanded(child: Text('Posisi Logo Watermark', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500))),
              DropdownButton<String>(
                value: _corner,
                underline: const SizedBox.shrink(),
                dropdownColor: _cardBg(context),
                items: const [
                  DropdownMenuItem(value: 'topLeft', child: Text('Kiri Atas')),
                  DropdownMenuItem(value: 'topRight', child: Text('Kanan Atas')),
                  DropdownMenuItem(value: 'bottomLeft', child: Text('Kiri Bawah')),
                  DropdownMenuItem(value: 'bottomRight', child: Text('Kanan Bawah')),
                ],
                onChanged: (c) {
                  if (c != null) {
                    setState(() => _corner = c);
                    OpenObsStream.setOverlayPosition(c);
                    _saveSettings();
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text('Ukuran Logo', style: TextStyle(fontSize: 13, color: _hint(context))),
              const SizedBox(width: 12),
              Expanded(
                child: Slider(
                  value: _overlayScale.toDouble(),
                  min: 5,
                  max: 50,
                  divisions: 9,
                  onChanged: (v) {
                    setState(() => _overlayScale = v.round());
                  },
                  onChangeEnd: (_) {
                    OpenObsStream.setOverlayScale(_overlayScale);
                    _saveSettings();
                  },
                ),
              ),
              IconButton(
                tooltip: 'Hapus Semua Overlay',
                icon: Icon(Icons.delete_outline_rounded, color: _hint(context)),
                onPressed: () {
                  setState(() => _overlayText = '');
                  _textOverlay.clear();
                  OpenObsStream.clearOverlay();
                  _saveSettings();
                },
              ),
            ],
          ),
          const Divider(),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _textOverlay,
                  style: const TextStyle(fontSize: 13),
                  decoration: const InputDecoration(
                    hintText: 'Tulis teks overlay watermark...',
                    isDense: true,
                  ),
                  onSubmitted: (t) {
                    setState(() => _overlayText = t);
                    _pushOverlay();
                  },
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: kConsoleLine,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                ),
                onPressed: () {
                  final t = _textOverlay.text.trim();
                  setState(() => _overlayText = t);
                  _pushOverlay();
                },
                child: const Text('Pasang'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _overlaySlider(
            label: 'Ukuran Teks',
            sliderKey: const Key('textSizeSlider'),
            value: _textSize.toDouble(),
            min: 12,
            max: 72,
            divisions: 60,
            display: '$_textSize',
            onChanged: (v) => setState(() => _textSize = v.round()),
            onChangeEnd: _pushOverlay,
          ),
          _overlaySlider(
            label: 'Opasitas',
            sliderKey: const Key('overlayOpacitySlider'),
            value: _overlayOpacity,
            min: 0.2,
            max: 1,
            divisions: 8,
            display: '${(_overlayOpacity * 100).round()}%',
            onChanged: (v) => setState(() => _overlayOpacity = v),
            onChangeEnd: _pushOverlay,
          ),
          _overlaySlider(
            label: 'Rotasi',
            sliderKey: const Key('overlayRotationSlider'),
            value: _overlayRotation.toDouble(),
            min: -180,
            max: 180,
            divisions: 72,
            display: '$_overlayRotation°',
            onChanged: (v) => setState(() => _overlayRotation = v.round()),
            onChangeEnd: _pushOverlay,
          ),
          _overlayColorRow('Warna Teks', _textColor, 'textColor', (c) {
            setState(() => _textColor = c);
            _pushOverlay();
          }),
          _overlayColorRow('Warna Latar', _textBgColor, 'bgColor', (c) {
            setState(() => _textBgColor = c);
            _pushOverlay();
          }),
          const Divider(),
          const SizedBox(height: 8),
          Row(
            children: [
              OutlinedButton.icon(
                onPressed: () async {
                  final ok = await OpenObsStream.pickChroma();
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(ok ? 'Latar layar hijau dipilih' : 'Batal / gagal')),
                    );
                  }
                },
                icon: const Icon(Icons.wallpaper_rounded, size: 16),
                label: const Text('Chroma Key'),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Sensitivitas', style: TextStyle(fontSize: 11, color: _hint(context))),
                    Slider(
                      value: _chromaSensitivity,
                      min: 0.1,
                      max: 1,
                      divisions: 9,
                      onChanged: (v) {
                        setState(() => _chromaSensitivity = v);
                      },
                      onChangeEnd: (_) {
                        OpenObsStream.setChromaSensitivity(_chromaSensitivity);
                        _saveSettings();
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
          const Divider(),
          const SizedBox(height: 8),
          Text(
            'FILTER VIDEO',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 1.2, color: _hint(context)),
          ),
          if (_videoFilters.isEmpty)
            Text(
              'Belum ada filter aktif.',
              style: TextStyle(fontSize: 12, color: _hint(context)),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final name in _videoFilters)
                  InputChip(
                    label: Text(
                      _filterLabels[name] ?? name,
                      style: const TextStyle(fontSize: 12),
                    ),
                    visualDensity: VisualDensity.compact,
                    deleteButtonTooltipMessage: 'Hapus ${_filterLabels[name] ?? name}',
                    onDeleted: _live ? () => _removeVideoFilter(name) : null,
                  ),
              ],
            ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: PopupMenuButton<String>(
                  enabled: _live,
                  onSelected: _addVideoFilter,
                  itemBuilder: (_) => [
                    for (final entry in _filterLabels.entries)
                      if (!_videoFilters.contains(entry.key))
                        PopupMenuItem(
                          value: entry.key,
                          child: Text(entry.value, style: const TextStyle(fontSize: 13)),
                        ),
                  ],
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(_rCtl),
                      border: Border.all(color: _cardBorder(context)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.add_rounded, size: 16, color: _live ? Colors.white : _hint(context)),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'Tambah Filter',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, color: _live ? Colors.white : _hint(context)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              TextButton.icon(
                onPressed: _live && _videoFilters.isNotEmpty ? _clearVideoFilters : null,
                icon: const Icon(Icons.clear_all_rounded, size: 16),
                label: const Text('Hapus Semua', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
          if (!_live)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Mulai siaran atau rekam untuk mengaktifkan filter video.',
                style: TextStyle(fontSize: 11, color: _hint(context)),
              ),
            ),
        ],
      ),
    ];
  }

  List<Widget> _generalSettings(BuildContext context) {
    return [
      const _SectionHeader(title: 'Pembaruan', icon: Icons.system_update_rounded),
      const SizedBox(height: 8),
      _SettingsCard(
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Periksa Pembaruan Otomatis', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
            subtitle: Text(
              'Versi terpasang: v$_appVersion (build $_appBuildNumber)',
              style: TextStyle(fontSize: 11, color: _hint(context)),
            ),
            value: _autoUpdateCheck,
            onChanged: (v) => setState(() {
              _autoUpdateCheck = v;
              _saveSettings();
            }),
          ),
          const Divider(),
          if (_updateStatus.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline_rounded, size: 14, color: _hint(context)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Status: $_updateStatus',
                      style: TextStyle(fontSize: 11, color: _hint(context)),
                    ),
                  ),
                ],
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _checkingUpdate ? null : () => _checkForUpdate(),
              icon: _checkingUpdate
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.refresh_rounded, size: 18),
              label: Text(
                _checkingUpdate ? 'Memeriksa...' : 'Periksa Pembaruan Sekarang',
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ),
        ],
      ),
    ];
  }
  List<Widget> _appearanceSettings(BuildContext context) {
    return [
      const _SectionHeader(title: 'Aksesibilitas', icon: Icons.palette_rounded),
      const SizedBox(height: 8),
      _SettingsCard(
        children: [
          Row(
            children: [
              const Expanded(child: Text('Mode Tema', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500))),
              DropdownButton<ThemeMode>(
                value: widget.themeMode,
                underline: const SizedBox.shrink(),
                dropdownColor: _cardBg(context),
                items: const [
                  DropdownMenuItem(value: ThemeMode.dark, child: Text('Gelap', style: TextStyle(fontSize: 13))),
                  DropdownMenuItem(value: ThemeMode.light, child: Text('Terang', style: TextStyle(fontSize: 13))),
                  DropdownMenuItem(value: ThemeMode.system, child: Text('Sistem', style: TextStyle(fontSize: 13))),
                ],
                onChanged: (m) {
                  if (m != null) _updateThemeSettings(themeMode: m);
                },
              ),
            ],
          ),
          const Divider(),
          Row(
            children: [
              const Expanded(child: Text('Warna Aksen', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500))),
              DropdownButton<String>(
                value: widget.accentName,
                underline: const SizedBox.shrink(),
                dropdownColor: _cardBg(context),
                items: const [
                  DropdownMenuItem(value: 'Merah', child: Text('Merah', style: TextStyle(fontSize: 13))),
                  DropdownMenuItem(value: 'Biru', child: Text('Biru', style: TextStyle(fontSize: 13))),
                  DropdownMenuItem(value: 'Hijau', child: Text('Hijau', style: TextStyle(fontSize: 13))),
                  DropdownMenuItem(value: 'Ungu', child: Text('Ungu', style: TextStyle(fontSize: 13))),
                  DropdownMenuItem(value: 'Oranye', child: Text('Oranye', style: TextStyle(fontSize: 13))),
                ],
                onChanged: (a) {
                  if (a != null) _updateThemeSettings(accentName: a);
                },
              ),
            ],
          ),
          const Divider(),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Mode Buta Warna', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
            subtitle: Text('Ganti status hijau/merah dengan biru/oranye kontras tinggi', style: TextStyle(fontSize: 11, color: _hint(context))),
            value: widget.colorBlind,
            onChanged: (v) => _updateThemeSettings(colorBlind: v),
          ),
          const Divider(),
          Row(
            children: [
              const Text('Skala Teks', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
              const SizedBox(width: 12),
              Expanded(
                child: Slider(
                  value: widget.textScale,
                  min: 0.9,
                  max: 1.3,
                  divisions: 4,
                  label: '${widget.textScale.toStringAsFixed(1)}x',
                  onChanged: (v) => _updateThemeSettings(textScale: v),
                ),
              ),
              SizedBox(
                width: 48,
                child: Text('${widget.textScale.toStringAsFixed(1)}x', style: TextStyle(fontSize: 12, fontFamily: 'monospace', color: _effectiveAccent)),
              ),
            ],
          ),
        ],
      ),
    ];
  }

  List<Widget> _performanceSettings(BuildContext context) {
    return [
      const _SectionHeader(title: 'Performa', icon: Icons.speed_rounded),
      const SizedBox(height: 8),
      _SettingsCard(
        children: [
          // Smart Performance Mode selector (choice chips - avoids dropdown overflow in narrow constraints)
          // Taps update _smartMode and auto-apply via _applySmartMode
          Text('Mode Performa', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                ChoiceChip(
                  label: const Text('Seimbang', style: TextStyle(fontSize: 11)),
                  selected: _smartMode == 'balanced',
                  visualDensity: VisualDensity.compact,
                  onSelected: (selected) {
                    if (selected) {
                      setState(() => _smartMode = 'balanced');
                      _applySmartMode('balanced');
                      _saveSettings();
                    }
                  },
                ),
                ChoiceChip(
                  label: const Text('Performa Maksimal', style: TextStyle(fontSize: 11)),
                  selected: _smartMode == 'performance',
                  visualDensity: VisualDensity.compact,
                  onSelected: (selected) {
                    if (selected) {
                      setState(() => _smartMode = 'performance');
                      _applySmartMode('performance');
                      _saveSettings();
                    }
                  },
                ),
                ChoiceChip(
                  label: const Text('Hemat Baterai', style: TextStyle(fontSize: 11)),
                  selected: _smartMode == 'saver',
                  visualDensity: VisualDensity.compact,
                  onSelected: (selected) {
                    if (selected) {
                      setState(() => _smartMode = 'saver');
                      _applySmartMode('saver');
                      _saveSettings();
                    }
                  },
                ),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: 20),
      const _SectionHeader(title: 'Lanjutan', icon: Icons.tune_rounded),
      const SizedBox(height: 8),
      _SettingsCard(
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('Hitung Mundur Mulai', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
              ),
              Text(
                _countdownSeconds == 0 ? 'Nonaktif' : '$_countdownSeconds detik',
                style: TextStyle(fontSize: 12, fontFamily: 'monospace', color: _effectiveAccent),
              ),
            ],
          ),
          Slider(
            key: const Key('countdownSlider'),
            value: _countdownSeconds.toDouble(),
            min: 0,
            max: 10,
            divisions: 10,
            label: _countdownSeconds == 0 ? 'Nonaktif' : '$_countdownSeconds detik',
            onChanged: (v) => setState(() => _countdownSeconds = v.round()),
            onChangeEnd: (_) => _saveSettings(),
          ),
          Text(
            'Hitung mundur sebelum siaran/rekaman dimulai. 0 = langsung mulai.',
            style: TextStyle(fontSize: 11, color: _hint(context)),
          ),
        ],
      ),
    ];
  }

  List<Widget> _advancedSettings(BuildContext context) {
    return [
      const _SectionHeader(title: 'Tentang', icon: Icons.info_rounded),
      const SizedBox(height: 8),
      _SettingsCard(
        children: [
          Text(
            'OpenOBS Mobile v$_appVersion\nStudio Siaran Langsung & Rekaman Seluler mirip OBS Studio.',
            style: TextStyle(fontSize: 13, color: _hint(context)),
          ),
          const SizedBox(height: 8),
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () async {
              await Clipboard.setData(const ClipboardData(text: '@rzz.roza'));
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Instagram @rzz.roza disalin')),
                );
              }
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  const Icon(Icons.camera_alt_outlined, size: 16),
                  const SizedBox(width: 8),
                  Text('Instagram: @rzz.roza', style: TextStyle(fontSize: 13, color: _hint(context))),
                  const SizedBox(width: 6),
                  Icon(Icons.copy_rounded, size: 13, color: _hint(context)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const GuideScreen()),
            ),
            icon: const Icon(Icons.help_outline_rounded, size: 16),
            label: const Text('Panduan Siaran & Bantuan', style: TextStyle(fontSize: 12)),
          ),
        ],
      ),
      const SizedBox(height: 32),
    ];
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.icon});

  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 16, color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: 8),
        Text(
          title.toUpperCase(),
          style: kTextDetail.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: 1.2,
            color: Theme.of(context).brightness == Brightness.dark ? Colors.white70 : Colors.black87,
          ),
        ),
      ],
    );
  }
}

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? kConsolePanel : Colors.white;
    final cardBorder = isDark ? kConsoleLine : kDayLine;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(_rCard),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(isDark ? 80 : 20),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: cardBg,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(_rCard),
          side: BorderSide(color: cardBorder),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    );
  }
}

class _LiveBadge extends StatelessWidget {
  const _LiveBadge({required this.text, this.label = 'SIARAN', required this.color});

  final String text;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 9,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              text,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                fontFamily: 'monospace',
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      );
}

class _VuMeter extends StatefulWidget {
  const _VuMeter({
    required this.level,
    required this.effectiveLiveRed,
    required this.effectiveAccent,
    required this.hintColor,
  });

  final ValueListenable<int> level;
  final Color effectiveLiveRed;
  final Color effectiveAccent;
  final Color hintColor;

  @override
  State<_VuMeter> createState() => _VuMeterState();
}

class _VuMeterState extends State<_VuMeter> {
  static const _floor = -60.0;
  double _db = _floor;
  double _peak = _floor;
  int _holdTicks = 0;

  @override
  void initState() {
    super.initState();
    _db = _levelToDb(widget.level.value);
    _peak = _db;
    widget.level.addListener(_onLevel);
  }

  @override
  void dispose() {
    widget.level.removeListener(_onLevel);
    super.dispose();
  }

  void _onLevel() {
    final db = _levelToDb(widget.level.value);
    setState(() {
      _db = db;
      if (db >= _peak) {
        _peak = db;
        _holdTicks = 15;
      } else if (_holdTicks > 0) {
        _holdTicks--;
      } else {
        _peak = math.max(db, _peak - 0.5);
      }
    });
  }

  Color get _color => _db > -6 ? widget.effectiveLiveRed : _db > -18 ? Colors.amber : widget.effectiveAccent;

  @override
  Widget build(BuildContext context) {
    final fill = ((_db - _floor) / -_floor).clamp(0.0, 1.0).toDouble();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: Column(
        children: [
          Row(
            children: [
              Icon(Icons.graphic_eq, size: 14, color: widget.hintColor),
              const SizedBox(width: 8),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: fill,
                    minHeight: 8,
                    backgroundColor: Theme.of(context).brightness == Brightness.dark ? kConsoleLine : kDayLine,
                    valueColor: AlwaysStoppedAnimation(_color),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 72,
                child: Text(
                  '${_db.toStringAsFixed(1)} dB',
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontSize: 11,
                    fontFamily: 'monospace',
                    color: Theme.of(context).brightness == Brightness.dark ? Colors.white70 : Colors.black87,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Row(
            children: [
              const SizedBox(width: 22),
              Text(
                'Peak ${_peak.toStringAsFixed(1)} dB',
                style: TextStyle(
                  fontSize: 10,
                  color: widget.hintColor,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const Spacer(),
              Text('-60..0 dB', style: TextStyle(fontSize: 10, color: widget.hintColor)),
            ],
          ),
        ],
      ),
    );
  }
}
