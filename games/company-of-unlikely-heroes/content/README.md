# Company content catalog

[`catalog.json`](catalog.json) is the built-in manifest. It assembles shared definitions in [`shared/`](shared/), one file per recruitable hero in [`heroes/`](heroes/), road and destination families in [`missions/`](missions/), expedition rewards and commissions in [`expedition/`](expedition/), and permanent guild progression and training in [`guild/`](guild/). Shared base profiles, statuses, abilities and reusable enemies have separate files; mission-local encounters, boards and actors live with their mission family. Variants that practice does not include are registered separately from their base mission. Practice has its own manifest in [`practice/`](practice/). A manifest contains only a nonempty `parts` array of paths relative to the manifest. Duplicate IDs in the same table across parts are errors, not overrides. For custom content, `--content=full-catalog.json` still accepts a complete catalog without a manifest. Each part and full catalog uses top-level dictionaries. Most are tables keyed by ID:

Asset recipes read `boards.bridge` directly from `shared/common.json`, the
`company_crossing` encounter from `missions/destinations/company_rescue.json`,
and wagon content from `missions/destinations/last_wagon.json`. Update recipe
references alongside manifest entries when moving content files.

When adding a stock hero or mission, add its file's path relative to `content/` to the `parts` array in [`catalog.json`](catalog.json). A file not listed there is not loaded by the default stock catalog. `practice/catalog.json` is intentionally narrower and independent: add a part there only when practice needs that content; do not mirror every stock catalog addition automatically.

Story destination files use `missions/story/<story_stub>/<mission_stub>.json`.

- **Missions** name an encounter and may specify a positive integer `tier` for authored challenge or complexity. Tiered commissions use it to select roads and destinations by position and length, as described below. The `escort` objective names a character *placement* as its `subject` and a board *location* as its `destination`. `leave_zone` names a `subject` placement and a board `zone`; the subject starts inside and must finish the round alive outside the zone. `defeat_all` requires no subject and defaults to the `enemies` team. The frontier objectives are listed below. `failures` supports `subject_dead` (for `escort`, `leave_zone`, or `wagon`), `deadline` (requires a positive encounter deadline), and `party_wiped`. Every mission referenced by a commission report must include `party_wiped`: a wipe takes precedence over victory, and surviving summons do not count. Standalone missions may omit it. Optional `default_party` is an ordered list of distinct commandable hero IDs, exactly one for each encounter slot. Direct `--mission` launch uses this list unless `--party` supplies another; the guild deploys its selected party. Author `text`, `victory_text`, `defeat_text`, and `victory_event` on the objective. For escort and leave-zone outcome events, `{subject}` is the lowercased display name and `{subject_label}` preserves its display case.
- **Encounters** specify a board, optional round deadline and ordered placements. An absent or zero deadline is untimed. Optional `party_slots` are ordered deployment coordinates, separate from NPC and object placements. A placement has a unique `id`, one `character` or `object` definition ID, and an `at` coordinate. An optional `hp` overrides starting HP from zero through the placement's effective maximum; use `0` for a starting corpse. An optional `seed` sets the opening random state (default `1`, allowed `1`–`2147483646`). Party order precedes placement order. Most nearest-target ties prefer the first eligible unit in deployment order, then objects in placement order.
- **Boards** specify dimensions, a `default_tile`, tile overrides and named locations. Optional `zones` maps each name to a nonempty list of distinct, passable cells; rules and presentation use the same named zone. Optional `shore_cells` lists eligible cells for the safe-shore tint: only the orthogonally connected group containing the objective destination is highlighted. Omit it for no tint. It does not change tile artwork or rules. Coordinates are zero-based pairs of whole numbers. **Tiles** define passability, label, artwork key and optional `collapse_to`.
- **Characters** inherit their field values from **classes**; an override replaces the entire scalar, array or map, including `abilities` and `habits`. The required `label` is the character's display name; an optional nonblank `epithet` supplies a subtitle in hero identity views and follows the name in the combat chooser. Catalogs without an epithet retain their existing labels. Keep each habit's behavior and the autonomous `behavior` compatible with the effective kit. `default_order` must be one of that character's habits. **Objects** and classes/characters list **capabilities** by ID, separate from their team and artwork.
- **Orders** provide player-facing labels. A character's `habits` map each order ID to a **behavior** ID. Labels are not executable IDs.
- **Events** are templates used by the rules. Use the supplied template names and placeholders when editing their text. Facts such as who was damaged and their coordinates are also available as event data. **Presentation** maps artwork/overlay keys to labels and optional colors.
- **Upgrades** optionally define between-mission rewards. Each entry specifies a commandable, non-minion `hero_id` (character, not class), `rarity`, positive integer acquisition `cap`, `label`, `description`, supported `effect`, and positive integer `amount`. The hero's effective kit and any referenced definitions must support the effect. The three unlock effects also name their granted `ability`; House Lights names the granted `order` and its `behavior`. Leave those grants out of the hero's base kit. Omitting `upgrades` preserves reward-free play.
- **Reward weights** optionally set positive whole-number `reward_weights` for all four tiers (`common`, `uncommon`, `rare`, `legendary`). With no weights the defaults are `60/28/10/2` respectively. For each deployed hero, the outing draws a tier among those with an eligible entry, then draws uniformly among that hero's remaining entries in that tier. Caps govern eligibility, not draw weight. Only the chosen reward uses an acquisition.

