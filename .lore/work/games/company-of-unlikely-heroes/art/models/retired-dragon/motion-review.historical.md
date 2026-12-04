# Retired Dragon | motion candidate

[Watch the six clips together](proofs/playback.html) · [See the motion strip](proofs/motion-strip.jpg) · [Compare contact with wing silhouette](board-check.png). The GIFs include playback; the strip is a pose index, not the motion proof. **Candidate for visual review, not runtime animation or a rules change.**

## Performance

Select the `Retired Dragon | FK` armature and choose an action in the Action Editor. The file opens on Walk. Actions use 24 fps. Action names start with `Retired Dragon | `. The original `Study only | ground / spread` pose pair remains available. For loops, the last frame duplicates the first; exclude it when repeating. Each GIF samples every third native frame. The one-shots have a half-second replay hold for review, not an extra authored beat.

| Action | Native frames | Choreography |
|---|---:|---|
| [Ready](proofs/Ready.gif) | 1–73, loop | The chin lifts with the breath. Chest and tail answer gently without moving the feet. F1 is a quiet hold or route pause. |
| [Walk](proofs/Walk.gif) | 1–49, loop | Four-beat creeping gait, long support and a short lifted swing on each foot. Weight shifts across the supporting feet. No armature-object travel. |
| [Hit](proofs/Hit.gif) | 1–31 | A short guarded dip at F8, a slower release. Returns to the exact Ready F1 shape. No counterstrike. |
| [Defeat](proofs/Defeat.gif) | 1–49 | Knees yield, the far side takes weight, the short final hold leaves the dragon on its side. Non-graphic. |
| [Roost](proofs/Roost.gif) | 1–65 | A little anticipatory lift, then a long exhale as the shoulders and jowls sink toward the feet. F65 is the relieved, upright rest, not defeat. |
| [Descent](proofs/Descent.gif) | 1–81 | Broad bank, counter-flare, feet lower and take weight, then the wings wrap the back. The local trajectory ends on the exact Ready F1 pose. Story motion only. |

**Anchoring:** model forward is −Y, up +Z. The rig object's origin stays on the ground beneath the trunk for every clip. The body bone carries small local shifts. Descent starts with body offset (−0.38, +0.50, +1.45) m and finishes at zero; this is a short local arrival, not a waypoint path or a request to offset the ground anchor. At F56 all four feet enter a 4.7 cm visual contact band; F57 takes weight; F81 has the mantle folded. Ready F1, Hit F31, Descent F81 share the same evaluated drawing. Roost F65 has the same registration but a different posture. Walk F1/F49 are identical to one another, not to Ready; crossfade or choose a transition rather than assuming a zero-pop Ready splice.

**Walk speed:** each stance travels 0.275 m backward over 74% of a two-second cycle. A matching ~0.186 m/s forward translation would cancel that motion; none is baked into the actor. At that diagnostic speed, maximum residual drift of one tracked toe per leg was 2.7–5.9 mm during the stance runs. Actual game timing and downhill contact are untested. Flat-ground feet cannot establish a terrain or collision contract. There are no grips or props on this rig.

## Space on the board

The upper images on the contact comparison use the cast camera (1.150829196, 0, −0.435386419 radians) and the unmodified 104.918 capture px/m × 0.375 display scale. The lower images show only limb vertices near the ground in plan view, at the same px/m. Aerial wings can cover a large image while no foot touches the board. Even after touchdown the wings remain open for several frames. These are neither occupied cells nor targeting masks. The animation does not change the dragon's size or define a game footprint.

| Action | Maximum frame (px) | Fixed-origin union (px) | Greatest vertex motion from F1 (m) |
|---|---:|---:|---:|
| Ready | 106 × 91 | 106 × 91 | 0.133 |
| Walk | 107 × 91 | 110 × 92 | 0.307 |
| Hit | 109 × 90 | 110 × 90 | 0.619 |
| Defeat | 131 × 99 | 132 × 99 | 1.595 |
| Roost | 107 × 90 | 108 × 93 | 0.829 |
| Descent | 230 × 129 | 247 × 189 | 3.957 |

