import 'package:flutter/material.dart';

/// Langkah-langkah mendapatkan RTMP URL untuk YouTube, TikTok, atau tes lokal.
class GuideScreen extends StatelessWidget {
  const GuideScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Panduan RTMP')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: const [
          _Guide(
            title: 'YouTube',
            icon: Icons.smart_display,
            steps: [
              'Buka YouTube Studio → Create → Go Live.',
              'Pilih mode Stream (bukan webcam).',
              'Salin Stream URL dan Stream key.',
              'Gabungkan: Stream URL + "/" + Stream key.',
              'Tempel di kolom RTMP URL, lalu tekan Start.',
              'Tips: set video unlisted/private dulu saat tes.',
            ],
          ),
          _Guide(
            title: 'TikTok',
            icon: Icons.music_note,
            steps: [
              'Butuh akses siaran langsung (menu Live di aplikasi TikTok atau TikTok LIVE Studio).',
              'Mulai sesi siaran, salin Server URL dan Stream key.',
              'Gabungkan keduanya menjadi satu URL RTMP.',
              'Tempel di kolom RTMP URL, lalu tekan Start.',
            ],
          ),
          _Guide(
            title: 'Tes lokal (MediaMTX)',
            icon: Icons.router,
            steps: [
              'Jalankan MediaMTX di laptop yang satu Wi-Fi: mediamtx',
              'Di aplikasi pakai: rtmp://<ip-laptop>:1935/live/test',
              'Tonton hasilnya: ffplay rtmp://<ip-laptop>:1935/live/test',
              'Aman untuk uji tanpa publik.',
            ],
          ),
          Card(
            child: Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                'Stream key itu seperti kata sandi. Jangan dibagikan ke orang lain.',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Guide extends StatelessWidget {
  const _Guide({required this.title, required this.icon, required this.steps});

  final String title;
  final IconData icon;
  final List<String> steps;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ExpansionTile(
        leading: Icon(icon),
        title: Text(title),
        children: [
          for (final step in steps)
            ListTile(dense: true, title: Text(step)),
        ],
      ),
    );
  }
}
