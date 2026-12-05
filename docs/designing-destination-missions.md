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

## Build the mission from simple rules

**Define what must be true to win, not how the player must make it true.**
On a 5×7 board with one direct command per round, a move is worth asking for
when it changes the situation. If the danger is already solved and only
walking, waiting, or guiding someone tile by tile remains, end the mission
where the last meaningful choice pays off.

| Piece | Building blocks |
|---|---|
| **Objective checks** | Reach a tile or zone. Survive until a given round. Keep a person or object alive until a given round. Keep a tile or zone clear. Hold one or more tiles for consecutive rounds. |
| **Board and actor behavior** | Make a column impassable or block a crossing. Have an enemy prioritize a target or follow a patrol until something changes. Have an ally move toward a destination, ignoring or reacting to threats. Spawn an enemy at a marked entry. |
| **Connections** | **When** an event happens, change a rule. Apply a rule **while** a condition holds or **until** it changes. Finish one objective, **then** check the next. |

Use those rules to give the player options. Let a player bypass, redirect,
or fight a threat if the board supports it. A specialist can make one
answer easier without being the only answer.

- **The Unfortunate Ritual:** Hold three circles at the end of two
  consecutive rounds. Any living character counts, including an enemy or
  summon. Killing an enemy on a circle can make the job harder.
- **The Wrong Side of the Door:** The crossing is blocked while the plate is
  empty. Any living character can hold it. Get a living hero to the exit;
  the plate is not a key the runner has to collect.
- **The Great Sheep Escape:** Keep all three sheep alive until all three are
  in the pen. Unpenned sheep react to nearby characters, including the
  shepherd. Where the company stands matters more than who does the herding.
- **A Modest Retirement:** The dragon has to reach his roost, but there is no
  arrival deadline. Clear space for both halves of the dragon and keep
  enemies away. The question is how to make room, not how to move fast enough.

**Example, not a stock mission:** Reach the relic to pick it up, then get its
carrier to the exit. A guard patrols past the relic until a hero comes within
two tiles, then pursues. Another guard attempts to enter near the exit every
other round. Being spotted changes the fight, not the win condition: slip
past, draw the guard away, or take it on. Let someone else recover the relic
if the carrier falls, and skip blocked entries so deliberately occupying one
is a valid tactic.

**Use time to change the board, not to enforce a route.** Surviving until
reinforcements arrive is a win condition. An enemy arriving every other
round is pressure. “Reach X before round T or lose” is not a pattern for
new destinations. Give the company something it can respond to instead.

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
   reconsider midway through. From the same board state, show two legal plans
   worth considering and what each gives up. Name how each spends the single
   direct command, if at all, and what the other heroes do under standing
   orders. The plans need not be equally good. Don't close off a clever legal
   win just because it wasn't the expected one.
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
   Check what each timed event changes about the next decision. Once the
   tactical problem is solved, count any remaining commands that merely
   repeat a move or wait.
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
  variant as a short telling of the same story. What happened, who needs the
  Order, and why does it matter? Keep mechanics and recruitment advice out of
  the listing. For example: “The small village of Rai'ded Of Ten is under siege.
  Heroes are on their way. Until then, they need you.” Read every variant on
  the actual commission board.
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

- **Design:** Keep the premise, intended tier, objective checks, board and
  actor behaviors, two plans from the same board state, recovery case, and
  closest stock comparison together.
- **Rules:** Check a full win, each distinct loss, and the important
  same-round conflicts. Use controlled inputs for new rules and confirm that
  Forecast agrees with Commit.
- **Play and presentation:** Reach the destination in a real commission of
  the intended length and compare a different legal arrival at that length.
  Review all listing variants, the battle brief, and the
  objective on the rendered board. Record gaps rather than treating a tier
  label, a placeholder, or an automated scorecard as approval.
