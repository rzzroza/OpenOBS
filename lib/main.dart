import 'package:flutter/material.dart';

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

class StudioScreen extends StatelessWidget {
  const StudioScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('OpenOBS Mobile')),
      body: const Center(
        child: Text('Studio belum terhubung ke core'),
      ),
    );
  }
}
