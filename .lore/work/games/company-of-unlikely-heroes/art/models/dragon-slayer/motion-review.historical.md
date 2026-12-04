# Slayer animation candidate

[Editable Blender](review/slayer-animation.blend) · [Motion sheet](review/motion-sheet.png)

[Ready](review/ready.gif) · [Move](review/move.gif) · [Mallet strike](review/strike.gif) · [Hit](review/hit.gif) · [Defeat](review/defeat.gif)

This animation-only derivative uses the [approved Slayer model](../../dragon-cast-models/slayer/refined/slayer.blend), SHA-256 `f23bc0b787ee5b15dea88bd792edfb1cf17d0b2b7a2bbdffa6566579286af4ba`. The model and material data are unchanged. Select `Slayer_Rig`, then choose a `Slayer | …` action in the Action Editor. The file opens at Ready. The saved FK keys remain editable; the solve does not rerun while manually posing in Blender, so move both hands with the tool if retiming or redirecting the strike.

| Action | Frames at 24 fps | Acting and edit cues |
|---|---:|---|
| Ready | 1–37 | Planted breath and quick head check. F37 closes onto F1. |
| Move | 1–19 | Two weighted, alternating steps, slightly forward chest and restrained mallet swing. F19 closes onto F1. The fixed root lets a later consumer repeat the cadence over one or two tiles. |
| Strike | 1–34 | F11 load, F15 contact, F18 heavy follow-through, then recover to Ready. Both hands stay on the mallet. |
| Hit | 1–18 | F3 shoulder check and F6 mallet follow, then recover to Ready. No independent attack motion. |
| Defeat | 1–29 | F8 buckle, F19 land on the side, F25 held finish. No graphic effect or equipment release. |

The duplicate closing loop keys are for seamless editing, not extra playback frames. GIF previews omit those keys and add an end pause before repeating each one-shot. Each GIF has a close view and an unscaled 27 px/m tactical inset. The registered camera angle matches the stock cast; these isolated proofs use the model's lighting, not the runtime cast shader or battle board. At that size the mallet and red shoulder carry the heavy attack; hand articulation requires the larger view. The loop has no board translation, so ground-speed matching, overlap and fit in combat are untested.

Earlier passes outside `review/` are diagnostics, not the candidate in this handoff. No atlas, Godot import, footprint or gameplay change is included.

See [verification and reproduction](tools/README.md) and the local `review/verification.txt` for the commands, hashes and checks.
