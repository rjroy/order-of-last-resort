---
title: Stock mission special asset audit
date: 2026-11-29
status: completed
tags: [battle-art, tactical-readability, stock-missions]
---

# Stock mission special asset audit

Bead `olr-9em`. This is an inventory, not an approval to make or install art.
The priorities below rank what is hardest to recognize on the board, not
mission difficulty. A status cue can coexist with the thing it describes.
Preserve inspection labels, grid and passability unless a separate design
decision changes them.

## Priority 1: Give the objective a recognizable form

| Mission | Element | Current presentation and evidence | Recommended asset |
|---|---|---|---|
| `dont_wake_the_giant` | Treasure, G3 | Plain stone with a small `T` badge. The `treasure_noise` marker in `rules/frontier_objectives.gd` supplies the target; `presentation/battle/battle_cues.gd` supplies the letter. The opening capture shows no on-tile treasure. | Low chest, cache or glinting hoard with a silhouette that reads at board size. Keep G3 visibly enterable; leave noise in the HUD. |
| `unfortunate_ritual` | Ritual circles, C2/D3/C4 | Three `R` badges on otherwise ordinary ground. The `ritual` branch supplies the cells and empty/occupied inspection text, but no circle artwork. | Three copies of an inset carved or chalked ring. Keep the rim visible with a unit on top; an occupancy accent can help, but it must not imply that only heroes count. Use the registration approach from the Dragon vent plates, not the same physical motif. |
| `last_wagon` | Village destination, G3 | The wagon has a sprite, but its endpoint is a small `D` on a plain road tile. See the `wagon` marker and the opening capture. | A drive-through village landmark, such as a roadside gatepost and banner or sign and threshold. Keep the route open and avoid implying that the sign is a damageable obstacle. |

## Priority 2: Improve a cue that already works

| Mission | Element | Current presentation and evidence | Recommended asset |
|---|---|---|---|
| `great_sheep_escape` | East sheep pen, F2–F4 and G1–G5 | All eight cells have `P` badges, but they are **not** letter-only: `bridge_art.gd::_draw_pen` adds a wash and perimeter. The flock already has sprites. | Add low rails, posts or straw at the perimeter, with visibly open approaches. Preserve the exact boundary and do not suggest a fence blocks legal steps. Use fewer repeated `P` badges if the pen stays clear under units and forecasts. |
| `bridge_is_out` | Far bank, G3 | The intact crossing has painted planks; cracks and missing spans get terrain treatments. The actual goal cell is only an `E` on the far bank (`sabotaged_bridge` marker). | Reuse the escort's lantern/arrow treatment or add a far-bank waypost that identifies G3, not just the general bank. Keep `!` on cracked spans if useful: it warns about a state already shown in the deck art. |

## Priority 3: Optional board cues, not missing physical props

These entries currently rely on mission text, progress text or Forecast rather
than missing letters or placeholder scenery. `rules/frontier_objectives.gd`
has special on-board entry treatment for the Dragon chapters, not these
ordinary finales. If a later pass adds cues, reuse the shared inward
reinforcement symbol and round tab as a starting point. Do not require
bespoke scenery for every spawn cell. Distinguish a skipped wave, a reserve
that waits, and a respawn when clear.

| Mission | Entry and evidence | Candidate cue |
|---|---|---|
| `hold_the_line` | No entry markers in the opening. `survive` progress text lists A1/G1 in round 3, B1/C1/G5 in round 5, A5/F5 in round 7, and waiting reserves when blocked. | Highest priority in this group: show next wave and a distinct waiting state. |
| `unfortunate_ritual` | `reinforcements.entry_cycle` alternates A1/A5 and G1/G5 starting in round 3. The opening has only ritual markers. | Mark the next pair without competing with the ritual circles. |
| `wrong_side_of_the_door` | A1/A5 repeat from round 3. The stock `storybook_battle_ink` path renders the plate, gate and exit, not hostile entries. | Add next-wave tabs only if they stay distinct from the exit and gate forecast. |
| `company_rescue` | A1/A5 every sixth round, stated in the brief. The opening uses the exit lantern, not enemy entry art. | Low-priority next-wave tabs. |
| `dont_wake_the_giant` | G1 every fifth round; the only opening objective marker is the G3 treasure. | Keep an entry cue visually subordinate to the treasure. |
| `last_wagon` | F1 every fifth round; the opening marks the village only. | Low-priority next-wave tab, separate from the destination landmark. |
| `bridge_is_out` | G4 respawn, distinct from the far-bank goal at G3. See `raider_entry` in the mission data. | A distinct raider approach cue only if useful; do not label it as an ordinary fixed wave. |

## Finales checked with no other asset gap

- `wrong_side_of_the_door`: the stock plate at C2, gate at D3 and doorway at
  F3 already have distinct visual forms with labels. The `P`, `G` and `E`
  definitions in `BattleCues` are not the stock presentation for this map.
- `company_rescue`: bridge, shared crate and ferryman are drawn; G3 already
  has a lantern/arrow and exit label. No need to commission a ferry sprite
  simply to replace the existing non-letter-only goal.
- `unwelcome_guest`: the troll has a sprite and the C2–E4 chalked square
  describes a rules boundary. That overlay is intentional; it need not
  become a wall or an object.
