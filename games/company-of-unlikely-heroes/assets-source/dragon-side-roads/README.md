# Dragon side-road art

`native/` preserves the six exact approved source PNGs. They were generated
on November 29, 2026 with native OpenAI image generation through Codex CLI
0.172.0. The tool did not expose a model or job ID. The
[candidate records and prompts](provenance/) preserve the original identities
and reference hashes. Their paths describe that review session, not
dependencies. The portable recipe reads only the tracked native PNGs.

The twelve installed PNGs and their
[registration manifest](../../assets/dragon-side-roads/art_manifest.json)
are under `assets/dragon-side-roads/`. Eleven are straight-alpha 288 × 240
canvases centered on 96 × 80 logical board cells. Do not trim frames
individually. The paired hunt mark is a 144 × 40 aspect-preserving cutout
drawn on a narrow paper backing at least 32 screen pixels wide where the
tile has room. The backing can extend up to about 10 screen pixels into the
tile to the left to clear the hero's shoulder. It stays within the hero's
row and never extends past the board's left edge.

| Standalone battle | Registered artwork |
|---|---|
| The Slayers' Yard Sale | F3 decorative shield, not equipment or terrain |
| The Ditch Has Right of Way | D3 dry when passable or pending; flooded over the irrigation-water fill after closure; D5's bridge is unchanged |
| Knock Before Opening | Permanent G1/G5 grates; early vapor at the next scheduled entry, with a wider, denser plume only for an imminent forecast arrival |
| Scree Run | D2 shelf; forecast-only C3–E3 warning edges and three transparent committed rockfall drawings on those cells |
| Make an Example | One paired pennant at the live marked hero's shoulder |

## Verify or rebuild

Use Python 3.14.8, NumPy 2.5.4, and ImageMagick 7.1.2-34. The optional art
proof also uses Fontconfig and Liberation fonts. From the repository root:

```sh
set -eu
game=games/company-of-unlikely-heroes
src="$game/assets-source/dragon-side-roads"
assets="$game/assets/dragon-side-roads"
out=$(mktemp -d /tmp/opencode/dragon-side-road-rebuild.XXXXXX)
export TMPDIR=/tmp/opencode MAGICK_TEMPORARY_PATH=/tmp/opencode
(cd "$src" && sha256sum -c SHA256SUMS)
python3 -B "$src/build_art.py" "$src/native" "$out/assets"
cmp "$out/assets/art_manifest.json" "$assets/art_manifest.json"
for png in "$out/assets"/*.png; do
    cmp "$png" "$assets/${png##*/}"
done
python3 -B "$src/verify_art.py" "$game" "$out/assets" "$src/native" "$out/proofs"
```

The recipe checks each source checksum, removes paper and its edge tint,
and reopens every output to verify straight RGBA pixels. The verifier checks
the transparent apertures, matching ford masks, separate steam layers, and
rockfall bounds. Its contact sheets are offline evidence, not live game captures.
