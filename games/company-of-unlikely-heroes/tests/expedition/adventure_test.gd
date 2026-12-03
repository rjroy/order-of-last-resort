extends SceneTree

# Run: godot --headless --path games/company-of-unlikely-heroes --script res://tests/expedition/adventure_test.gd
# Commission transitions use controlled encounters; standalone recipes exercise authored boards.
var failures: Array[String] = []
var adventure: Script
var catalog: Script
var rules: RefCounted
var defs: Dictionary


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if not ResourceLoader.exists("res://expedition/adventure.gd"):
		failures.append("Missing adventure.gd")
	else:
		adventure = load("res://expedition/adventure.gd")
		catalog = load("res://content/catalog.gd")
		rules = load("res://rules/rules.gd").new()
		defs = catalog.read_default()
		_test_selection()
		_test_deployment()
		_test_manual_reservation()
		_test_pressure()
		_test_invalid_transitions()
		for seed_value in [1, 12345, 98765]:
			_test_controlled_carry_and_reset(seed_value)
		_test_controlled_carry_and_reset(12345, true)
		await _test_authored_victories()
		await _test_authored_defeat()
		# Let Godot's audio mixer release the queued final launch before shutdown.
		await create_timer(0.1).timeout
	if failures.is_empty():
		print("PASS: adventure integration")
	else:
		for failure in failures:
			push_error("FAIL: " + failure)
	quit(0 if failures.is_empty() else 1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _start(picks: Array, reward_seed := 12345) -> Dictionary:
	var run := _commission_start(defs, picks, reward_seed)
	return _choose_first_route(run)


func _commission_start(source: Dictionary, picks: Array, reward_seed: int) -> Dictionary:
	var commissions = load("res://expedition/commissions.gd")
	var offers: Array = commissions.board(source, 101)
	return adventure.call("start_commission", source, offers[0], picks, reward_seed)


func _choose_first_route(run: Dictionary) -> Dictionary:
	if run.get("phase") != "route" or run.get("reports", []).is_empty():
		return run
	return adventure.call("choose_route", run, run.reports[0].mission_id)


func _combat_fixture() -> Dictionary:
	return preload("res://tests/fixtures/controlled_commission.gd").build(defs)


func _choose_if_offered(run: Dictionary) -> Dictionary:
	if run.get("phase") != "reward":
		return run
	var offers: Array = run.get("reward_offers", [])
	if offers.is_empty() or not adventure.has_method("choose_reward"):
		_check(false, "Reward transition provides a selectable offer")
		return run
	return adventure.call("choose_reward", run, offers[0].hero_id, offers[0].upgrade_id)


func _entity(state: Dictionary, id: String) -> Dictionary:
	for unit in state.get("units", []):
		if unit.get("id") == id:
			return unit
	return {}


func _test_selection() -> void:
	for picks in [[], ["knight", "healer"], ["knight", "healer", "wizard", "alchemist"],
			["knight", "knight", "wizard"], ["knight", "healer", "missing"]]:
		_check(_start(picks).is_empty(), "Reject invalid company: %s" % [picks])
	var before := defs.duplicate(true)
	var run := _start(["alchemist", "wizard", "knight"])
	_check(defs == before, "Selection does not mutate definitions")
	_check(run.get("phase") == "ready", "Valid company is ready")
	_check(run.get("party") == ["alchemist", "wizard", "knight"],
		"Company preserves the order in which heroes were picked")
	_check(run.get("mission_ids", []).size() == 1, "A selected report supplies the first mission")
	_check(run.get("mission", {}).is_empty(), "Ready company is not yet deployed")
	_check(_start(["knight", "healer", "wizard"]).get("phase") == "ready",
		"A second distinct legal company can embark")


func _test_deployment() -> void:
	for picks in [["wizard", "knight", "alchemist"], ["knight", "healer", "wizard"], ["rogue", "healer", "wizard"], ["necromancer", "healer", "wizard"], ["bard", "healer", "wizard"]]:
		var ready := _start(picks)
		if ready.is_empty():
			_check(false, "Legal company starts before deployment")
			continue
		var before := ready.duplicate(true)
		var run: Dictionary = adventure.call("begin_mission", ready)
		_check(ready == before, "Deployment does not mutate ready run")
		_check(run.get("phase") == "mission", "Deployment enters mission phase")
		var state: Dictionary = run.get("mission", {})
		if state.is_empty():
			_check(false, "Deployment produces a playable mission")
			continue
		var party: Array = picks
		for i in range(3):
			_check(state.units[i].id == party[i], "Units act in chosen company order")
			var slot: Array = defs.encounters[state.encounter_id].party_slots[i]
			_check(state.units[i].position == Vector2i(slot[0], slot[1]),
				"Deployment position follows the same order as actions")
		var forecast: Dictionary = rules.preview_round(state)
		var acted: Array = []
		for event in forecast.get("events", []):
			var actor: String = event.get("unit_id", "")
			if actor in party and actor not in acted:
				acted.append(actor)
		_check(acted == party, "Forecast resolves each hero in chosen order")


func _test_manual_reservation() -> void:
	var fixture := _combat_fixture()
	# The open board gives Wizard a free step or an aimed Blast, and Healer
	# a separate free step even after Wizard's edited action.
	fixture.encounters.test_commission_battle.placements[0].at = [3, 1]
	fixture.classes.test_commission_enemy.max_hp = 20
	var ready := _choose_first_route(_commission_start(fixture, ["wizard", "healer", "knight"], 12345))
	var run: Dictionary = adventure.call("begin_mission", ready)
	var state: Dictionary = run.get("mission", {})
	if state.is_empty():
		_check(false, "Manual reservation fixture deploys")
		return
	state = rules.set_order(state, "wizard", "order_cautious")
	_check(state.orders.get("wizard") == "order_cautious", "Wizard would otherwise hold")
	var before := state.duplicate(true)
	var wizard_turn: Dictionary = rules.state_before_action(state, "wizard")
	_check(rules.preview(wizard_turn, "wizard", "move", "2,1", true).valid
		and rules.preview(wizard_turn, "wizard", "wizard_blast", "fixture_foe", true).valid,
		"Both of Wizard's direct actions are legal")
	var chosen: Dictionary = rules.choose_manual(state, "wizard", "move", "2,1")
	_check(chosen.overrides == {"wizard": {"ability_id": "move", "target_id": "2,1"}},
		"Hybrid reserves Wizard's move")
	var edited: Dictionary = rules.choose_manual(chosen, "wizard", "wizard_blast", "fixture_foe")
	var command: Dictionary = edited.overrides.get("wizard", {})
	_check(edited.overrides.size() == 1 and command.get("ability_id") == "wizard_blast"
		and command.get("target_id") == "fixture_foe",
		"Reserved actor can replace the move with an aimed Blast without taking another slot")
	var healer_turn: Dictionary = rules.state_before_action(edited, "healer")
	_check(rules.preview(healer_turn, "healer", "move", "2,2", true).valid,
		"Healer's competing input is legal on the edited forecast board")
	_check(rules.choose_manual(edited, "healer", "move", "2,2") == edited,
		"Cannot reserve a second actor with a legal input in the same round")
	var cleared: Dictionary = rules.clear_manual(edited)
	_check(cleared.overrides.is_empty(), "Clearing releases the override")
	var reassigned: Dictionary = rules.choose_manual(cleared, "healer", "move", "2,2")
	_check(reassigned.overrides == {"healer": {"ability_id": "move", "target_id": "2,2"}},
		"Released override can be reassigned")
	_check(state == before and chosen.overrides.get("wizard", {}).get("ability_id") == "move"
		and edited.overrides.get("wizard", {}) == command,
		"Editing and reassignment do not mutate prior snapshots")
	var plan: Dictionary = rules.preview_round(edited)
	var committed: Dictionary = rules.commit_round(edited, plan)
	_check(_matches_preview(committed, plan) and committed.get("round") == before.round + 1,
		"Edited override commits in the same round")
	_check(_entity(committed, "fixture_foe").hp < _entity(before, "fixture_foe").hp
		and _entity(committed, "wizard").position == _entity(before, "wizard").position,
		"Committing the edit executes Blast instead of the original move")
	_check(committed.get("overrides", {}).is_empty(), "Committing resets the reservation")


func _test_pressure() -> void:
	var ready := _start(["knight", "healer", "wizard"])
	if ready.is_empty():
		return
	var run: Dictionary = adventure.call("begin_mission", ready)
	var state: Dictionary = run.get("mission", {})
	if state.is_empty():
		return
	var before := state.duplicate(true)
	var plan: Dictionary = rules.preview_round(state)
	_check(state == before, "Combat forecast does not mutate the board")
	_check(plan.get("valid", false), "Opening combat forecast is valid")
	var committed: Dictionary = rules.commit_round(state, plan)
	_check(_matches_preview(committed, plan), "Combat commit agrees with forecast")
	var threatened := false
	for event in plan.get("events", []):
		if event.get("type") in ["damage", "move"] and not _entity(state, event.get("unit_id", "")).is_empty():
			var profile: Dictionary = rules.entity_profile(state, event.get("unit_id", ""))
			if profile.get("team") == "enemies":
				threatened = true
	_check(threatened, "Enemies actively move or attack in opening combat")


func _test_invalid_transitions() -> void:
	var ready := _start(["wizard", "healer", "knight"])
	if ready.is_empty():
		return
	var run: Dictionary = adventure.call("begin_mission", ready)
	var state: Dictionary = run.get("mission", {})
	if state.is_empty():
		return
	_check(adventure.call("begin_mission", run) == run, "Cannot deploy over an active mission")
	_check(adventure.call("settle_mission", run, state) == run, "An ongoing mission cannot settle")
	var mistagged := state.duplicate(true)
	mistagged.outcome = "victory"
	mistagged["_terminal_commit"] = true
	_check(adventure.call("settle_mission", run, mistagged) == run,
		"An outcome tag and boolean marker are not a committed victory")
	var forecast: Dictionary = rules.preview_round(state)
	_check(adventure.call("settle_mission", run, forecast.get("result", {})) == run,
		"A forecast is not a committed terminal result")
	_check(adventure.call("choose_route", run, "missing") == run, "Active mission cannot select a route")


## Controlled transition fixture: stage terminal boards, then use real round
## commits; commission routing chooses the next encounter.
func _test_controlled_carry_and_reset(reward_seed: int, force_hp := false) -> void:
	var picks := ["wizard", "healer", "knight"]
	var fixture := _combat_fixture()
	if force_hp:
		fixture.upgrades = {"wizard_spare_robes": defs.upgrades.wizard_spare_robes.duplicate(true)}
		fixture.upgrades.wizard_spare_robes.amount = 2
	var ready := _choose_first_route(_commission_start(fixture, picks, reward_seed))
	if ready.is_empty():
		_check(false, "Controlled transition company starts")
		return
	var run: Dictionary = adventure.call("begin_mission", ready)
	var state: Dictionary = run.get("mission", {}).duplicate(true)
	if state.is_empty():
		_check(false, "Controlled transition mission deploys")
		return
	_check(state.orders.get("wizard") != "order_blast", "Wizard starts with a different standing order")
	state = rules.set_order(state, "wizard", "order_blast")
	_check(state.orders.get("wizard") == "order_blast", "Wizard accepts the nondefault Blast order")
	for unit in state.units:
		if rules.entity_profile(state, unit.id).get("team") == "enemies":
			unit.hp = 0
	var down := _entity(state, picks[0])
	var injured := _entity(state, picks[1])
	down.hp = 0
	down.statuses = {"knockdown": {"source_id": picks[2]}}
	injured.hp = 3
	injured.statuses = {"knockdown": {"source_id": picks[2]}}
	var plan: Dictionary = rules.preview_round(state)
	var terminal: Dictionary = rules.commit_round(state, plan)
	_check(terminal.get("outcome") == "victory", "Controlled first mission commits victory")
	_check(_entity(terminal, picks[0]).get("hp") == 0, "Controlled fixture contains a downed hero")
	_check(not _entity(terminal, picks[0]).get("statuses", {}).is_empty(),
		"Controlled fixture carries a transient status into the victory")
	_check(_entity(terminal, picks[1]).get("hp") == 3, "Controlled fixture contains a wounded survivor")
	var settled: Dictionary = _choose_if_offered(adventure.call("settle_mission", run, terminal))
	if force_hp:
		_check(settled.get("upgrades_by_id", {}).get("wizard", {}).get("wizard_spare_robes") == 1,
			"Controlled wounded wizard claims the maximum-HP reward")
	_check(settled.get("phase") == "route" and settled.get("mission_index") == 1,
		"First victory advances exactly once")
	if settled.get("phase") != "route":
		return
	_check(settled.get("party") == picks and settled.get("mission", {}).is_empty(),
		"Between missions preserves pick order and clears the old board")
	var debrief: Dictionary = settled.get("last_result", {})
	_check(debrief.get("mission_id") == state.mission_id and debrief.get("outcome") == "victory"
		and not str(debrief.get("text", "")).is_empty(),
		"Debrief retains mission identity, outcome and text without the previous board")
	var debrief_heroes: Dictionary = debrief.get("heroes_by_id", {})
	_check(debrief_heroes.get(picks[0], {}).get("hp") == 0
		and debrief_heroes.get(picks[1], {}).get("hp") == 3,
		"Debrief records pre-recovery HP, not revived carry HP")
	for id in picks:
		var hero: Dictionary = debrief_heroes.get(id, {})
		_check(hero.get("max_hp") == _entity(terminal, id).get("max_hp")
			and not str(hero.get("label", "")).is_empty() and hero.has("knocked_down"),
			"Debrief records maximum HP, label and knockdown state for " + id)
	_check(settled.get("carry_by_id", {}).get(picks[0], {}).get("hp") == 1,
		"Downed hero revives with exactly one HP")
	_check(settled.get("carry_by_id", {}).get(picks[1], {}).get("hp") == 3,
		"Wounded survivor carries exact HP")
	for id in picks:
		_check(settled.get("carry_by_id", {}).get(id, {}).get("order") == terminal.get("orders", {}).get(id),
			"Standing order carries for " + id)
	var second: Dictionary = adventure.call("begin_mission", _choose_first_route(settled))
	var next: Dictionary = second.get("mission", {})
	_check(second.get("last_result", {}).is_empty(), "Active departure clears previous debrief")
	if next.is_empty():
		_check(false, "Second mission deploys")
		return
	_check(next.get("orders", {}).get("wizard") == "order_blast",
		"Nondefault Blast order carries into the next deployed mission")
	for index in range(picks.size()):
		var id: String = picks[index]
		_check(next.units[index].id == id, "Next mission preserves chosen turn order")
		_check(_entity(next, id).get("statuses", {}).is_empty(), "Next mission clears transient status for " + id)
		var carried: Dictionary = settled.carry_by_id[id]
		var bonus := 0
		for upgrade_id in settled.get("upgrades_by_id", {}).get(id, {}):
			var upgrade: Dictionary = fixture.upgrades[upgrade_id]
			if upgrade.get("effect") == "max_hp":
				bonus += int(upgrade.amount) * int(settled.upgrades_by_id[id][upgrade_id])
		var next_hero := _entity(next, id)
		_check(next_hero.get("max_hp") == carried.max_hp + bonus,
			"Next mission applies the selected maximum HP gain for " + id)
		_check(next_hero.get("max_hp") - next_hero.get("hp") == carried.max_hp - carried.hp,
			"Next mission preserves carried missing HP for " + id)
	_check(adventure.call("settle_mission", second, terminal) == second,
		"Cannot reuse a previous mission's terminal result")
	var last := next.duplicate(true)
	for unit in last.units:
		if rules.entity_profile(last, unit.id).get("team") == "enemies":
			unit.hp = 0
	var final_plan: Dictionary = rules.preview_round(last)
	var final_state: Dictionary = rules.commit_round(last, final_plan)
	_check(final_state.get("outcome") == "victory", "Controlled second mission commits victory")
	_check(adventure.call("settle_mission", second, final_state).get("mission_index") == 2,
		"Second victory advances commission")

	var failure_run: Dictionary = adventure.call("begin_mission", _start(picks))
	var failure_state: Dictionary = failure_run.get("mission", {}).duplicate(true)
	if failure_state.is_empty():
		_check(false, "Failure fixture deploys")
		return
	for id in picks:
		_entity(failure_state, id).hp = 0
	var failure_plan: Dictionary = rules.preview_round(failure_state)
	var defeated: Dictionary = rules.commit_round(failure_state, failure_plan)
	_check(defeated.get("outcome") == "defeat", "Controlled party wipe commits defeat")
	var failed: Dictionary = adventure.call("settle_mission", failure_run, defeated)
	_check(failed.get("phase") == "finished" and failed.get("outcome") == "defeat",
		"First mission defeat finishes adventure")
	_check(adventure.call("begin_mission", failed) == failed, "Finished commission cannot repeat a mission")
	_check_fresh(picks, "Defeat")


func _test_authored_victories() -> void:
	# These routes show that each of the four original rosters can win both
	# authored battles independently. They are not balance benchmarks.
	var pursue := "healer:order=order_aggressive"
	var samples := "alchemist:order=order_throw_samples"
	var advance_knight := {"knight": "order_knight_advance_move"}
	var hold_wizard := {"wizard": "order_cautious"}
	var routes := [
		{
			"party": ["knight", "healer", "wizard"],
			"patrol": [
				["wizard", "wizard_blast", "raider_two"],
				["wizard", "wizard_blast", "raider_two"],
				["wizard", "wizard_blast", "raider_three"],
				["wizard", "wizard_blast", "raider_three"],
			],
			"rescue_loadouts": [pursue],
			"rescue": [
				["wizard", "wizard_blast", "near_north"],
				["wizard", "wizard_blast", "crate"],
				["wizard", "wizard_blast", "near_south"],
				["wizard", "wizard_blast", "near_south"],
				["wizard", "move", "0,0"], # Block the first north respawn.
				{"orders": hold_wizard, "command": ["wizard", "wizard_blast", "crate"]},
				["knight", "move", "2,1"],
				["wizard", "move", "0,1"],
				["wizard", "move", "1,1"],
				["wizard", "wizard_blast", "harpooner"],
				["wizard", "wizard_blast", "near_south_wave_6"],
				["wizard", "wizard_blast", "near_north_wave_12"],
				["wizard", "wizard_blast", "near_south_wave_12"],
				["wizard", "wizard_blast", "near_south_wave_12"],
				["wizard", "wizard_pull", "knight"],
				{"orders": advance_knight, "command": ["knight", "move", "1,2"]},
				["knight", "knight_push", "civilian"],
				{"orders": {"wizard": "order_blast"}, "command": ["knight", "move", "2,2"]},
				["knight", "knight_push", "civilian"],
				["knight", "move", "3,2"],
				["knight", "knight_push", "civilian"],
				["knight", "move", "4,2"],
				["knight", "knight_push", "civilian"],
			],
		},
		{
			"party": ["wizard", "alchemist", "knight"],
			"loadouts": [samples],
			"patrol": [
				["wizard", "wizard_blast", "raider_one"],
				["wizard", "wizard_blast", "raider_one"],
				["wizard", "wizard_blast", "raider_three"],
				["wizard", "wizard_blast", "raider_three"],
			],
			"rescue": [
				{"orders": hold_wizard, "command": ["wizard", "wizard_blast", "harpooner"]},
				["wizard", "wizard_pull", "knight"],
				{}, # Wizard recovers from Pull.
				["wizard", "wizard_blast", "harpooner"],
				["wizard", "wizard_blast", "near_south"],
				["wizard", "wizard_blast", "near_south"],
				["wizard", "wizard_blast", "crate"],
				["wizard", "wizard_blast", "crate"],
				["wizard", "wizard_blast", "near_south_wave_6"],
				{}, # Guard reflects the last hit from the southern Harpooner.
				["knight", "move", "1,2"],
				["knight", "knight_push", "civilian"],
				["knight", "move", "2,2"],
				["wizard", "wizard_blast", "near_south_wave_12"],
				["wizard", "wizard_blast", "near_south_wave_12"],
				{"orders": advance_knight, "command": ["knight", "knight_push", "civilian"]},
				["knight", "move", "3,2"],
				["knight", "knight_push", "civilian"],
				["knight", "move", "4,2"],
				["knight", "knight_push", "civilian"],
			],
		},
		{
			"party": ["healer", "knight", "alchemist"],
			"loadouts": [pursue, samples],
			"patrol": [
				["healer", "move", "1,0"],
				["healer", "healer_heal", "healer"],
				["alchemist", "alchemist_acid", "raider_three"],
				{}, {}, {},
			],
			"rescue_loadouts": ["healer:offense=wizard_blast", samples],
			"rescue": [
				["healer", "wizard_blast", "harpooner"],
				["healer", "wizard_blast", "harpooner"],
				["healer", "wizard_blast", "near_south"],
				["healer", "move", "2,1"],
				{"orders": {"healer": "order_healer_triage", "knight": "order_knight_advance_move"},
					"command": ["alchemist", "move", "0,0"]},
				{"orders": {"knight": "order_guard"}, "command": ["healer", "wizard_blast", "crate"]},
				["healer", "wizard_blast", "crate"],
				["knight", "move", "1,2"],
				{"orders": {"healer": "order_support"}, "command": ["knight", "knight_push", "civilian"]},
				["knight", "move", "2,2"],
				{"orders": {"healer": "order_healer_triage"}, "command": ["knight", "knight_push", "civilian"]},
				["knight", "move", "3,2"],
				["knight", "knight_push", "civilian"],
				["knight", "move", "4,2"],
				["knight", "knight_push", "civilian"],
			],
		},
		{
			"party": ["wizard", "healer", "alchemist"],
			"loadouts": [pursue, samples],
			"patrol": [
				["wizard", "wizard_pull", "raider_two"],
				["alchemist", "move", "2,3"],
				["wizard", "wizard_blast", "raider_three"],
				["wizard", "wizard_blast", "raider_three"],
				{},
				{},
			],
			"rescue_loadouts": [pursue, samples, "wizard:utility=rogue_confusing_dodge"],
			"rescue": [
				# Without a Knight, position the Wizard to swap the Ferryman onto the landing.
				{"orders": {"wizard": "order_wizard_dodge"},
					"command": ["wizard", "rogue_confusing_dodge", "alchemist"]},
				["alchemist", "alchemist_acid", "harpooner"],
				{"orders": {"wizard": "order_wizard_stand_back"},
					"command": ["alchemist", "alchemist_potion", "civilian"]},
				["alchemist", "alchemist_acid", "harpooner"],
				["wizard", "rogue_confusing_dodge", "civilian"],
			],
		},
	]
	for route in routes:
		for entry in [["bridge_patrol", "patrol"], ["company_rescue", "rescue"]]:
			var mission_id: String = entry[0]
			var key: String = entry[1]
			var loadouts: Array = route.get(key + "_loadouts", route.get("loadouts", []))
			var state := await _open_standalone(mission_id, route.party, loadouts)
			_play_victory(state, route.get(key, []), "%s %s" % [mission_id, route.party])


func _test_authored_defeat() -> void:
	var state := await _open_standalone("company_rescue", ["knight", "healer", "wizard"], [])
	if state.is_empty():
		return
	state = rules.set_order(state, "wizard", "order_cautious")
	_check(state.orders.get("wizard") == "order_cautious", "Defeat route sets a legal cautious order")
	for round_index in range(20):
		if state.get("outcome") != "ongoing":
			break
		if round_index == 0:
			# Leave the other two heroes outside the Knight's aura.
			state = _stage_route_command(state, ["knight", "move", "2,1"], "Defeat route round 1")
		var before := state.duplicate(true)
		var plan: Dictionary = rules.preview_round(state)
		_check(state == before and plan.get("valid", false), "Defeat route previews without mutation")
		if not plan.get("valid", false):
			return
		state = rules.commit_round(state, plan)
		_check(_matches_preview(state, plan), "Defeat route commits forecast gameplay")
	_check(state.get("outcome") == "defeat", "Actual standalone rescue produces defeat")


func _open_standalone(mission_id: String, party: Array, loadouts: Array) -> Dictionary:
	var label := "%s %s" % [mission_id, party]
	var launch := PackedStringArray(["--mission=" + mission_id, "--party=" + ",".join(party)])
	for loadout in loadouts:
		launch.append("--loadout=" + loadout)
	var scene: Node = load("res://main.tscn").instantiate()
	scene.configure_launch(launch)
	root.add_child(scene)
	await process_frame
	var state: Dictionary = scene.battle_snapshot()
	_check(scene.current_screen() == "battle" and state.get("mission_id") == mission_id
		and state.get("party") == party and state.get("round") == 1
		and state.get("outcome") == "ongoing", label + ": standalone launch deploys this fresh party")
	scene.queue_free()
	await process_frame
	return state


## Each step is one round: a direct [actor, ability, target] tuple, or a
## dictionary with optional order changes and a command tuple. {} uses only standing orders.
func _play_victory(state: Dictionary, route: Array, label: String) -> void:
	if state.is_empty():
		return
	var escort: bool = state.objective.handler == "escort"
	var hostile_attack := false
	var hybrid_round := false
	for index in route.size():
		var round_label := "%s round %d" % [label, index + 1]
		if state.outcome != "ongoing":
			_check(false, round_label + ": route continues after the mission ended")
			return
		var step: Variant = route[index]
		var orders: Dictionary = step.get("orders", {}) if step is Dictionary else {}
		for actor in orders:
			state = rules.set_order(state, actor, orders[actor])
			_check(state.orders.get(actor) == orders[actor], round_label + ": standing order accepted for " + actor)
		var action: Array = step.get("command", []) if step is Dictionary else step
		if not action.is_empty():
			state = _stage_route_command(state, action, round_label)
		var before := state.duplicate(true)
		var plan: Dictionary = rules.preview_round(state)
		_check(state == before and plan.get("valid", false), round_label + ": valid non-mutating forecast")
		if not plan.get("valid", false):
			return
		var direct_performed := false
		var standing_performed := false
		for event in plan.get("events", []):
			if event.get("type") == "damage" and event.get("target_id") in state.party:
				var source: String = event.get("source_id", "")
				if rules.entity_profile(state, source).get("team") == "enemies":
					hostile_attack = true
			var resolved: Dictionary = event.get("resolved_action", {})
			var actor: String = resolved.get("unit_id", "")
			if not action.is_empty() and actor == action[0]:
				direct_performed = resolved.get("ability_id") == action[1]
			elif actor in state.party:
				standing_performed = true
		if not action.is_empty():
			_check(direct_performed, round_label + ": forecast executes the direct command")
			hybrid_round = hybrid_round or (direct_performed and standing_performed)
		state = rules.commit_round(state, plan)
		_check(_matches_preview(state, plan) and state.orders == before.orders,
			round_label + ": commit matches forecast and preserves standing orders")
	_check(hybrid_round, label + ": a direct command and another hero's standing action resolve together")
	_check(state.outcome == "victory" and rules.is_committed_terminal(state),
		label + ": route produces a committed victory")
	if escort:
		var ferryman := _entity(state, state.objective.subject)
		_check(ferryman.hp > 0 and ferryman.position == state.objective.destination,
			label + ": living escort actually reaches the landing")
	else:
		_check(hostile_attack, label + ": patrol victory survives an actual hostile attack")


func _stage_route_command(state: Dictionary, action: Array, label: String) -> Dictionary:
	var actor: String = action[0]
	var ability: String = action[1]
	var target: String = action[2]
	var chosen: Dictionary = rules.choose_manual(state, actor, ability, target)
	var command: Dictionary = chosen.overrides.get(actor, {})
	_check(chosen.overrides.size() == 1 and command.get("ability_id") == ability
		and command.get("target_id") == target, label + ": manual action accepted: %s" % [action])
	var turn_state: Dictionary = rules.state_before_action(chosen, actor)
	_check(rules.preview(turn_state, actor, ability, target, true).get("valid", false),
		label + ": action is legal at the actor's turn")
	return chosen


func _check_fresh(picks: Array, label: String) -> void:
	var fresh := _start(picks)
	_check(fresh.get("phase") == "ready" and fresh.get("mission_index") == 0,
		label + ": fresh departure begins at first mission")
	_check(fresh.get("party") == picks and fresh.get("mission", {}).is_empty()
		and fresh.get("carry_by_id", {}).is_empty() and fresh.get("upgrades_by_id", {}).is_empty(),
		label + ": fresh departure keeps only newly picked company")


func _matches_preview(committed: Dictionary, plan: Dictionary) -> bool:
	var gameplay := committed.duplicate(true)
	gameplay.erase("_terminal_commit")
	return gameplay == plan.get("result")
