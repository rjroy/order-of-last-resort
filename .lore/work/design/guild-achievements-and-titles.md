---
title: Guild achievements and titles
date: 2026-12-03
status: approved
tags: [achievements, guild-book, guild-progression, ux]
modules: [guild, expedition, guild-book]
related: [.lore/work/design/guild-record.md]
---

# Guild achievements and titles

## Decision

Add **Guild honors** to the stock campaign's guild book. It is a place to
read about what the company has done and choose what the guild puts under its
name. It is not a second progression economy, a raw statistics browser, or a
list of story spoilers.

Ship the complete initial slate together: eight three-rank Slayer ladders and
eight single-award titles. All 32 awards are cosmetic, optional to display,
and paid for by deeds already done, not guild points. Only one title is
displayed at a time. There is no title equip requirement for an achievement,
commission, or later story. Do not change encounter weights or combat.

This design follows the three achievement families in `olr-7eo`. The first
release implements only count-based honors and title selection. A future
one-off feat can earn a stable achievement ID when it actually happens,
without creating a lifetime counter or pretending we can credit it after the
fact. Vignettes and story arcs remain out of scope; later consumers can
evaluate recorded roster completions or mission wins without conflating story
discovery, party requirements, and the equipped title. `olr-q95` is independent.

Keep one award identity space, with two ways to prove an award: evaluate a
known total, or observe a specific committed event once. This release needs
only the first evaluator, for enemy kills. Do not add a rule language, a
generic event recorder, or empty UI sections for future rewards. The earned
set can later hold a non-title achievement; title selection still resolves
only IDs with a current, equippable title grant.

## Initial title register

Each ladder has one visible family entry, with three separately earned ranks.
A single award has one entry, one threshold, and no numeral. Group explicitly
by the stock character IDs below, not string matching, team name, or art key.
The guild record still keeps its original per-ID counts. The last threshold
does not cap the underlying record.

| Ladder | Stable family ID | Count these character IDs | I / II / III |
|---|---|---|---:|
| Goblin Slayer | `goblin_slayer` | `goblin` | 10 / 35 / 100 |
| Bruiser Slayer | `bruiser_slayer` | `bruiser`, `road_windup_bruiser` | 5 / 20 / 50 |
| Grunt Slayer | `grunt_slayer` | `grunt` | 10 / 35 / 100 |
| Archer Slayer | `archer_slayer` | `archer`, `road_crate_archer`, `road_longbow_archer` | 5 / 20 / 50 |
| Harpooner Slayer | `harpooner_slayer` | `harpooner` | 5 / 15 / 40 |
| Hookhand Slayer | `hookhand_slayer` | `hookhand` | 3 / 10 / 25 |
| Raider Slayer | `raider_slayer` | `frontier_wagon_raider`, `road_valley_raider`, `dragon_valley_raider` | 3 / 10 / 25 |
| Slayer of Slayers | `slayer_of_slayers` | `dragon_slayer`, `sale_shield_slayer` | 3 / 10 / 25 |

| Single title | Stable ID | Count these character IDs | Threshold |
|---|---|---|---:|
| Tall Order | `tall_order` | `road_swing_giant`, `ogre` | 5 |
| No More Encores | `no_more_encores` | `frontier_war_drummer` | 3 |
| Shield Complaint Department | `shield_complaint_department` | `shieldbearer`, `sale_shield_slayer` | 5 |
| Three Points of Disagreement | `three_points_of_disagreement` | `road_long_spearman` | 5 |
| Duel Process | `duel_process` | `duelist` | 4 |
| The Other Company | `the_other_company` | `rival_knight`, `rival_wizard`, `rival_healer` | 6 |
| Collections Department | `collections_department` | `road_armor_lender` | 3 |
| Out of Office, Permanently | `out_of_office_permanently` | `captain` | 3 |

A `sale_shield_slayer` kill advances both *Slayer of Slayers* and *Shield
Complaint Department*, once in each entry. Bomber Slayer is intentionally
absent: an enemy bomber's explosion doesn't credit a company kill, and a title
should not discourage setting off a chain. Do not expand a family to a merely
similar enemy, or add unlisted bosses or named characters by default.

