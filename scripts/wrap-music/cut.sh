#!/bin/bash
# Cuts the Year End Wrap's nine card tracks into
# NoFeed/Resources/WrapMusic/wrap-1.m4a … wrap-9.m4a.
#
# The Story rises from start to finish, like the year it describes:
#   cards 1–6  "Reflective Piano" by AtlasAudio (C# minor): the opening, then
#              ever busier sections up to its climax, under the hard numbers
#              https://pixabay.com/music/solo-piano-reflective-piano-512251/
#   cards 7–9  "Inspirational Piano" by AtlasAudio (E major, the relative major
#              of C# minor, so it opens up rather than changes song): the turn
#              at "Now imagine 2027", a build, and the full arrangement arriving
#              as the summary appears
#              https://pixabay.com/music/modern-classical-inspirational-piano-636491/
#
# Both are under the Pixabay Content License: free for commercial use, no
# attribution required; using them inside a larger work (this app) is allowed,
# redistributing the files on their own is not. So the full MP3s are NOT kept
# in this repository: download them from the pages above and pass their paths.
#
#   ./cut.sh atlasaudio-reflective-piano-512251.mp3 atlasaudio-inspirational-piano-636491.mp3
#
# Every section starts on a note (onsets measured from the waveform). Each card
# is set to its own loudness, rising card by card, with a step up at card 9 so
# the summary lands as the peak.
set -euo pipefail
reflective="${1:?usage: cut.sh <reflective-piano.mp3> <inspirational-piano.mp3>}"
inspirational="${2:?usage: cut.sh <reflective-piano.mp3> <inspirational-piano.mp3>}"
here="$(cd "$(dirname "$0")" && pwd)"
out="$here/../../NoFeed/Resources/WrapMusic"
mkdir -p "$out"

# card  song  start(s)  on screen(s)  LUFS   ends at (s, optional)
sections=(
  "1 R  0.171   8.0  -21"           # the opening (unchanged from the first cut)
  "2 R 11.363   4.0  -20.5"         # the intro rising: "now, the other side"
  "3 R 27.756   6.5  -20"           # the first lift as the five rows appear
  "4 R 40.457   6.0  -19"           # the busiest passage under the #1 app
  "5 R 52.218  11.0  -18"           # into the climax; it breaks as the days light up
  "6 R 63.054   6.0  -17.6"         # the climax itself: the most tension, the pickups
  "7 I 24.903   6.0  -15.8"         # E major: "Now imagine 2027"
  "8 I 44.965   6.5  -15.0  52.09"  # the build, stopping where card 9 arrives
  "9 I 52.090   9.0  -13"           # the full arrangement arrives: the summary
)
tail=1.8   # extra seconds past the card for the app's cross-fade

loud() {  # integrated loudness of a stretch of a song
  ffmpeg -hide_banner -ss "$2" -t "$3" -i "$1" -af ebur128 -f null - 2>&1 \
    | awk '/Integrated loudness:/{f=1} f&&/I:/{print $2; exit}'
}

for s in "${sections[@]}"; do
  read -r card song start secs target until <<<"$s"
  src=$reflective; [ "$song" = I ] && src=$inspirational
  if [ -n "${until:-}" ]; then
    len=$(python3 -c "print(round($until - $start, 3))"); fade=0.3   # ends on the next card's downbeat
  else
    len=$(python3 -c "print($secs + $tail)"); fade=1.2
  fi
  fade_at=$(python3 -c "print(round($len - $fade, 3))")
  measured=$(loud "$src" "$start" "$secs")
  gain=$(python3 -c "print(round($target - ($measured), 2))")
  ffmpeg -v error -y -ss "$start" -t "$len" -i "$src" \
    -af "volume=${gain}dB,alimiter=limit=0.84:attack=5:release=80:level=false,afade=t=in:d=0.01,afade=t=out:st=${fade_at}:d=${fade}" \
    -ar 48000 -c:a aac -b:a 160k "$out/wrap-$card.m4a"
  printf "wrap-%s.m4a  %s from %6.2fs  %5.2fs  target %5.1f LUFS  gain %+.1f dB\n" "$card" "$song" "$start" "$len" "$target" "$gain"
  unset until
done
