# Mountain vent creature: concept for review

[Open the exact concept](native/mountain_vent_creature.png). A low, four-legged animal with pale digging paws and slabs of slate laid across its back like rough shingles. Its pale mineral band catches ordinary light, not magic. The large view shows the creature braced to scramble; the smaller view shows the same animal tucking its limbs beneath its plates to fit a crack.

The [65×54 px silhouette check](proofs/vent-creature-token-size.png) keeps the low roof and pale paws distinct against paper. The eyes and separate plate edges become secondary at that size; the broad mineral band and paws do most of the work. Before production, check that those shapes still hold together against both slate battlefields, and that the fourth foot and plate overlaps read clearly when it takes a step. This proof is not an in-game capture or an animation test.

## Where it belongs

| Chapter | Proposed visual use |
|---|---|
| [The Empty Mountain](../../../../games/company-of-unlikely-heroes/content/missions/story/the_dragon_who_retired/empty_mountain.json) | One species for the creature at D3 and the existing G1 arrivals. |
| [One Last Flight](../../../../games/company-of-unlikely-heroes/content/missions/story/the_dragon_who_retired/one_last_flight.json) | Reuse it for the creatures at F2 and F4 and the alternating corner arrivals. |

The [story copy](../../../../games/company-of-unlikely-heroes/content/expedition/stories.json) establishes that creatures come up through the drains after the old dragon leaves. This concept gives the existing placements a distinct creature, not a new power or a boss. Stock Goblins elsewhere stay unchanged. Existing timing, attacks, objectives and movement are untouched. The creature has not been modeled or bound in the game.

## Provenance and review boundary

The user requested one illustrated concept. One Codex CLI 0.172.0 native OpenAI `image_gen` call used the project's ChatGPT subscription and exited 0. No retries or fallback, no model ID exposed. The exact references were the accepted Empty Mountain ground, the selected Flight surround and ground proof, and the three-cast review sheet. [Prompt](provenance/prompt.txt) · [Native path, thread, source fingerprints and verification](provenance/concept.json).

The delivered 1536×1024, opaque 8-bit sRGB PNG decodes, is byte-identical to the native output, and was inspected at full size. Its SHA-256 is `4c171a421c6472306580a0c3ce013b26a2fb8a55c608f6594758ad170e69a01e`. The user approved this exact image and added it to the modeling queue: “vent creature looks better than expectwd ... you can add that to the model queue”. This releases an editable model candidate, not sprite art, game binding, or model acceptance.

To reproduce the small proof with ImageMagick 7.1.2-34, choose a fresh destination; the patch of paper removes the small secondary pose from the proof only:

```sh
src=.lore/local/dragon-cast-concepts/vent-creature/native/mountain_vent_creature.png
magick "$src" \( "$src" -crop 538x170+0+0 +repage -resize '538x314!' \) \
  -geometry +998+0 -compose Over -composite -crop 1518x803+7+185 +repage \
  -thumbnail '65x54>' -gravity center -background '#ddcbb6' -extent 97x74 \
  -depth 8 -strip -define png:exclude-chunks=date,time new-proof.png
```