Use the listed numbers for the first release. They are thresholds, not a
claim about how many normal outings they take. Before altering them, check
progress in ordinary outings as well as the convenient encounters. Avoid
optimizing around replays or kills that compete with the objective.

## Award and profile contract

- Define the stock register as authored content. The domain owns stable
  achievement IDs, criteria, title labels, earned status, and selected title
  validation; the guild book consumes a view model and never writes records
  or grants awards. For ladders use IDs such as `goblin_slayer_1` through
  `goblin_slayer_3`. A single title uses its base ID. In this release the
  achievement ID is also the ID of the title it grants; don't create a second
  parallel catalogue of identical title entries. Keep IDs stable when copy or
  tuning changes. Validate unique IDs, category and rank consistency, positive
  strictly ascending thresholds, and nonempty duplicate-free member IDs. Reject
  invalid authored data rather than shipping an unreachable award.
- A family is visible after at least one recorded kill across its listed
  members, or if a rank is already earned. Encountering an enemy without a
  recorded kill does not leave evidence in the existing record. Don't add
  a second encounter tracker for disclosure. An in-progress title shared by
  ordinary and story enemies shows a broad, non-spoiling requirement, not
  an inventory of every enemy that can advance it.
- Evaluate every qualifying rank, not just the highest. Equality qualifies;
  crossing several thresholds in one return or importing an already eligible
  v5 record earns each one, with only one summary line per family in the UI.
  Sum across the listed IDs with bounded arithmetic, saturating at the
  profile counter maximum for display. No arithmetic wrap at extreme saves.
- Scoped v6 adds one required top-level JSON object, `guild_honors`, alongside
  the existing `guild_record` and other scoped fields. Its exact shape is
  `{"earned_ids": [], "equipped_title_id": null}` for a fresh guild. The first
  field is an array of unique strings using the existing profile ID grammar;
  decode as a set and write in ID order. The second is `null` or one string
  present in that set. Require both keys and reject extra keys, wrong types,
  malformed IDs, duplicates, and equipped IDs outside the set.
- Decode the same `guild_record` format in v5 and v6. Normalize v4 with the
  existing empty-record migration, and v4 and v5 with empty `guild_honors` in
  memory; write v6 on the next scoped save. Reads alone never rewrite. Keep
  unscoped v1–v3 behavior unchanged. Preserve unknown but well-formed earned
  IDs and the matching equipped ID if a newer or older catalogue no longer
  presents them. Render no title for an unknown ID, and let the player clear
  or replace it. Do not infer missing history.
- Grant awards by union, never by recalculating away the guild's past.
  Threshold changes do not remove an award or unequip a title. Keep titles
  equippable at lower earned ranks after earning a higher one. New ranks do not
  auto-equip; keep the existing title. Equip or clear by explicit action, using
  the locked profile mutation and validating the latest guild identity and
  earned set; no board renewal, payment, guild rename, or receipt change.
- On a stock return, evaluate once against the post-merge guild record and
  persist new awards in the same locked write as the record, payout, receipt
  and next board. That evaluation also catches up any eligible recorded
  history; it does not trigger a second award mutation or notice after return.
- Launching into an existing stock guild or explicitly choosing **Reload
  profile** after a profile error runs award reconciliation after board
  preparation. Reread the same guild under the profile lock, union newly
  eligible IDs, and write only if the earned set changes. Invoke this for
  those entry reasons explicitly, not from the shared board renderer or
  from every call to the commission hub. Creating a fresh guild initializes
  the empty fields; completing or skipping the founders' drill, leaving a
  practice replay, Back navigation, and conflict recovery do not reconcile.
  Conflict recovery may reread and display already saved awards. A catch-up
  failure does not block the board: retain the last confirmed earned set,
  leave unconfirmed titles unequippable, and try again at the next qualifying
  entry or return. Show a nonblocking board and register status, `Couldn't
  update guild honors. Commissions are still available.` Make the specific
  profile diagnostic and existing recovery guidance available from the
  register; do not offer a new write trigger. For a rank whose confirmed
  record already meets the threshold, display `Requirement met · award
  not confirmed` instead of an ordinary locked `35 / 35` row. No award
  mutation from render, preview, practice, standalone, or custom content.
  An unrelated custom save write must preserve scoped award fields.

