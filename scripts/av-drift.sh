#!/usr/bin/env bash
# Measure A/V drift from a recorded stream.
#
# Test pattern required: dark screen and silent audio most of the time, with
# ONE white video frame flashed together with a short beep, once per second.
# Drift = (flash-beep offset of the last pair) - (offset of the first pair).
#
# Usage: av-drift.sh FILE [MAX_DRIFT_MS]   (default gate: 50 ms)
# Exit: 0 = within gate, 1 = drift over gate, 2 = could not measure.
set -euo pipefail

file="${1:?usage: av-drift.sh FILE [MAX_DRIFT_MS]}"
max_drift_ms="${2:-50}"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

# Beep onsets = end of each detected silence interval.
ffmpeg -hide_banner -nostats -i "$file" -map 0:a:0 \
  -af silencedetect=noise=-30dB:d=0.15 -f null - 2>&1 \
  | awk '/silence_end/ {print $5}' > "$tmp/beeps"

# Flash onsets = first bright frame after a dark one.
ffmpeg -hide_banner -nostats -i "$file" -map 0:v:0 \
  -vf "signalstats,metadata=print:key=lavfi.signalstats.YAVG" -f null - 2>&1 \
  | awk '/pts_time:/ {for (i=1;i<=NF;i++) if ($i ~ /^pts_time:/) {t=$i; sub("pts_time:","",t)}}
         /lavfi.signalstats.YAVG=/ {split($0,a,"="); y=a[2]; if (y>128 && prev<=128) print t; prev=y}' \
  > "$tmp/flashes"

awk -v thr="$max_drift_ms" '
  NR==FNR { f[++nf]=$1; next }
  { b[++nb]=$1 }
  END {
    if (nf==0 || nb==0) { print "av-drift: no flashes or beeps found" > "/dev/stderr"; exit 2 }
    for (i=1; i<=nb; i++) {
      best=1e9; bd=0
      for (j=1; j<=nf; j++) {
        d=f[j]-b[i]; if (d<0) d=-d
        if (d<best) { best=d; bd=f[j]-b[i] }
      }
      if (best<=0.5) { n++; dlt[n]=bd*1000 }
    }
    if (n<2) { print "av-drift: not enough paired flash+beep events" > "/dev/stderr"; exit 2 }
    drift=dlt[n]-dlt[1]
    printf "pairs: %d  first offset: %.0f ms  last offset: %.0f ms  drift: %.0f ms (gate %d ms)\n",
           n, dlt[1], dlt[n], drift, thr
    exit ((drift<0?-drift:drift) > thr) ? 1 : 0
  }' "$tmp/flashes" "$tmp/beeps"
