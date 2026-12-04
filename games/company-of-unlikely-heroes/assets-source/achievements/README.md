# Guild achievement stamps

Ronald approved the exact 17 Candidate 01 motifs on 2026-12-04 and authorized their use in Guild honors and toasts, with more room for the motif in the small ranked toast (`olr-1qf`). He separately accepted the in-game appearance after reviewing native captures of the ranked toast and hidden vignette entry. Godot draws the border and rank separately. See the [approved design](../../../../.lore/work/design/guild-achievement-catalog-and-toasts.md#icon-direction-and-delivery).

## Source and delivery

- [`source.png`](source.png) is the unmodified 1774 × 887 opaque sRGB raster. SHA-256: `a77cbaf04843ed65b4e3400a9e72bfdb19de8e485bbc6bae5f9ca6cd5baf1d03`.
- Created on 2026-12-04 with one native OpenAI `image_gen` call through Codex CLI 0.174.0 (ChatGPT login verified, `codex exec` exit 0). The image model was not reported. Native staging was `~/.codex/generated_images/01a242e1-72be-7260-8c7e-c99f9f0942cb/exec-88dbdf33-ae47-4c21-9e61-7dfbec9020f7.png`.
- [`manifest.json`](manifest.json) preserves the crop rectangles, blank last cell, and hashes of the accepted masters and reviewed contact sheet. The approved sheet is kept as local evidence at `.lore/local/guild-achievement-stamps/candidate-01/build/contact.png`, SHA-256 `578a6d17a0f4d3b3ed909ca13a50b1eb2cf3ca736826787de885fe8da9351b05`. It predates the toast layout change and is not a game capture.
- [`motifs/`](motifs/) holds the exact accepted, editable masters. Each is a path-only SVG with a `0 0 64 64` viewBox, sRGB ink `#31291f`, and transparent padding of at least 4 units per side. The [runtime SVGs](../../assets/achievements/) are byte-identical copies. The [presentation map](../../content/guild/honor-icons.json) links all 17 stock family, solo, and vignette IDs to those copies.

## Reproduce and check

Use the preserved raster, not a new image generation. The recipe thresholds each crop at 50% and uses Potrace's tight bounds to fit the longest side to 56 units. Verified with ImageMagick 7.1.2-34 Q16-HDRI, Potrace 1.16, `rsvg-convert` 2.63.3, and Python 3.14.8. From the repository root:

```sh
set -eu
game=games/company-of-unlikely-heroes
authoring=$game/assets-source/achievements
scratch=$(mktemp -d /tmp/opencode/stamp-rebuild.XXXXXX)
python3 "$authoring/rebuild.py" "$authoring/source.png" "$scratch/build"
diff -qr "$authoring/motifs" "$scratch/build/motifs"

# The runtime export is a byte copy, with no image conversion.
mkdir "$scratch/runtime"
for master in "$authoring"/motifs/*.svg; do
  name=${master##*/}
  cp "$master" "$scratch/runtime/$name"
  cmp "$scratch/runtime/$name" "$game/assets/achievements/$name"
done
```

The rebuilt SVGs match the masters byte-for-byte. The recipe checks alpha, ink color, safe padding, and agreement with the raster; its contact PNG is review evidence, not a runtime input.

Godot 4.7.2 imported all 17 runtime SVGs as textures. Isolated Web and Linux data exports contained the icon map and all 17 imported textures. The confirmed and provisional scene tests verify that a ranked toast uses real artwork and places the numeral beside the motif. Native captures at 960 × 615 and logical checks at 720 × 615 verified that the wider stamp leaves the Commission Board footer and painting area unchanged.
