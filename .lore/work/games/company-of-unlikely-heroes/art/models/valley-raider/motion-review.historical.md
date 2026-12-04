# Valley Raider animation candidate

[Editable Blender](motion-review/valley-raider-animation.blend) · [Motion sheet](motion-review/motion-sheet.png)

[Ready](motion-review/ready.gif) · [Move](motion-review/move.gif) · [Orchard-hook cut](motion-review/strike.gif) · [Hit](motion-review/hit.gif) · [Defeat](motion-review/defeat.gif)

This animation-only derivative uses the [approved Valley Raider model](../../dragon-cast-models/valley-raider/refined/valley-raider.blend), SHA-256 `eaeeb3c5fbe70682416bedc5553fa76a76a497ccc65fe7fd86ee18319a549970`. The model and material data are unchanged. Select `Valley Raider_Rig`, then choose a `Valley Raider | …` action in the Action Editor. The file opens at Ready. The saved FK keys remain editable; the solve does not rerun in Blender when manually posing. Keep the right hand on the `tool` control when refining the cut.

| Action | Frames at 24 fps | Acting and edit cues |
|---|---:|---|
| Ready | 1–41 | Small cloth, head and weight shift above planted boots. F41 closes onto F1. |
| Move | 1–23 | Narrow two-step approach with a free-arm counter-swing, in place for later board travel. F23 closes onto F1. |
| Strike | 1–24 | F6 draws the hook beside the hip, F9 cuts forward, F11 follows through, and the free elbow counterbalances. Returns to Ready. |
| Hit | 1–18 | F3 shoulder check and F6 equipment settle with an outward free hand. Returns to Ready. |
| Defeat | 1–29 | F8 buckle, F19 side contact, F25 held finish. No graphic effect or equipment release. |

The duplicate closing loop keys are for seamless editing, not extra playback frames. GIF previews omit those keys and add an end pause before repeating each one-shot. Each GIF has a close view and an unscaled 27 px/m tactical inset. The registered camera angle matches the stock cast; these isolated proofs use the model's lighting, not the runtime cast shader or battle board. The bent silhouette and free elbow carry most of the attack read at 27 px/m; the hook's small arc is clearer in the close view. Ground-speed matching, overlap and fit in combat are untested.

Earlier passes outside `motion-review/` are diagnostics, not the candidate in this handoff. No atlas, Godot import, footprint or gameplay change is included.

See [verification and reproduction](../slayer/tools/README.md) and the local `motion-review/verification.txt` for the commands, hashes and checks.
