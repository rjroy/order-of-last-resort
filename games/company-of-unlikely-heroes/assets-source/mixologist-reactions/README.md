# Mixologist reaction art

On December 11, 2026, Ronald approved the second-pass Mixologist board review
for `orderoflastresort-wk7` and authorized integration and native verification.
The exact four mechanical PNGs and the cosmetic atlas and timing are preserved
under [assets/mixologist-reactions](../../assets/mixologist-reactions/).
[SHA256SUMS](SHA256SUMS) identifies the accepted revisions and their four
unchanged native masters. The offline review at
`.lore/local/olr-5dl/wk7-candidates/pass2-review.md` is approval context, not a
build input or evidence of live playback.

## Runtime files

- `hit.png`, `move.png`, `heal.png`, `knockdown.png`: `576 × 576` sRGB RGBA,
  centered at `(288, 288)`. These indicate the mechanic family, not polarity,
  travel direction, effect timing, or strength. The review used 16, 20, and
  24 px placements and found hit and knockdown clearer at 20–24 px.
- `cosmetic-landing.png` and `cosmetic-landing.json`: `3200 × 896` sRGB RGBA
  atlas and exact approved timing manifest. Cells are `320 × 224` with
  head anchor `(160, 112)` from the top-left, in a ten-column grid.
  Row order: Upward Rain, Cork Moon, FINE Bubbles, Spectral Napkin. All active
  cels have at least 16 source pixels of transparent padding. The first
  unused cel and the remainder of each row are fully zero RGBA. The review
  projected each cell at `160 × 112` on the 1280 × 820 board and `120 × 84`
  on the 960 × 615 board. Import, in-game placement, and playback are
  verified separately.

## Native masters

Each PNG below is an untouched saved output of one native OpenAI `image_gen`
call in Codex CLI 0.174.0 under the verified ChatGPT subscription. No image
model identifier was reported. The stage IDs below are relative to
`~/.codex/generated_images/` and are historical identifiers, not recipe paths.
No third-party clip art was supplied. The game's painted board crop in the first
cosmetic round was a style and scale reference only.

| Master | Exact brief | Origin and role |
|---|---|---|
| [mechanical-first-native.png](mechanical-first-native.png), `1254 × 1254` | [Initial marks](prompts/mechanical-first.txt) | `01a267c0-4151-7a93-b932-047c9cef0098/exec-553a29d0-bfad-440e-a59e-1afbacb263c8.png`. Source of move and heal. The original hit and knockdown designs were not approved. |
| [mechanical-second-native.png](mechanical-second-native.png), `1536 × 1024` | [Hit and knockdown](prompts/mechanical-second.txt) | `01a26863-fa8b-7230-b29e-5b6b91c19b03/exec-4a753f60-d910-47f6-9a73-e303d9f822f4.png`. Source of the approved fist and falling figure. First master was attached for style. |
| [cosmetic-first-native.png](cosmetic-first-native.png), `1536 × 1024` | [Initial gags](prompts/cosmetic-first.txt) | `01a267bf-9189-7990-9e0a-a79bce53ef1e/exec-bc68f490-5627-4172-90aa-9e5023eb4195.png`. Source of rain, cork and FINE. The original sheet was rejected for dirty gutters, clipped napkin and crowding; it is a source only. |
| [napkin-native.png](napkin-native.png), `1536 × 1024` | [Isolated cloth poses](prompts/napkin.txt) | `01a26864-5a83-7341-a136-dab99fb885f8/exec-724179df-6b1e-48d8-84f4-d11f02b8fe02.png`. Three separate cloth poses, not a timeline. The attached reference was the `512×256+0+768` crop of the first cosmetic master. |

## Rebuild and verify

Use Python 3.14.10 and ImageMagick 7.1.2-36 Q16-HDRI. The recipe reads only the
preserved masters. It contains the exact crop, scaling, placement, alpha, and
sequence settings, with no dependency on screenshots, preview images, fonts,
WebPs, native staging, or an image generator. The cosmetic crop removes
alpha-1 gutter noise outside each pose's true-alpha bounds, not the backdrop
by RGB. FINE uses a fixed crop to register its surviving letters consistently.
The atlas retains the source's near-opaque paint and exact-zero end cels.

From this directory:

```sh
sha256sum -c SHA256SUMS
python3 rebuild.py
```

Both commands exited `0`: a fresh scratch rebuild matched each approved PNG
and the JSON byte-for-byte. The default rebuild leaves the accepted files
untouched. To export instead of comparing, pass `--output NEW_DIRECTORY`; the
directory must not already exist. The source directory can be moved without
changes if using `--output`; the default comparison locates the corresponding
runtime directory relative to this file. A second rebuild from just the four
masters and recipe in an isolated directory also matched all six files.
