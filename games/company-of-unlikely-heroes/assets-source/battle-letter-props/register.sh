#!/usr/bin/env bash
set -euo pipefail

source_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
source_png=$source_dir/native-spritesheet.png
output_dir=${1:?Usage: bash register.sh FRESH_OUTPUT_DIR}
printf '%s  %s\n' e5b7a101a342005a5f5479596feb2090093d1ad6a03eaa7d5153e72d925caca9 "$source_png" \
    | sha256sum -c -
mkdir -- "$output_dir"

register() {
    local crop=$1 size=$2 origin=$3 canvas=$4 name=$5 expected_rgba=$6 digest
    local output=$output_dir/$name.png
    magick -size "$canvas" canvas:none \
        \( "$source_png" -crop "$crop" +repage -filter Lanczos -resize "${size}!" \) \
        -geometry "$origin" -compose Over -composite -colorspace sRGB -depth 8 "PNG32:$output"
    [[ $(magick identify -format '%wx%h' "$output") == "$canvas" ]]
    digest=$(magick "$output" -depth 8 rgba:- | sha256sum)
    if [[ ${digest%% *} != "$expected_rgba" ]]; then
        printf '%s: unexpected decoded RGBA digest: %s\n' "$output" "${digest%% *}" >&2
        return 1
    fi
    printf '%s: verified %s decoded RGBA\n' "$output" "$canvas"
}

register 448x363+166+117 174x141 +83+0 288x240 long-way-round-approach \
    4449a638974e28d023f4bab10316b11a374d0058efcd1c64ba624665059884d0
register 604x132+845+295 216x49 +36+147 288x240 noble-villainy-d3-footing \
    b509744469d1cf368827da06f33396784ab9c804d7ace419619f7577a240a473
register 1424x46+56+764 796x28 +34+10 864x240 noble-villainy-e3-g3-passage-edge \
    1acf72ce93694e913c079f7906da61d40dc79401b6e757e6c1f79515f9ca20d3
