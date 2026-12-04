#!/usr/bin/env bash
set -euo pipefail

if (( $# < 1 || $# > 2 )); then
    printf 'Usage: bash %s OUTPUT_DIRECTORY [APPROVED_REGISTERED_FRAME_DIRECTORY]\n' "$0" >&2
    exit 2
fi

source_dir=$(dirname -- "${BASH_SOURCE[0]}")
strip="$source_dir/pose-strip.png"
out="$1"
glance_crop='81x42+201+233'
release_crop='257x247+313+188'
textures=(rest.png glance.png release.png)
frames=(01-rest.png 02-glance.png 03-release.png)

for texture in "${textures[@]}"; do
    if [[ -e "$out/$texture" || -L "$out/$texture" ]]; then
        printf 'Refusing to overwrite %s\n' "$out/$texture" >&2
        exit 1
    fi
done
if [[ $(magick identify -format '%m %wx%h' "$strip") != 'PNG 2172x724' ]]; then
    printf 'Expected a 2172x724 PNG pose strip: %s\n' "$strip" >&2
    exit 1
fi

work=$(mktemp -d "${TMPDIR:-/tmp}/marta-edwin.XXXXXXXX")
cleanup() {
    rm -f -- "$work"/{01-rest,02-glance,03-release,raw-glance,raw-release,rest,glance,release,reassembled}.png
    rmdir -- "$work"
}
trap cleanup EXIT

crop() {
    magick "$1" -crop "$2" +repage "$3"
}

overlay_pose() {
    local raw="$1" polygon="$2" blur="$3" output="$4"
    magick "$work/01-rest.png" -alpha off \
        \( "$raw" -alpha off \
            \( -size 724x724 xc:black -fill white -stroke none \
                -draw "polygon $polygon" -blur "$blur" -alpha off \) \
            -compose CopyOpacity -composite \) \
        -compose Over -composite -alpha off "$output"
}

assert_equal_pixels() {
    local actual="$1" expected="$2" label="$3" error
    if ! error=$(magick compare -metric AE "$actual" "$expected" null: 2>&1); then
        printf '%s did not match: %s\n' "$label" "$error" >&2
        exit 1
    fi
    printf '%s: exact pixel match (%s)\n' "$label" "$error"
}

crop "$strip" '724x724+0+0' "$work/01-rest.png"
crop "$strip" '724x724+724+0' "$work/raw-glance.png"
crop "$strip" '724x724+1448+0' "$work/raw-release.png"
# Reuse the reviewed painted-paper registration. These masks affect only the
# eye pieces and the near shoulder, including the small area it uncovers.
overlay_pose "$work/raw-glance.png" \
    '204,244 221,238 267,238 278,242 277,268 206,271' '6x2' "$work/02-glance.png"
overlay_pose "$work/raw-release.png" \
    '319,285 363,247 391,228 444,197 466,198 475,222 488,263 520,287 562,308 557,327 515,333 509,369 483,397 463,418 374,426 346,407 330,364 323,332' '12x4' "$work/03-release.png"

registered="$work"
if (( $# == 2 )); then
    registered="$2"
    for frame in "${frames[@]}"; do
        assert_equal_pixels "$work/$frame" "$registered/$frame" "Recipe vs approved $frame"
    done
fi

# Copy the base as authored. The patches are opaque RGB replacement pixels,
# not transparent overlays or a blend. Each replaces a region of rest.
cat -- "$registered/01-rest.png" > "$work/rest.png"
crop "$registered/02-glance.png" "$glance_crop" "PNG24:$work/glance.png"
crop "$registered/03-release.png" "$release_crop" "PNG24:$work/release.png"

verify_patch() {
    local name="$1" rect="$2" expected="$3"
    magick "$work/rest.png" "$work/$name.png" -geometry "+${rect#*+}" \
        -compose Over -composite -alpha off "$work/reassembled.png"
    assert_equal_pixels "$work/reassembled.png" "$registered/$expected" "Reassembled $name"
}

verify_patch glance "$glance_crop" 02-glance.png
verify_patch release "$release_crop" 03-release.png
mkdir -p -- "$out"
for texture in "${textures[@]}"; do
    magick "$work/$texture" null:
    ( set -o noclobber; cat -- "$work/$texture" > "$out/$texture" )
done
