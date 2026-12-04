---
title: Guild achievement catalog and toasts
date: 2026-12-04
status: approved
tags: [achievements, guild-book, notifications, ux]
modules: [guild, expedition, guild-book]
related: [.lore/work/design/guild-achievements-and-titles.md, .lore/work/design/guild-record.md]
---

# Guild achievement catalog and toasts

## Decision

Guild honors has two jobs: show what the guild can earn or has earned, and
provide access to the rewards it has earned. One catalog entry serves both.
The toast marks the moment; the book is where the player finds the award
again. There is no separate rewards inventory or all-time stats page.

This extends the existing [Guild honors design](guild-achievements-and-titles.md),
which only showed discovered titles and earned vignettes. It does not change
the award criteria, recorded history, save format, or settlement boundary.
Start with the current 32 title awards and *Not So Bad*. No new achievements,
vignettes, story arcs, currency, telemetry, or gameplay perks are included.

## Catalog and reward actions

Open **Guild honors** from the Commission Board as today. Keep the existing
register and detail treatment, with **Slayer titles**, **Other titles**, and
**Vignettes** in that order. All stock entries are present from the first visit,
even on a fresh guild. Keep one row per Slayer family for scanning; the detail
leaf shows all three ranks as separate awards, each with its own icon and full
name. Singles and the vignette get one row each. Keep authored order when
earns happen; don't reshuffle the rows under focus.

| State | What the catalog shows | What the player can do |
|---|---|---|
| Public, unearned | Icon, full name, requirement, current recorded progress, **Not earned** | Inspect. No reward action. |
| Hidden, unearned | Icon and full name only | Read the identity. No requirement, hint, progress, lock explanation, preview, or reward action. |
| Earned title | Icon, name, requirement and **Earned** or **Equipped** | Preview and explicitly **Equip title**. **Remove title** is available for the current title. |
| Earned vignette | Icon, name, requirement and **Earned** | **Open vignette** in the same book flow, with its existing Replay and Close. Close restores the originating catalog focus and scroll. |
| Earned, no associated reward | Icon, name, requirement and **Earned** | No action is needed. This state is available to future awards, not new content for this release. |

Configure *Not So Bad* as hidden until earned. Other current entries are
public. A public criterion can still use spoiler-safe wording, for example
`Counts certain shield-bearing foes` rather than enumerating unencountered
story variants. Hidden means **hide the conditions**, not hide the name or
replace the icon with a question mark. Use the same name and icon before and
after earning. The icon and name must not give away the hidden scene or
condition. Earning it may reveal `Finish 3 commission wins with Marta and
Edwin together` and the **Open vignette** button. Do not show an enabled
action, a disabled teaser button, or dialogue before earning.

For a public rank show `27 / 35 recorded kills`, not lifetime stats. Each
rank detail can show its own threshold; the family row should name the
highest earned rank or the next threshold, not display three competing
progress bars. Hidden, unearned ranks do not contribute a counter or
threshold to that family summary. Keep **Equipped** visible even when a
higher rank is earned.
If a requirement is met but a save problem leaves the award unconfirmed,
show the existing nonblocking diagnostic and do not make the reward usable.
A hidden unearned entry keeps its disclosure boundary even during that error.

In the spread, row focus previews without activating a reward. Keep the
existing two-view layout below 820 logical px: arrows move the list cursor
and Enter opens inspectable details; a separate action equips or opens the
reward. An identity-only hidden row stays in the reading order but doesn't
open a blank detail leaf. **Back to register** restores the row and scroll.
On entering Guild honors, keep the current valid selection if returning from
a reward. The first visit after an earned toast selects its exact award ID,
not just its family. For a ranked title, put keyboard focus on the family
row and seed the detail preview with that rank instead of the equipped one.
In the narrow layout, Enter on that row opens the same seeded rank. The
equipped title never changes without **Equip title**. A vignette lead
selects its entry, not **Open vignette**. Otherwise choose the equipped
title, first earned entry, then first inspectable entry. With nothing
earned, the register is still useful and navigable. Logical fixture sizes
are not physical window breakpoints. The shipped project keeps its
1280 × 820 logical canvas and scales it to the window or browser surface,
with letterboxing as needed. This change does not introduce physical
resize reflow.

## Icon direction and delivery

Use small bookplate stamps: strong ink silhouettes, a quiet border, no
shorthand that depends on color, and no rendered words. Target a 28 px list
slot with a larger impression in the detail leaf. All 33 awards get an icon.
A Slayer family's artwork can be shared; rank is a visible I, II, or III in
the same part of the stamp on each award icon. The full award name and rank
remain adjacent text for accessibility. Hidden awards use their normal icon,
not dimmed beyond readability or replaced with a placeholder.

