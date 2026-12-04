# Valley Raider | editable Blender model candidate

[Pose sheet](refined/pose-sheet.png) · [Tactical-size strip](refined/tactical-strip.png) · [Editable Blender file](refined/valley-raider.blend)

Built for the opening and reinforcement in *A Modest Retirement*. Direction: the [exact released concept](../../dragon-cast-concepts/review.WGPg48/native/dragon_valley_raider.png), SHA-256 `aca7b1762645c1687d84e126b428329a2ac089a771779d963bdefad323a36532`, and the accompanying review notes. The saved file is a candidate for visual review, not an accepted cast master. The earlier blockout `valley-raider.blend` at this directory's top level is preserved; use `refined/valley-raider.blend` for review. The refined file lifts the near straw brim to reveal the face and turns the small curved hook outside the torso.

## Model and pose controls

Blender 5.2.2 LTS, metres, +Z up and −Y forward. Ready bounds including equipment are 1.119 × 0.730 × 2.008 m. The self-contained rig has 17 bones, 135 closed mesh parts and 8,788 base faces. Arms, trousers and garment layers have blended weights; the orchard hook is rigidly attached to its own bone. No one else's meshes were linked or reused; the hash-matched accepted Opposing Shepherd was a scale and working-clothes precedent, not a source model.

Select `Valley Raider_Rig` and enter Pose Mode with overlays on. Frame 1 is Ready; frame 17 is the short orchard-hook cut. The keys deliberately hold; this is **not** a motion take. The hook sits in the right hand at these checkpoints, but moving the `tool` bone in a new pose requires repositioning the grip. The left hand is open. Use the Armature's rest position to inspect the neutral body.

The straw brim, diagonal indigo cloth and narrower body separate the Raider from the Slayer. The steel curve reads in the isolated small proof, particularly in Ready. It is a minor silhouette mark, not a guaranteed read on a textured board. The sleeves and neck still have fairly simple shape transitions, and the brim still shadows the eyes from high tactical view. The full model has neither cloth simulation nor proof of collision-free motion. No Godot contrast, occupancy, or animation test was run.

## Verification record

Saved source SHA-256: `eaeeb3c5fbe70682416bedc5553fa76a76a497ccc65fe7fd86ee18319a549970`. The build, read-only Blender reopen/render and ImageMagick sheet each exited 0. Source digest was unchanged across rendering; raw stills and composed sheets decoded and were visually inspected. Reopen measured the grip center error below 0.001 mm and the planted soles about 3 mm above ground, checked framing and joint endpoints, and asserted closed base meshes, normalized weights and rigid attachment transforms.

Commands from the repository root, using a fresh render directory to avoid overwriting the reviewed sheets:

```bash
p=/tmp/opencode/olr-humanoids.AoQtEJ
d="$PWD/.lore/local/dragon-cast-models/valley-raider/refined"
e=$(mktemp -d "$d/review-repro.XXXXXX")
sha256sum "$d/valley-raider.blend" > "$e/source.sha256"
timeout 180 blender -b -t 5 "$d/valley-raider.blend" --python-exit-code 1 -P "$p/review.py" -- "$e"
MAGICK_THREAD_LIMIT=2 bash "$p/sheet.sh" "$e" valley-raider
sha256sum -c "$e/source.sha256"
```

The actual build command was `timeout 90 blender -b -t 4 --python-exit-code 1 -P "$p/build.py" -- valley-raider "$d/valley-raider.blend" "$PWD/.lore/local/dragon-cast-concepts/review.WGPg48/native/dragon_valley_raider.png"`. Construction and checking scripts are in temporary scratch, not required by the saved blend. Actual logs in that directory: `valley-raider-refined-build.log`, `valley-raider-refined-review.log`, `valley-raider-refined-sheet.log`; the digest record is `valley-raider-refined.sha256`. Cycles CPU, 16 samples, transparent 420 px square stills, stock cast orthographic angle and 2.70 m framing. The third panel is the reverse of Ready.