## Guild book experience

### Find the register

On the Commission Board, add **Guild honors** to the footer's utility group
beside **Play set** and **Replay practice**. Don't squeeze another action
into the masthead or put it in the commission-card focus chain. At compact
sizes the utility group may wrap while keeping the commission actions and
the book's Help and Options reachable. Leave initial focus on the first
commission. Only stock campaign books show the utility.

The Commission Board's existing guild-name block shows the active title as
one subordinate line, never as part of the stored name: `The Last Lantern`
above `Goblin Slayer II`. No title means no reserved blank line on the board.
Keep the name visually primary and use the existing wrap or ellipsis rules
for narrow layouts. Don't carry the title into hero names, battle labels,
receipts, or anywhere that expects the actual guild name.

### Browse, preview, and equip

Use the existing illustrated book materials, typography, focus treatment,
and button styles. This is a working register, not a trophy wall. At wide
sizes, place one scrollable register on the left and a reading/action leaf
on the right, borrowing the Guild Petitions pattern. Divide the register into
**Slayer titles** and **Other titles**, with each group in the authored order
above. Show only discovered entries. Each row has its name, strongest earned
rank or next threshold, and a text **Equipped** marker where applicable. Do
not create 24 duplicate ladder rows or a wall of locked silhouettes.

Selecting a row previews its details without writing anything. For example:

```text
Goblin Slayer
Defeat goblins in stock campaign commissions.

I     Earned                 10 recorded kills
II    Equipped               35 recorded kills
III   72 / 100 recorded kills

The Last Lantern
Goblin Slayer II
```

For thresholds not yet earned, say `72 / 100 recorded kills`, not `72
lifetime kills`. Once all ranks are earned, say **All ranks earned** and do
not invent another goal. Each family uses short, authored requirement copy
that describes its actual members without naming unencountered story variants.
For *Raider Slayer*, use `Counts certain raider foes. Goblins don't count,
even when a field report calls them raiders.` Where names will help, show
only names whose IDs already contributed recorded credit. A single title
uses the same detail area without rank rows.

