# Marta and Edwin: a painted-paper vignette

`olr-3uz`. Marta, the Unimpressed Healer, acknowledges Edwin, the Anxious
Knight, after their shared outings. Ronald selected painted cut paper and the
left-hand **Hard Cut** playback, then authorized in-game use via CLI on
2026-12-04. This package preserves those three poses, not the comparison's
labels, loop, or blended alternative. The game still needs its own playback
review. There is no caption or dialogue in the pixels.

## Source receipt

- [`pose-strip.png`](pose-strip.png) is the editable recipe input: the
  original 2172 × 724 PNG, unmodified. SHA-256:
  `94a9363f2bed7e7e6008d6da53953430451a6d620825fbfa12a7cc56e6a647ab`.
  The ignored receipt at
  `.lore/local/vignettes/olr-3uz/motion-study/art/pose-strip.png` matched it
  byte for byte at packaging. The native Codex staging identifier was
  `generated_images/01a23fd6-f63f-7480-bbec-3e04b60d5b34/exec-932b5d60-f926-4376-840e-2562814e4e7b.png`.
- Codex CLI 0.174.0 made one native OpenAI `image_gen` call on 2026-12-03
  PST using the project's ChatGPT login. The image model was not reported.
  The attached reference was the rightmost `724x724+1448+0` crop of
  `.lore/local/vignettes/olr-3uz/marta-edwin-style-comparison.png`, SHA-256
  `1c23328b11ced8e3c9a6c918549acc59873f2e9e161d416edc63a747207db98d`
  for the crop. The comparison used the accepted Knight guard study and
  Healer field medic study for the character designs. No new art was
  generated for packaging.
- The approval comparison was
  `.lore/local/vignettes/olr-3uz/motion-study/playback/output/comparison.gif`,
  SHA-256 `55efd0d07dcc3aa0922a6c9008e42ee4a838504fcd167c574482fcfa25735a08`.
  The GIF is for review only. The lossless left-hand source frames were
  compared to the registered art before exporting the textures below.
  Neither the GIF nor the temporary full-size poses are needed to rebuild.

## Runtime textures

The [runtime texture directory](../../../assets/vignettes/marta-edwin/)
contains opaque, 8-bit sRGB PNGs. Positions are top-left integer pixels in the
724 × 724 rest plate. Draw only one replacement patch at a time, always over
rest. Switching to the release patch restores Marta's rest gaze because
the glance patch is no longer shown. Fit the whole picture with one
transform so the patch and base stay aligned.

| File | PNG dimensions | Top-left offset | SHA-256 |
| --- | --- | --- | --- |
| `rest.png` | 724 × 724 | (0, 0) | `e2064ae670ba866f8336b97b2274cdfff170d2f9c26ddc9e280153c5b1711d71` |
| `glance.png` | 81 × 42 | (201, 233) | `b097dfd3c6a7145d24945216f0a773ee8197674e040bdbc39837bfc2ced25f47` |
| `release.png` | 257 × 247 | (313, 188) | `d31ac7e4f37637d8e0e6c19d9acfd3305cc6f521f5f1d22c93dea5a835a7747a` |

## Rebuild and verification

Use Bash and ImageMagick 7.1.2-34 Q16-HDRI (the verified version). From the
repository root, run the recipe with a fresh destination:

```sh
src=games/company-of-unlikely-heroes/assets-source/vignettes/marta-edwin
out=$(mktemp -d /tmp/opencode/marta-edwin-check.XXXXXXXX)
TMPDIR=/tmp/opencode bash "$src/bake.sh" "$out"
```

The recipe crops three squares at x = 0, 724 and 1448, reuses the reviewed
feathered masks within the glance and release frames, and exports opaque
replacement rectangles without resizing. It rejects existing texture files.
It checks that reassembling each patch over rest reproduces the corresponding
full pose. The source-only invocation above exited 0; all three rebuilt
textures matched the packaged pixels exactly (`magick compare -metric AE`
reported 0). PNG byte identity is not promised for a fresh rebuild.

The exact packaging invocation used the approved registered images directly
after matching them against the recipe:

```sh
src=games/company-of-unlikely-heroes/assets-source/vignettes/marta-edwin
runtime=games/company-of-unlikely-heroes/assets/vignettes/marta-edwin
art=.lore/local/vignettes/olr-3uz/motion-study/art
bash -n "$src/bake.sh"
TMPDIR=/tmp/opencode bash "$src/bake.sh" "$runtime" "$art"
```

Both commands exited 0. The lossless comparison frames `frame-00.png` to
`frame-04.png`, cropped to `724x724+0+33`, matched the registered
rest/glance/release/release/release poses at AE 0. The source strip and all
three packaged PNGs decoded fully, all three textures were opened visually,
the rest PNG matched the approved base byte for byte, and the published
patches each reassembled to their approved 724 × 724 pose at AE 0. Godot
import and consumer playback are separate checks.
