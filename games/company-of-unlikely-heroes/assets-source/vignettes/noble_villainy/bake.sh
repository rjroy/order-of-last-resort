#!/usr/bin/env bash
set -euo pipefail

if (( $# != 1 )); then
    printf 'Usage: bash %s NEW_OUTPUT_DIRECTORY\n' "$0" >&2
    exit 2
fi
here=$(dirname -- "$(realpath -e -- "${BASH_SOURCE[0]}")")
strip="$here/pose-strip.png"
(cd -- "$here"; sha256sum -c source.sha256)
[[ $(magick identify -format '%m %wx%h %[colorspace] %z %[opaque]' "$strip") == 'PNG 1774x887 sRGB 8 True' ]]
mkdir -- "$1"
cd -- "$1"
tmp=$(mktemp -d -- "$PWD/.bake.XXXXXXXX")
trap 'rm -r -- "$tmp"' EXIT

png() {
    local dest=$1
    shift
    magick "$@" -alpha off -colorspace sRGB -depth 8 -strip \
        -define png:exclude-chunks=date,time "PNG24:$dest"
}

# Freeze the panel with actual sole/tread contact. Sample the raised lead leg
# and shadow from the left panel; everything else stays at the right-panel art.
png "$tmp/frame-contact.png" "$strip" -crop 887x887+887+0 +repage
outline='498,559 534,546 574,530 599,536 619,557 631,588 634,635 644,662 661,685 664,711 650,739 621,743 555,743 521,742 505,726 508,701 497,676 482,659 470,630 476,596 483,569'
png rest.png "$tmp/frame-contact.png" \
    \( "$strip" -crop 887x887+0+0 +repage -alpha off \
       \( -size 887x887 xc:black +antialias -fill white -stroke none \
          -draw "polygon $outline" -blur 16x5 -alpha off \) \
       -compose CopyOpacity -composite \) \
    -compose Over -composite
png patch-contact.png "$tmp/frame-contact.png" -crop 226x247+452+510 +repage
magick rest.png patch-contact.png -geometry +452+510 -compose Over -composite \
    -depth 8 RGB:- | cmp - <(magick "$tmp/frame-contact.png" -depth 8 RGB:-)

sha256sum -c "$here/runtime.sha256"
