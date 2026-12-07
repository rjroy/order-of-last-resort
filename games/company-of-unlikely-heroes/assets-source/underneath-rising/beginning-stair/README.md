# Hillside entrance artwork

This package preserves the exact approved offline artwork for “Bringing This to an… Beginning,” hillside entrance candidate 02. Ronald approved the offline appearance and authorized native standalone integration. This record does not establish acceptance in Godot. See [provenance](provenance/sources.md) and [art manifest](art_manifest.json) for the approval identifier, originals and exact runtime hashes.

The four native PNGs are immutable. The opaque stair source has a painted checkerboard, not alpha. The local cutout recovers its outer edge and keeps the source-painted cavities. The old hillside-independent reference sheet is retained only to reproduce the existing amber Forecast crop; its other items are unused. The shared field helper and Empty Mountain aperture reference are read from their existing game paths, not duplicated.

| Runtime textures, relative to game | Registration and format |
| --- | --- |
| `assets/boards/beginning_stair.png` | 1536 × 1024 sRGB RGB; Line registration A1 `(272,176)`, column `(184,18)`, row `(-28,146)`. Fixed banks are ground pigment confined to the authored twelve cells A1–C2 and A4–C5. |
| `assets/storybook-surrounds/beginning_stair.png` | 1280 × 820 sRGB straight RGBA; all 35 cells fully clear. RGB joins the corresponding terrain outward over 54 page pixels. |
| `assets/underneath-tactical/beginning-stair/{a,b,c}-{intact,collapsed}.png` | 288 × 240 sRGB straight RGBA per 96 × 80 logical cell at A3, B3 and C3. The run is registered as one strip before being split; each pair has identical alpha and seam pixels. Guard foot `(49,62)` unchanged. |
| `assets/underneath-tactical/beginning-stair/forecast.png` | 288 × 240 sRGB straight RGBA. Draw over the intact state with `(0,+11)` PNG-pixel offset, equivalent to `(0,+11/3)` logical pixels. The approved ink is slightly translucent (max alpha 253). |
| `assets/underneath-tactical/beginning-stair/f1-sill.png` | 288 × 240 sRGB straight RGBA in F1; separate from the tread states. |

The original proof is static. The stair rise is shallow at game scale and the amber cue is thin at compact size. The material behind the opening is the registered terrain, not surround pixels; do not paint banks into the surround aperture or stack a second terrain transform.

## Rebuild or verify

Tested with Python 3.14.8, NumPy 2.5.4 and ImageMagick 7.1.2-34. The recipe resolves its dependencies relative to the game's source tree. It does not read any gameplay manifest, cast data, ignored review output or credentials. Rebuilding shares the approved fixed registration but does not install, modify, import or launch the game.

```sh
p=games/company-of-unlikely-heroes/assets-source/underneath-rising/beginning-stair
python3 -B "$p/check_mask.py"
python3 -B "$p/build.py" --verify
out=$(mktemp -d /tmp/opencode/hillside-rebuild.XXXXXX)/output
python3 -B "$p/build.py" --output "$out"
```

`--verify` reopens the runtime files and checks exact hashes, PNG mode/size, alpha, aperture, and rims. `--output` writes a new game-relative texture tree and validates it against the same offline-approved hashes. The intermediate full-sheet RGBA is verified and discarded; its separate RGB native and reproducible recipe remain the source of record.
