# Barnaby’s Order of Last Resort launcher icon

Ronald approved this version on 2026-12-13. Godot uses the editable SVG directly via `application/config/icon`.

- [Editable SVG](../../assets/barnabys-order-app-icon.svg), 4,305 bytes. Four editable trace paths, square `viewBox="0 0 1254 1254"`, with an intentional opaque background.
- [Original PNG](barnabys-order-app-icon-source.png), 1,262,786 bytes. Unchanged 1254 × 1254 8-bit opaque sRGB generation.

## Direction and origin

The crooked shield evokes the Anxious Knight’s protective role. The open book represents the guild book, where the player founds a guild and leads their company. The game guide, the Crooked Storybook Fantasy art record, and Ronald Roy’s existing first-launch book cover informed the brief. No source image was uploaded.

The generation brief asked for a single square bookbinder-style mark: a near-frontal lopsided medieval shield with one broad dent on its upper right edge, a thick antique-gold rim, an oxblood face, and a bold open book with no lettering. It specified large flat shapes on an opaque near-black aubergine ground, no gradients or texture, and readability at 16 to 24 px. The native result had subtle tonal variation and tighter vertical padding than requested. Tracing snaps to the requested four sRGB colors (`#21191F`, `#D29C52`, `#873836`, `#F7DFAD`) and recenters the unchanged proportions to give approximately 9.5% vertical and 15.4% horizontal padding.

Generated with one native OpenAI `image_gen` call through Codex CLI 0.174.0, authenticated with ChatGPT. The exact image model was not reported. The saved staging artifact is retained at:

```text
/home/rjroy/.codex/generated_images/01a27078-0a9a-7211-aec0-d6c6b6850c78/exec-24c92b78-26cd-4319-b84e-008f216f9820.png
```

Staging and package PNG SHA-256: `c6603332ab99213c83e7845ba780e80915406661a04c31baf558fbceb1063e13`  
SVG SHA-256: `86cff507f7682bf1a2e1f19c5d52265eeb3605ef4453a6858a6adebaece1fb36`

## Verified conversion

Python 3.14.10, ImageMagick 7.1.2-36, Potrace 1.16, and `rsvg-convert` 2.63.4. The script quantizes the source without dithering and stacks the four traced fills to avoid seams. It refuses to overwrite an existing output. From this directory, use a fresh output directory:

```sh
check=$(mktemp -d /tmp/opencode/olr-icon-check.XXXXXX)
python3 trace.py barnabys-order-app-icon-source.png "$check/rebuilt.svg"
cmp ../../assets/barnabys-order-app-icon.svg "$check/rebuilt.svg"
for size in 16 24 32 48 64 128 256 512 1254; do
  rsvg-convert -w "$size" -h "$size" ../../assets/barnabys-order-app-icon.svg \
    -o "$check/render-$size.png"
  magick "$check/render-$size.png" -format '%wx%h %[opaque]\n' info:
done
```

`cmp` passed. The SVG parses and contains no raster embedding, external references, clipping instructions, scripts, or event handlers. All nine renders decoded at the specified size and were opaque. The silhouette and dent hold at 16 px; the page split is softer at 16 px and easier to see at 24 px and above. The square ground remains visible on light backgrounds and recedes on dark.
