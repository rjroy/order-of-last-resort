# The Noble and his household: cast recipe

Bake directly from the three checksum-pinned accepted Blender sources under `.lore/work/games/company-of-unlikely-heroes/art/models/noble-retainers/`. Their archive documents concept approval and exact master identities. The three `actors/` recipes, two `supplements/` recipes and one 81 KB actions-only library are inputs to the ordinary full or subset build. No renderer opens an ignored scratch model or saves over the source. No runtime script loads the .blends.

From the repository root, use Python 3, Blender 5.2.2 LTS and ImageMagick 7 (`magick`). The optional labeled proof also needs Fontconfig (`fc-match`) and an installed sans font. To choose where the build runs, set `TMPDIR` to an existing writable directory; otherwise Python selects the platform temporary directory. The staging directory is retained for inspection.

```sh
set -e
tools=games/company-of-unlikely-heroes/tools/cast
roles='noble_spear_guard noble_bow_guard underneath_noble'
stage=$(python3 -c 'import os, tempfile; print(tempfile.mkdtemp(prefix="retainers.", dir=os.environ.get("TMPDIR") or None))')
export TMPDIR="$stage" MAGICK_TEMPORARY_PATH="$stage" MAGICK_THREAD_LIMIT=1
python3 -B "$tools/bake_subset.py" "$stage/atlas" $roles --threads 3
python3 -B "$tools/verify_cast.py" --assets "$stage/atlas" $roles
python3 -B "$tools/noble_retainers/proof.py" "$stage/atlas" "$stage/board-size.png"
```

The output contains only three actors. When explicitly publishing, install their three role-named PNGs and merge only those `.actors` entries, not the staging manifest. No entry in `masters.json` is needed. Godot import and native mission review are separate. `proof.py` reconstructs the actual registered drawings at 0.375 display scale and shows actor plus detached arrow at launch; it does not render the model or the game.

- **Spear**: breath, in-place march, close thrust (F10, 375 ms), recoil, fall. Pole stays held; no projectile. Foreshortening makes the diagonal stronger than the tip at board size.
- **Noble**: idle in his composed Ready posture, unarmed walk, retreat, flinch and fall. There is no attack. The new two-second idle turns his head and upper body toward the pursuers without moving his feet or releasing his hands.
- **Bow**: low carry, in-place march, draw/release, recoil, defeat. The source collapse drops the bow. Its maximum extent requires extra transparent space: 384 capture, origin [192,280], same orientation and scale as 320 [160,248]. All bodies have common 104.918 px/m and every take has a fixed cropped anchor.

## Release without changing the approved mesh or skeleton

The five active arrow mesh pieces are independently skinned to one bone. Reserves stay on the quiver; neither the quiver nor the bowstring belongs in the projectile. Release field three can be the usual **object name** (object and descendants, origin at that object's evaluated world location) **or** `{"bone":"arrow","meshes":[...]}` (explicit skinned pieces, origin at that pose bone's evaluated head in world space). This is a choice of one attachment type, not a second optional root competing with the existing one. There is no rigid-group duplicate of the arrow.

Full-sized nocked arrow is visible F13 through F16. The F17 action marker is the first separated pose and starts the one-drawing `arrow_projectile` clip at 667 ms. The stock renderer excludes those five meshes from all subsequent actor drawings. The tip vector `[61.016, 0.778]` is measured between the F17 bone head and the center of the original iron tip's terminal six-vertex ring, in common-camera pixel coordinates (right, down); screen-space authoring scale is identical across the two canvas sizes. Use the emitted per-clip anchor, tip and release offset, not another archer's dimensions or a centered projectile pivot. The native demonstration's outgoing trajectory is not baked into actor frames.

## Supplemental action source

`build_actions.py` reads the SHA-pinned Bow Ready and Noble Ready actions, clones posed channels into new local actions, and adds only a quick bow recoil and a composed Noble watch. It does not edit a native take, introduce kit, or regenerate character meshes. The library under `art/production/noble-retainers/house-performances.blend` contains the two actions, not a second character scene. To re-author in a new location, not over the checked-in library:

```sh
timeout 60 blender -b -t 2 --python-exit-code 1 \
  -P "$PWD/$tools/noble_retainers/build_actions.py" -- "$stage/new-actions.blend"
```

The exact checked-in library hash is pinned in both supplements. A regenerated Blender container may differ in bytes; review any replacement and update both pins together. For the release helper's synthetic bone-vs-subtree/visibility tests run `blender -b -t 2 --python-exit-code 1 -P "$PWD/$tools/test_release_socket_blender.py"`. `verify_cast.py --stock` can also compare a staged stock Archer with every shipped pixel and registered clip unchanged.