| Group | Motif direction |
|---|---|
| Goblin, Bruiser, Grunt, Archer | Goblin ear silhouette, dented gauntlet, plain footman's helmet, fletched arrow |
| Harpooner, Hookhand, Raider, Slayer of Slayers | Barbed harpoon, open hook, wagon wheel, scored slayer shield |
| Tall Order, No More Encores, Shield Complaint Department, Three Points of Disagreement | Tall boot, muted drum, dented shield, three spear tips |
| Duel Process, The Other Company, Collections Department, Out of Office, Permanently | Crossed foils, mirrored crests, ledger clasp, empty captain's chair |
| Not So Bad | Two simple overlapping camp cups. No faces, pose, equipment, or scene detail that implies the requirement. |

Author 17 base marks, then compose them with rank text where needed. Use the
base motifs and stable icon IDs across catalog, toast, and reward details;
do not generate files dynamically at runtime. Store accepted editable marks
and provenance under `assets-source/achievements/` and package their Godot
textures under `assets/achievements/`. The current export presets include
runtime resources and exclude `assets-source/`. Verify real book-size samples
in the incumbent parchment palette before approving the icon set. This design
authorizes no icon generation or asset integration.

The authored stock catalog supplies a boolean `hidden_until_earned` on
each award definition, defaulting to false. Keep icon metadata in a separate
presentation map: one stable `icon_id` per family or single-entry ID, mapped
to a packaged motif texture. The normalized view supplies one descriptor per
award (motif and optional rank). Do not read or validate this map in the
locked award/economy path. A missing map, missing entry, unknown `icon_id`,
or unloadable texture uses one deterministic neutral ink mark and keeps the
name and action readable. Settlement must still accept an otherwise valid
award. A shipping check, not settlement, rejects incomplete mappings, bad
rank presentation, or missing packaged assets. No icon data enters the save.

## Toasts: reached now, earned on return

Show a single, non-modal paper slip at a time, separate from help hints.
It never steals focus, pauses the game, catches pointer input, or adds a
reserved row to the book. On the Commission Board, temporarily use the
existing footer-note space beside **Guild honors**. At the three logical
fixture sizes keep the same footer height. In cramped space drop the
extra-award count first, then use a short criterion, for example `Not So Bad · 3 wins together`
or `Goblin Slayer II · 35 goblins`. The lead icon, exact name, and a short
recorded deed must remain readable; give the full criterion in accessible
text. Do not substitute a generic `N new guild honors`. Below the verified
widths, wrap the temporary slip in the note area rather than cover controls
or clip the lead. Restore the mission-count note when it fades.
On an intermediate debrief or route report, anchor the slip outside the
reward and route actions. If there is no safe position on that page, skip
the provisional slip. The confirmed toast matters more than an overlay
that hides a choice. Use an icon, status text, and associated name, with no
sound or flashing required.

| Moment | Toast | Source of truth |
|---|---|---|
| First safe intermediate book screen after a committed threshold crossing | **Milestone reached: Goblin Slayer II**. `Awards are saved on return to the guild.` | Provisional results of this stock outing, not the canonical earned set. |
| Successful confirmed return | **Earned: Goblin Slayer II** or **Vignette unlocked: Not So Bad** | Only the exact `newly_earned_ids` from this confirmed write. |
| Stock entry catches up recorded history | **Earned from your guild record: Not So Bad** and its recorded deed, such as `3 wins together` | Only the exact IDs granted by that confirmed reconciliation. The lead and deed stay visible; `+N more` is optional. |

