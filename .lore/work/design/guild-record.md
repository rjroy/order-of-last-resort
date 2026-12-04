---
title: Guild record
date: 2026-12-03
status: approved
tags: [guild-save, achievements, progression]
modules: [guild, expedition, rules]
---

# Guild record

## Decision

Build a local record of reusable play facts in each stock campaign guild's save before
building achievements. A later release should credit qualifying history the
guild has already recorded. The record must not depend on any current reward
definition, log export, or telemetry setting.

Keep one-off feats out of the record. When an achievement for *One Stands
Alone* or *I Didn't Even Touch You* ships, its rule can observe a committed
mission and mark its own stable achievement ID earned once. It doesn't need
a lifetime counter, and we don't promise credit for feats the game wasn't
watching for. The same principle applies to a particular skill combination
unless there's an independent reason to keep a reusable stat for it.

## What to keep

| Fact | Stored total | Meaning |
|---|---|---|
| Mission wins | By stable mission ID | One per won mission occurrence, including roads and finales. Keep variants under their own IDs. |
| Completed outings | By exact recruited roster | One per victorious finale. Sort the distinct stable hero IDs so deployment order doesn't change the lineup. A later rule for Marta and Edwin sums all recorded rosters containing both, regardless of the third hero. |
| Enemy kills | By stable enemy `character_id` | Count lethal HP loss of an `enemies`-team character credited to the `heroes` team, including company summons and Reflecting Aura as defined below. Variants keep their IDs; a later rule can group them. |

Keep known totals only, not individual mission histories, timestamps, turns,
builds, arbitrary combinations, or presentation text. Use nonnegative integer
counts, sparse maps for mission and enemy IDs, and unique roster rows
containing sorted hero IDs and their count. Persist unknown-to-the-current-
catalog IDs as history; renaming a display label does not change what it counts.
Use stable IDs or an explicit migration if an identity truly changes.

This buys retroactive credit for rules that can be answered from these facts,
not for every rule we might invent. A later arc can sum the recorded wins for
*Explosive Situation* and *The Veteran Explosive Situation*. The same record
cannot answer how many of those wins were achieved with Marta. Don't add that
cross-tabulation unless there is a decided use for it.

## Progress boundary

Build a small record delta for the active commission from committed play.
Apply it on a confirmed return to the guild, atomically with the usual
settlement. Count earlier mission wins and company kills even if the outing
later ends in defeat or forfeit; neither defeat nor forfeit adds a completed
outing. Only stock campaign commissions using the confirmed return receipt
earn credit. Don't count custom-catalog commissions (which only renew their
boards), practice, standalone missions, previews, or unfinished turns.
An outing that never settles contributes nothing.

