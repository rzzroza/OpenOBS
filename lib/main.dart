import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:openobs_stream/openobs_stream.dart';
import 'package:permission_handler/permission_handler.dart';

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

  @override
  void initState() {
    super.initState();
    OpenObsStream.onStatus((status) {
      if (mounted) setState(() => _status = status);
    });
  }

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    final permissions = await [Permission.camera, Permission.microphone].request();
    if (permissions.values.any((status) => !status.isGranted)) {
      setState(() => _status = 'permission denied');
      return;
    }
    try {
      await OpenObsStream.start(_url.text.trim());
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

  Widget get _preview => !kIsWeb && Platform.isAndroid
      ? const AndroidView(viewType: OpenObsStream.previewViewType)
      : const ColoredBox(color: Colors.black);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('OpenOBS Mobile')),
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
          Text(_status),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                FilledButton(onPressed: _start, child: const Text('Start')),
                OutlinedButton(onPressed: _stop, child: const Text('Stop')),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
