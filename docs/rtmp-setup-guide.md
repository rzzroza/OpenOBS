# Panduan RTMP URL

RTMP URL = alamat server + stream key, digabung jadi satu:

```
<server url>/<stream key>
```

## YouTube

1. Buka YouTube Studio → **Create** → **Go Live**.
2. Pilih mode **Stream** (bukan webcam).
3. Salin **Stream URL** dan **Stream key**.
4. Gabungkan: `rtmp://a.rtmp.youtube.com/live2/<stream-key>`.
5. Tempel di kolom RTMP URL app, tekan **Start**.
6. Saat tes, set visibilitas video ke **unlisted/private**.

## TikTok

1. Butuh akses LIVE (menu Live di app TikTok atau TikTok LIVE Studio).
2. Mulai sesi live, salin **Server URL** dan **Stream key**.
3. Gabungkan keduanya menjadi satu URL RTMP.
4. Tempel di app, tekan **Start**.

## Tes lokal (MediaMTX)

Aman untuk uji tanpa publik:

```bash
mediamtx
# di app: rtmp://<ip-laptop>:1935/live/test
ffplay rtmp://<ip-laptop>:1935/live/test   # tonton hasil
ffmpeg -i rtmp://<ip-laptop>:1935/live/test -c copy test.flv   # rekam untuk av-drift
```

HP dan laptop harus satu Wi-Fi.

## Keamanan

Stream key seperti password: siapa pun yang punya bisa siaran atas nama kamu. Jangan dibagikan, dan reset jika bocor.
