# Designing story arcs

A story arc is a chain of named jobs. Each destination should be worth taking
on its own, and what happens there should change what the Order is asked to do
next. The roads are how the company reaches the job, not where the player has to
find the missing chapter. This guide builds on the
[guild book flow](../games/company-of-unlikely-heroes/README.md#take-a-commission),
[destination design](designing-destination-missions.md), and
[road design](designing-road-missions.md).
For the realm these jobs take place in, see [Barnaby's worldbuilding notes](barnaby-worldbuilding.md).

## Write the chain before the encounters

Start with a request, the people it affects, and a consequence that makes the
next job necessary. For each chapter, write down what changed since the last
job, what the Order can do about it, and what decision will make that work
interesting on the board. Escalate the stakes or change the kind of decision,
not just the enemy count. The last job should answer the opening question and
leave the player knowing what changed for the people involved.

Put the reason to take the job in the **story listing**, the rules for winning
it in the **battle brief**, and the outcome in the **return note** or an optional
**resolution vignette**. Don't make a skippable vignette the only place the
player learns what to do next. Give the destination a separate
ordinary replay listing that makes sense without the previous chapter or a
promise of another one. Both branches of the last fork must reach the named
destination. Ordinary roads can echo the setting or show local consequences,
but no required clue, character introduction, or plot turn should depend on
which roads the company happens to draw.

**The Dragon Who Retired** starts with a village paying to move a dragon who
is willing to leave. The Order defends his home from slayers, then escorts him
to a new roost. With him gone, the mountain's vents back up. Reaching the
warning bell is the third job; its settled return reveals who used to keep
those vents clear. In the final job the Order holds a landing window so the
dragon can clear them. He gets to retire, and the village takes responsibility
for the mountain. The jobs are linked by consequences, but ask the player to
defend, escort, warn, and hold rather than repeat one objective at higher HP.
See the [original arc design](../.lore/work/design/destination-story-chains.md)
for the chapter briefs and rationale. It also records earlier proposals and
art handoffs; use the [shipped chain data](../games/company-of-unlikely-heroes/content/expedition/stories.json)
and the installed asset packages below for current behavior and assets.

## Fit the arc to the Commission Board

- In the built-in campaign, give the arc a stable ID, an opening threshold
  in **lifetime guild points**, and an ordered list of distinct destination
  IDs. Spending points does not close a lead. The dragon opens at zero points
  and uses three five-mission outings (T3 finales) and one ten-mission outing
  (T6 finale). Those are choices for this arc, not a required length or mix.
- If a story chapter is eligible at board generation, one such chapter
  replaces an ordinary offer of the same length. The board keeps two
  five-mission offers and one ten-mission offer. If several stories are
  eligible, they rotate on renewal;
  reopening the book does not reroll the board. There is no separate chapter
  picker. Each chapter uses the normal recruitment, forks, and finale.
- The next chapter becomes eligible only when its predecessor's destination
  victory is confirmed on return to the guild. Loss, forfeit, ignoring the
  offer, and standalone practice do not advance it. Wounds, standing orders,
  and temporary upgrades carry from the roads into that outing's finale, not
  from battle to battle across separate chapters.
- After the last settled win, the arc stops taking a featured slot. The
  unchecked **Play set** option lets that guild add its destinations to future
  ordinary board draws. It does not change current offers, guarantee replays,
  or restart the story. A replay does not show the story return note.

## Brief the four art layers separately

**Commission painting: sell the job.** Give each chapter a finished dramatic
painting from a traveler's viewpoint. Choose one action that makes the job
matter, then compose around it. *A Modest Retirement* shows the old dragon
taking a careful step as a channel opens behind him; *The Empty Mountain*
connects a figure pulling the warning bell to the village below. Neither is a
terrain diagram or a picture of the ending. Keep the focal action visible
through the real Commission card crops, including short image slots, without
sacrificing the story label, title, length, or listing. See the
[destination painting package](../games/company-of-unlikely-heroes/assets-source/guild-book/destinations/README.md).

**Battle board: paint the ground and frame as separate assets.** Give each
chapter a specialized playable terrain plate and a matching surround. The
plate can tell the story through wear, weather, and traces of use, but it must
read beneath the existing grid and figures. Don't paint in a grid, misleading
obstacles, or an objective. The surround frames the scene outside the playable
area and meets the ground cleanly at its transparent opening. Put the strongest
scenery around the field, not over cells the player must read or click.
The [dragon board package](../games/company-of-unlikely-heroes/assets-source/dragon-boards/README.md)
shows how the four terrain plates and surrounds were registered.

**Cast: model new NPCs for the roles they actually play.** Give a new named
subject or distinct story enemy an identifiable silhouette at board size.
Brief its role, facing, contact and footprint, then list the poses and actions
it needs: movement, a strike or reaction, an arrival, a rest pose, or a
victory performance as applicable. Keep editable motion masters and
reproducible runtime art. Reuse existing cast where their appearance and
motion still fit; not every role needs a new model or new rules. The
[dragon cast recipes](../games/company-of-unlikely-heroes/tools/cast/README.md#the-dragon-who-retired)
show the distinction: the grounded escort occupies two cells with one HP
pool, while the finale's victory descent is a performance, not a combatant.
The early design's one-cell escort suggestion is not the rule in the game.

**Tactical props: keep state separate from scenery and cast.** Make the
physical door, roost, bell, plates, and other usable objects separate,
registered assets. Give changing props aligned variants, such as an intact,
damaged, and broken door. Use separate cues for timing and the distinction
between predicted and committed changes: an irrigation tile waiting to open
is still passable, a blocked entry must read differently from an imminent
arrival, and a vacant plate must not look pressed. Keep these cues visible
with figures and Forecast overlays in place. Don't bake them into the terrain,
surround, or model art. See the
[destination props](../games/company-of-unlikely-heroes/assets-source/dragon-tactical/README.md)
and [side-road props](../games/company-of-unlikely-heroes/assets-source/dragon-side-roads/README.md)
for shipped examples.

## Show the chapter resolution in a vignette

Use a vignette for a beat the player should **see**, not a recap of the fight.
In *The Underneath Rising*, *Noble Villainy* ends with a bread carrier putting a
boot on the first public stair tread. That small gesture shows who can use the
stair now. Keep the camera and painted cut-paper layers fixed, change only what
the gesture needs, and cut between held poses. Hold the final pose without
looping. Keep dialogue outside the illustration. See the
[vignette authoring guide](authoring-vignettes.md) and the shipped
[*Preventing a Tragedy* asset recipe](../games/company-of-unlikely-heroes/assets-source/vignettes/preventing_a_tragedy/README.md).

Bind the scene to its chapter with an optional, unique `resolution_vignette`
ID in the [story chain data](../games/company-of-unlikely-heroes/content/expedition/stories.json).
It plays after the first confirmed win of that built-in story chapter, before
the Commission Board. **Continue** or **Escape** returns to the board.
Losses, standalone practice, custom campaigns, ordinary replays, and reloading
a save do not trigger it. The settled win makes it replayable from
**Guild Honors → Vignettes**, including wins recorded before the vignette was
added. **Close** or **Escape** from a replay returns to Honors.

## Reward chapter wins with roads at every road tier

Plan optional roads for **T1 through T5**. Let them show a local echo or
aftermath that makes sense whenever it appears. They are neither new chapters
nor required stops. Give each an ordinary road kind and report, and set
`requires_chapter_win` on the report to the chapter's destination ID. See the
[catalog authoring guide](../games/company-of-unlikely-heroes/content/README.md#authoring-commission-reports).

| Confirmed chapter win in The Dragon Who Retired | Road added to the eligible pool |
|---|---|
| 1. An Unreasonable Eviction | T1: The Slayers' Yard Sale |
| 2. A Modest Retirement | T2: The Ditch Has Right of Way |
| 3. The Empty Mountain | T3: Knock Before Opening |
| 4. One Last Flight | T4: Scree Run; T5: Make an Example |

Departure reads the guild's settled chapter wins, including wins already
recorded in existing saves. The eligible roads join normal fork draws at the
proper tier and kind in both ordinary and story outings, regardless of
**Play set**. They receive no special weighting or guaranteed appearance
and must not supply minimum road-kind coverage. In the
[tier schedule](designing-commission-tiers.md#slot-schedule), T3 is a road
only at slot 5 of a ten-mission outing. Slot 5 of a five-mission outing is
always its named finale.

### Draw a quick teenage colored-pencil report

Think of a practiced amateur teenager jotting down what caught their eye.
Use sparse, slightly doubled pencil contours, a few flat, scrawled strokes
of muted ochre, brick red, or gray, and warm cream paper left bare inside
shapes and around the drawing. Leave little or no shading. Don't polish it
into a finished illustration. Draw **one truthful clue about the immediate
encounter**, not a map, a tactical solution, or a hint about the road beyond.

Use the accepted second [Yard Sale sketch](../games/company-of-unlikely-heroes/assets/story-arc-reward-scout-reports/slayers_yard_sale.png)
as the style reference: the big blank tag hanging from the shield is the
whole observation. The accepted T5
[Make an Example chase](../games/company-of-unlikely-heroes/assets/story-arc-reward-scout-reports/make_an_example.png)
shows how to keep that economy with people: two scarfed runners are after
one traveler, and the drawing doesn't tell the player whom to protect or
attack. Leave paper around the clue and check that it survives the real
centered cover crops at normal (404 × 238) and compact (267 × 168) sizes.

Keep the exact mission-ID art in the dedicated `story-arc-reward-scout-reports`
source and runtime folders. The [accepted report package](../games/company-of-unlikely-heroes/assets-source/story-arc-reward-scout-reports/README.md)
records the approved art and rebuild steps. This is not a style reference
for ordinary road reports, which keep their child-crayon sketches, or for
Commission paintings.

## Review in the running game

- **Board and return:** Read every story card at normal and compact sizes,
  including its painting crop and accessible Choose action. Check the named
  finale from both last-fork options. Test a loss and a confirmed win, the
  next chapter's eligibility, the last return note, and ordinary replay
  before and after changing **Play set** and renewing the board.
- **Resolution vignette:** Confirm the first settled win plays the scene before
  the board, and that a loss, practice, ordinary replay, or reload does not.
  Replay it from Honors using an older save with the win recorded. Check the
  captions, cuts, final hold, and both return paths at normal and compact sizes.
- **Battle:** Reach each finale through an outing of its intended length
  with a plausible wounded company, not just a fresh standalone launch.
  Inspect the terrain and surround join, cast poses and occupied cells, and
  prop states in the opening, in Forecast, and after Commit. Check a full
  win, meaningful failures, and the final payoff. Confirm that the art
  agrees with the rules and leaves the important cells and cues readable.
- **Reward roads:** Check eligibility before and after settlement and after
  reloading a guild with recorded wins. Exercise ordinary and story forks at
  the intended tiers, with **Play set** off as well as on. Read the exact
  report and sketch together in both real fork layouts; check that the clue
  stays recognizable and ordinary report art is unchanged.
- **Evidence:** Keep approved masters, registrations, and rebuild recipes
  tracked. Keep disposable captures in `.lore/local/`. Record which states
  and crops were actually seen. Asset approval, offline proofs, and automated
  checks don't establish live readability or that a fight is fun.
