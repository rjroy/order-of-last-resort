#!/usr/bin/env bash
set -eu
p="$1";out="$2";test ! -e "$out"
magick -size 1080x540 xc:'#e6d9c4' -font "$(fc-match -f '%{file}' sans)" -fill '#3b302a' -pointsize 29 -annotate +22+42 'The Retired Dragon' -pointsize 17 -annotate +23+72 'One elder, two articulated study poses' \
 \( "$p/ground.png" -trim +repage -resize 495x225 \) -geometry +22+90 -composite \
 \( "$p/flight.png" -trim +repage -resize 495x225 \) -geometry +552+90 -composite \
 -pointsize 17 -annotate +22+346 '01    Resting weight' -annotate +552+346 '02    Spread and tuck' \
 -stroke '#b9a991' -draw 'line 22,361 1058,361' -stroke none \
 \( "$p/ground-cast.png" -resize 37.5% -trim +repage \) -geometry +210+383 -composite \
 \( "$p/flight-cast.png" -resize 37.5% -trim +repage \) -geometry +670+389 -composite \
 -pointsize 15 -annotate +22+514 'Cast camera at display scale, centered for comparison. Not registered or integrated.' "$out"
