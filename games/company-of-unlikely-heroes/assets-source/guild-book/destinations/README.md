# Guild book destination paintings

These paintings show destinations from a traveler’s viewpoint, not battle grounds. The connected study was reviewed before the original batch generation on 2026-11-21. The four story destination paintings were approved for installation on 2026-11-29; the original batch retains its earlier candidate status.

The package defines twenty-one distinct opaque 960 × 500, 8-bit sRGB PNGs for `assets/guild-book/destinations/`: the original twelve, the four dragon destinations, and the five Underneath Rising destinations. Each destination has one exact texture, regardless of how the player reaches it. No source painting, crop tool, scratch path, or generator is needed to play.

## Origin and composition

The original batch used OpenCode’s built-in `experimental_image_generate` with `openai/gpt-image-2`. `manifest.json` records the generation jobs, scene briefs, visual references, source dimensions and checksums, crop coordinates, and exact texture checksums. The PNGs in `native/` are unchanged tool outputs. The `../study/connected-study.png` master is shared with the connected study rather than duplicated here. See the [study README](../study/README.md) for extraction and identity. References beginning with `assets/` or `assets-source/` in the manifest are game-root relative; native and study references are relative to this folder.

The four story masters were generated using Codex native OpenAI `image_gen` with a ChatGPT subscription; the image model was not reported. The historical records in `story-provenance/` retain their original review-time statuses and reference identities, which are provenance rather than rebuild inputs; some paths now point to verified tracked copies. The replacement prompts are preserved alongside them. The manifest identifies the accepted native files and the exact approved crops: Eviction and Flight from the first review, Retirement and Mountain from the replacement review. The former Retirement and Mountain candidates were not installed. The accepted Flight texture SHA-256 is `e63dfd49fabacd440ddfd7b417ff5bcfc78824b009b252ab6d55cdbb2fbb33ea`.

The [Underneath Rising provenance](story-provenance/underneath-rising.md) records approval of the five exact paintings, their native staging paths and visual references. The four rectangle crops use the historical recipe. Noble Villainy uses the recorded `center-cover` fit without stripping PNG metadata; the manifest pins the exact approved output bytes for all five.

Replacement prompt paths are relative to this directory. The Mountain reference
is the tracked Eviction texture, identical by hash to its former local copy at
`.lore/local/story-destination-art/unreasonable_eviction.png`.
The Retirement reference is an earlier image, not the installed Retirement
texture; its historical scratch path and hash are retained without claiming
the images match. The original Eviction native also supplies Flight's dragon
identity reference. Other old staging and proof paths describe review-time
artifacts and need not be present for a rebuild.

The paired masters use a horizontal split. The crop rectangles omit the panel seam and place the major forms in view at commission size (355 × 200) and practice size (250 × 100, centered cover). For `bridge_is_out`, the full native study’s destination quadrant is `750x497+10+10`; the gameplay crop `750x391+10+63` keeps the broken elevated bridge and part of the far-bank ruins. `company_rescue` instead uses the corrected low plank crossing and moored ferry. The abandoned top panel in `river-and-square.png` remains only as a correction input; its bridge read as a pier.

The crooked watch perch, fairground pennants and paired waystones distinguish three traveler views around the same ochre frontier clearing. These are illustrative suggestions at the edge of the field, not canon changes to its terrain or indicators of how to win. In the giant ravine the figure deliberately reads as near-indistinguishable from the rock. No treasure position is pictured.

## Verification and rebuild

From this directory with Python 3 and ImageMagick 7.1.2-34 (Q16-HDRI):

```sh
python3 prepare.py
python3 prepare.py --render-to /path/to/empty/staging-directory
```

The default checks source identity and packaged texture hashes, dimensions, format, opacity and decoding. The second command builds separate textures from the packaged masters and verifies exact checksums; it does not overwrite existing textures. Repeat `--mission ID` to restrict either command to a subset. The Underneath crops were rebuilt byte-for-byte with ImageMagick 7.1.2-36. On that version the historical `company_rescue` crop did not reproduce its pinned bytes with either the original or the current recipe; the installed texture still matched its approved hash. The historical recipe and pin were left unchanged. Image generation itself is not deterministic.

The original twelve candidates were reviewed at commission and practice sizes; story paintings were reviewed at 355 × 200, 355 × 145 and 355 × 52. To reconstruct a single card-size proof from a packaged texture, use `magick INPUT.png -thumbnail '355x200^' -gravity center -extent 355x200 PROOF.png`. Replace both dimensions with `250x100` for the practice crop.
