# Mountain Vent Creature: motion candidate

[Six motion beats](proofs/motion-beats.png) · [Scramble versus strike at stock display scale](proofs/scramble-vs-strike-board-size.png) · [Editable Blender file](mountain_vent_creature_motion_candidate.blend)

The user authorized the animation pass. This derivative uses the [exact approved model](../../dragon-cast-models/vent-creature/mountain_vent_creature_candidate.blend) without changing its geometry or weights. The dragon's footprint is separate work; these movements assume no new creature ability, layout or rule.

| Action | Native range at 24 fps | Preview and motion |
|---|---|---|
| `Vent Creature \| Ready Idle` | F1–37, 1.50 s loop | [Watch](proofs/ready-idle.gif): watchful brow lift and breath, feet planted. |
| `Vent Creature \| Move` | F1–25, 1.00 s loop | [Watch](proofs/move.gif): anchored low diagonal scramble; it makes no world-space progress. |
| `Vent Creature \| Emergence` | F1–27, one shot | [Watch](proofs/emergence.gif): starts low and back with the shovel paws pulled in, then climbs into Ready. Prepared for a vent-edge entrance but no camera, effect, position or terrain transition is bound. |
| `Vent Creature \| Paw Strike` | F1–25, one shot | [Watch](proofs/paw-strike.gif): settles back at F8, raises and extends one paw to the F12 contact beat, then returns to Ready. |
| `Vent Creature \| Hit` | F1–17, one shot | [Watch](proofs/hit.gif): short head and shoulder recoil, then settles. |
| `Vent Creature \| Defeat` | F1–35, one shot | [Watch](proofs/defeat.gif): buckles, rolls without gore, and holds the settled F29 silhouette. |

The widened strike has a held wind-up and a single high paw, distinct from the alternation and low roof of the scramble. Those differences still read in the small side-by-side proof. The defeat practice pose spreads the forelimbs away from the turning shell and tips the plates on their existing pivots. Intersection probes still report shoulder and haunch mesh overlaps with plate edges, including in the native Ready geometry; do not treat this as a collision-free bake. Check the roll and foot skate when binding at actual game scale. No enemy, damage, target, steam or floor effect is authored in these actions.

## Verification and reproduction

Source SHA-256: `c5fb3241d1d7c4ea3e833e352c49895a322ffcdd555f7c32f7ddebae82ea6c92`, unchanged across construction and read-only review. Motion candidate SHA-256: `afcae07e88fa182e68fda0ec8826fced4173f960d38f6cc399a9ac791e44dbac`. The source and derivative produced matching rest matrix, geometry, topology, material-slot and weight fingerprints: `19ad952e3b644eea14982896530054ae70346d25c2a3bc9686c84c4a7a559c4d`.

Blender 5.2.2 reopened 20 rig bones and 36 weighted meshes. The [mechanical report](proofs/mechanical-checks.json) records all six action ranges, exact loop closure, zero root drift in XY, integer and half-frame clearance, camera containment, and existing plate/limb overlap probes. The 70 transparent render samples use the saved higher front-three-quarter model-review camera with its existing angle, 104.9 px/m orthographic scale, and a larger vertical canvas than the first test. The small preview resizes to 0.375, over a muted crop of each real terrain plate. These are offline proof frames, not a game capture or sprite sheet. The [GIF frame delays](proofs/review-sampling.json) follow 24-fps sample differences rounded to centiseconds; one-shot proofs add a 450 ms final hold before replay.

The first version exposed a between-key floor dip and is not the selected file. A fixed anatomical elbow pole removed it. The first render setup also caught the highest roll frame near the top of the proof; adding vertical canvas resolved that without changing the native motion or horizontal pixels per metre.

From the repository root, use a fresh output directory:

```sh
p="$PWD/.lore/local/dragon-cast-animation/vent-creature"
s="$PWD/.lore/local/dragon-cast-models/vent-creature/mountain_vent_creature_candidate.blend"
w=$(mktemp -d /tmp/opencode/olr-vent-motion.XXXXXX)
mkdir "$w/frames" "$w/review"
timeout --signal=TERM --kill-after=5s 180s blender --background "$s" \
  --threads 5 --python-exit-code 7 --python "$p/motion.py" -- "$w/vent.blend"
timeout --signal=TERM --kill-after=5s 250s blender --background "$w/vent.blend" \
  --threads 6 --python-exit-code 7 --python "$p/inspect_motion.py" -- "$w/frames" "$s"
python3 -B "$p/package_proofs.py" "$w/frames" "$w/review"
for pair in "source:$s" "derivative:$w/vent.blend"; do
  timeout --signal=TERM --kill-after=5s 25s blender --background "${pair#*:}" \
    --threads 2 --python-exit-code 7 --python "$p/check_bind_state.py" -- "$w/${pair%%:*}.sha"
done
cmp "$w/source.sha" "$w/derivative.sha"
```

The native derivative is pending motion review. No sprites, game integration, stock Goblin changes, or tracked edits.
