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
out=$(realpath -e -- "$1")
cd -- "$out"
tmp=$(mktemp -d -- "$PWD/.bake.XXXXXXXX")
trap 'rm -r -- "$tmp"' EXIT

png() {
    magick "$@" -alpha off -colorspace sRGB -depth 8 -strip \
        -define png:exclude-chunks=date,time "PNG24:$dest"
}

dest=rest.png png "$strip" -crop 724x724+0+0 +repage
dest="$tmp/raw-release.png" png "$strip" -crop 724x724+724+0 +repage
dest="$tmp/raw-look.png" png "$strip" -crop 724x724+1448+0 +repage

overlay() {
    local base=$1 change=$2 outline=$3
    png "$base" \
        \( "$change" -alpha off \
           \( -size 724x724 xc:black +antialias -fill white -stroke none \
              -draw "polygon $outline" -blur 15x5 -alpha off \) \
           -compose CopyOpacity -composite \) \
        -compose Over -composite
}

# Only the hand, forearm, contact area and nearby shadow move in the first cut.
hand='138,545 161,523 219,536 258,543 286,530 322,475 361,454 416,455 453,483 466,529 431,557 393,594 372,631 300,638 197,640 143,628 118,596'
# The second cut preserves the released hand and changes just the face.
face='349,264 371,227 422,218 472,225 512,228 540,240 553,278 550,338 531,372 514,395 472,410 436,415 403,399 376,373 347,347 333,310'
dest="$tmp/frame-release.png" overlay rest.png "$tmp/raw-release.png" "$hand"
dest="$tmp/frame-look.png" overlay "$tmp/frame-release.png" "$tmp/raw-look.png" "$face"

verify_patch() {
    local name=$1 rect=$2 origin="+${2#*+}"
    dest="patch-$name.png" png "$tmp/frame-$name.png" -crop "$rect" +repage
    magick rest.png "patch-$name.png" -geometry "$origin" -compose Over -composite \
        -depth 8 RGB:- | cmp - <(magick "$tmp/frame-$name.png" -depth 8 RGB:-)
    printf '%s reassembly: exact RGB pixel match\n' "$name"
}

verify_patch release 383x224+100+435
verify_patch look 473x463+100+196

sha256sum -c "$here/runtime.sha256"
