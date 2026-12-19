#!/usr/bin/env bash
# Self-check for av-drift.sh using synthetic fixtures with known offsets.
set -euo pipefail
cd "$(dirname "$0")/.."
dir="$(mktemp -d)"
trap 'rm -rf "$dir"' EXIT

gen() { # $1 = output, $2 = beep phase expression
  ffmpeg -hide_banner -loglevel error -y \
    -f lavfi -i "color=black:s=320x240:r=30:d=10" \
    -f lavfi -i "aevalsrc='0.5*sin(2000*PI*t)*lt($2,0.1)':s=44100:d=10" \
    -vf "drawbox=x=0:y=0:w=iw:h=ih:color=white:t=fill:enable='lt(mod(t,1),0.033)'" \
    -c:v libx264 -pix_fmt yuv420p -c:a aac -shortest "$1"
}

gen "$dir/nodrift.mp4" "mod(t-0.02,1)"          # constant -20 ms offset
gen "$dir/drift.mp4"   "mod((t-0.02)/1.01,1)"    # -10 ms per second

echo "--- no drift (must pass) ---"
bash scripts/av-drift.sh "$dir/nodrift.mp4" 50

echo "--- drift (must fail gate) ---"
if bash scripts/av-drift.sh "$dir/drift.mp4" 50; then
  echo "SELFTEST FAIL: drift should exceed the 50 ms gate"
  exit 1
fi
echo "selftest ok"
