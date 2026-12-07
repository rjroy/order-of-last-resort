# Powder market painted layers

Production candidate for **The Source of the Powder**. Ronald approved the [connected-shop concept](../../../../../.lore/work/games/company-of-unlikely-heroes/art/concepts/powder-market/README.md) and authorized layered production and Godot integration. That approval covers the concept, not the appearance of these derivatives in play.

`build.py` reads the 1567 × 1004 concept directly from the repository and checks its SHA-256 (`a55c08a72e3bd27409a3b59fb8d0d2f3f0e1f2284b92f99d7e205bb228b2ddbf`). No duplicate native, generated replacement, runtime manifest, review capture or mission data is a recipe input. The other dependency is the repository’s `assets-source/storybook-field/register.py`, which provides the tested aperture coordinates and image sampling. [outputs.sha256](outputs.sha256) identifies the five runtime files exactly.

| Texture, relative to game | Draw contract |
| --- | --- |
| `assets/boards/powder_market.png` | 1536 × 1024 sRGB RGB. 7 × 5 Line registration, A1 center `(272,176)`, column `(184,18)`, row `(-28,146)` in texture pixels. No actors, grid, shops or sills on playable ground. |
| `assets/storybook-surrounds/powder_market.png` | 1280 × 820 straight RGBA. Grid aperture `(185.538,126.987)` to `(1094.462,668.013)` in page pixels; every pixel center inside is alpha zero. The exterior shop masses reach the grid without a transparent moat. |
| `assets/underneath-tactical/powder-market/{north-shop,south-shop}.png` | 576 × 240 straight RGBA each, over 192 × 80 logical units at F1 and F5, respectively. Draw once per pair of cells, origin at F-cell top-left. Do not independently center each frontage. |
| `assets/underneath-tactical/powder-market/exit-sill.png` | 288 × 240 straight RGBA per 96 × 80 logical cell, top-left aligned to its G-row cell. Draw the same stone at G2, G3 and G4 with low anchor `(56,52)` logical. It retains the higher-contrast G4 crop byte for byte. No objective marker baked in. |

Each shop is one masked source region, including its source-painted shadow. The recipe samples that region with the same coordinates on both sides of the aperture: the exterior goes into the surround, and the on-board portions into the tactical strips. No painted roof is cut off at the page opening. Only the paving uses a separate fit, with soft-edged source-pixel repairs where the original objects were lifted. This avoids squeezing the entire square to fit the two blocker rows. The playable footprint is the existing four authored cells, not the shop alpha silhouette.

## Lower frontage revision

The first registered lower frontage made the door squat and compressed the gap between the awning and the roof. In the promoted revision the vertical source scale inside the aperture is 1.92 rather than 2.64 source pixels per page pixel. The whole lower shop uses one oblique projection through the grid edge. Its left footing meets the blocked F5/G5 row; its doorway, roof and return wall continue into the south and east surround. No part of the frontage is drawn over the G4 lane. That frontage revision changed only the lower shop strip and the surround.

## Shared exit stone

The three original crops looked alike at play scale. One shared G4 stone now marks all three exits; the recipe still removes all three original marks from the underpainting. The sill PNG total fell from 41,827 to 14,292 bytes, a saving of 27,535 bytes. The ground, surround and both shop textures are byte-identical to the lower-frontage revision.

## Verification and limits

Rebuilt with Python 3.14.8, NumPy 2.5.4 and ImageMagick 7.1.2-34. From repository root:

```sh
p=games/company-of-unlikely-heroes/assets-source/underneath-rising/powder-market
python3 -B "$p/build.py" --verify
work=$(mktemp -d /tmp/opencode/powder-market.XXXXXX)
python3 -B "$p/build.py" --output "$work/export" --proof "$work/check"
```

`--output` requires a fresh destination; it creates a game-relative texture tree and checks it against the runtime inventory. `--verify` checks the existing package without writing textures. Optional `--proof` reopens all five PNGs and writes a 1280 × 820 assembly, a 768 × 492 reduction, and a temporary grid-registration view. Two independent builds matched the runtime PNGs byte for byte.

In the inspected offline composites the upper shop continues north and east and the lower shop continues east and south. Each frontage straddles F and G; their western edges are transparent, and neither painted facade covers an escape cell. The revised doorway has more height beneath the awning, and the deeper roof remains joined to the wing beyond the aperture. The three sills still read as low individual stones, not gates. The compact reduction is an art check, **not** a simulated live Godot layout; framing, marker overlap and interaction need their own native checks.