## Optional ordinary-actor cast presentation

Character-owned `cast_key`, `cast_art_key`, `cast_team` and `cast_variant`
bind a packaged cast family only while the effective team, art key and variant
still match. The `cast_presentation` dictionary optionally maps ability IDs in
`actions` to `{ "handler": "<rules handler>", "clip": "<clip id>" }`, and
can name `hit` and `defeat` clips. Supported handlers are `move`, `attack`,
`hook`, `push`, `blast`, `enemy_heal`, `swap_ally`, `perform`, and `sweep`.
The ability must be in the effective kit;
its actual handler must match before the committed action plays. A move needs
an actual displacement. An optional positive `impact_frame` sets contact on
that sampled source frame; absent or unsampled frames use the default timing.
An `attack` or `move` binding may provide `bonus: { "stat": "damage" |
"movement", "clip": "<clip id>" }` for the corresponding activated fallen-ally
trait. The move must actually take multiple steps. A missing alternate clip
falls back to the normal action clip.

`hit` and `defeat` require a damageable character and work without action mappings.
Optional `events` maps these event keys to a clip ID or to
`{ "clip": "<clip id>", "impact_frame": 20 }` to select a positive integer
source frame for contact. An appearance such as `corpse_bell_raised` takes
effect at the start of its clip.

| Keys | Plays on |
|---|---|
| `adjacent_guard`, `adjacent_damage_bonus`, `ally_death_guard`, `retaliate` | The character who actually provides the trait effect, not the character whose action triggered it. |
| `swapped`, `displaced` | The recipient of a committed swap or forced move. |
| `recover`, `reserve_arrival` | A living character's knockdown recovery or an actual reserve's entry onto the board. |
| `tactical_retreat` | A character's actual tactical retreat, instead of its normal move. |
| `sheep_flee`, `sheep_entry`, `wagon_advance`, `wagon_stall`, `leave_zone` | Matching objective events, only for the subject in that objective. |
| `death_heal` | Replaces the ordinary defeat take only when the fallen unit actually heals an ally. Provide a `defeat` clip for other falls. |
| `borrowed_armor` | The lender grants armor at round start, not when the armor blocks a hit. |
| `health_damage_bonus` | A prelude to the actor's own attack when it receives the actual health-dependent bonus. |
| `windup_strike` | The stored tile is struck on the delayed turn, even if empty; marks and skipped turns do not play the strike. |
| `corpse_bell_raised` | The newly risen actor enters on a successful round-end raise. |

Optional `holds` maps `sheep_penned` or `wagon_wreck` to a clip ID. These pose
selectors come from the committed pen position or destroyed wagon, never queued
wait actions. A looping hold animates; a non-looping hold uses its final frame.
`ready` is reserved for idle. The metadata selects
artwork only; missing clips and changed custom art use existing fallbacks and
never alters rules.

## Guild petitions and equipped kits

[`guild/progression.json`](guild/progression.json) defines the permanent petitions for the built-in guild. `kits` names each recruit’s base `offense` and `utility` ability IDs; Move is separate. A petition grants a recruit, an ability for one recipient and slot, a standing order and its behavior, or a supported passive technique. Its `cost` is paid once by the guild, not once per deployment. `prerequisites` lists other petition IDs. [`guild/training.json`](guild/training.json) supplies the actions and habits introduced by guild training. Add mechanical effects in rules code rather than expressing new behavior as a purchase label.

