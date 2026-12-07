# Records room: Learning the Truth

The recipe uses two [archived paintings](../../../../../.lore/work/games/company-of-unlikely-heroes/art/concepts/truth-records-room/README.md), both 1566 × 1005. The original indoor room supplies the tested floor and shared bookcase (`cf810678dcb798544b080dd845961f8711fb2012562b1741fb09a35557e79bba`). Ronald approved the south-cutaway repaint with “that works ... go ahead and use it.” That exact repaint supplies the surround (`a51a6d707980a09d098147752a1deb228c33af78b266e7792786b0ad9cc5488b`). The recipe verifies both files before building or verifying the package.

| Texture, relative to game | Registration |
| --- | --- |
| `assets/boards/truth_storehouse.png` | 1536 × 1024 sRGB RGB, 7 × 5 Line fit. A1 center `(272,176)`, column `(184,18)`, row `(-28,146)` in texture pixels. Dressed indoor stone with no furniture, paper, markers or figures. The band of source floor beneath all five cases, **including their shadows**, is repaired with unoccupied paving. |
| `assets/storybook-surrounds/truth_storehouse.png` | 1280 × 820 straight RGBA, all 491,228 pixel centers inside the standard aperture fully transparent. A3 is the only visible door. The lower side walls are solid; short pairs of timber details on the south cutaway below A5 and G5 imply the unseen arrivals. No door leaf, recess, gap, extra sill or entry icon. |
| `assets/underneath-tactical/truth-storehouse/bookcase.png` | One 288 × 240 straight RGBA texture. Draw at the top-left of each **present** B2–F2 blocker’s cell, 96 × 80 logical units, zero offset. Source is the third case from the left; both feet, toe space and canopy are retained. The alpha-above-50% box is `[26,264) × [6,222)` PNG pixels. |

The walls, ceiling beams and A3 opening use the established room registration. A horizontal fit confined to the south beam aligns its existing pairs of timber details with the center of each outer column; the two corner posts stay fixed. The original floor and bookcase retain their exact runtime bytes. No donor doors or locally reconstructed hall geometry are used. The posts are understated architectural details, not gameplay markers: arrival and report state remain separate.

## Reproduction and verification

Tested with Python 3.14.10, NumPy 2.5.5 and ImageMagick 7.1.2-36. Besides the two archived paintings, the recipe imports reusable grid, reflection, sampler and lossless writer functions from `../tragedy-estate/build.py` and `../../storybook-field/register.py`. It does not read estate textures, gameplay manifests, discarded concepts, captures or generated imports.

```sh
p=games/company-of-unlikely-heroes/assets-source/underneath-rising/truth-storehouse
python3 -B "$p/build.py" --verify
work=$(mktemp -d /tmp/opencode/records-room.XXXXXX)
python3 -B "$p/build.py" --output "$work/export" --proof "$work/proof"
```

`--output` needs a fresh destination. It writes exactly three game-relative PNGs and checks the [runtime hashes](outputs.sha256); `--verify` checks the packaged copies without writing them. Optional `--proof` reopens all three PNGs and exports an empty room, a five-instance assembly and a temporary grid overlay, with the latter two shown at 1280 × 820 and 768 × 492. The compact image is an art reduction, not a native viewport capture. The published files and proofs were reproduced byte for byte in a relocated minimal tree. Native screen-space occlusion, cast changes and runtime object state are separate checks.
