# The Dragon Who Retired: cast concept review

[See the three concepts together](proofs/dragon-cast-concepts.png). The full PNGs below are the exact versions for review. These are concepts for `olr-7kj`, not models, animations, sprite sheets, or assets in the running game.

| Concept | Where the design appears | Visual review |
|---|---|---|
| [Retired Dragon](native/dragon_retiree.png) | *A Modest Retirement* at B3 and along the route to the roost; the same dragon returns to descend in *One Last Flight*, where he is not a deployed unit. | Pale jaw, swept ivory horns, olive-brown weight and russet wing mantle match the Commission paintings. The smaller view shows the same identity in flight. The grounded figure is much wider than it is tall; preserve the head and folded-wing read without assuming that the painted pose fits one tile. The far-side wing root will need checking before it becomes a model. |
| [Slayer](native/dragon_slayer.png) | *An Unreasonable Eviction*: one shared design for `slayer_north` and `slayer_south`, including their reserve appearances. | A low iron cap, broken rust cloak, round back-shield and square-headed mallet set the faction apart. The broad stance reads as braced more than fast in this still; a later movement test should make the quick approach clear without making the mallet look weightless. The divided skirt borrows a little much from the knight reference. |
| [Valley Raider](native/dragon_valley_raider.png) | *A Modest Retirement*: `retirement_raider` at the opening and the round-five reserve. | The wide straw brim, diagonal indigo mantle and working hook read as local equipment. The lean stance and open face separate him from the Slayer and the stock Goblin. At small size the hat carries most of that distinction; the hook is legible as a projection, not yet as a clearly curved tool. |

The [small silhouette check](proofs/concept-silhouettes-small.png) fits each grounded concept inside 65×54 px on paper, in the same order. The three basic shapes stay distinct at that size. It does not test sprite registration, actual board contrast, occupancy, animation, or selection cues.

## Later motion cues

These are visual requirements to review after concept acceptance, not promises of new rules or animations in this handoff.

| Actor | Readable movement, attack and response | Story cue |
|---|---|---|
| Retired Dragon | One gentle, weighted waypoint step; settle on an occupied or threatened route. A flinch or guarded dip for a hit, a clear non-graphic fall for defeat. **No attack cue.** | A relieved settle at the roost; the same form banks and descends when the finale's landing window opens. No controllable flight is implied. |
| Slayer | Strong purposeful advance that reads through a one- or two-tile move. Compact two-handed wind-up, strike toward the door, then recovery. On a hit, the shoulder and grip recoil; on defeat, the figure drops distinct from the equipment. | Same silhouette on both approaches and both reserve waves; keep focus on pursuit of the shelter, not on guarding a shield. |
| Valley Raider | Ordinary one-tile approach to the dragon, narrower step and compact close hook strike. Separate hit recoil from the wind-up; a clear non-graphic defeat. | Same silhouette on the early encounter and reserve; it should never read as the civilian being escorted. |

The stock goblins are unchanged, including the Eviction guard, Retirement guard, Empty Mountain vent creature and Last Flight arrivals. No new vent creature was authorized. The cave door is a separate objective prop under `olr-sty`, not a cast character. The [authored chapter file](../../../../games/company-of-unlikely-heroes/content/expedition/stories.json) and the [game cast direction](../../../work/games/company-of-unlikely-heroes/art/non-hero-cast.md) are the references for scope.

## Provenance

The user authorized one native concept attempt per new cast role. All three were generated in parallel with Codex CLI 0.172.0, native OpenAI `image_gen`, and the same-project ChatGPT subscription. All exited 0 with actual paths; no retries or fallback. The image model was not exposed. Approved Commission originals were referenced for dragon and Slayer continuity; first-frame excerpts from existing humanoid and goblin sheets were used for proportion or contrast. No standalone story paintings were used as references.

The three full PNGs are byte-identical copies of their staged native outputs. All decoded and were inspected at full size and together. The [provenance folder](provenance/) holds the prompts and records of exact native paths, threads, reference fingerprints, crop recipes, dimensions and checksums. The contact sheet was reproduced byte-for-byte using ImageMagick. From the repository root, choose a fresh output file:

```sh
p=.lore/local/dragon-cast-concepts/review.WGPg48
out=$(mktemp -d /tmp/opencode/olr-cast-proof-repro.XXXXXX)
python3 -B "$p/provenance/package.py" --sheet "$out/dragon-cast-concepts.png"
```

Small proof source crops, respectively: `1484x620+14+307`, `904x1450+50+50`, `780x1465+120+28`. Each was scaled to fit `65x54`, padded to `85x72`, and laid out left to right without modifying the originals.

The next decision is exact visual acceptance or revision of the linked concepts. Modeling, motion, sprites, and runtime integration are not part of this batch.
