# Learning the Truth: loose report sprite

Ronald approved the exact registered sprite and authorized integration on 2026-12-06: “works perfectly ... please integrate.” Approval followed the offline board-size proof with the existing `T` marker unchanged. It is not acceptance of the in-game appearance.

- [Native art](truth-report-native.png): 1774 × 887 sRGBA, 684,051 bytes. One native OpenAI image generation through Codex CLI 0.174.0 used the existing records-room bookcase sprite as a style and camera reference. The image model was not disclosed. The archive matches native staging byte for byte.
- [Approved registered sprite](../../../assets/underneath-tactical/truth-storehouse/report-scrolls.png): 288 × 240 sRGBA, 18,227 bytes. This is the byte-for-byte copy of the reviewed PNG, not a re-encode. The [checksum manifest](SHA256SUMS) pins both files.

Draw the full transparent canvas in a 96 × 80 logical cell at zero offset. The scrolls' painted area is about 42 × 23 logical pixels, centered near `(49,55)`. Reuse the same art for the loose report at G1 and any dropped cell. Do not attach it to a carrier or bake the report marker into the sprite.

## Reproduce and verify

From this directory, using ImageMagick 7.1.2-36 and a fresh output in a writable staging directory:

```sh
sha256sum -c SHA256SUMS
work=$(mktemp -d /tmp/opencode/truth-report.XXXXXX)
magick -size 288x240 canvas:none \
  \( truth-report-native.png -crop 1094x629+336+144 +repage -filter Lanczos -resize 132x \) \
  -geometry +81+127 -compose Over -composite PNG32:"$work/report-scrolls.png"
magick "$work/report-scrolls.png" -depth 8 RGBA:- | sha256sum
```

The expected decoded RGBA SHA-256 is `cabeedd4eefe257b8cb009d9976abe4ceee44cf3d61bfc6a40598cf682321fe6`. A clean rebuild matched every pixel and PNG chunk except timestamp metadata. Keep the exact approved runtime PNG rather than replacing it with a regenerated file. The original review, light/dark transparency proof, and offline G1 comparisons at both sizes remain under `.lore/local/underneath-rising-art/truth-report-prop/`.
