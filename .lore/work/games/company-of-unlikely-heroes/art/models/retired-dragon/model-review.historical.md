# Retired Dragon | editable model candidate

[Review the saved model in both poses](review.png) · [Open the Blender source](retired-dragon.blend). The user released modeling from [this exact painting](../../dragon-cast-concepts/review.WGPg48/native/dragon_retiree.png) (`f2e57eb7c095d10dacf58276dc4610a6204ef93f1807b83c37cdedbb2b9bd5df`). The concept contains both depictions. Model acceptance is pending. No external assets, downloads, runtime edits, export or atlas.

**Using the source:** select `Retired Dragon | FK` in the Outliner and enter Pose Mode. Toggle overlays to see bones. Frame 1 is the folded ground study; frame 25 spreads both wings and tucks the feet. Keys hold between the two studies. Playable actions, walk, settle, flight timing and root motion are not authored. Each wing has a shoulder, forearm and five rays. The inner web stays attached to the flank. An editable shape key driven by each shoulder's quaternion supplies web tension at full spread. The compact foot chains, neck and seven tail joints are FK, not IK. The chest carries the body root. Mesh/material assemblies are editable, not a welded print mesh.

**Observed:** the ground view keeps the low neck, paired ivory horns and reddish folded mantle over the hip. Flight exposes the same curled tail and dorsal keel. The initial inspection showed narrow paddle-like wings and feet hanging vertically. The revision broadened the skin between wrist and hip, added spread correctives, tucked the limbs and broke up smooth skin with scale pigmentation. The ground expression is sharper, the jaw narrower and the sails more orderly than the concept. The cast angle shortens the snout and hides the far shoulder behind the near horn. Flight from that angle reads mainly through span, not ragged edges. Materials are Blender study materials, not the cast ink pass. Separate intersecting limb/shoulder islands, single-surface double-sided sails, and small faceted scutes are deliberate. Intermediate flaps, wrist twists, shoulder extremes and foot contacts in motion have not been validated; two pose checks do not establish animation readiness.

**Scale:** cast axes +Z up, −Y forward; origin at ground beneath trunk. Metres are authoring scale only. Evaluated XYZ extents: ground 1.592 × 4.943 × 1.968 m, flight 6.040 × 4.847 × 1.943 m. Flight is a local pose and has no airborne world offset. The two lower figures use the orthographic rotation and pixel density in `games/company-of-unlikely-heroes/tools/cast/bake_actor.py`, 104.918 capture px/m and 0.375 display scale. Enlarged canvases prevent clipping; previews center each silhouette and do not claim runtime registration. Trimmed display crops: ground 108×92 px and spread 234×74 px. No tile fit, selection, combat or world-scale decision implied.

**Verification:** Blender 5.2.2 LTS, local CPU Cycles, eight samples, transparent background, three area lights, ambient fill. The exact `.blend` reopened, all eight meshes validated, all weights normalized, all meshes bound to the same 41-bone rig. 9,324 mesh polygons, 12 named material swatches. No external images or libraries. In-memory perturbations of one foreleg, tail, nape and far ray moved actual vertices by 0.349, 0.252, 0.389 and 0.660 m respectively. Both corrective drivers evaluated 0 then 1. Four inspection PNGs were rendered from the reopened file and decoded. Source SHA-256 before/after: `f581b3de8157338927b30cf61f4d39a8b8ad3e9e60342101c0cfef334670f039`. [Inspection log](inspection.log), [articulation log](articulation.log).

From the repository root, these commands repeat the completed checks in a fresh location. Build, checks, regeneration and four decoded image comparisons returned 0; the regenerated model gave zero differing pixels in all four views. Binary `.blend` identity on rebuild is not required. A first sheet script lacked Pillow and then a named font; the packaged script uses installed ImageMagick and resolves the actual font path with Fontconfig. It returned 0.

```sh
set -e
r="$PWD/.lore/local/dragon-cast-models/retired-dragon"
d=$(mktemp -d /tmp/opencode/elder-check.XXXXXX)
sha256sum "$r/retired-dragon.blend" > "$d/source.sha"
mkdir "$d/render" "$d/regen-render"
timeout 180 blender -b "$r/retired-dragon.blend" -t 5 --python-exit-code 1 -P "$r/check.py" -- "$d/render"
timeout 90 blender -b "$r/retired-dragon.blend" -t 3 --python-exit-code 1 -P "$r/articulation.py"
sha256sum -c "$d/source.sha"
bash "$r/proof.sh" "$d/render" "$d/review.png"
timeout 120 blender -b -t 4 --python-exit-code 1 -P "$r/build.py" -- "$d/regenerated.blend"
timeout 180 blender -b "$d/regenerated.blend" -t 5 --python-exit-code 1 -P "$r/check.py" -- "$d/regen-render"
for pose in ground flight ground-cast flight-cast; do
  magick compare -metric AE "$r/proofs/$pose.png" "$d/regen-render/$pose.png" null:
done
```