Choose an earned rank to preview exactly how it would look under the guild
name. On first open, select the equipped family and rank when known;
otherwise select the first earned family, then the first discovered family.
Default to the strongest earned rank for a newly chosen family unless the
currently equipped rank belongs to it. An explicit **Equip title** action
saves the previewed rank. A locked rank shows progress and cannot equip.
Keep **Remove title** available from the current-title area whenever a
selection is stored, independent of the row being browsed. **Equipped**
describes confirmed save state, not the preview. A normal successful write
confirms the requested selection. For an ambiguous result (such as lock
cleanup failing after publication), read the canonical scoped profile and
check the same guild's current selection. If it matches the request, show
the confirmed selection; if it differs, show the confirmed current selection
and say `The current title is different. Review it and try again.` Only a
known pre-publication failure may say `Title wasn't saved. Try again.`
If readback cannot confirm the same guild's state, show `Couldn't confirm the
guild title.` Offer **Reload title**, a read-only check of the same scoped
guild that does not run award reconciliation. Mark the selection unconfirmed,
don't show a stale title as equipped on either page, and require a successful
canonical read before another title write. Preserve the preview where it still
makes sense.

No discovered entries is a legitimate empty state:
`No honors recorded yet. Titles appear as your company defeats enemies and
returns to the guild.` Put the Back action in the same place as on other
book leaves. On narrow windows, use the spread as long as text and actions
fit; otherwise make list and detail two views of the same page. Detail Back
returns to the previously focused row and scroll position. Page Back
returns to the Commission Board with focus on **Guild honors**. Preserve
the original board generation if still current; if another instance has
advanced it, show the latest canonical saved board instead of resurrecting
the stale offers. Back neither renews the board nor reconciles awards. Keep
the title actions outside the detail scroll area. Tab and Shift-Tab move between
regions; Up, Down, Home, and End navigate the register. In a split layout,
enter on the list with focus on the selected row (or page Back if empty).
Arrows only move the cursor; Enter or a row click opens detail, with focus
on **Back to register**, never on **Equip title**. The detail Back action
restores the row and scroll position. In the spread, focusing a row may
preview detail without moving focus. Reuse existing
focus actions and visible Back controls without assuming controller-specific
prompts. Don't rely on color, embossing, hover, or sound to distinguish
earned, equipped, and unearned ranks. Expose the full text of visibly
shortened title labels. No new illustrations or badges are required.

### Announce once, on confirmed return

Never interrupt a round, debrief, or unrelated book page with an award modal.
After a confirmed return, reuse the board status area below the masthead:
`New guild honors: Goblin Slayer II and 2 more.` Use highest newly earned rank
per family in that notice; **Guild honors** opens the normal register.
Likewise, when a stock entry reconciliation earns titles from recorded play,
show one grouped notice: `Your guild record earned 4 titles.` This is not a
claim action and does not equip anything.

The notice is a convenience, not durable unread state. The locked mutation
returns a transient list of `newly_earned_ids`: candidate IDs minus the latest
earned set read under that lock, only after the operation's own successful
write. Keep it out of the serialized profile and receipt. A no-op or
already-settled return yields no delta. Never diff a stale UI snapshot against
a reloaded profile: a newer save may include awards from elsewhere. Receipt
readback confirms settlement, not the delta. If the write result is ambiguous
or a conflicting return is discarded, omit the notice. Keep at most one batch
for the current board visit, without changing initial focus. Don't repeat
that batch on navigation, reload, or a later retry; a reload that grants a
genuinely new batch can announce that batch. Saved awards remain in the
register. No saved notification queue or acknowledgment is required.

## Verification for implementation

- Evaluate controlled record fixtures immediately below, at, and above the
  cutoffs. Exercise overlapping families, different variants, multiple ranks
  at once, rare singles, and large sums. Compare the authored slate to the
  agreed families; verify each counted ID resolves to a stock enemy.
- Load a populated v5 guild and reconcile all qualifying ranks without another
  outing. Reopen with no new awards, preserve a chosen lower rank through later
  awards and rule tuning, and clear back to the original name. Cover a fresh
  guild, migrated v4 without old counters, an unscoped guild, and a retained
  unknown equipped ID. No change to pay, recruit state, board or receipt from
  title actions.
- Confirm a stock return at two thresholds, including when earlier kills
  survive a later loss or forfeit. Check the canonical save after failed
  publication, retry, and conflict. No unconfirmed honor, duplicate award,
  or extra credit from practice, custom, or standalone play. Verify initial
  load and explicit profile reload can reconcile, ordinary Back and practice
  exits never do, and stale-screen profiles cannot announce someone else's
  awards. Exercise an ambiguous publication without claiming it failed.
  Block catch-up with an existing save lock: the board remains usable, the
  register shows the diagnostic and distinguishes a met-but-unconfirmed
  threshold, and no new write action is offered.
- Exercise the book at `1280 × 820` and `960 × 615`, the existing desktop and
  compact regression viewports, with an empty guild, a long name and title,
  and a fully discovered register.
  Capture the board, list, and long detail; check usable focus and visible
  actions. With keyboard alone open the leaf, preview without writing, equip
  a lower rank, return to the same board if unchanged, and clear the title.
  Advance a test guild's board from another instance while the register is
  open; Back shows the newer saved offers with focus on **Guild honors**
  without generating a replacement board. Verify
  disclosure text, scroll/focus restoration, save-error behavior, and a
  single non-modal summary for a multi-award catch-up and return.