- `unreasonable_eviction`, `modest_retirement`, `empty_mountain`,
  `one_last_flight`: the cave door, roost, irrigation covers, warning bell
  and vent plates are installed. The opening captures show physical art
  where the raw marker data still contains fallback kinds. Each chapter
  also has a distinct entry decoration and a separate schedule tab
  (`presentation/battle/dragon_tactical_art.gd`, [asset provenance](
  ../../../../../games/company-of-unlikely-heroes/assets-source/dragon-tactical/README.md)).
  Door, channel and plate states are covered by the Dragon tactical scene
  check. The final dragon descent is a presentation beat, not a missing
  objective marker.

## Roads

The current report pool contains **34 ordinary roads** (counting variants
as distinct playable IDs) and **5 chapter-locked roads**. No ordinary road
has a confirmed missing physical objective like the giant's treasure.

| Mission | Current presentation and evidence | Disposition |
|---|---|---|
| `last_crate_on_the_road` | The D3 crate is a placed, moveable, damageable object. The common crate drawing in `bridge_art.gd::_draw_object_segment` gives it a distinct silhouette. | Keep the shared crate. A bespoke crate would not clarify the rule. |
| `empty_helmets` | `rules/frontier_combat.gd` announces the chosen corpse tile and rise round. The normal corpse is drawn and the risen soldier has a `bell_rise` cast cue. There is no placed bell or separate board marker for the chosen corpse. | Optional tactical follow-up: a small pending-rise symbol on that corpse, if the event text proves too easy to miss. Do not add a targetable bell prop: the mechanic is tied to the corpse. |
| `borrowed_armor`, `veteran_borrowed_armor` | The Lender has dedicated cast art and a `lend_armor` clip; `presentation/cast/cast_cues.gd` adds the borrower's guard reaction. The rules report the recipient and first-hit block. | Not missing prop art. If players lose track of the recipient after the animation, test a temporary armor-status cue rather than adding a board object. |
| `very_long_spear`, `very_long_spear_crossed_spears`; `big_windup` and its tier variants | The Spearman and Windup Bruiser have distinct cast art. The spear follow-through and marked smash tile are attack information, not separate props. | Keep attack reach/impact in Forecast and playback; not an asset request. |
| `slayers_yard_sale` | F3 has the dedicated oversized sale shield, drawn on passable ground (`side_road_art.gd`). | Already installed; no replacement. |
| `ditch_right_of_way` | D3 has dry and flooded ford art, drawn with a connected water channel. D5 retains the passable plank crossing. An `F` badge supplements the ford. | Already installed. Preserve the dry/pending/committed distinction rather than replacing the terrain with a badge. |
| `knock_before_opening` | G1 and G5 have textured grates. The `E` badge and forecast steam distinguish the scheduled entry from other possible spawn points. | Already installed. Steam and timing are state cues, separate from the physical grate. |
| `scree_run` | D2 has shelf artwork; C3–E3 use a warning strip and committed rockfall effect. The strip stays passable. | Already installed. Keep the warning separate from a committed fall. |
| `make_an_example` | The order mark moves with the called-out hero and clears when the mark or Caller falls. The Caller and two flankers reuse `captain`, `grunt` and `dragon_valley_raider` cast art. | Keep the tactical order mark. Distinct Caller/flanker silhouettes are optional, low-priority cast polish if the borrowed cast is confusing; none is missing a sprite. |

Other ordinary roads are defeat-all encounters on shared terrain without
separate mission objects or marked objective cells in their authored data.
Changing an enemy formation or loadout does not by itself require a new
board asset. The old 11-road baseline is not the current pool, and the
side-road art to-do list in the game guide is not proof of missing assets:
the live renderer and focused scene check show the installed side-road props.

## Evidence and limits

Audited the shipped `content/catalog.json` and joined its mission records to
the commission and story reports. Paths in the tables are relative to
`games/company-of-unlikely-heroes/`; the finale IDs resolve to JSON files in
`content/missions/destinations/` or `content/missions/story/the_dragon_who_retired/`.
The mission files define objective cells and entry timing. The audit covers
mission props, special terrain and objective cues, not report illustrations,
generic cast upgrades, common selection/target stamps, or replay animations
except where they express a mission-specific terrain change.

The graphical probe opened all **52** boards (39 roads and 13 finales) as
standalone battles with the founding party, printed their marker dictionaries
and saved a 1280 × 820 capture of each. Both batches exited 0. Godot emitted
an ObjectDB/resource diagnostic at road-probe shutdown, after the captures
were written. The capture script, outputs, logs and reviewed montages are
local evidence in `.lore/local/olr-9em/`, not source assets. With that local
script present, the two capture commands are:

```sh
export XDG_DATA_HOME="$PWD/.lore/local/olr-9em/userdata"
probe="$PWD/.lore/local/olr-9em/finale_probe.gd"
godot --path games/company-of-unlikely-heroes --script "$probe"
godot --path games/company-of-unlikely-heroes --script "$probe" -- --roads
```

From the repository root, any opening can also be reproduced directly:

```sh
godot --path games/company-of-unlikely-heroes -- \
  --mission=dont_wake_the_giant --party=knight,healer,wizard
```

The focused graphical checks `bridge_art_test`, `outing_art_test` and
`dragon_tactical_scene_test` under `res://tests/presentation/` each exited 0.
The headless `dragon_side_road_art_scene_test` also passed (exit 0, with
shutdown diagnostics). These checks and opening screenshots are not full
gameplay or human playtests. Ordinary-road mid-battle cues above were
reviewed in the rules and presentation source, not played through.