Use the existing [lethal-hit path](../../../games/company-of-unlikely-heroes/rules/combat.gd#L237)
to increment a mission-local count on the living-to-fallen transition. Credit
the rules' source of the lethal HP loss, whether the effect is an attack,
retaliation, or sourced HP loss such as alchemy. Do not follow earlier actors
in the chain: an enemy bomber's blast does not count even if a hero set it off.
Misdirection and Body Double change the recipient, not kill credit.

Reflecting Aura is the exception: for the reflected portion only, credit the
unit whose aura reflected it, not the original attacker. Carry the aura
owner's identity from [reflection resolution](../../../games/company-of-unlikely-heroes/rules/statuses.gd#L326)
to the kill tally separately from the existing combat source. Overflow that
hits the ward keeps the original source. This accounting must not change which
unit deals damage for rules, presentation, or retaliation. Scripted falls
without a credited source, despawns, and objective removals are not kills.
Don't infer attribution from combat text or animations.

Keep the count on the battle state. Forecast can project it on a copy;
only the result accepted by [round commit](../../../games/company-of-unlikely-heroes/rules/rules.gd#L353)
carries it forward, and forfeit preserves earlier committed kills. Start
each mission with an empty count. At
[mission settlement](../../../games/company-of-unlikely-heroes/expedition/adventure.gd#L259),
merge that mission's counts into the active outing once, using the committed
mission ID and outcome to add its win if any. A final victory also records
the recruited roster. There is no mid-outing save to migrate.

Apply the outing delta to the latest profile within the existing
[locked return](../../../games/company-of-unlikely-heroes/guild/guild_profile.gd#L390),
before generating the next board. Use the same receipt identity and write as
pay and story wins, not a separate credit write. A retried confirmed return
must not apply the delta twice. If a write reports an error, inherit the
[existing return statuses](../../../games/company-of-unlikely-heroes/guild/guild_profile.gd#L432):
`settled`, `retryable`, `conflict`, and `unconfirmed`. A later return can
replace the receipt. Missing evidence does not mean this attempt failed,
and aggregate totals cannot prove that a particular attempt settled. Do not
infer a retry or a new credit path from the record.

## Compatibility and future use

Add a required `guild_record` object to story-scoped profile format v5. The
profile owns the version; the record needs no second version number. Use
`mission_wins` and `enemy_kills` maps and a `completed_outings` array of
`{hero_ids, count}` rows. In memory, counts are integers; on disk every count
is a canonical base-10 string (`"0"` or digits starting with `1`–`9`), not a
JSON number, to preserve the full `0` to `9223372036854775807` range. Reject
malformed v5 records and reject an overflowing settlement before writing
anything. Never reset or round existing totals to fit.

Read v4 as the same story-scoped profile with an empty record, preserving its
board snapshot, receipt validation, and all existing progression. Reading
alone doesn't rewrite the file; the next ordinary scoped write emits v5.
Unscoped saves still read v1–v3 and write v3 without a record. If an unscoped
guild joins the stock campaign through story-board initialization, give it an
empty record and write v5 then. Custom-catalog play adds no credit and must not
remove or zero the record from an already scoped profile.

Missing credit on an older save means no recorded evidence, not proof that
the player never did it. The initial migration does not import old counts:
pay and the latest receipt don't describe full history, and story wins remain
in their existing progression fields. Preserve the record through unrelated
profile saves and future migrations.

Future reward definitions read the current record when the guild loads and
after settlement. They use stable reward IDs so reevaluating the same facts
does not award duplicates. The save version governs data compatibility, not
which rewards a guild is eligible for. A newly qualifying arc may use the
existing board renewal flow; loading a save need not replace its current
offers. Existing story leads and roster requirements remain independent.

The record ships without a stats UI, cosmetics, achievement definitions,
vignettes, new arcs, or analytics. `olr-q95` can later observe the same
committed results for different questions, without becoming a dependency
or a second source of progression.

## Verification for implementation

- Settle an outing with wins on two variants and a lost finale. Read back the
  guild save: each variant has its own credit, the finale has none, qualifying
  kills survive the loss, and the lineup has no completion. Repeat with a
  forfeit after a settled road win.
- Win finales using the same heroes in two deployment orders and another
  roster sharing a pair. A read-only query over the saved rows should get
  two for the exact first roster and three for the shared pair.
- Use controlled combat cases for direct kills, company-sourced alchemy HP
  loss, and a lethal enemy attack reflected by a hero into an enemy. Each
  earns one kill. Assert no credit for lethal overflow from the original
  enemy attack, enemy-sourced blast deaths, scripted falls, or forecast-only
  kills. Exercise a terminal round and a mission that runs for several rounds.
- Retry the same return after success and exercise a failed write followed by a
  retry. Verify exactly one delta is visible after reload, alongside the
  usual payout and story results. Verify that conflict and an unconfirmed
  attempt with a superseded receipt do not get a second credit path. Also
  verify practice and standalone launches leave the record unchanged.
- Migrate a v4 fixture with pay, unlocks, story progress, a populated board,
  and a scoped receipt. Reading leaves the file untouched, and the next write
  preserves those fields while adding an empty v5 record. Verify a v3 custom
  guild stays unscoped and a later stock initialization starts an empty
  record. Verify custom play cannot change a scoped profile's totals.
- Round-trip counts above `2^53` and at the maximum in each aggregate. Reject
  malformed numeric encoding and verify that overflowing settlement leaves
  the previous profile bytes untouched.
- After recording play, reload and save through unrelated profile mutations
  and confirm the totals survive. Evaluate a test-only criterion introduced
  after the counts were recorded; it must qualify without another outing.
