#!/usr/bin/env bash
# Bake the accepted reverse: open hand as rest, clenched fist as the cut.
set -euo pipefail
if (( $# != 1 )); then
    printf 'Usage: bash %s NEW_OUTPUT_DIRECTORY\n' "$0" >&2
    exit 2
fi
here=$(dirname -- "$(realpath -e -- "${BASH_SOURCE[0]}")")
strip="$here/pose-strip.png"
source "$here/registration.env"
(cd -- "$here"; sha256sum -c source.sha256)
[[ $(magick identify -format '%m %wx%h %[colorspace] %z %[opaque]' "$strip") == 'PNG 1774x887 sRGB 8 True' ]]

mkdir -- "$1"
cd -- "$1"
tmp=$(mktemp -d -- "$PWD/.bake.XXXXXXXX")
trap 'rm -rf -- "$tmp"' EXIT

png() {
    local dest=$1
    shift
    magick "$@" -alpha off -colorspace sRGB -depth 8 -strip \
        -define png:exclude-chunks=date,time "PNG24:$dest"
}

# The original first panel is now the final pose. Keep the original
# registration mask to reconstruct the accepted open-hand rest.
png "$tmp/frame-final.png" "$strip" -crop "$base_crop" +repage
png "$tmp/raw.png" "$strip" -crop "$second_crop" +repage -roll "$shift_xy"
[[ $(magick identify -format '%wx%h' "$tmp/frame-final.png") == "$side"x"$side" ]]
[[ $(magick identify -format '%wx%h' "$tmp/raw.png") == "$side"x"$side" ]]
png rest.png "$tmp/frame-final.png" \
    \( "$tmp/raw.png" \
       \( -size "$side"x"$side" xc:black +antialias -fill white -stroke none \
          -draw "polygon $outline" -blur "$feather" -alpha off \) \
       -compose CopyOpacity -composite \) \
    -compose Over -composite

# The patch is an opaque replacement for the tight bounds of all decoded changes.
bounds=$(magick rest.png "$tmp/frame-final.png" -compose Difference -composite \
    -separate -evaluate-sequence max -threshold 0 -format '%@' info:)
[[ $bounds == '218x356+579+462' ]]
origin="+${bounds#*+}"
png patch-final.png "$tmp/frame-final.png" -crop "$bounds" +repage
magick rest.png patch-final.png -geometry "$origin" -compose Over -composite \
    -depth 8 RGB:- | cmp - <(magick "$tmp/frame-final.png" -depth 8 RGB:-)
printf 'Reassembled frame matches the registered frame exactly (decoded RGB).\n'
sha256sum -c "$here/runtime.sha256"
