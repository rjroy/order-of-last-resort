# Battle letter props

On December 7, 2026, Ronald accepted the exact artwork in the candidate-review
gallery and authorized integration: “works for me ... finish any integration
you need.” See `olr-5dl`. The gallery used a diagnostic overlay fixture in
native Godot at 1280 × 820 and 960 × 615. This was acceptance of the
artwork and its placement direction, not a check of integrated gameplay.
[`SHA256SUMS`](SHA256SUMS) identifies the accepted runtime files exactly.

| Runtime PNG | Canvas | Placement |
| --- | --- | --- |
| `long-way-round-approach.png` | 288 × 240 | North edge flush at B1; flip vertically at D5. Apply the accepted RGB × 0.76 modulation at runtime, with alpha unchanged. |
| `noble-villainy-d3-footing.png` | 288 × 240 | Low, walkable fitting within D3. No interactive state is painted into it. |
| `noble-villainy-e3-g3-passage-edge.png` | 864 × 240 | One continuous strip near the far edge of E3–G3. Do not split into per-cell assets. |

The three runtime PNGs are 8-bit straight-alpha sRGB color textures. The
existing `assets/dragon-side-roads/scree_shelf.png` is reused unchanged.

## Source

One native OpenAI `image_gen` call via Codex CLI 0.174.0 (ChatGPT subscription)
produced `native-spritesheet.png` on December 7, 2026. The invocation exited 0;
the tool did not expose the model version or job ID. The preserved 1536 × 1024
RGBA sheet is byte-identical to the generated original
`exec-be8d92b5-c5b4-4ee9-abd4-da8c5290880f.png`. The
[generation prompt](generation-prompt.txt) used these native Godot opening
captures as visual references, not as production inputs:

| Reference | SHA-256 |
| --- | --- |
| `the_long_way_round.png` | `30705b0408ae245649a7cae9c4db75e5b869be6226aea10933242bc299ae28f2` |
| `noble_villainy.png` | `5fd6eaa95b81ceee7ce9933c5ee0583a8aadbf29534690b53b581580cda28916` |

The sheet has real transparency with faint, nonzero alpha specks in its
gutters. Inspection over dark and light backgrounds showed no visible matte.
Registration uses only cropping, resampling and transparent padding, with no
keying or tint. The registered files include both zero and 255 alpha pixels.
Only the approach touches a canvas boundary, along its north edge.

## Verify and rebuild

Run from this directory with ImageMagick 7.1.2-36 Q16-HDRI:

```sh
sha256sum -c SHA256SUMS
out=$(mktemp -d /tmp/opencode/battle-letter-props.XXXXXX)/rebuild
bash register.sh "$out"
```

Rebuilding needs only the packaged source sheet. The recipe verifies the
dimensions and exact decoded RGBA bytes of each output. PNG container metadata
can differ between runs; keep the packaged files and their pinned hashes as
the accepted versions.
