# Mountain vent creature: editable Blender candidate

[Pose sheet](candidate-proofs/vent-creature-pose-sheet.png) · [Blender candidate](mountain_vent_creature_candidate.blend) · [Approved concept](../../dragon-cast-concepts/vent-creature/native/mountain_vent_creature.png)

The user approved the exact concept to start modeling: “vent creature looks better than expectwd ... you can add that to the model queue”. Concept SHA-256: `4c171a421c6472306580a0c3ce013b26a2fb8a55c608f6594758ad170e69a01e`. The [approval and source record](../../dragon-cast-concepts/vent-creature/provenance/concept.json) predates this build. The Blender file is a candidate, not visually accepted or integrated.

The low wedge, three slate shingles, pale paws and watchful eye anchor the likeness. The 20-bone `Vent_Creature_Rig` has separate body, head, tail, four limb chains and shingle pivots. The limb skin uses normalized blend weights at joints; shingle meshes and small features follow their named bones. Meshes, procedural pigment materials, rig and pose keys are editable and contained in the file. Reopened Ready bounds are **1.976 × 1.034 × 0.850 m**, with +X forward and (0,0,0) the ground anchor. The preview stage is in a separate collection.

At frames 1, 18, 35, 53 and 70 the timeline markers show Ready, low scramble, tucked emergence, close paw jab and rolled defeat. These are pose studies, not final clips. For a future sprite pass, retain the broad pale paws and roof shape, test same-cell scale with adjacent actors, separate the jab wind-up from the low scramble, and check plate/foreleg clearance through the whole defeat and turn. There is still a small close overlap on the rolled defeat and the face recedes beneath the plate from behind. Diagnostic [side](candidate-proofs/side.png), [opposite three-quarter](candidate-proofs/rear.png), and [stock camera](candidate-proofs/stock-camera.png) show the choices. The pose sheet uses the stock elevation at the opposite azimuth so the face is inspectable; final bake facing and tile fit are not established.

## Verification

- Blender 5.2.2 LTS build and fresh background reopen exited 0. The final `.blend` SHA-256 is `c5fb3241d1d7c4ea3e833e352c49895a322ffcdd555f7c32f7ddebae82ea6c92`, unchanged by the inspection run.
- Reopen checked the 20 bones, the three plate pivots, 36 bound parts, 7,470 normalized base vertices and positive volume with no nonmanifold edges per base mesh. This does not prove that separate parts never intersect. No external asset links.
- Five distinct pose bounds met framing and ground clearance checks. Eight 800×600 Cycles proofs decoded. I inspected the pose sheet, side view and stock camera, and retained the exact [reopen evidence](candidate-proofs/checks.json).
- A first construction attempt exited 7 before save because a shingle cap lacked a face material index. After correction, the initial and two refined candidates built and reopened. The earlier captures and sources remain untouched; the candidate above corrects the most obvious back-plate occlusion, shoulder clipping and mitten-like color join. The build reports two Blender 6.0 deprecation warnings for node setup, not render errors.

## Reproduction

The construction and read-only inspection scripts take explicit paths. Use a new scratch directory from the repository root. The recipe was run for the exact candidate above; detached Blender files are not assumed to be byte reproducible.

```sh
p="$PWD/.lore/local/dragon-cast-models/vent-creature"
concept="$PWD/.lore/local/dragon-cast-concepts/vent-creature/native/mountain_vent_creature.png"
out=$(mktemp -d /tmp/opencode/olr-vent-review.XXXXXX)
timeout --signal=TERM --kill-after=5s 90s blender --background --factory-startup \
  --threads 6 --python-exit-code 7 --python "$p/build_model.py" -- "$out/vent.blend" "$concept"
timeout --signal=TERM --kill-after=5s 175s blender --background "$out/vent.blend" \
  --threads 6 --python-exit-code 7 --python "$p/inspect_model.py" -- "$out/proofs"
bash "$p/assemble_proof.sh" "$out/proofs" "$out/vent-creature-pose-sheet.png"
```

Proposed visual reuse is the late-chapter opening foes and reserves in *The Empty Mountain* and *One Last Flight*. This package adds no creature to the game, changes no goblins or mission rules, and includes no sprites or production motion.