Ownership is separate from what is equipped. Borrowed abilities retain their existing rules and do not bring the donor’s habits or rewards. A character’s standing order must be compatible with the equipped kit. `requires_abilities` on an outing upgrade filters out offers for abilities the deployed hero is not using. Standalone runs do not pay or consume guild points.

## Authoring commission reports

[`expedition/commissions.json`](expedition/commissions.json) adds report text and route eligibility to existing missions without changing their encounters or objectives. Commission catalogs supply all three of these optional top-level dictionaries together:

| Field | What to author |
|---|---|
| `mission_kinds.<kind_id>` | A nonblank `label` and a `descriptors` array of onward clues. Describe the kind of challenge shared by missions of this type, without naming an exact mission or giving details that apply to only one. |
| `mission_reports.<mission_id>` | An entry keyed by an existing mission ID, with `kind` referencing `mission_kinds` and a `descriptors` array for the immediate field report. Give concrete information about this mission, such as an enemy interaction, an objective constraint, or a board hazard. |
| `commission_settings.recruitment_roster` | Ordered array of distinct commandable hero IDs available for recruitment. Party size comes from destination encounter `party_slots`; all reported missions must have the same number of slots, and the roster must be large enough. |
| `commission_settings.tiered` | Optional boolean. Set `true` to enable the slot schedule for the entire catalog. Omitting it or setting `false` preserves the legacy custom catalog rules and seeded route selection, without filtering by tier. |
| `missions.<mission_id>.tier` | Required for each reported mission in a tiered catalog: a whole number from 1 to 5 for roads, or 3 or 6 for destinations. This authored tier controls eligibility. |

On a mission report, the presence of `destination_descriptors` is the destination flag; there is no separate boolean. Its strings describe the finale's job for the commission board. Give a destination report the regular `descriptors` as well. Each descriptor array must be nonempty and contain only nonblank strings; multiple strings are alternate versions of the same report or clue. For example, `formation` clues describe enemies that depend on one another, `shield_wall` reports name the Shieldbearers protecting the Archer, and `last_wagon` destination text explains the job of getting supplies to the village.

Reports with `destination_descriptors` are eligible only as finales. Reports without it are road candidates. A mission with no report stays outside the commission pools. Every reported mission must support the selected roster: its encounter needs the same number of deployment slots as the destinations, its placement IDs must not collide with recruit IDs, and its failures must include `party_wiped`. An authored `default_party` is not needed for commission deployment.

In the built-in tiered campaign, a road report can set `requires_chapter_win`
to a chapter's `destination_id` in [`expedition/stories.json`](expedition/stories.json).
The initiating guild must have settled a victory for that chapter before
departure. The road joins normal draws for its tier and kind; it does not
depend on the Play set and does not count toward minimum road kind coverage.

