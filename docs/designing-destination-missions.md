# Designing destination missions

Use this guide for the named job that ends a commission. Use
[Designing balanced road missions](designing-road-missions.md) for the choices
at forks and [Designing commission tiers](designing-commission-tiers.md#slot-schedule)
for the slot schedule.

A good destination makes the job worth taking and gives the company a fair
chance to read the danger, change its plan, and finish what it came to do.
The player chooses the destination before recruiting. Both roads at the last
fork lead there. The party brings its wounds, standing orders, and outing
upgrades, but has no next battle to save HP for.

## The current destination baseline

On a tiered
[commission board](../games/company-of-unlikely-heroes/expedition/commissions.gd),
the two five-mission offers have distinct T3 destinations, and the ten-mission
offer has a T6 destination. Only reports with `destination_descriptors` are
eligible. The board does not fill empty slots from the other tier: a tiered
catalog needs at least two T3 destinations and one T6 destination. Custom
catalogs that do not opt into tiering still draw all three distinct destinations
from one unfiltered pool. A tier sets where the job appears, not whether it
is balanced. Test each stock destination at its intended commission length.

These are the nine stock destinations. Use the row that asks for a similar
decision as a comparison, not as proof that either mission is balanced. Rules
below come from the linked mission data and the
[objective handlers](../games/company-of-unlikely-heroes/rules/frontier_objectives.gd),
[behaviors](../games/company-of-unlikely-heroes/rules/behaviors.gd), and
[round resolver](../games/company-of-unlikely-heroes/rules/rules.gd).
Every destination loses on a company wipe.

| Stock destination | Rule and tactical decision | What to check |
|---|---|---|
| **The Unwelcome Guest** ([`unwelcome_guest`](../games/company-of-unlikely-heroes/content/missions/destinations/unwelcome_guest.json), T3) | The troll follows the nearest living hero and stops adjacent. It must finish outside the square alive. Lure it or shove it; damaging orders can spoil either plan. | Compare a shove with a lure that needs no specialist. Preview a lethal standing attack and check that rearranging the party or changing orders prevents it. Test a dead troll outside the boundary as a loss. |
| **The Great Sheep Escape** ([`great_sheep_escape`](../games/company-of-unlikely-heroes/content/missions/destinations/great_sheep_escape.json), T3) | All three sheep must be alive in the east pen together. Unpenned sheep react at round end to the nearest living non-sheep character within two tiles, including the opposing shepherd. Penned sheep no longer flee. Decide whether to change the flock's approach or take the shepherd out of the way. | Compare two approach angles, including a blocked escape where a sheep can sidestep toward the pen. Check that Forecast shows which sheep scatter and that losing even one ends the mission. |
| **The Wrong Side of the Door** ([`wrong_side_of_the_door`](../games/company-of-unlikely-heroes/content/missions/destinations/wrong_side_of_the_door.json), T3) | Any living character can hold C2 to keep D3 open. One living hero must reach F3. Rear waves attempt A1 and A5 in rounds 3, 7, 11, and so on. Choose when to protect or replace the holder and when to send the runner. | Forecast an early holder moving or falling before a later hero crosses. Compare holding, replacing, or leaving the plate after passage. Block one rear entry and check that it doesn't queue. |
| **The Last Wagon** ([`last_wagon`](../games/company-of-unlikely-heroes/content/missions/destinations/last_wagon.json), T3) | A living wagon must reach G3. At round end an adjacent enemy stalls it; otherwise it can take one step along an open route. Raiders target it, and another attempts F1 every fifth round. Decide whether to clear an adjacent threat now or intercept the next one. | Compare a displacement that buys a wagon step with an attack that leaves the raider adjacent. Check friendly traffic, renewed pressure after a delay, and wagon destruction. Track wagon HP separately from hero HP. |
| **Hold the Line** ([`hold_the_line`](../games/company-of-unlikely-heroes/content/missions/destinations/hold_the_line.json), T3) | One hero must survive round 8; kills are optional. Reserves arrive in rounds 3, 5, and 7, and blocked reserves wait. War Drum can chip heroes without being reflected. Decide whether to remove a threat, shelter, or give ground to keep someone standing. | Try a retreat as well as a defense. Unblock a delayed entry and see when the reserve can act. Check who can survive the last beat and that a wipe in round 8 is still a loss. |
| **The last ferryman** ([`company_rescue`](../games/company-of-unlikely-heroes/content/missions/destinations/company_rescue.json), T6) | Lead the living Ferryman to the safe bank. On his own move he can reach the column of the leading living hero, even on a different row, but cannot pass it or walk through an occupied tile. Harpooners attempt the near corners every sixth round. Decide when to lead, clear the lane, or protect the Ferryman; Marta can directly Heal him if equipped with Heal and in range. | Compare stepping east with stepping aside. Forecast a Harpoon pull and a Heal, then check whether the delay opens the party to the next wave. Clearing enemies alone is not a win; test the Ferryman falling as a loss. |
| **The Bridge Is Out** ([`bridge_is_out`](../games/company-of-unlikely-heroes/content/missions/destinations/bridge_is_out.json), T6) | One living hero must reach G3. Raiders crack sections of C2 through C4, then drop them on a second hit, defeating occupants. Further saboteurs are due at G4 from round 5 at four-round intervals; blocked entry waits. There is no round limit. Race the crossing or spend commands interrupting sabotage. | Compare an unassisted rush with delaying a saboteur before its turn. Check previewed cracks and drops, and whether a lost lane leaves another route or triggers the severed-crossing loss. |
| **Don't Wake the Giant** ([`dont_wake_the_giant`](../games/company-of-unlikely-heroes/content/missions/destinations/dont_wake_the_giant.json), T6) | A living hero must end the round on G3 with noise at most 10. Moves and holds are silent; ordinary executed hero abilities add 2, performances 3, and noisy enemy abilities add 1. A round without hero noise subtracts 1, to a minimum of 0. A goblin attempts G1 every fifth round. Decide when an ability is worth the noise and when to switch orders or wait. | Forecast stepping onto G3 with and without noisy standing orders. Test exactly 10 and above 10 at round end, including a quiet hero round with enemy noise and a wait that exposes the party to a wave. |
| **The Unfortunate Ritual** ([`unfortunate_ritual`](../games/company-of-unlikely-heroes/content/missions/destinations/unfortunate_ritual.json), T6) | All three circles need living occupants at the end of two consecutive rounds. Enemies and summons count; a gap resets progress. Waves attempt entry in rounds 3, 7, 11, and so on, alternating west then east. Decide whether to use an enemy as an occupant or remove it and cover that circle yourself. | Check a round where standing orders leave a circle open and break the streak. Compare replacing the occupant with accepting a reset, and check both wave sides and skipped blocked entries. |

Read the data and handlers together when verifying this table. Some current
copy still describes earlier tuning: the Gate and Ritual wave descriptions,
the Wagon cadence, and the Giant noise limit and cadence do not consistently
match the effective rules. Check those surfaces in the game; don't use copy
or an old scorecard as the rules reference.

## Rules for designing a destination

1. **Let the job dictate the decision.** State what would make the player
   reconsider midway through. Write two legal example rounds: one where the
   best use of the single direct command is objective progress, and another
   where it is defense, recovery, or no override at all. Name what the other
   heroes do under their standing orders. A new objective should change what
   players try to do, not just what the victory screen says.
2. **Make timing and outcomes explicit.** Name what wins, what loses, when
   each is checked, and what counts: deployed heroes, enemies, summons,
   subjects, or forced movement. Say what happens if victory and failure line
   up in the same round. Stock outcomes are checked after round effects;
   a wipe or handler-specific failure takes priority over victory. A gate
   can still close within initiative, and arriving at the treasure doesn't
   end the round. Show the board state, the forecast change, and the outcome.
3. **Budget attention, not just rounds or HP.** Count the direct commands
   needed to make progress and where standing orders can take over. Mark the
   first round where a threat demands a response. Chip damage matters when
   it forces a choice between progress and protection. A stalled objective
   can cost both HP now and another wave later. Check how waves join remaining
   threats and whether blocking entry skips a wave or merely postpones it.
   If there is a clock, show the slack on an ordinary route. If there isn't,
   check that waiting is neither free nor an unavoidable spiral.
4. **Give the company a way back into the plan.** Compare the cheapest
   sensible win with one disrupted route: a lost holder, a stalled escort, or
   a misplaced runner, for example. Show what the company can give up to
   recover. Not every mistake needs to be recoverable. Test ordinary movement
   and a plausible starting company before relying on a particular hero,
   learned order, or reward. Let specialists offer a better answer without
   making them the hidden price of entry.

## Evidence to bring to review

| Check | Evidence |
|---|---|
| **Isolated rules and counterplay** | Use a [standalone stock launch](../games/company-of-unlikely-heroes/README.md#launch-a-standalone-mission) or a controlled fixture. A plain standalone starts with fresh guild kits, not your profile or road state. Record the mission ID, deployment order, kit, and orders. Save a baseline Forecast and two legal responses with different costs. Commit the key rounds and confirm the same timing and outcomes. |
| **Real commission arrival** | Test the commission length for the intended tier. Record the seed, length, route, recruit and deployment choices, entry HP by hero, loadouts, orders, and rewards. Try more than one legal company, including a plausible wounded arrival and a better-prepared one. Compare rounds, direct commands spent on progress versus protection or recovery, falls, and actual terminal HP. Record subject HP and objective progress separately where relevant. There is no next-leg HP at the destination. |
| **Scripted screen** | Use the [rules probe](../games/company-of-unlikely-heroes/tools/road_balance/README.md) with `--suite destination` for reproducible, isolated cases. The default cap is **20 rounds**, not a mission deadline. Compare `objective_first` with the combat-focused policies and inspect raw objective events. Orders stay fixed and the objective policy looks one round ahead. A cap is inconclusive; a policy loss says what that setup and policy did, not what a player can do. |
| **Player judgment** | Ask what the player thought would win, which threat changed the plan, and whether recovery looked possible. Note whether the briefing prepared them and whether they would choose the job again. A scripted win establishes a route, not that the fight is fair or enjoyable. |

## Write the listing and brief, then review the board

- **Commission listing (`olr-9yv`):** Write each `destination_descriptors`
  variant as a small story. What happened, who needs the company, and what
  might be lost? Flag constraints that matter to recruitment or preparation
  without spelling out the solution. For example: “The village is waiting
  for its last wagon of supplies. Raiders are closing in; get it home before
  they wreck it.” Read every variant on the actual commission board.
- **Battle brief:** Give the exact win and loss conditions, timing or wave
  triggers, and any unusual targeting or movement rule. Keep the brief,
  progress readout, tile inspection, and Forecast consistent with runtime.
  Use the [catalog guide](../games/company-of-unlikely-heroes/content/README.md#authoring-commission-reports)
  for report and deployment fields.
- **Art and objective readability (`olr-9em`):** A
  [destination painting](../games/company-of-unlikely-heroes/assets-source/guild-book/destinations/README.md)
  introduces the place; it is not a tactical map. If there is an illustrated
  field report, use the [child-scout sketch style](designing-road-missions.md#design-the-field-report-image-with-the-mission)
  and show a truthful observation, not the solution. On the battle board,
  distinguish a deliberate tactical marker, such as a circle boundary or an
  exit flag, from a placeholder for a physical subject. A lone `T` can mark
  a cell without making a treasure readable as treasure. Record the mission,
  element, current display, and proposed asset or marker change. Check the
  objective at play size and with Forecast overlays, including any change of
  state, such as a cracked span or stalled wagon.

## Review before adding a destination

- **Design:** Keep the premise, intended tier, two example rounds, recovery
  case, and closest stock comparison together.
- **Rules:** Check a full win, each distinct loss, and the important
  same-round conflicts. Use controlled inputs for new rules and confirm that
  Forecast agrees with Commit.
- **Play and presentation:** Reach the destination in a real commission of
  the intended length and compare a different legal arrival at that length.
  Review all listing variants, the battle brief, and the
  objective on the rendered board. Record gaps rather than treating a tier
  label, a placeholder, or an automated scorecard as approval.
