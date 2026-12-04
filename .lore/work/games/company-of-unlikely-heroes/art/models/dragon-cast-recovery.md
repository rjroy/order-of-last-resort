---
title: Dragon cast source recovery
date: 2026-12-04
status: completed
tags: [dragon-cast, art, provenance, recovery]
---

# Dragon cast source recovery

This index connects the original concepts, editable pre-animation models and
the existing accepted motion masters. Recovery does not approve any new
artifact. The installed atlas recipes and their verification commands are in
the [cast guide](../../../../../../games/company-of-unlikely-heroes/tools/cast/README.md#the-dragon-who-retired).

| Actor | Concept and provenance | Pre-animation source | Accepted motion master |
|---|---|---|---|
| Retired Dragon | [image](../concepts/retired-dragon/dragon_retiree.png), [record](../concepts/retired-dragon/dragon_retiree.json), [prompt](../concepts/retired-dragon/dragon_retiree.prompt.txt) | [model](retired-dragon/retired-dragon.blend), `f581b3de8157338927b30cf61f4d39a8b8ad3e9e60342101c0cfef334670f039` | [motion](retired-dragon/retired-dragon-motion.blend) |
| Slayer | [image](../concepts/dragon-slayer/dragon_slayer.png), [record](../concepts/dragon-slayer/dragon_slayer.json), [prompt](../concepts/dragon-slayer/dragon_slayer.prompt.txt) | [refined model](dragon-slayer/slayer.blend), `f23bc0b787ee5b15dea88bd792edfb1cf17d0b2b7a2bbdffa6566579286af4ba` | [motion](dragon-slayer/slayer-animation.blend) |
| Valley Raider | [image](../concepts/valley-raider/dragon_valley_raider.png), [record](../concepts/valley-raider/dragon_valley_raider.json), [prompt](../concepts/valley-raider/dragon_valley_raider.prompt.txt) | [refined model](valley-raider/valley-raider.blend), `eaeeb3c5fbe70682416bedc5553fa76a76a497ccc65fe7fd86ee18319a549970` | [motion](valley-raider/valley-raider-animation.blend) |
| Mountain Vent Creature | [image](../concepts/mountain-vent-creature/mountain_vent_creature.png), [record](../concepts/mountain-vent-creature/concept.json), [prompt](../concepts/mountain-vent-creature/prompt.txt) | [model candidate](mountain-vent-creature/mountain_vent_creature_candidate.blend), `c5fb3241d1d7c4ea3e833e352c49895a322ffcdd555f7c32f7ddebae82ea6c92` | [motion](mountain-vent-creature/mountain-vent-creature-motion.blend) |

The model review records called the pre-animation files candidates; the later
motion records call the exact four sources approved for animation. The concept
records for the first three initially say candidate, while later model records
say released for modeling and the vent concept record describes the three as
accepted. These statements describe different points in the process; no
separate exact-image approval record for the first three was recovered here.
The vent concept record quotes approval for modeling. The existing motion
masters are accepted as documented in the cast guide, not by this recovery.

The [three-cast review](../concepts/retired-dragon/three-cast-review.historical.md),
[vent review](../concepts/mountain-vent-creature/review.historical.md), and
each actor's `model-review.historical.md` and `motion-review.historical.md`
are byte-preserved historical records. Their relative links, scratch paths,
screenshots and commands refer to the old package and may no longer work.
Likewise, paths inside the unmodified JSON are historical identifiers, not
durable dependencies. The exact generation inputs are:

- Retired Dragon: [original A Modest Retirement painting](../concepts/retired-dragon/references/modest_retirement.png)
  and the tracked [One Last Flight painting](../../../../../../games/company-of-unlikely-heroes/assets-source/guild-book/destinations/native/one_last_flight.png).
  The tracked same-name A Modest Retirement native differs from the original
  input, so the recovered copy is the source to use.
- Slayer: the tracked [Unreasonable Eviction painting](../../../../../../games/company-of-unlikely-heroes/assets-source/guild-book/destinations/native/unreasonable_eviction.png)
  and [Rival Knight crop](../concepts/retired-dragon/references/rival-knight-first-frame.png).
- Valley Raider: [Wagon Raider](../concepts/retired-dragon/references/wagon-raider-first-frame.png)
  and [Goblin](../concepts/retired-dragon/references/goblin-first-frame.png) crops.
- Vent Creature: the tracked [Empty Mountain ground](../../../../../../games/company-of-unlikely-heroes/assets/boards/dragon_empty_mountain_board.png),
  [One Last Flight paired-ground proof](../concepts/mountain-vent-creature/references/one_last_flight-paired-ground.png)
  and [three-cast review sheet](../concepts/mountain-vent-creature/references/dragon-cast-concepts.png).

The proof and sheet are retained because they were exact generation inputs,
not as substitutes for the four original concepts. Their hashes and the
tracked references' hashes match the respective provenance records.

The motion records identify the selected exact model hashes as their inputs.
Earlier blockouts and vent refinements were not selected: the refined humanoid
models and the vent candidate are the inputs to the motion lineage. Their
pose-study keys are not full motion clips. The retired dragon model build and
vent model build are archived under their `authoring/` directories. The
humanoid model build scripts were recorded under
`/tmp/opencode/olr-humanoids.AoQtEJ`, which was unavailable on recovery; the
saved editable models remain usable. No build recipe was reconstructed.

## Historical motion authoring

The archived scripts retain their original bytes. Their review scripts may
expect original filenames, scratch layout, render inputs or tools and are not
standalone production pipelines. The humanoid motion authoring script is shared
by both actors. With Blender 5.2.2, these original authoring invocations can
write new derivatives to a fresh scratch directory. They do not replace the
accepted masters; a regenerated `.blend` need not be byte-identical.

```sh
art="$PWD/.lore/work/games/company-of-unlikely-heroes/art"
out=$(mktemp -d /tmp/opencode/dragon-cast-authoring.XXXXXX)
blender -b "$art/models/retired-dragon/retired-dragon.blend" -t 3 --python-exit-code 1 -P "$art/models/retired-dragon/authoring/motion-animate.py" -- "$out/dragon.blend"
for role in slayer valley-raider; do
  case "$role" in slayer) base="$art/models/dragon-slayer/slayer.blend";; *) base="$art/models/valley-raider/valley-raider.blend";; esac
  blender -b "$base" -t 4 --python-exit-code 1 -P "$art/models/dragon-slayer/authoring/motion-animate.py" -- "$out/$role.blend"
done
blender -b "$art/models/mountain-vent-creature/mountain_vent_creature_candidate.blend" -t 5 --python-exit-code 7 -P "$art/models/mountain-vent-creature/authoring/motion-motion.py" -- "$out/vent.blend"
```

Independent verification ran all four adapted invocations successfully to
produce new derivatives. It did not establish atlas or binary equivalence with
the accepted masters. In particular the archived vent
review script imports `motion.py` by its original name, so it needs an
appropriately named scratch copy of `motion-motion.py`; do not run it as if the
renamed archive were the original package.
