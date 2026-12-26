#!/usr/bin/env bash
# Builds nofeed-linkedin.mp4 (feed, 4:5) and nofeed-story.mp4 (Instagram Story, 9:16) from the Simulator recordings in takes/.
set -euo pipefail
cd "$(dirname "$0")"
TMP=$(mktemp -d)
for take in takes/*.mp4; do
  name=$(basename "$take" .mp4); mkdir -p "$TMP/f/$name"
  ffmpeg -v error -i "$take" -vf fps=30 -q:v 2 "$TMP/f/$name/%04d.jpg"
done
swiftc -O render.swift -o "$TMP/render"
swiftc -O music.swift -o "$TMP/music"
"$TMP/music" > "$TMP/music.f32"
encode() { # <feed|story> <height> <output>
  "$TMP/render" "$TMP/f" ../reel/captions/icon-rounded.png "$1" | ffmpeg -v error -y \
    -f rawvideo -pix_fmt rgba -s "1080x$2" -r 30 -i - -f f32le -ar 48000 -ac 2 -i "$TMP/music.f32" \
    -vf "scale=out_color_matrix=bt709:out_range=tv,format=yuv420p,noise=c0s=2:c0f=t" \
    -colorspace bt709 -color_primaries bt709 -color_trc bt709 \
    -c:v libx264 -preset slow -crf 17 -c:a aac -b:a 192k -movflags +faststart "$3"
  echo "✓ $3"
}
encode feed 1350 nofeed-linkedin.mp4
encode story 1920 nofeed-story.mp4
echo "frames left in $TMP"
