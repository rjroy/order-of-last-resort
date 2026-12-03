# Ferryman stock rescue regression

From the repository root, run with a graphical Godot 4 display and a new,
empty directory for each capture command:

```sh
godot --headless --path games/company-of-unlikely-heroes --script res://tests/battle/ferryman_reactions_test.gd
godot --path games/company-of-unlikely-heroes --script res://tests/journeys/ferryman_rescue_scene_test.gd -- --output="$PWD/.lore/local/ferryman-rescue-capture"
godot --path games/company-of-unlikely-heroes --script res://tests/expedition/ferryman_adventure_scene_test.gd -- --output="$PWD/.lore/local/ferryman-adventure-capture"
godot --path games/company-of-unlikely-heroes --script res://tests/presentation/ferryman_impact_geometry_scene_test.gd -- --output="$PWD/.lore/local/ferryman-impact-capture"
```

## The shared rescue route

The standalone and commission captures share the same 21 direct commands,
with the Knight on Guard, the Healer on Support, and the Wizard on Hold.
Both cast actors are visible at opening. The standalone test checks normal
art binding, forecast and commit agreement, flinch on actual damage, travel,
and `safe_bank` on a victory that names the Ferryman and the actual landing.

| Rounds | Direct commands | What to see |
| --- | --- | --- |
| 1–4 | Healer moves to A4, then B4. Knight moves to C2 and pushes the crate. | The Ferryman takes his first step from B3 to C3. |
| 5–8 | Knight moves to B2, then B3. Healer heals the Ferryman. Knight pushes him to D3. | The far-bank Harpooner wounds the Ferryman, and the Healer buys him time. |
| 9–13 | Knight moves to C3 and pushes the crate again. Healer heals the Knight, then herself twice. | Guard reflects the far-bank Harpooner's shots until he falls. |
| 14–18 | Knight pushes the Ferryman, Healer heals the Knight, Knight moves to D3, pushes again, then moves to E3. | The Ferryman reaches F3 alive while the Knight crosses behind him. |
| 19–21 | Knight moves to E2, F2, then G2. | The Ferryman walks from F3 to G3 at 1/5 HP. His final round queues `travel` before `safe_bank`. |

The commission capture uses a stock catalog copy without story chains or
story reward reports. It removes the rescue report's destination descriptors
and sets the rescue to tier 1 without changing the encounter. It finds a seed
offering that road, recruits Knight, Healer and Wizard in an isolated guild,
and selects the report through the commission UI. On victory, it checks that
the commission leaves battle and retains the terminal replay. It watches at
normal speed without seeking or disabling the board process, and requires
the whole `safe_bank` clip to play and the overlay to close naturally.

## Related checks

The rule-emitted reaction test uses controlled positions and real potion,
Harpoon, movement and Wizard Blast resolutions. It checks flinch, lethal down,
knockdown and subsequent recovery, a Boot Toffee blocked move and Pocket
Paramedic's zero-damage knockdown. It also checks custom art identity fallback.
The reaction regression also covers real same-round Jelly Knees, Harpooner hit
and recovery or death, so an already-prone actor cannot replay an upright-start
reaction.

The [impact geometry regression](../presentation/ferryman_impact_geometry_scene_test.gd)
is separate from the winning route. It compares rendered pixels against a
civilian-hidden reference at projectile flight, impact, later travel, and rest.
It checks the impact at the Ferryman's hit-time position, not at his later
destination.

## Route history

An early standalone route used a crate push and Wizard Pull and Blast. The
later shared route moved the Healer south for three rounds, then tried to move
the Knight to B3 in round 4. After the threat refactor in `6271ee1`, the
Harpooners prioritize reachable heroes before the Ferryman. The crate still
blocked C3 at the start of round 4 and the Ferryman still occupied B3. Those
older sequences are not current recipes.

Images are disposable diagnostic evidence, not runtime approval or evidence
of player enjoyment.
