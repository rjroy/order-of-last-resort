# Learning the Truth: approved Bailiff model

Ronald accepted the exact reviewed model and authorized integration and a commit on 2026-12-05: “works... go ahead and integrate then committ”. This accepts the editable model, not the future sprite sheet or in-game appearance.

[truth-bailiff.blend](truth-bailiff.blend) is the approved 831,346-byte native source, copied byte for byte from the reviewed file. SHA-256: `728e2dfced56b79ac35f41e84b475d96bdd1b127af0542e197fce2d035470acf`. Run `sha256sum -c SHA256SUMS` in this directory to verify it without opening Blender.

The model follows the [approved storybook concept](../../concepts/truth-bailiff/README.md). It is original mesh work; the Noble and guards supplied rig and display conventions, not costume or mesh parts. The Bailiff wears an oxblood civic mantle with a plain clasp and office keys, not the Noble's livery. No weapon, report mesh or carry attachment is in the model.

## Native handoff

`Bailiff_Rig` is a self-contained, 20-bone armature with ground root, metre scale, `+Z` up, `−Y` forward, anatomical left at `+X`, and `Bailiff | Ready` saved at frame 1. The 24 fps diagnostic takes are `Neutral T` (true bind), `Ready`, `Escape` (in place, frames 1–25), `Close contact` (empty left hand at frame 11 of 21), `Hit` (1–13), and `Stumble` (1–12). Stumble is a loss of balance, not a floor-settled defeat. `mantle.L/R`, hands, wrists and keys are independently editable. The model does not use cloth simulation.

Built and independently reopened in Blender 5.3.0 (`02f0899d78e3`). The local final `build.py` created the native source; the read-only `inspect.py` produced studio and stock camera proofs using the project's `bake_actor.setup` for stock framing. Build and inspection exited 0. The matching-hash audit sampled 73 integer frames, found no overlap for the tested garment, hand, key and opposite-sole pairs, and measured the support sole within 1.2 mm of the ground. It does not certify subframes or arbitrary poses.

The reviewed `model-review.jpg`, `board-review.png`, `build.log`, `inspect.log`, and `audit.json` remain under `.lore/local/underneath-rising-art/truth-bailiff-model/`. The inspection log records the saved source hash unchanged after rendering. These files and local authoring scripts are evidence, not dependencies for opening or baking the master. This archival pass did not relaunch Blender or claim byte-identical procedural regeneration.