The board offers three distinct destinations at lengths **5/5/10**, counting
the finale. Stock opts into the [commission tier schedule](../../../docs/designing-commission-tiers.md#slot-schedule)
with baseline and story-earned roads. Short roads follow **T1, T1, T2, T2** before a T3
finale; long roads follow **T1, T1, T2, T2, T3, T4, T4, T5, T5** before a
T6 finale. The two short offers draw distinct T3 destinations; the long offer
draws a T6 destination. Legacy catalogs draw all three from the same pool.

Each fork offers two different kinds. In tiered play both roads must be in
the current slot's tier, and the onward clue names a kind in the next road
tier. Exactly one option at the next fork matches that clue. At the last fork
both reports point to the named destination instead. A commission catalog
needs at least three destinations and at least two road kinds with eligible
missions: in every road tier for tiered catalogs, across the whole pool for
legacy catalogs. Tiered catalogs require at least two T3 destinations and one
T6 destination. Tiered selection prefers unvisited base missions but may
repeat one; it never relaxes the tier or the promised kind.

To migrate a custom tiered catalog, remove the retired `road_tier` field from
every report and assign each road mission its intended `tier` from 1 to 5.
Assign each destination tier 3 or 6, and check the destination pool minimums
and that each road tier has at least two road kinds. Reports still determine
pool membership; mission tiers determine eligibility within tiered pools.

**Authoring a road variant:** Give it a new mission ID and a report keyed by
that ID. Use a separate `encounter` ID when changing the layout or placements.
Set optional `base_mission_id` to the original mission to group it for repeat
checks. Use optional `enemy_max_hp` on the mission to set positive whole
maximum HP by enemy placement ID, without changing shared character definitions
or the original standalone opening. Register stock variants in the default
manifest, not the practice manifest.

Make each alternate description accurate for that variant's enemies and
layout. State the objective, any unusual loss or timing condition, and the
tactical fact that could change the player's choice. Keep kind clues general
enough to fit any variant they might promise. For stock reports, exact-ID art
wins; base art is a fallback only when the variant uses the same encounter ID.
Changed or new encounters without exact art may be text-only. Custom reports
still do not use stock report art. Direct `--mission` launches can use an authored
default party or an explicit `--party`, regardless of route eligibility.

**Migrating an external catalog:** Replace `commission_settings.roster_adventure`
with `recruitment_roster`, an ordered array of the old roster's hero IDs, and
remove the obsolete `adventures` route definitions. The loader does not use
those routes. For a standalone-only pack, omit all three commission tables
(`commission_settings`, `mission_kinds`, and `mission_reports`) and launch
with `--mission`. Supplying any one of the three triggers commission validation,
which requires all three.

## Supported rule handlers

The catalog selects code handlers, not arbitrary scripts. New mechanics need new rule code.

| Ability handler | Accepted `targeting.kind` | Parameters |
|---|---|---|
| `move` | `cell` | Optional positive `steps` (default 1); if present, target `range` must be `1`. Each step follows a legal orthogonal route. Ally-death movement bonuses add to the budget. |
| `apply_status` | `none` | `status` |
| `push` | `entity` or `automatic` | `collision_damage` |
| `bonk`, `blast` | `entity` or `automatic` | `damage`, `status`, optional `source_suffix` |
| `heal` | `entity` or `automatic` | `amount`; optional `prefer_wounded_self` and `prefer_wounded_civilians` for automatic healing. When enabled, an eligible wounded caster comes first, then the nearest eligible wounded civilian, then the normal nearest-target fallback. |
| `enemy_heal` | `automatic` | Positive `amount` and optional positive `charges` in `params`. Use `targeting.teams: ["enemies"]`, no objects, and optional `targeting.range`. Heals the nearest wounded living teammate other than the actor. If charges are supplied, a successful execution spends one charge per actor and ability for the battle; otherwise uses are unlimited. |
| `pull` | `entity` or `automatic` | `recoil_damage`, `status` |
| `hook` | `entity` or `automatic` | No parameters. Moves a nonadjacent target one tile toward the actor if that tile is vacant. Neither damages nor moves the actor; it does not trigger attack redirection. |
| `attack` | `entity` or `automatic` | `damage`, optional `source_suffix`, `status` and `surround_bonus` |
| `swap_furthest` | `automatic` | No parameters; swaps the actor with the furthest eligible other living character. |
| `swap_ally` | `automatic` | `character` (ally character ID) and positive `range` in `params`. Swaps with a matching living teammate if both can enter each other's cells, once per actor and ability per battle. |
| `misdirect` | `entity` | `status` referencing a status with the `misdirect` handler. |
| `summon` | `cell` or `entity` | `character` referencing a non-commandable character with the `minion` capability; lower `priority` acts first after its summoner. |
| `sweep` | `none` | `damage` and a required `targeting.range`; hurts all other damageable characters in range. |
| `stop_target` | `automatic` | `status` referencing a status with the `stop_move` handler. |
| `repel` | `automatic` | No parameters. The nearest other character takes a step away if the destination is open; select the dominant axis, with horizontal breaking ties. A blocked step does not choose another character or direction. |
| `perform` | `automatic` | Exactly one of `status`, positive `damage`, or `damage_ability` referencing another performance with its own damage. Also requires `listener_event`, an event template. Selects a living opponent using the encounter seed. |
| `healing_potion`, `plain_tonic` | `entity` | Positive `amount` and finite `range`; include self and friendly characters, including civilians and summons. Only `healing_potion` draws a reaction. |
| `acid` | `entity` | Positive `damage` and finite `range`; only living hostile characters. Deals direct damage and draws a reaction. |
| `repeat_batch` | `entity` | No targeting filters: uses the bottled recipe's current targeting and excludes the original recipient. Does not draw or refill the bottle. |
| `nominate` | `entity` | No parameters. The necromancer nominates a living opponent for their own undead to pursue. |

Entity selection filters by `range` (Manhattan distance), `teams`, `objects` (include objects), and `capabilities` (all listed IDs are required). Without a range limit any distance is allowed. Automatic targeting selects the nearest eligible entity with ties broken deterministically. An automatic heal with `prefer_wounded_self: true` includes its wounded actor when it passes the other target filters; otherwise it targets the nearest eligible other entity, even at full health. Handlers also enforce the physical capabilities they need: `mobile` for movement and pull recoil; `pushable`/`pullable` for displacement; `damageable`/`healable` for damage/healing. `blocks_movement` is independent of whether an entity can be damaged or moved. `commandable` identifies units exposed to player commands; `protectable`, `recoverable` and `tauntable` govern applicable status effects.

`hook` needs a minimum target distance of two. If `targeting.range` is supplied, it must be at least `2`; omitting it places no upper bound on distance. The hook chooses the dominant axis toward the actor, with horizontal breaking ties. An occupied landing prevents the hook rather than moving the target along a different axis. A hook emits a `pull` event with `from_position` and landing `position`, but no `recoil_position`. An `attack` with `surround_bonus: {"character": "<id>", "damage": 1}` adds that damage once if another living ally of the specified character is orthogonally adjacent to the target. A character with `surround_as: "<id>"` also qualifies as the named ally for this check only; it keeps its own ID, team and abilities. Check adjacency after misdirection and before any aura redirects the damage.

`swap_furthest` is an exception to nearest automatic selection: it excludes objects and breaks equal Manhattan distances by lowest instance ID, regardless of unit order. `misdirect` selects an opposing character with at least one other living character orthogonally adjacent. The player selects that opponent, not the alternate victim. At its next attack, the marked character redirects to the adjacent living character with the lowest instance ID, excluding itself and the original attack target. This can be its ally. If no alternate remains, the original attack proceeds; either way the mark is consumed. An aura can subsequently redirect the attack. The mark event names a currently adjacent candidate, while the attack forecast and resolution identify the actual recipient.

`perform` is also an exception to nearest selection. The player cannot supply a target, and allied, neutral (`civilian`), defeated and object entities are excluded. The handler uses the usual `teams`, `capabilities` and optional range filters. A damage performance affects its listener directly, without attack redirection; a status performance selects only opponents that can receive that status. If none qualifies, the action still takes place and reports `performance_dry` without drawing from the seed. As with other `automatic` actions, a `use_ability` behavior can make it a standing order; the actor's direct command replaces it for the round.

Alchemy treats civilians and heroes as friendly to each other, and compares other character teams relative to the caster or status recipient. Its [reaction pool](../rules/alchemy_reactions.gd) is shared by the two recipes, which favor opposite kinds of outcomes. Each caster advances its own dose stream; neither changing recipients nor consuming other encounter randomness rerolls it. An authored encounter seed takes precedence. Otherwise, an outing derives the dose seed from its seed, mission ID, and position in the outing; standalone missions default to 1. Reaction markers are emitted even if a target falls before its status can apply. End-of-round reactions check eligibility on the board after all activations and before objective movement; eligible heals resolve before HP losses, which are not a hit.

With `summon`, **cell** targeting places the creature on a vacant adjacent tile at its authored maximum HP; **entity** targeting selects a defeated opponent that matches the filters and is on a vacant tile. This consumes that corpse and uses half of its maximum HP, rounded up, as both the current and maximum HP of the new creature. Summons and already-consumed bodies cannot be raised. Each summoner can have only one living summon of a given character ID. Summons are added to the board immediately and join initiative starting next round, immediately after their summoner, ordered by `priority` then instance ID. Profiles with the `minion` capability may not include abilities that use the `summon` handler.

| Behavior handler | Parameters and compatibility |
|---|---|
| `use_ability` | `ability` without an explicit target (`none` or `automatic`). |
| `hold` | No parameters. |
| `pursue` | `ability` with entity targeting that accepts `team`, plus `move_ability`. |
| `rescue` | `ability` with entity targeting and a `pull` handler. |
| `threat` | A damaging `ability` with entity targeting, `move_ability`, `pursue_range`, `fallback_teams`, and `taunt_status` with a `retarget` handler. |
| `escort` | `move_ability`. |
| `hook_and_seek` | An entity `ability` using `hook`, `team`, `move_ability`, and `taunt_status`. Honors active taunt first; otherwise hooks the nearest legal target or takes one step toward the nearest member of `team`. |
| `follow_ally` | `move_ability`; approaches the nearest other friendly character, stopping when adjacent. Requires the `follow_ally` event template. |
| `most_injured` | Healing `ability` with entity targeting, or an automatic heal with a Direct entity choice; uses it on the legal recipient missing the most HP, or holds if everyone it can reach is healthy. |
| `nearest_target` | Entity `ability`; uses it on its nearest legal recipient or holds if none qualifies. |
| `follow_party` | `move_ability`. Takes one legal step along the shortest path to adjacency with the nearest living commandable hero in deployment order on ties. Excludes minions and civilians, and holds when already adjacent. The move event names that hero and the landing tile. |
| `retreat` | `move_ability` and opposing `team`. Step away from the nearest living member of that team, with lowest instance ID breaking enemy-distance ties. Among equally distant legal steps, prefer the direction most aligned with the vector away from that enemy, then the fixed direction order. Hold if no step increases distance. |
| `greet` | `move_ability`, opposing `team`, `greeting_range`, and a nonempty list of `greetings` ability IDs from the effective kit. With an opponent within `greeting_range`, picks among legal greetings. An entity greeting picks its nearest legal target; automatic greetings use their own targeting rules. Otherwise, takes one step along the shortest path to a reachable tile within `greeting_range` of the nearest opponent where at least one greeting is legal on the current board. It waits if no such path exists. |
| `retreat_attack` | `team`, damaging entity `ability`, and `move_ability`. Retreats if adjacent to an opponent and a legal move increases distance from the nearest threat. Cannot retreat again the next round; otherwise attacks or pursues. |
| `finite_healer` | `team: "enemies"`, `heal_ability` using `enemy_heal`, damaging entity `ability`, and `move_ability`. Heals when legal, otherwise attacks or pursues. The heal's optional charges determine whether uses are limited. |
| `swap_ally` | `team`, `ally`, `swap_ability` using `swap_ally` for that ally, damaging entity `ability`, and `move_ability`. Swaps if the actor is closer to the opposition than the ally, otherwise attacks or pursues. |

Every `move_ability` must refer to a `move` handler and belong to the effective kit. The supported status/expiry pairs are `reflect` / `actor_turn_start`, `skip_action` / `consume_action`, `retarget` or `stop_move` / `actor_turn_end`, and `misdirect` / `consume_attack`. These statuses belong to characters with turns. A crate can still take the damage from a status-inflicting attack, but does not acquire its turn-based status. `reflect` takes a `range` and can filter its redirect targets with `teams`, `objects` and `capabilities`; `retarget` can filter permitted sources with `teams`. `misdirect` takes no parameters and persists until the next attack. `stop_move` takes no parameters and blocks only the Move ability until the end of the affected character's next turn.

`skip_action` may specify a `skip_event` for an upright skip instead of using the default `recover`, which represents getting up from a knockdown. Both prevent the next action. The status may also give a positive `immunity_rounds` and an `immune_label`. That status cannot be refreshed while pending or immune. After consuming the skipped turn, the same status becomes an immunity marker for the rest of that round and the specified number of full following rounds. Other status IDs are unaffected. The Bard's `laughter` uses one full following round and a dedicated `laugh_skip` event; ordinary `knockdown` does not grant immunity.

Catalogs with a `swap_furthest` or `swap_ally` ability must provide the `swap` event template. A `misdirect` ability needs `misdirect_mark`; a `misdirect` status needs `misdirect_redirect` and `misdirect_missing`. `summon` needs `summon` for cell targeting or `raise` for entity targeting. `sweep`, `repel`, `stop_target` and `follow_party` need events of the same names. `hook` needs `hook_pull`, and a configured surround bonus needs `surround_bonus`. `perform` needs `performance_dry` and the configured `listener_event`. Listener events receive `{actor}`, `{ability}`, and `{target}`; damage performances also provide `{amount}`. Catalogs without these handlers need not include their templates. Use the placeholders in the built-in templates when authoring replacements.

## Authoring frontier missions

Use the individual files in [`missions/`](missions/) for combat encounters, enemy kits and objective-driven missions. Keep stable mission IDs for direct launches and replay fixtures. Ordered `party_slots` support both guild and standalone play. An optional `default_party` permits a direct launch without selecting heroes; otherwise supply `--party` with one distinct commandable hero per slot in deployment order. From the repository root, test a slotted standalone launch with `godot --path games/company-of-unlikely-heroes -- --mission=<id> --party=<hero,...>` and, when authored, without `--party`. Check restart and a guild launch with a selected party too.

The [objective schema](objectives.gd) distinguishes `board.locations` (one coordinate per ID) from `board.zones` (nonempty sets of distinct cells). Both use in-bounds, initially passable cells. Use names, not inline coordinates, in these objective fields. Subjects refer to character placements in the encounter, not character definitions. [Objective rules](../rules/frontier_objectives.gd) run round-end effects before checking victory. Party wipe and objective-specific losses such as excess noise take precedence over victory.

| Objective | Fields and round-end goal |
|---|---|
| `pressure_gate` | `plate`, `gate`, `exit` are locations; the plate and gate must be different cells. Any living character on the plate opens the gate immediately. A living deployed hero must finish at the exit. |
| `survive` | Positive `turns`. Keep a deployed hero alive through that round; killing all enemies does not end the mission early. |
| `herd_sheep` | `subjects` lists distinct sheep placements; `pen` is a zone with at least one cell per sheep. All sheep must finish alive in the pen after unpenned sheep flee nearby characters. |
| `collapsing_bridge` | `exit` is a location; `collapses` is a nonempty list of `{round, cells}` entries with positive rounds and `cells` naming a zone. Scheduled cells become impassable `void` and defeat occupants before checking for a living deployed hero at the exit. |
| `sabotaged_bridge` | `exit` and `entry` are locations, `cells` names the vulnerable zone, `subjects` lists the opening enemy placements, `subject` is one of those placements used as the spawn template, and `interval` is a positive number of rounds. Copies of the subject enter at the interval when the entry is clear. They move toward the vulnerable cells and strike adjacent sections; the first hit cracks a section and the second changes it to impassable `void`, defeating occupants. |
| `treasure_noise` | `treasure` is a location; `threshold` is a nonnegative noise budget. A living deployed hero must reach the treasure. Movement and holding are silent; executed hero performances add 3 noise, other hero abilities add 2, and enemy abilities add 1. At round end, if heroes made no noise, reduce noise by 1 to a minimum of 0. Exceeding the budget at round end loses the mission. |
| `ritual` | `circles` is a zone; `required_turns` is positive. Every circle must hold a living character, including enemies or summons, at the end of that many consecutive rounds. An empty circle resets progress. |
| `wagon` | `subject` is the wagon placement; `destination` is a location. The wagon advances one legal step at round end unless an enemy is adjacent or its route is blocked. It must reach the destination alive. |
| `dragon_escort` | `subject` is the dragon placement; `destination` names the roost, `route` is the ordered zone of head waypoints, and `channels` is the zone opened after the positive, zero-based `trigger` waypoint. Optional `two_tile: true` adds a fixed rear one cell west. The route must then step east from the placement to the roost, with both cells in bounds, on passable ground, and outside the channels at every step. Keep both starting cells free of other placements and party slots. Omit `two_tile` for a single-cell escort. |

To stage enemy waves for `survive`, author `reserve_waves` as a nonempty array of `{ "round": 3, "placements": ["enemy_id"] }` entries. Each round must be an integer from `2` through `turns`; each placements list must be nonempty, and IDs must be distinct across all waves and identify enemy character placements that start alive. Author those placements in the encounter with valid, distinct starting cells; they stay off the opening board. Clear entries join initiative for the scheduled round. Blocked entries wait and retry for later rounds through `turns`, without displacing occupants. The legacy pair `reserve_round` and `reserve_placements` remains supported for a single wave but cannot be combined with `reserve_waves`. See Hold the Line for an authored example.

For encounter waves, set `reinforcements` to an object with an integer `interval` of at least 2 and a nonempty `placements` list of distinct character placement IDs. These placements also start on the board and supply the character and default entry cell for each wave. Optional `start_round` is an integer of at least 2; it defaults to the interval. Waves are prepared at that round and every interval thereafter. Optional `end_round` is an inclusive final round, at least `start_round`; set it equal to `start_round` for one wave. Without it, waves recur indefinitely. Optional `entries` maps placement IDs to alternative in-bounds passable entry coordinates without moving the opening placements; omitted IDs use their opening cells. Alternatively, `entry_cycle` is a nonempty list of maps, each assigning a distinct in-bounds passable entry to every reinforcement placement. It cannot be combined with `entries`. Successive scheduled waves use successive maps, wrapping around even when entries are blocked. One full-health character enters at each vacant entry and acts in that round. A blocked entry is skipped; it does not queue. Each arrival has a unique ID. See The Last Ferryman, Don't Wake the Giant, and The Unfortunate Ritual for examples.

**Combat traits.** `traits` is a profile array, replaced as a whole by a character override. `adjacent_guard` protects the named character ID; `adjacent_damage_bonus` buffs the named ally's attack. `death_blast` can chain through living characters on either team; `retaliate` needs a surviving defender and an attacker still in range. `ally_death_bonus` counts fallen teammates matching `allies` and scales exactly one of `damage`, `reduction`, or `movement`. Use `max_reduction` to cap that trait's armor (the authored Bandit cap is 1). Adjacent guard can absorb a hit completely; ally-death armor cannot reduce a remaining positive hit below 1 damage. Extra movement follows legal paths rather than jumping over occupied cells. See [combat traits](../rules/frontier_combat.gd) and the authored profiles for parameters.

**Make rules visible.** Give the objective short, actionable text and explain danger before it resolves. Use the [battle cues](../presentation/battle/battle_cues.gd) and rule-derived progress and markers for board glyphs, legend, tile inspection, and forecast. Check that reused enemy art has distinct role labels and that inspection explains traits and special abilities. Check ordered forecast events for reactions, uses left, losses, and round-end changes; do not rely on color alone.

**Verify changes.** From the repository root, use `godot --headless --path games/company-of-unlikely-heroes --script res://tests/<area>/<suite>.gd`. Run `frontier_catalog_validation_test` for authored field checks, `special_objectives_test` and `combat_encounters_test` for rule interactions, and `objective_cues_scene_test` for standalone markers and forecast. The [`standalone_victory_test` guide](../tests/journeys/standalone_victory_test.md) covers independent scene replays of all 15 frontier missions through public standalone launches.

## Loading and snapshots

`Catalog.read_default()` loads editable definitions; `Catalog.read_source(path)` runs the same JSON and schema checks for custom files and returns either `{definitions}` or `{error}`. `Catalog.validate(defs)` accepts JSON-shaped data, including whole Godot floats produced by the JSON parser, and returns path-qualified errors. `Catalog.build(defs, mission_id, party_ids = [])` fails with `{}` for invalid data, invalid picks or an unknown mission. A supplied party fills slots in order, using character IDs as unit IDs. An empty party is valid only for fixed encounters without slots; callers that want the authored demo party must pass `default_party` explicitly. A successful build keeps only definition IDs and encounter/runtime values on entities. Statuses are stored once in each entity's `statuses` dictionary.

The state holds a `catalog` reference with a detached, recursively read-only `defs` dictionary. Unit class and team and the encounter deadline come from those definitions, not mutable copies. The objective destination and `outcome` are the runtime authorities for the exit and result. Deep-copying state for forecasts shares the catalog reference while copying mutable units, terrain, orders, statuses and encounter random state. Greeting and performance choices advance the random state only in the forecast result; committing that forecast keeps the same choices. Rebuilding the same mission starts from the authored seed. Editing the original definitions or building a second mission does not modify an existing state.

`Adventure.start_commission(defs, offer, picks, reward_seed)` defaults to the offer's seed for unauthored doses; supplying the optional fourth argument makes rewards and those doses repeatable from that argument without changing route draws. Reward draws use their own RNG, independent of forecasts and encounter seeds. Only committed non-final victories with eligible entries require a choice. The selected hero's counts deploy with that hero and reset when the company returns to the guild. Max-HP rewards raise current HP only by the new maximum gained since the last mission, preserving missing HP; debrief results still describe the completed mission.

With **Me or You**, a wounded Healer still takes the entire Heal. At full HP, the Healer instead divides that amount evenly among the other living deployed teammates (including teammates already at full HP, but not summons). Party order breaks ties for indivisible points. A teammate's unused share is lost rather than redistributed.

Village Troubles uses tier 1 for the Goblin Mob and tier 2 for the Harpoon Squad and Unwelcome Guest. These are authored complexity labels, not measured difficulty. The Guest's troll is a targetable opponent with a movement-only kit; carried damaging orders can injure or kill it even if it is pushed outside the square earlier in the same round.

To check the built-in Bard without a standalone mission, run `godot --headless --path games/company-of-unlikely-heroes --script res://tests/battle/bard_test.gd` from the repository root. Commission scene tests also check recruitment and deployment.

Godot reads the manifest and its parts directly with `FileAccess`; no import step is needed when running from source. For a Godot export preset, include `content/**/*.json` and `content/catalog.json` under **Filters to export non-resource files/folders**. The checked-in [Web export preset](../export_presets.cfg) includes nested content parts through its `*.json` filter.
