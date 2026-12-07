#!/usr/bin/env bash
set -euo pipefail

if (( $# != 1 )); then
    printf 'Usage: bash %s NEW_OUTPUT_DIRECTORY\n' "$0" >&2
    exit 2
fi

here=$(dirname -- "$(realpath -e -- "${BASH_SOURCE[0]}")")
strip="$here/pose-strip.png"
(cd -- "$here"; sha256sum -c source.sha256)
[[ $(magick identify -format '%m %wx%h %[colorspace] %z %[opaque]' "$strip") == 'PNG 2172x724 sRGB 8 True' ]]
mkdir -- "$1"
cd -- "$1"
tmp=$(mktemp -d -- "$PWD/.bake.XXXXXXXX")
trap 'rm -r -- "$tmp"' EXIT

png() {
    magick "$@" -alpha off -colorspace sRGB -depth 8 -strip \
        -define png:exclude-chunks=date,time "PNG24:$dest"
}

dest=rest.png      png "$strip" -crop 720x720+2+2 +repage
dest="$tmp/raw-pivot.png" png "$strip" -crop 720x720+726+2 +repage
dest="$tmp/raw-exit.png"  png "$strip" -crop 720x720+1450+2 +repage

# Keep the first panel as rest. Widen the old matte slightly for the revised
# cut edges, still ducking in between the Bomber's and Edwin's hands.
outline='0,128 88,125 172,123 218,144 245,197 264,226 274,271 329,270 355,292 354,319 307,337 304,362 306,392 319,419 322,453 305,480 284,518 282,583 299,638 311,671 280,694 162,704 60,705 0,700'
rect='370x607+0+110'

for pose in pivot exit; do
    dest="$tmp/frame-$pose.png" png rest.png \
        \( "$tmp/raw-$pose.png" -alpha off \
           \( -size 720x720 xc:black +antialias -fill white -stroke none \
              -draw "polygon $outline" -blur 10x3 -alpha off \) \
           -compose CopyOpacity -composite \) \
        -compose Over -composite
    dest="patch-$pose.png" png "$tmp/frame-$pose.png" -crop "$rect" +repage
    magick rest.png "patch-$pose.png" -geometry "+${rect#*+}" -compose Over -composite \
        -depth 8 RGB:- | cmp - <(magick "$tmp/frame-$pose.png" -depth 8 RGB:-)
    printf 'Rest plus %s patch: exact RGB pixel match\n' "$pose"
done

sha256sum -c "$here/runtime.sha256"
