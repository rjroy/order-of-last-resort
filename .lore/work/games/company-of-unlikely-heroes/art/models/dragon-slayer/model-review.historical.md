# Slayer | editable Blender model candidate

[Pose sheet](refined/pose-sheet.png) · [Tactical-size strip](refined/tactical-strip.png) · [Editable Blender file](refined/slayer.blend)

Built for the shared Slayer design in *An Unreasonable Eviction*. Direction: the [exact released concept](../../dragon-cast-concepts/review.WGPg48/native/dragon_slayer.png), SHA-256 `d0ddd7f3770233bd43ad6a5aa63969701015b23fd8134faa730ed39d8f5d878e`, and the accompanying review notes. The saved file is a candidate for visual review, not an accepted cast master. The earlier blockout `slayer.blend` at this directory's top level is preserved; use `refined/slayer.blend` for review. The refined file fixes the hair breaking through the helmet and adds an uneven fall to the rust cloak.

## Model and pose controls

Blender 5.2.2 LTS, metres, +Z up and −Y forward. Ready bounds including equipment are 1.362 × 0.894 × 1.917 m. The self-contained rig has 18 bones, 167 closed mesh parts and 12,500 base faces. Arms, trousers and several cloth layers use blended weights. The mallet and shield are rigid, independently editable bone attachments. No one else's meshes were linked or reused; the hash-matched accepted Bruiser was a scale and posing convention reference.

Select `Slayer_Rig` and enter Pose Mode with overlays on. Frame 1 is Ready; frame 17 is the downward mallet pose. The keys deliberately hold; this is **not** a motion take. The FK checkpoints use solved two-hand contact; re-posing the mallet on its `tool` bone requires moving the hands too. The `shield` bone follows the chest and is independently adjustable. Use the Armature's rest position to inspect the neutral body.

The shield and square head remain legible at about 27 px/m. The two-handed grip and sunk shoulders are clearer in the big views than in the small ones. The fall of the cloak is still stiffer and shorter in silhouette than in the painting; bracer-to-sleeve transitions and facial planes are rough. The strike pose changes shaft angle and plants the leading foot, but it does not establish the wind-up, timing, or playability of a full swing. No Godot contrast, occupancy, or animation test was run.

## Verification record

Saved source SHA-256: `f23bc0b787ee5b15dea88bd792edfb1cf17d0b2b7a2bbdffa6566579286af4ba`. The build, read-only Blender reopen/render and ImageMagick sheet each exited 0. Source digest was unchanged across rendering; raw stills and composed sheets decoded and were visually inspected. Reopen measured both grip center errors below 0.001 mm and the planted soles about 3 mm above ground, checked framing and joint endpoints, and asserted closed base meshes, normalized weights and rigid attachment transforms. It does not assert collision-free retargeting or test motion.

Commands from the repository root, using a fresh render directory to avoid overwriting the reviewed sheets:

```bash
p=/tmp/opencode/olr-humanoids.AoQtEJ
d="$PWD/.lore/local/dragon-cast-models/slayer/refined"
e=$(mktemp -d "$d/review-repro.XXXXXX")
sha256sum "$d/slayer.blend" > "$e/source.sha256"
timeout 180 blender -b -t 5 "$d/slayer.blend" --python-exit-code 1 -P "$p/review.py" -- "$e"
MAGICK_THREAD_LIMIT=2 bash "$p/sheet.sh" "$e" slayer
sha256sum -c "$e/source.sha256"
```

The actual build command was `timeout 90 blender -b -t 4 --python-exit-code 1 -P "$p/build.py" -- slayer "$d/slayer.blend" "$PWD/.lore/local/dragon-cast-concepts/review.WGPg48/native/dragon_slayer.png"`. Construction and checking scripts are in temporary scratch, not required by the saved blend. Actual logs in that directory: `slayer-refined-build.log`, `slayer-refined-review.log`, `slayer-refined-sheet.log`; the digest record is `slayer-refined.sha256`. Cycles CPU, 16 samples, transparent 420 px square stills, stock cast orthographic angle and 2.70 m framing. The third panel is the reverse of Ready.