Do not show pending news during Forecast or mid-animation. At an accepted
[`Adventure.settle_mission`](../../../games/company-of-unlikely-heroes/expedition/adventure.gd#L259)
transition, compare eligible IDs calculated from the departure guild record
plus the run's committed delta before and after that mission. Use detached
records and the existing evaluator; a projection that cannot merge safely
produces no pending notice. Exclude IDs already earned at departure or
already shown for this attempt. Unconfirmed hidden awards never enter pending
batches; they still participate in eligibility and can appear after a
confirmed grant. A new intermediate result can show newly crossed ranks,
whether it leads to a debrief or directly to a route report. Register the
pending batch against that exact destination page. The mission transition
can mount the page before installing its final-action replay overlay. Wait
until replay has finished or been dismissed and the same page instance
is still active before showing, announcing, or starting the timer. Drop the batch
if the page changes or play goes straight into another battle. Only
confirmed awards need to survive those transitions.

On a terminal result, do not show a second provisional slip a click before
**Return to guild**. Show the true award on the board after return instead.
That is when *Not So Bad* unlocks after the third completed victory. Earlier
committed qualifying kills can still earn on a settled defeat or forfeit
under the existing record rules. No credit comes from practice, standalone
play, custom missions, or a discarded forecast.

Pending does not enable the reward, persist any receipt, or claim anything
was earned. If the player abandons the run, or settlement cannot be
confirmed, drop its pending notices on leaving that run. A confirmed
settlement replaces pending with the true awards, even if the pending
prediction differed from the latest saved record. Already-settled retries,
conflicts, failed saves, and ambiguous readback without an exact delta
announce no newly earned awards. Use the existing failure/status messages
for save recovery. Never infer credit from the UI's stale profile.

Batch each intermediate result or confirmed transaction into one toast.
Within a Slayer family show the highest new rank. Lead with a vignette
unlock when present, otherwise use authored order. Show the lead and
`+N more` for the remaining display entries; the count is families and
singles, not suppressed lower ranks. Keep full individual ranks in the
catalog. A confirmed toast always connects the lead to its criterion, such
as `3 recorded wins with Marta and Edwin`. Use record-based language for
both confirmed return and entry: settlement can grant awards using prior
history as well as this outing. The exact write delta identifies awards
newly granted, not which outing caused all of their qualifying deeds.

Show a pending slip for up to 5 seconds and a confirmed one for up to 10,
or until the player changes screens. Keep the confirmed lead available for
the first Honors visit from that board even after the slip fades. Clear it
after that visit or when leaving the board flow; it never equips or opens
anything automatically. Drop pending state on return, abandonment, or
recovery; keep save errors in their existing status treatment. Do not replay
toasts on ordinary navigation or store unread state. Replace the current
inline success notice with this one toast; retain actual warnings and
receipts as status content. **Show hints** controls tooltips, not these notices.

Use a book-level notification presenter with one timer, read-only data, and
stock flow events; use the accessible notification path supported by the
game's Godot version. Expose equivalent status and full names as text, do
not rely on a grade color or sound, and preserve focus. The catalog always
remains an accessible way to confirm what was saved after a toast disappears.

## Verification for implementation

- A fresh guild lists 32 title awards and one vignette, including locked
  *Not So Bad* with its real name and icon but no requirement, progress,
  caption or action in the visual or accessibility tree. Confirm unlocked
  views only expose controls for the correct reward type. Equip a lower
  title, earn a higher one without replacing it, and open, replay, and close
  the vignette without changing profile bytes.
- At a committed intermediate mission transition, cross two ranks and a
  second family; show one pending batch linked to that result. Reopen the
  same page or continue without a new threshold and observe no new pending
  batch. Exercise a final-action replay that finishes, is dismissed, and is
  abandoned by changing screen; the batch appears once on the same page or
  is dropped, never invisibly timed under replay. Check a route without
  a debrief, an immediate next battle, Forecast-only kills, and a hidden
  threshold crossing with no pending disclosure. A terminal third shared
  victory or forfeit with earlier kills announces only awards actually
  earned on confirmed return.
  Abandoning an unreturned run grants nothing.
- Confirm that a successful return uses its own award delta, not the pending
  set or cached screen state. Exercise mixed catch-up, retry, conflict, and
  a failed or ambiguous write. Profile bytes and exact IDs, not screenshots
  alone, establish that awards are granted once and rewards stay gated.
  At `720 × 615`, verify that a mixed catch-up on stock entry still shows
  its exact lead and short recorded deed and selects that award on the first
  Honors visit after the notice. An overflow count may be omitted.
- Inspect rendered logical-viewport captures at `1280 × 820`, `960 × 615`,
  and the existing `720 × 615` split fixture. Verify all icons resolve and
  rank marks are legible at actual size. Exercise a missing texture and a missing mapping;
  the fallback still appears and the same return still settles correctly.
  Use keyboard only to browse locked entries, use each reward, and return
  to the same row. Announce rank II with rank I equipped and verify both
  wide and narrow flows preview II without changing I. Verify toast contrast,
  narrow lead-and-deed fit, wrap, expiry,
  non-interception, and unchanged painting space with **Show hints** both on
  and off. Separately open a real `960 × 615` native window or equivalent
  browser canvas using the shipped scaling settings. Inspect the scaled wide
  catalog and an active toast for readable name, deed, and reward controls,
  no clipping, and normal keyboard focus. Don't count a logical fixture as
  that check or expect a physical resize to select the split layout. Verify
  the packaged icon files reach native and Web exports.
