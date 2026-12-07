#!/usr/bin/env bash
set -euo pipefail

if (( $# != 1 )) || [[ ! -d "$1" ]]; then
	printf 'Usage: %s <existing scratch directory>\n' "$0" >&2
	exit 2
fi
source_dir="$(cd -- "$(dirname -- "$0")" && pwd)"
cd -- "$1"
set -o noclobber

trace() {
	local name="$1" crop="$2" target
	for target in "$name-raster.png" "$name-mask.pbm" "$name.svg"; do
		if [[ -e "$target" || -L "$target" ]]; then
			printf 'Refusing to replace %s\n' "$target" >&2
			return 1
		fi
	done

	# Trace only the supplied transparency; RGB is never used as a key.
	magick "$source_dir/stencil-master.png" -crop "$crop" +repage "$name-raster.png"
	magick "$name-raster.png" -alpha extract -threshold 50% -negate "$name-mask.pbm"
	potrace --svg --resolution 72 --turdsize 8 --alphamax 1 --opttolerance 0.4 \
		--color '#ffffff' --output - "$name-mask.pbm" |
		sed -e '/^<!DOCTYPE svg PUBLIC /,+1d' \
			-e 's/width="544\.000000pt" height="544\.000000pt"/width="544" height="544"/' > "$name.svg"
}

trace star '544x544+40+368'
trace report '544x544+663+387'
