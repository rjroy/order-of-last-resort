---
title: "The Dragon Who Retired: four terrain paintings"
date: 2026-11-28
status: draft
tags: [destination-missions, environment-art, story-art]
modules: [battle-presentation]
related: [.lore/work/design/destination-story-chains.md]
---

# The Dragon Who Retired: four terrain paintings

Art direction for `olr-ctr`: paint the ground that sits behind the game's existing battle overlay. Give it the care of a painting that can hold your eye, but tell the story through what's happened to the land, not by staging a scene with people or a dragon. The [authored chapters](../../../games/company-of-unlikely-heroes/content/expedition/stories.json) are the story source; the [existing board art manifest](../../../games/company-of-unlikely-heroes/assets/boards/manifest.json) identifies the reference type. These are not new Commission paintings or standalone story scenes.

Use a 3:2 opaque landscape, steep downward view with the same shallow oblique angle as the existing terrain. Continuous natural ground fills the picture; no horizon or separate painted arena. Keep the full 7×5 play area clearly walkable at the opening. Deep shadows, water, chunky vegetation, holes and raised obstacles do not belong in it. No baked grid, UI, labels, objective props or markers. The terrain, grid and marker art are separate layers. Marker art remains with `olr-sty`.

| Chapter | What the ground should tell us | Mechanical boundaries, not art instructions |
|---|---|---|
| **An Unreasonable Eviction** | A warm spill at the edge of a well-worn doorstep meets fresh siege scrapes from the other direction. A pale mineral seam and the sheen of ground swept for years tie the two together. | The door is separate at A3. Both entry corners remain usable. |
| **A Modest Retirement** | Packed earth crosses a worked orchard. Plant litter, soil washed by old irrigation, and a dry passage suggest how the farmers and the dragon depend on the same land. | The escort spine B3–F3 is dry. C2/C4 start passable; the existing channel changes remain separate. |
| **The Empty Mountain** | Return to the pale seam and polish of the first doorstep, now cold and dust-covered. Fresh powder and shallow stress checks suggest pressure below, not a break you could fall into. | The bell at F3 and emergence at G1 remain separate; no art establishes a special quiet tile or a hazard. |
| **One Last Flight** | Deposits fan in one direction across solid summit stone, toward clearer light. A trace of vapor at the far edge can suggest release without veiling the ground. | The existing plates at C2/D3/C4 and four corner entries are separate; no painted vents or holes. |

For review, compare the unaltered paintings with the existing terrain type, then use a separate offline crop and overlay to check all 35 cells. Mark the overlay as approximate. A proof is not a runtime capture or approval to edit the game.

## Integration decision

The user directed integration of the four reviewed terrain paintings and their
matching surrounds, including the wider-join Flight refinement. The terrain
originals are the runtime board PNGs; the surround originals, generation
records and reproducible derivatives are documented in the
[dragon board package](../../../games/company-of-unlikely-heroes/assets-source/dragon-boards/README.md).
The existing grid and dynamic objective layers remain separate. Integration does
not establish human acceptance of the in-game appearance.
