# Harpooner stock rescue regression

## Run the stock rescue

From the repository root, on Linux with graphical Godot 4 and X11 or XWayland:

```sh
mkdir -p "$PWD/.lore/local"
run=$(mktemp -d "$PWD/.lore/local/harpooner-rescue.XXXXXX")
mkdir "$run/data" "$run/config" "$run/cache"
XDG_DATA_HOME="$run/data" XDG_CONFIG_HOME="$run/config" XDG_CACHE_HOME="$run/cache" \
  godot --display-driver x11 --path games/company-of-unlikely-heroes \
  --script res://tests/journeys/harpooner_rescue_scene_test.gd -- --output="$run/captures"
```

On another graphical backend, omit `--display-driver x11`. The capture
directory must be new or empty and under the ignored `.lore/local/`. The test
uses an isolated profile path and checks that standalone play does not write it.

The driver opens one stock `company_rescue` battle with the Knight on Guard,
the Healer on Support, and the Wizard on Blast Nearest. Each row below gives
the direct commands to commit in order; leave the standing orders unchanged.

| Rounds | Direct commands | What to see |
| --- | --- | --- |
| 1–5 | Healer moves to A4, then B4. Knight moves to C2 and pushes the crate. Wizard Blasts the crate. | Blast and Guard defeat the A1 Harpooner. Moving the crate clears C3 for the Ferryman, and the far-bank Harpooner pursues in rounds 4 and 5. |
| 6–9 | Healer moves to B3, then heals the Knight. Wizard moves to B2, then pulls the far-bank Harpooner. | Guard sends the round-6 ranged shot into the crate and reflects the next two ranged shots back at the Harpooner. After the Pull, he thrusts at the Knight on C2; Guard reflects the final hit. |
| 10–13 | Knight moves to B2. Wizard pulls the south Harpooner. Healer moves to A3. Knight moves to B3. | The Knight gets behind the Ferryman without moving into his occupied tile. |
| 14–20 | Knight pushes the Ferryman, then alternates stepping to C3, D3, E3 with another push from each tile. | The Ferryman reaches G3 at 5/5 HP in round 20 for a committed victory. |

The `ready`, action, flight and rest images show the normal board, not a
separate sprite viewer. The test checks that forecasting leaves the board
unchanged and plays no clips, then compares the committed state and events
with the forecast. It checks the Harpooner's action-time geometry, clip
binding, detached projectile and playback completion. The ready comparison
changes only the Harpooner's cast binding, leaving the Ferryman and the board
state intact. These are deterministic checks, not approval of the runtime
appearance or evidence of player enjoyment.

## Related cast checks

```sh
godot --headless --path games/company-of-unlikely-heroes --script res://tests/presentation/harpooner_binding_test.gd
godot --headless --path games/company-of-unlikely-heroes --script res://tests/presentation/harpooner_body_double_test.gd
godot --path games/company-of-unlikely-heroes --script res://tests/presentation/harpooner_corpse_playback_test.gd
godot --path games/company-of-unlikely-heroes --script res://tests/presentation/harpooner_projectile_tip_test.gd
```

The projectile tip registration belongs to the approved F11 detached prop and
is preserved by the cast packing recipe. The projectile regression checks that
its root starts at the hand and its tip, not the root, reaches the target.

## Route history

The driver originally reset the encounter for separate close, pursue, and
ranged/defeat captures. Commit `cdb713b` replaced those short controls with one
stock journey through victory. That journey's round-3 Pull targeted the A1
Harpooner (`near_north`). Since `635409e`, Blast Nearest favors enemies tied
with allies, so standing Blast defeats him before that Pull. Those earlier
sequences are historical, not recipes for the current stock launch.

Commit `2954eb1` replaced that route with a 13-round rescue. The threat
refactor in `6271ee1` made the Harpooners try heroes before the escort
subject. The old round-4 move to B3 then failed because C3 was still blocked
and the Ferryman had not left B3. The current route clears C3 explicitly.
