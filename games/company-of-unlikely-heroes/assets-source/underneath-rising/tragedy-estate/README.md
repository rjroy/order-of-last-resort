# Estate forecourt: Preventing a Tragedy

Production candidate derived from the [approved estate concept](../../../../../.lore/work/games/company-of-unlikely-heroes/art/concepts/tragedy-estate/README.md). Ronald approved the concept with “that's perfect” and authorized layered production and integration. That is not final acceptance of the in-game appearance.

The 1566 × 1004 native painting is read directly from the repository. Its SHA-256 is `34d2b832a33963b9bf4af250b02f0d781386f1d033eaab71c01c8fe9c2e59955`. No generated replacement, duplicate master, captured game image or gameplay JSON is a recipe input. `build.py` reuses the existing field aperture and pixel-center sampler from `assets-source/storybook-field/register.py`. [outputs.sha256](outputs.sha256) identifies the exact three exported files.

| Texture, relative to game | Draw contract |
| --- | --- |
| `assets/boards/tragedy_estate.png` | 1536 × 1024 sRGB RGB, 7 × 5. A1 center `(272,176)`, column `(184,18)`, row `(-28,146)` in texture pixels. Gridless dressed paving. All three original wagons, shafts and contact shadows were underpainted with nearby courses of the same stone. |
| `assets/storybook-surrounds/tragedy_estate.png` | 1280 × 820 straight RGBA. The 491,228 pixel centers inside the standard 7 × 5 aperture are fully transparent. The manor, planting, dry wall and both carriage posts are exterior. No extra A3 sill: the open drive passes between the posts. |
| `assets/underneath-tactical/tragedy-estate/wagon.png` | One 288 × 240 straight RGBA texture. Draw in a 96 × 80 logical rectangle at the top-left of each **present** wagon cell, E1, C3 and G4. No offset, independent instances. Undercarriage anchor `(48,55)` logical. Alpha above 50% occupies `[40,258) × [38,199)` in the PNG, wholly inside one cell. No HP indicator baked in. |

The registered grid faces along the page axes. Both paintings use one continuous source mapping. The north band preserves the native roof edge and window courses; the transfer in vertical scale happens in the broad paving, not at the grid seam. Cell A3 centerline at the west grid boundary samples native `(225.79,506.15)`, facing the gap between the original posts. The house is somewhat shallower on the finished page than on the native canvas. The frame intentionally remains open to the east.

The west wagon provides the clear chest, sack and near wheels for all three placements. A traced contour preserves the paint; the shadow is reconstructed from its local darkness so patches of paving do not follow the sprite when an instance moves or disappears. The three repairs in the underlying painting have their own aligned donor patches. Only the shared wagon layer carries a visible wagon.

## Rebuild and inspect

Validated with Python 3.14.10, NumPy 2.5.5 and ImageMagick 7.1.2-36. From the repository root:

```sh
p=games/company-of-unlikely-heroes/assets-source/underneath-rising/tragedy-estate
python3 -B "$p/build.py" --verify
work=$(mktemp -d /tmp/opencode/estate-board.XXXXXX)
python3 -B "$p/build.py" --output "$work/export" --proof "$work/proof"
```

`--output` requires a new destination, writes one game-relative tree, reopens each PNG losslessly and checks its hash. `--verify` checks the installed copies without overwriting them. Optional `--proof` reopens those same three files and writes a bare court, a three-object assembly and a registration grid; the latter two have 1280 × 820 and 768 × 492 views. The compact view is a reduction of the art, not a simulation of the native HUD. A minimal relocated rebuild produced the same PNGs and offline proof bytes as the published package. Final viewport framing, casting and object-state behavior require native checks.
