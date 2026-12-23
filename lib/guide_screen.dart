import 'package:flutter/material.dart';

/// Panduan menyiapkan URL siaran untuk platform umum dan tes lokal.
class GuideScreen extends StatelessWidget {
  const GuideScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Panduan Siaran')),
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
              'Tempel di kolom URL Server / Stream Key, lalu tekan Mulai.',
              'Tips: set video unlisted/private dulu saat tes.',
            ],
          ),
          _Guide(
            title: 'TikTok',
            icon: Icons.music_note,
            steps: [
              'Butuh akses siaran langsung (menu Live di aplikasi).',
              'Ambil Server URL dan Stream Key dari halaman Live Center / RTMP.',
              'Gabungkan URL + key.',
              'Tempel di kolom URL Server / Stream Key, lalu tekan Mulai.',
              'Catatan: akses RTMP TikTok bisa berbeda tiap akun.',
            ],
          ),
          _Guide(
            title: 'Tes Lokal (MediaMTX)',
            icon: Icons.dns,
            steps: [
              'Jalankan MediaMTX di laptop/PC: docker run --rm -p 1935:1935 bluenviron/mediamtx',
              'Di aplikasi pakai: rtmp://<ip-laptop>:1935/live/test',
              'Tonton hasilnya: ffplay rtmp://<ip-laptop>:1935/live/test',
              'Pastikan HP dan laptop satu jaringan Wi-Fi.',
            ],
          ),
          _Guide(
            title: 'Protokol yang Didukung',
            icon: Icons.settings_ethernet_rounded,
            steps: [
              'RTMP/RTMPS: paling umum untuk YouTube, Twitch, TikTok, dan server RTMP.',
              'SRT: cocok untuk jaringan kurang stabil (butuh server tujuan SRT).',
              'RTSP/UDP: untuk target yang mendukung protokol tersebut.',
              'Jika ragu, gunakan RTMP dari platform tujuan Anda.',
            ],
          ),
        ],
      ),
    );
  }
}

class _Guide extends StatelessWidget {
  final String title;
  final IconData icon;
  final List<String> steps;
  const _Guide({required this.title, required this.icon, required this.steps});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 8),
                Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              ],
            ),
            const SizedBox(height: 8),
            for (var i = 0; i < steps.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${i + 1}. ', style: const TextStyle(fontWeight: FontWeight.w600)),
                    Expanded(child: Text(steps[i])),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
