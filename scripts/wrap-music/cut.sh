#!/bin/bash
# Cuts the Year End Wrap's nine card tracks from one song into
# NoFeed/Resources/WrapMusic/wrap-1.m4a … wrap-9.m4a.
#
# Song: "Reflective Piano" by AtlasAudio, from Pixabay
#   https://pixabay.com/music/solo-piano-reflective-piano-512251/
# Pixabay Content License: free for commercial use, no attribution required;
# using it inside a larger work (this app) is allowed, redistributing the file
# on its own is not. So the full MP3 is NOT kept in this repository: download it
# from the page above and pass its path.
#
#   ./cut.sh ~/Downloads/atlasaudio-reflective-piano-512251.mp3
#
# Each card plays its own section of the song, chosen for that card's mood, and
# starting exactly on a note (onsets measured from the waveform). The whole song
# gets one gain, not one per card, so its arc (quiet opening, climax at 1:08,
# quiet ending) survives across the Story. Each file runs the card's length
# (WrapTiming.cards) plus 1.8 s for the app's cross-fade.
set -euo pipefail
src="${1:?usage: cut.sh <reflective-piano.mp3>}"
here="$(cd "$(dirname "$0")" && pwd)"
out="$here/../../NoFeed/Resources/WrapMusic"
mkdir -p "$out"

#            card  start(s)  seconds on screen   section
sections=(   "1    0.171     8.0"   # the opening: the song's own beginning
             "2   85.156     4.0"   # quiet after the climax: "the other side"
             "3   11.363     6.5"   # the intro rising as the five rows appear
             "4   52.218     6.0"   # entering the climax as the minutes count up
             "5   59.312    11.0"   # the climax; its peak lands as the days light up
             "6   40.457     6.0"   # the busiest passage: restless pickups
             "7   76.541     6.0"   # falling away as the bars shrink to a third
             "8   27.756     6.5"   # the first lift: days given back
             "9   97.207     9.0" ) # the song's real ending closes the Story
tail=1.8

# Levels: the song runs from -26 LUFS (the opening) to -14 (the climax). Kept
# whole, the opening is barely audible on a phone and the climax jumps out.
# Each section moves halfway towards -20 LUFS: the climax is still clearly
# the loudest card and the quiet ones still quiet, but every card is heard.
loud() {  # integrated loudness of a stretch of the song
  ffmpeg -hide_banner -ss "$1" -t "$2" -i "$src" -af ebur128 -f null - 2>&1 \
    | awk '/Integrated loudness:/{f=1} f&&/I:/{print $2; exit}'
}

for s in "${sections[@]}"; do
  read -r card start secs <<<"$s"
  len=$(python3 -c "print($secs+$tail)")
  fade_at=$(python3 -c "print($len-1.2)")
  measured=$(loud "$start" "$secs")
  gain=$(python3 -c "print(round((-20 - ($measured)) / 2, 2))")   # halfway to -20 LUFS
  ffmpeg -v error -y -ss "$start" -t "$len" -i "$src" \
    -af "volume=${gain}dB,alimiter=limit=0.84:attack=5:release=80,afade=t=in:d=0.01,afade=t=out:st=${fade_at}:d=1.2" \
    -ar 48000 -c:a aac -b:a 160k "$out/wrap-$card.m4a"
  printf "wrap-%s.m4a  from %6.2fs  %4.1fs  gain %+.1f dB\n" "$card" "$start" "$len" "$gain"
done
