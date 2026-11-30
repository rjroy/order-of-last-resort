# Stock mission props

[`native/stock-mission-props-atlas.png`](native/stock-mission-props-atlas.png)
is the exact approved 1536 × 1024 opaque sRGB PNG. Its SHA-256 is
`953020fa219bddebfea2823c93f00c701c5e700feee167546181c67db02ba9bf`.
It was generated on 2026-11-29 with OpenAI's native `image_gen` via
Codex CLI 0.172.0. No image model ID was exposed. The inputs were two
contact sheets: the approved Dragon vent plate and warning bell, and the
opening stock boards for the five missions below. Direction was warm
painted storybook props, clear at board scale and on passable ground.
Approval covered the exact first complete atlas, including its original
ritual circle, not the later ritual-only edit.

The original six cuts in [`assets/stock-mission-props/`](../../assets/stock-mission-props/)
are 8-bit sRGB straight-alpha PNGs. `build_art.py` pins the atlas hash,
records the six pixel rectangles, estimates and removes the neutral matte,
preserves fully opaque pigment byte for byte, and unblends partial edges.
There is no rescaling, redrawing, or baked board registration. The natural
aspect crops have a three-pixel transparent border. The renderer sets
in-game size and placement.

| PNG | Pixels | Board use | SHA-256 |
| --- | ---: | --- | --- |
| `treasure.png` | 304 × 260 | Don't Wake the Giant, G3 | `576a9047b445beae7b5068c0fbeeb5cbc57820f95081afb5b9e948a2317bb51c` |
| `ritual.png` | 389 × 257 | The Unfortunate Ritual, C2/D3/C4 | `cfe12d6212575be6c490d9b30cf0ed46ce9e44ae0d35a7bbc23c5f5dd6d75a17` |
| `village.png` | 317 × 374 | The Last Wagon, G3 | `b7b80274713184f2e79055cd09f2e1f70e30140ff217016d5feee1032241623a` |
| `pen-rail-horizontal.png` | 222 × 111 | Retained assembly source, not a pen stamp | `22f641b78aedff22a732ea7a652947a2f84d85fd5b29622aa6877b58b1eb0a86` |
| `pen-rail-side.png` | 123 × 164 | Retained original cut, not a pen stamp | `d1605aa251490510262d0c24aa22f752798f3db6141c641e21bc4ec7cd131656` |
| `far-shore.png` | 250 × 340 | The Bridge Is Out, G3 | `f2a4cdc161cef93e2eefa37f18d354dad3845213a9fb47081a0053042ac06f09` |
| `pen-fence.png` | 378 × 1317 | The Great Sheep Escape, connected outer fence | `64c7b3753b0afe022e3f52fe011b68a4dc4808448604f27d0df984ca4c2e1d2a` |

`build_pen_fence.py` makes the active pen decoration by assembling
cropped rail and post pigment from `pen-rail-horizontal.png`. It projects
the long rail along the outer east edge, shares the two corner posts with
the top and bottom returns, and leaves the west open. It does not use the
angled side cut as a tile. No new image was generated, and the original
atlas and cuts are unchanged. The PNG canvas is at 3× density. Draw it
relative to the top-left of G1 at logical offset `(-8, -19)` and size
`(126, 439)`; this canvas already includes transparent placement margins.

## Rebuild

From repository root, with Python 3.14.8, NumPy 2.5.4 and ImageMagick 7.1.2-34:

```sh
set -eu
game=games/company-of-unlikely-heroes
source="$game/assets-source/stock-mission-props"
out=$(mktemp -d /tmp/opencode/stock-mission-props.XXXXXX)/assets
python3 -B "$source/build_art.py" --self-test
python3 -B "$source/build_art.py" "$out"
for png in "$out"/*.png; do
  cmp "$png" "$game/assets/stock-mission-props/${png##*/}"
done
python3 -B "$source/build_pen_fence.py" --self-test
python3 -B "$source/build_pen_fence.py" "$out/pen-fence.png"
cmp "$out/pen-fence.png" "$game/assets/stock-mission-props/pen-fence.png"
```

The recipe reopens each PNG and checks decoded pixels against its output
array. Dark and light composites and stills at stock board capture scale
were inspected for matte residue and paint loss. A few pale subpixel edge
variations are discernible at source scale on dark backgrounds, not at the
reviewed capture scale. Static composites do not verify runtime layers,
occupant overlap, or Forecast.

The fence recipe checks alpha padding, clear western approaches and the
continuity of all three runs. A connected-components check at 63% alpha
found one connected foreground silhouette. The fence was also inspected
on dark, light and stock-board backgrounds at play scale, including
clearance beneath the G column label.
