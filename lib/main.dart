import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:openobs_stream/openobs_stream.dart';

import 'guide_screen.dart';

void main() => runApp(const OpenObsApp());

class OpenObsApp extends StatelessWidget {
  const OpenObsApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'OpenOBS Mobile',
      theme: ThemeData(colorSchemeSeed: Colors.deepPurple, useMaterial3: true),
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

  @override
  void initState() {
    super.initState();
    OpenObsStream.onStatus((status) {
      if (!mounted) return;
      setState(() {
        if (status.startsWith('bitrate:') || status.startsWith('record')) {
          _stats = status;
        } else {
          _status = status;
        }
      });
    });
  }

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    try {
      final url = _url.text.trim();
      if (_screen) {
        await OpenObsStream.startScreen(url, record: _record, filters: _filters);
      } else {
        await OpenObsStream.start(url, record: _record, filters: _filters);
      }
    } on PlatformException catch (e) {
      setState(() => _status = 'error: ${e.message}');
    }
  }

  Future<void> _stop() async {
    try {
      await OpenObsStream.stop();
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
        title: const Text('OpenOBS Mobile'),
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
      body: Column(
        children: [
          Expanded(child: _preview),
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              controller: _url,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'RTMP URL',
                hintText: 'rtmp://host/app/key',
              ),
            ),
          ),
          SwitchListTile(
            dense: true,
            title: const Text('Rekam layar (bukan kamera)'),
            subtitle: const Text('Butuh izin berbagi layar dari Android'),
            value: _screen,
            onChanged: (v) => setState(() => _screen = v),
          ),
          SwitchListTile(
            dense: true,
            title: const Text('Rekam juga ke MP4'),
            subtitle: const Text('File disimpan di folder app (Android/data)'),
            value: _record,
            onChanged: (v) => setState(() => _record = v),
          ),
          SwitchListTile(
            dense: true,
            title: const Text('Filter mic'),
            subtitle: const Text('Peredam noise + echo cancel'),
            value: _filters,
            onChanged: (v) => setState(() => _filters = v),
          ),
          Text(_status),
          Text(
            _stats,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: FilledButton(onPressed: _start, child: const Text('Start')),
                ),
                const SizedBox(width: 8),
                OutlinedButton(onPressed: _stop, child: const Text('Stop')),
                const SizedBox(width: 8),
                IconButton(
                  onPressed: () async {
                    final ok = await OpenObsStream.flipCamera();
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(ok ? 'Kamera dibalik' : 'Gagal / Hanya aktif saat kamera live')),
                      );
                    }
                  },
                  icon: const Icon(Icons.cameraswitch),
                  tooltip: 'Ganti Kamera',
                ),
                IconButton(
                  onPressed: () async {
                    final ok = await OpenObsStream.pickOverlay();
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(ok ? 'Overlay logo dipilih' : 'Batal / Gagal')),
                      );
                    }
                  },
                  icon: const Icon(Icons.image),
                  tooltip: 'Logo Overlay',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