`Maximum frame` is the widest and tallest evaluated model projection in each action (these extrema can occur on different frames). `Fixed-origin union` includes all frames at the same origin. These values exclude antialiasing, ink and atlas padding. Near-ground limbs in Ready span about 1.48 × 2.08 m in local XY; moving feet sweep out a larger area. The full body is nearly 5 m long. Use the intended obstruction and movement rules to choose cells, not a rounded-up wing span.

## Source and checks

Native source: [retired-dragon-motion.blend](retired-dragon-motion.blend), derived directly from the [approved rig](../../dragon-cast-models/retired-dragon/retired-dragon.blend) with the [approved motion direction](../../dragon-cast-concepts/review.WGPg48/README.md). SHA-256: source `f581b3de8157338927b30cf61f4d39a8b8ad3e9e60342101c0cfef334670f039`, animation candidate `40c5c35eb9a6ab161a9b6d06d41ea6479c22c16573d1ac41c7ead31a5b403988`. Both hashes remained unchanged on reopen and rendering. Eight bound meshes, 41 bones; rest vertex coordinates, polygon indices, weights, memberships, shape-key coordinates, bone rest matrices, material colors and shader graph connection fingerprint match the source. All editable action keys drive the original skeleton, not duplicate characters. The membrane tension drivers still run during the flight fold. No exporter or external generator was used.

The two loops close on the exact evaluated mesh; all six clips move actual vertices. Every native frame was evaluated. Walk had three to four feet near the floor in all 49 frames. Hit returns to neutral; Defeat and Roost retain their different end poses. Full measurements are in [measurements.json](measurements.json) and [ground.csv](ground.csv). Scene timeline is set to Walk's 1–49 loop; when previewing a longer action, set the playback end to its last frame. The file contains the original source study as well as six new named actions.

**Inspection and refinement:** initial ground checks found the tail crossing the plane on the dip, and an airborne tuck intruding below ground during the descent. The corrected tail lifts as the torso lowers; the descent takes weight before the wings finish folding. The fall's far limbs and wing now compress into the landing side rather than propping up the torso on the sail. Final motion proofs use an in-memory review floor for shadow and a fixed camera per clip, checked against the entire evaluated silhouette, not a per-frame auto fit. The walk is intentionally short-strided; the distant feet and folded far wing overlap from some views. The bank and flare remain broader and easier to read than the soft breathing motion. This is a flat-ground FK performance, not terrain IK, gameplay pathfinding, a flying-unit mechanic or actual Godot playback. Presentation GIFs use low-sample renders and a limited palette. The actual Blender material and rig are unchanged.

**Reproduce from repository root.** Blender 5.2.2 LTS, CPU Cycles, ImageMagick, Python and Fontconfig. Output paths must be fresh. The authoring script refuses a different source hash. The two inspections do not save a `.blend`. Final build, native frame checks, contact inspection, both identity checks, montage, and playback packaging returned 0; logs are included. An initial authoring run returned 1 on a shadowed action variable and did not save a model. Its corrected rerun succeeded before the floor/pose refinement.

```sh
set -eu
r="$PWD/.lore/local/dragon-cast-animation/retired-dragon"
s="$PWD/.lore/local/dragon-cast-models/retired-dragon/retired-dragon.blend"
m="$r/retired-dragon-motion.blend"
d=$(mktemp -d /tmp/opencode/elder-motion-check.XXXXXX)
sha256sum "$s" "$m" > "$d/before.sha"
timeout 160 blender -b "$s" -t 3 --python-exit-code 1 -P "$r/animate.py" -- "$d/rebuilt.blend"
mkdir "$d/motion" "$d/board"
timeout 300 blender -b "$m" -t 5 --python-exit-code 1 -P "$r/inspect.py" -- "$d/motion"
python "$r/package.py" "$d/motion" "$d/proofs"
timeout 95 blender -b "$m" -t 3 --python-exit-code 1 -P "$r/boardcheck.py" -- "$d/board"
python "$r/boardproof.py" "$d/board" "$d/board-check.png"
for b in "$s" "$m"; do timeout 100 blender -b "$b" -t 3 --python-exit-code 1 -P "$r/identity.py"; done
sha256sum -c "$d/before.sha"
```
