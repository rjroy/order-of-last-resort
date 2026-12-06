# Learning the Truth: Bailiff cast

`underneath_bailiff` uses the [accepted native master](../../../../../.lore/work/games/company-of-unlikely-heroes/art/models/truth-bailiff/) and a separate [three-action library](../../../../../.lore/work/games/company-of-unlikely-heroes/art/production/truth-bailiff/performances.blend). The [approved concept](../../../../../.lore/work/games/company-of-unlikely-heroes/art/concepts/truth-bailiff/) is the storybook revision, SHA-256 `a2a6729e02211dc2e394c128e4b3d54883b1a253d6d6601d4ea4320ebce6664f`. [Actor recipe](../actors/underneath_bailiff.json) and [supplement](../supplements/underneath_bailiff.json) pin the exact model and action-library digests. The game loads one PNG. No report, weapon, projectile or rules event is baked into it.

| Take | Performance |
|---|---|
| `ready` | Two-second looping aisle check. The first drawing is the accepted wary stance, not neutral T. |
| `advance` | In-place native Escape pace. The board places the actor on its move path. |
| `close_strike` | Native empty-handed contact with a shoulder turn for the cast camera; **source F11, 417 ms**, on the existing `grunt_strike` feedback beat. |
| `hit` | Native Hit: brief recoil and recovery. |
| `defeat` | Loses his footing, gathers his knees and falls onto his side. Final F24 stays down through exclusive F28. |

**Bake from repo root** with Blender **5.2.2 LTS** (`d13f752e3b9c`) on PATH, Python 3, ImageMagick 7 and, for proof labels, Fontconfig. Use an empty disk-backed staging location. No compatibility wrapper, `.godot`, generated captures or external libraries are recipe inputs.

```bash
set -eu
tools=games/company-of-unlikely-heroes/tools/cast
mkdir -p .lore/local/cast-bake
stage=$(mktemp -d "$PWD/.lore/local/cast-bake/bailiff.XXXXXXXX")
mkdir "$stage/tmp"
export TMPDIR="$stage/tmp" MAGICK_TEMPORARY_PATH="$stage/tmp" MAGICK_THREAD_LIMIT=1
for pass in first repeat; do
  timeout 360 python3 -B "$tools/bake_subset.py" "$stage/$pass" underneath_bailiff --threads 6
  python3 -B "$tools/verify_cast.py" --assets "$stage/$pass" underneath_bailiff
done
for file in underneath_bailiff.png manifest.json; do cmp "$stage/first/$file" "$stage/repeat/$file"; done
python3 -B "$tools/truth_bailiff/proof.py" "$stage/first" "$stage/board.png" --frame-pins "$stage/frames.json"
cmp "$stage/frames.json" "$tools/truth_bailiff/frame-pins.json"
```

The partial manifest describes this actor only. Publish the PNG and merge just `.actors.underneath_bailiff` into the shared manifest. The proof reconstructs every cropped drawing about its clip-local ground anchor at 0.375 display size. It does not replace review in native Godot.

**Authoring and validation.** The cast renderer is unchanged: 320² capture, `[160,248]` ground origin, stock orthographic orientation, 104.918 px/m and the existing ink/contour treatment. No scaling or yaw override. The 5.3.0-authored master was opened read-only with the pinned 5.2.2 renderer. Blender warns when reading a newer file; all 129 evaluated mesh coordinate arrays for all 73 integer source frames matched the 5.3.0 reference byte-for-byte. Both had 20 bones, 21 materials and the six expected takes and lengths. The stock Ready proof had zero decoded pixel difference. The immutable source hash stayed intact. Python 3.14.10 and ImageMagick 7.1.2-36 were used for this bake.

`build_actions.py` writes only three new Actions to a fresh path, never a copy of the master or geometry. The idle rotates the head away from and back to Ready. The contact uses the 21 frames of the native reach, adding a chest turn so that the palm clears the torso in projection. Its F11 impact and planted feet do not change. The side fall rotates around the pelvis, gathers the legs and fits the deformed character to its 1.125 mm ground baseline on each source frame. Validation sampled every integer frame of all three additional takes (97 samples), checking hands/cuffs and keys against the main cloth layers and coat, sleeves against the mantle/yoke, keys against hands, and floor error below 0.02 mm. No physical simulation or general guarantee about arbitrary poses. To re-author into a fresh scratch file, run `timeout 120 blender -b -t 6 --python-exit-code 1 -P "$PWD/$tools/truth_bailiff/build_actions.py" -- "$stage/new-performances.blend"`. Blender container bytes may differ; the committed action library is the exact reproducible bake input.

**Verified output:** `underneath_bailiff.png`, 784 × 1492, 383,942 bytes, SHA-256 `2ecc9b4d5087087bdd5901b5cb81d2260d0d4d70356602ab0d828d86c3e27fe9`. Two independent official bakes and both verifiers passed; the PNG and partial manifest were byte-identical. Single-role `manifest.json`: `2dde93eb417eae3b937568d60ca2c70bc0e6dcdfa38cd3e0c0ff625e137b53a1`. The 37 frame pins are decoded 8-bit RGBA on transparent registered 320² canvases, before display scaling. Durations in milliseconds: Ready 2000; advance 1042; close strike 875; hit 542; defeat 1125. The action turn exposes the empty palm at contact; the final defeat drawing is held for 167 ms. At board size the dark red shoulder wrap remains visible, while individual keys and the sideways gaze are close-view details.
