# Battle badge faces

On 2026-12-07 Ronald accepted the exact `olr-5dl` candidate gallery and authorized integration: “works for me ... finish any integration you need.” The gallery showed the star and report in native Godot diagnostic fixtures at 1280 × 820 and 960 × 615, not in integrated play. The approval comment on `olr-5dl` records the two SVG hashes. The local evidence is `.lore/local/olr-5dl/candidate-review/index.html` (SHA-256 `1d4a1937ab4a31ad0b070228596fc2241bc00acd3c08bb0d664e8a6b29fa5ef3`); it is not required to rebuild the art or run the game.

- [Star](../../assets/battle-badges/star.svg) (1,389 bytes) marks a point of interest, such as a loose shelf or the Noble Villainy holding point.
- [Rolled report](../../assets/battle-badges/report.svg) (1,213 bytes) marks the report on the board and accompanies the “Report” label in the objective reader. Its curl is less distinct at the compact board scale.

The runtime files are the exact approved, editable SVG masters. Each is a single white path mask with a square 544 × 544 viewBox and real transparent padding. The consumer applies the sRGB tint and, on the board, draws the dark circle independently. Intended board face size is about 12–18 px. The masks contain no letters, fonts, bitmaps, or external references.

## Raster origin

[`stencil-master.png`](stencil-master.png) is the unchanged 1254 × 1254 sRGBA sheet, including its alpha channel. One native OpenAI `image_gen` call in Codex CLI 0.174.0 used a verified ChatGPT subscription login and exited successfully. The native image model was not reported. Native staging was `~/.codex/generated_images/01a25192-c8ed-7663-b15f-8ae01d3ce227/exec-09db915e-28c0-46e5-838d-1224c4528343.png`; its bytes match the preserved master. See the [original brief](prompt.txt).

The [loose report prop](../../assets/underneath-tactical/truth-storehouse/report-scrolls.png) was attached as a physical reference for rolled paper and the curl. No prop pixels, fonts or existing glyph outlines are used in the masks. The sheet has 1,390,794 fully transparent and 1,213 fully opaque pixels; most interior pixels have alpha near 255. The trace thresholds that alpha only, without color keying or backdrop removal.

## Reproduce and verify

From this directory, use ImageMagick 7.1.2-36 and Potrace 1.16. librsvg `rsvg-convert` 2.63.4 renders the standalone paths for inspection. Rebuild from the preserved raster, not a new image generation.

```sh
set -eu
sha256sum -c SHA256SUMS
scratch=$(mktemp -d /tmp/opencode/badge-rebuild.XXXXXX)
bash trace.sh "$scratch"
for name in star report; do
  cmp "$scratch/$name.svg" "../../assets/battle-badges/$name.svg"
  rsvg-convert -w 16 -h 16 "../../assets/battle-badges/$name.svg" > "$scratch/$name-16.png"
done
```

A fresh trace reproduces both approved SVGs byte-for-byte. Keep the approved SVGs in place rather than replacing them with a fresh trace. Godot import and checks of the integrated game are separate from this asset package.
