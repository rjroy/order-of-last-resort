extends SceneTree

# Run: godot --headless --path games/company-of-unlikely-heroes --script res://tests/expedition/special_objectives_test.gd
# Controlled boards test rules, not the coordinates or balance of authored encounters.
const Fixture = preload("res://tests/fixtures/rules_catalog.gd")
const Catalog = preload("res://content/catalog.gd")
const Board = preload("res://rules/board.gd")
const IDS := ["wrong_side_of_the_door", "hold_the_line", "great_sheep_escape",
	"bridge_is_out", "dont_wake_the_giant", "unfortunate_ritual", "last_wagon"]
var rules = preload("res://rules/rules.gd").new()
var failures: Array[String] = []


func _initialize() -> void:
	_test_authored_openings()
	_test_gate()
	_test_fixed_reinforcements()
	_test_rotating_reinforcements()
	_test_authored_reinforcements()
	_test_survival()
	_test_sheep()
	_test_bridge()
	_test_authored_bridge_pressure()
	_test_bridge_sabotage()
	_test_bridge_stranded_company()
	_test_saboteur_stop_move()
	_test_stranded_spent_swap()
	_test_combat_untimed()
	_test_noise()
	_test_ritual()
	_test_ritual_future_occupants()
	_test_wagon()
	_test_objective_knockdown()
	_test_mixed_objective_skips()
	_test_guard_objective_knockdown()
	_test_ordinary_selected_hold_recovery()
	if failures.is_empty():
		print("PASS: special objectives")
	else:
		for failure in failures:
			push_error("FAIL: " + failure)
	quit(0 if failures.is_empty() else 1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _unit(id: String, character: String, position: Vector2i) -> Dictionary:
	return {"id": id, "character_id": character, "position": position,
		"hp": 10, "max_hp": 10, "statuses": {}}


func _fixture(objective: Dictionary, units: Array, behavior_fixture := "", knockdown_fixture := false,
		definitions: Dictionary = {}) -> Dictionary:
	var defs: Dictionary = Fixture.definitions() if definitions.is_empty() else definitions
	# No autonomous actions obscure the controlled end-of-round boards.
	for profile in defs.classes.values():
		profile.erase("behavior")
		profile.habits = {}
	if behavior_fixture == "sheep":
		defs.behaviors["hold"] = {"handler": "hold", "params": {}}
		defs.classes.civilian.behavior = "hold"
	elif behavior_fixture == "wagon_raider":
		defs.classes.enemy.behavior = "threat"
		defs.behaviors.threat.params.ability = "enemy_attack"
		defs.behaviors.threat.params.fallback_teams = ["civilian"]
		defs.abilities.enemy_attack.targeting.teams = ["civilian"]
	elif behavior_fixture == "noise_enemy":
		defs.classes.enemy.behavior = "threat"
		defs.behaviors.threat.params.ability = "enemy_attack"
	elif behavior_fixture in ["mixed_skips", "mixed_hold", "objective_guard"]:
		if behavior_fixture != "mixed_hold":
			defs.classes.civilian.abilities.append("knight_aura")
			defs.behaviors["fixture_guard"] = {"handler": "use_ability", "params": {"ability": "knight_aura"}}
			defs.classes.civilian.behavior = "fixture_guard"
			# Keep the Guard effect observable without reflecting the test hit.
			defs.classes.civilian.capabilities.erase("protectable")
	elif behavior_fixture == "ordinary_hold":
		defs.orders["order_hold"] = {"label": "Hold"}
		defs.behaviors["hold"] = {"handler": "hold", "params": {}}
		defs.classes.knight.habits = {"order_hold": "hold"}
	if behavior_fixture in ["mixed_skips", "mixed_hold"]:
		defs.characters.bard = {"class": "wizard", "label": "Bard"}
		defs.upgrades = {"fixture_laughing_fit": {
			"hero_id": "bard", "effect": "laughing_fit", "amount": 2, "rarity": "common",
			"cap": 1, "label": "Fit", "description": "Fixture fit"}}
		defs.statuses.laughter = {"label": "Laughter", "handler": "skip_action",
			"expiry": "consume_action", "params": {"skip_event": "laugh_skip",
				"immunity_rounds": 1, "immune_label": "Immune"}}
		defs.abilities["fixture_laugh"] = defs.abilities.knight_aura.duplicate(true)
		defs.abilities.fixture_laugh.params.status = "laughter"
		defs.classes.wizard.abilities.append("fixture_laugh")
		defs.events.laugh_skip = {"text": "laugh_skip"}
		defs.abilities.healer_bonk.targeting.teams = ["civilian"]
		defs.abilities.healer_bonk.targeting.range = 2
	if knockdown_fixture:
		defs.abilities.wizard_blast.params.damage = 0
		defs.abilities.wizard_blast.targeting = {
			"kind": "entity", "range": 1, "capabilities": ["damageable"]}
	defs.tiles["void"] = {"label": "Void", "art_key": "void", "passable": false}
	defs.missions.fixture.failures = [{"handler": "party_wiped", "event": "Party lost"}]
	var state: Dictionary = rules.new_game(defs, "fixture")
	_check(not state.is_empty(), "Controlled catalog builds before injecting runtime objective")
	if state.is_empty():
		return {}
	state.units = units
	state.party = ["knight", "healer", "wizard"]
	state.objective = objective.duplicate(true)
	state.terrain = []
	state.obstacles = []
	state.orders = {}
	state.overrides = {}
	state.round = 1
	return state


func _heroes() -> Array:
	return [_unit("knight", "knight", Vector2i(0, 0)),
		_unit("healer", "healer", Vector2i(0, 1)),
		_unit("wizard", "wizard", Vector2i(0, 2))]


func _entity(state: Dictionary, id: String) -> Dictionary:
	for unit in state.get("units", []):
		if unit.id == id:
			return unit
	_check(false, "Missing fixture entity: " + id)
	return {}


func _round(state: Dictionary, label: String) -> Dictionary:
	if state.is_empty():
		_check(false, label + ": cannot forecast an empty fixture")
		return {}
	var before := state.duplicate(true)
	var forecast: Dictionary = rules.preview_round(state)
	_check(state == before and forecast == rules.preview_round(state), label + ": repeatable, pure forecast")
	_check(forecast.get("valid", false), label + ": valid forecast")
	if not forecast.get("valid", false):
		return {}
	var result: Dictionary = rules.commit_round(state, forecast)
	var comparable := result.duplicate(true)
	comparable.erase("_terminal_commit")
	_check(comparable == forecast.get("result"), label + ": commit agrees with forecast")
	return result


func _objective(handler: String, fields: Dictionary) -> Dictionary:
	var result := {"handler": handler}
	result.merge(fields)
	return result


func _test_authored_openings() -> void:
	var defs: Dictionary = Catalog.read_default()
	for id in IDS:
		for party in [["knight", "healer", "wizard"], ["necromancer", "rogue", "bard"]]:
			var state: Dictionary = rules.open_mission(defs, id, party)
			_check(not state.is_empty(), "%s opens with %s" % [id, party])
			if state.is_empty():
				continue
			_check(state.get("outcome") == "ongoing" and state.get("party") == party,
				id + ": preserves selected company and starts ongoing")
			_round(state, id + " opening")


func _test_gate() -> void:
	var obj := _objective("pressure_gate", {"plate": Vector2i(2, 1),
		"gate": Vector2i(3, 1), "exit": Vector2i(4, 1)})
	var units := _heroes()
	units.append(_unit("enemy", "harpooner", Vector2i(2, 1)))
	var state := _fixture(obj, units)
	if state.is_empty():
		return
	_entity(state, "knight").position = Vector2i(3, 2)
	var open: Dictionary = rules.preview(state, "knight", "move", "3,1")
	_check(open.get("valid", false), "Living enemy on plate opens gate to an ordinary move")
	_entity(state, "enemy").hp = 0
	_check(not rules.preview(state, "knight", "move", "3,1").get("valid", false),
		"Dead character does not hold gate open")
	_entity(state, "enemy").position = Vector2i(7, 7)
	_entity(state, "healer").position = Vector2i(2, 1)
	_check(rules.preview(state, "knight", "move", "3,1").get("valid", false),
		"Hero also opens gate")
	_entity(state, "healer").position = Vector2i(1, 1)
	_check(not rules.preview(state, "knight", "move", "3,1").get("valid", false),
		"Gate closes immediately when plate is vacated")
	# An ordinary push can also supply the occupant, without a plate-specific action.
	var push_obj := _objective("pressure_gate", {"plate": Vector2i(3, 1),
		"gate": Vector2i(5, 1), "exit": Vector2i(6, 1)})
	var push_units := _heroes()
	push_units.append(_unit("enemy", "harpooner", Vector2i(2, 1)))
	var push_state := _fixture(push_obj, push_units)
	if push_state.is_empty():
		return
	_entity(push_state, "knight").position = Vector2i(1, 1)
	var push: Dictionary = rules.preview(push_state, "knight", "knight_push", "enemy")
	_check(push.get("valid", false), "Ordinary knight push can target a plate occupant")
	if push.get("valid", false):
		var pushed: Dictionary = rules.apply_plan(push_state, push)
		_check(_entity(pushed, "enemy").position == Vector2i(3, 1),
			"Push puts the enemy on the pressure plate")
		_entity(pushed, "wizard").position = Vector2i(5, 2)
		_check(rules.preview(pushed, "wizard", "move", "5,1").get("valid", false),
			"Pushed enemy opens gate for another hero")
	var pending := _round(state, "Gate before exit")
	if not pending.is_empty():
		_check(pending.outcome == "ongoing", "Opening the gate is not itself victory")
	_entity(state, "knight").position = Vector2i(4, 1)
	var win := _round(state, "Hero at exit")
	if not win.is_empty():
		_check(win.outcome == "victory", "Any living hero at exit wins")
	_entity(state, "knight").hp = 0
	var dead := _round(state, "Dead hero at exit")
	if not dead.is_empty():
		_check(dead.outcome != "victory", "Dead hero at exit does not win")


func _wave_fixture(waves: Dictionary, objective: Dictionary = {}) -> Dictionary:
	var defs: Dictionary = Fixture.definitions()
	if not waves.is_empty():
		defs.encounters.fixture.placements.append({"id": "other_enemy", "character": "harpooner", "at": [8, 8]})
		defs.encounters.fixture.reinforcements = waves
	var target := _objective("survive", {"turns": 12}) if objective.is_empty() else objective
	return _fixture(target, _heroes(), "", false, defs)


func _check_wave(state: Dictionary, next_round: int, expected: Dictionary, scenario: String) -> Dictionary:
	var label := "%s prepares round %d" % [scenario, next_round]
	var previous_ids := {}
	for unit: Dictionary in state.get("units", []):
		previous_ids[unit.id] = true
	var result := _round(state, label)
	if result.is_empty():
		return {}
	_check(result.outcome == "ongoing" and result.round == next_round, label + ": still ongoing")
	var entries := {}
	for unit: Dictionary in result.units:
		if previous_ids.has(unit.id):
			continue
		_check(Board.team(result, unit) == "enemies" and unit.hp > 0 and not entries.has(unit.position),
			label + ": each arrival is a fresh, living enemy on a distinct tile")
		entries[unit.position] = unit.character_id
		# Remove arrivals so they cannot block a later wave or influence combat.
		unit.hp = 0
	_check(entries == expected, "%s: expected %s, got %s" % [label, expected, entries])
	return result


func _test_fixed_reinforcements() -> void:
	var state := _wave_fixture({"interval": 3, "placements": ["harpooner"], "entries": {"harpooner": [9, 1]}})
	for next_round in range(2, 8):
		var expected := {Vector2i(9, 1): "harpooner"} if next_round in [3, 6] else {}
		state = _check_wave(state, next_round, expected, "Fixed wave")
		if state.is_empty():
			return


func _test_rotating_reinforcements() -> void:
	var waves := {"interval": 3, "start_round": 2, "placements": ["harpooner", "other_enemy"],
		"entry_cycle": [
			{"harpooner": [0, 0], "other_enemy": [0, 4]},
			{"harpooner": [10, 0], "other_enemy": [10, 4]}]}
	for blocked in [false, true]:
		var state := _wave_fixture(waves)
		if state.is_empty():
			return
		if not blocked:
			_entity(state, "knight").position = Vector2i(1, 0)
		for next_round in range(2, 10):
			var expected := {}
			match next_round:
				2, 8:
					expected[Vector2i(0, 4)] = "harpooner"
					if next_round == 8 or not blocked:
						expected[Vector2i(0, 0)] = "harpooner"
				5:
					expected = {Vector2i(10, 0): "harpooner", Vector2i(10, 4): "harpooner"}
			state = _check_wave(state, next_round, expected, "Rotating wave, first entry blocked=%s" % blocked)
			if state.is_empty():
				return
			# The blocked entry must not retry on intervening rounds. The cycle
			# must still go east on the next wave and wrap back west on the third.
			if next_round == 2 and blocked:
				_entity(state, "knight").position = Vector2i(1, 0)


func _test_authored_reinforcements() -> void:
	# The first two waves are a player-facing contract, not a second schedule
	# algorithm. Keep these round/cell/character tuples in sync with the brief.
	var west := {Vector2i(0, 0): "goblin", Vector2i(0, 4): "goblin"} # A1/A5
	var east := {Vector2i(6, 0): "goblin", Vector2i(6, 4): "goblin"} # G1/G5
	var giant := {Vector2i(6, 0): "goblin"} # G1
	var wagon_raid := {Vector2i(5, 0): "frontier_wagon_raider"} # F1
	var briefing_waves := {
		"wrong_side_of_the_door": {3: west, 7: west},
		"dont_wake_the_giant": {5: giant, 10: giant},
		"unfortunate_ritual": {3: west, 7: east},
		"last_wagon": {5: wagon_raid, 10: wagon_raid}}
	for id: String in briefing_waves:
		var defs: Dictionary = Catalog.read_default()
		var mission: Dictionary = defs.missions[id]
		var encounter: Dictionary = defs.encounters[mission.encounter]
		for placement: Dictionary in encounter.placements:
			if placement.has("character") and Catalog.profile(defs, placement.character).team == "enemies":
				defs.characters[placement.character].behavior = "hold"
		var state: Dictionary = rules.open_mission(defs, id, ["knight", "healer", "wizard"])
		_check(not state.is_empty(), id + ": stock encounter opens for reinforcement checks")
		if state.is_empty():
			continue
		state.orders = {}
		_check_authored_wave_opening(state, id)
		if id == "last_wagon":
			# Keep the encounter ongoing for two waves without changing its schedule.
			var wagon := _entity(state, state.objective.subject)
			for unit: Dictionary in state.units:
				if Board.team(state, unit) == "enemies":
					unit.position = wagon.position + Vector2i.RIGHT
					break
		var expected_waves: Dictionary = briefing_waves[id]
		for next_round in range(2, int(expected_waves.keys().max()) + 1):
			var expected: Dictionary = expected_waves.get(next_round, {})
			for entry: Vector2i in expected:
				_check(Board.is_vacant(state, entry), "%s: advertised entry %s is clear for round %d" % [
					id, Board.coordinate(entry), next_round])
			state = _check_wave(state, next_round, expected, id)
			if state.is_empty():
				break


func _check_authored_wave_opening(state: Dictionary, id: String) -> void:
	if id in ["wrong_side_of_the_door", "unfortunate_ritual"]:
		var east_of: int = state.objective.gate.x if id == "wrong_side_of_the_door" \
			else floori((state.width - 1) / 2.0)
		var opening := 0
		for unit: Dictionary in state.units:
			if Board.team(state, unit) == "enemies" and unit.hp > 0:
				opening += 1
				_check(unit.character_id == "goblin" and unit.position.x > east_of,
					id + ": each opening enemy is a Goblin on the east side")
		_check(opening == 2, id + ": two opening Goblins")
	elif id == "dont_wake_the_giant":
		_check(state.objective.threshold == 10, "Giant uses the advertised inclusive noise limit of 10")
		_check(state.objective.treasure == Vector2i(6, 2), "Stock treasure is at the advertised G3")


func _test_survival() -> void:
	var obj := _objective("survive", {"turns": 6})
	var state := _fixture(obj, _heroes())
	if state.is_empty():
		return
	# Enemy remains alive: survival is not an elimination objective.
	state.units.append(_unit("enemy", "harpooner", Vector2i(8, 8)))
	for turn in range(1, 7):
		state = _round(state, "Survival turn %d" % turn)
		if state.is_empty():
			return
		_check(state.outcome == ("victory" if turn == 6 else "ongoing"),
			"Survival resolves on turn six, not earlier")
	_check(_entity(state, "enemy").hp > 0, "Survival does not require killing the enemy")
	var wiped := _fixture(obj, _heroes())
	if wiped.is_empty():
		return
	wiped.round = 6
	for id in wiped.party:
		_entity(wiped, id).hp = 0
	var result := _round(wiped, "Wipe on survival boundary")
	if not result.is_empty():
		_check(result.outcome == "defeat", "Party wipe takes priority over survival victory")


func _test_sheep() -> void:
	var pen := [Vector2i(4, 4), Vector2i(5, 4), Vector2i(6, 4)]
	var obj := _objective("herd_sheep", {"subjects": ["s1", "s2", "s3"], "pen": pen})
	var units := _heroes()
	for index in range(3):
		units.append(_unit("s%d" % (index + 1), "ferryman", pen[index]))
	var state := _fixture(obj, units)
	if state.is_empty():
		return
	_entity(state, "s3").position = Vector2i(6, 5)
	var partial := _round(state, "Two sheep penned")
	if not partial.is_empty():
		_check(partial.outcome == "ongoing", "Two of three sheep are insufficient")
	_entity(state, "s3").position = pen[2]
	var all := _round(state, "Three sheep penned")
	if not all.is_empty():
		_check(all.outcome == "victory", "Three living sheep in pen win")
	_entity(state, "s3").hp = 0
	var dead := _round(state, "Dead sheep in pen")
	if not dead.is_empty():
		_check(dead.outcome != "victory", "Dead sheep cannot count as penned")
	_test_sheep_flee(obj)


func _test_sheep_flee(obj: Dictionary) -> void:
	var units := _heroes()
	units.append(_unit("s1", "ferryman", Vector2i(4, 6)))
	units.append(_unit("s2", "ferryman", Vector2i(9, 8)))
	units.append(_unit("s3", "ferryman", Vector2i(9, 9)))
	var state := _fixture(obj, units, "sheep")
	if state.is_empty():
		return
	# Sheep hold on their own turns; the objective controls end-of-round movement.
	_entity(state, "knight").position = Vector2i(3, 6)
	var first := _round(state, "Sheep flee adjacent hero")
	if first.is_empty():
		return
	var sheep: Vector2i = _entity(first, "s1").position
	_check(absi(sheep.x - 3) + absi(sheep.y - 6) > 1,
		"Sheep moves away from an adjacent hero")
	_entity(first, "knight").position = Vector2i(0, 0)
	var settled := _round(first, "Sheep with no nearby character")
	if not settled.is_empty():
		_check(_entity(settled, "s1").position == sheep,
			"Sheep settles rather than wandering when no character is nearby")
	var penned := state.duplicate(true)
	_entity(penned, "s1").position = Vector2i(4, 4)
	_entity(penned, "knight").position = Vector2i(3, 4)
	var safe := _round(penned, "Penned sheep near hero")
	if not safe.is_empty():
		_check(_entity(safe, "s1").position == Vector2i(4, 4),
			"Penned sheep stays settled even when a hero is adjacent")


func _test_bridge() -> void:
	var obj := _objective("collapsing_bridge", {"exit": Vector2i(9, 2),
		"collapses": [{"round": 2, "cells": [Vector2i(4, 2)]}]})
	var state := _fixture(obj, _heroes())
	if state.is_empty():
		return
	state.round = 1
	var first := _round(state, "Bridge before collapse")
	if first.is_empty():
		return
	_check(rules.tile_definition(first, Vector2i(4, 2)).get("passable", false),
		"Scheduled bridge section remains passable before its round")
	var second := _round(first, "Bridge scheduled collapse")
	if second.is_empty():
		return
	_check(not rules.tile_definition(second, Vector2i(4, 2)).get("passable", true),
		"Scheduled section becomes impassable on its round")
	_check(rules.tile_definition(second, Vector2i(5, 2)).get("passable", false),
		"Unscheduled neighboring section remains passable")
	var occupied := first.duplicate(true)
	_entity(occupied, "knight").position = Vector2i(4, 2)
	var fallen := _round(occupied, "Collapse under hero")
	if not fallen.is_empty():
		_check(_entity(fallen, "knight").get("hp", 0) <= 0,
			"A hero on a collapsing section falls and is defeated")
	_entity(second, "knight").position = Vector2i(9, 2)
	var won := _round(second, "Bridge exit")
	if not won.is_empty():
		_check(won.outcome == "victory", "Living hero reaching far side wins")


func _bridge_opening() -> Dictionary:
	var defs: Dictionary = Catalog.read_default()
	var state: Dictionary = rules.open_mission(defs, "bridge_is_out", ["necromancer", "rogue", "bard"])
	_check(not state.is_empty(), "Authored bridge opens for the test company")
	if not state.is_empty():
		for id in state.party:
			_entity(state, id).hp = 1000
			_entity(state, id).max_hp = 1000
	return state


func _remove_bridge_enemies(state: Dictionary) -> void:
	for unit in state.units:
		if Board.team(state, unit) == "enemies":
			unit.hp = 0


func _bridge_hits(events: Array) -> Array:
	return events.filter(func(event: Dictionary) -> bool:
		return event.get("type") == "bridge_hit")


func _test_saboteur_stop_move() -> void:
	var defs: Dictionary = Catalog.read_default()
	var state: Dictionary = rules.open_mission(defs, "bridge_is_out", ["knight", "healer", "wizard"])
	_check(not state.is_empty(), "Stock bridge opens for stopped saboteur test")
	if state.is_empty():
		return
	var start: Vector2i = _entity(state, "bridge_raider").position
	var free := _round(state.duplicate(true), "Unrestrained saboteur approaches")
	if free.is_empty():
		return
	_check(_entity(free, "bridge_raider").position != start,
		"Unrestrained saboteur would move toward the crossing")
	var stopped := state.duplicate(true)
	_entity(stopped, "bridge_raider").statuses["held_in_place"] = {"source_id": "knight"}
	var result := _round(stopped, "Saboteur held in place")
	if not result.is_empty():
		_check(_entity(result, "bridge_raider").position == start,
			"Ordinary stop_move prevents the saboteur's voluntary approach")


func _test_stranded_spent_swap() -> void:
	var defs: Dictionary = Catalog.read_default()
	# Give only the Knight a one-use swap, already spent. No deployed hero has
	# another nonlocal movement ability.
	defs.classes.knight.abilities.append("ogre_swap")
	var state: Dictionary = rules.open_mission(defs, "bridge_is_out", ["knight", "healer", "wizard"])
	_check(not state.is_empty(), "Stock bridge opens with the controlled one-use swap")
	if state.is_empty():
		return
	_entity(state, "knight")["ability_uses"] = {"ogre_swap": 1}
	for cell in [Vector2i(2, 1), Vector2i(2, 2), Vector2i(2, 3)]:
		Board.set_tile(state, cell, "void")
	_check(not rules.tile_definition(state, Vector2i(2, 2)).get("passable", true),
		"Controlled stranded company has a severed center lane")
	var result := _round(state, "Severed bridge with only a spent swap")
	if not result.is_empty():
		_check(result.outcome == "defeat",
			"A spent one-use swap cannot keep a stranded company in an ongoing mission")


func _test_bridge_stranded_company() -> void:
	var defs: Dictionary = Catalog.read_default()
	var state: Dictionary = rules.open_mission(defs, "bridge_is_out", ["knight", "healer", "wizard"])
	_check(not state.is_empty(), "Stock company opens for the stranded-crossing test")
	if state.is_empty():
		return
	var spans := [Vector2i(2, 1), Vector2i(2, 2), Vector2i(2, 3)]
	var severed := false
	for turn in range(1, 31):
		var before := state.duplicate(true)
		state = _round(state, "Stock company waits for bridge sabotage round %d" % turn)
		if state.is_empty():
			return
		var closed := true
		for cell in spans:
			closed = closed and not rules.tile_definition(state, cell).get("passable", true)
		if closed:
			severed = true
			for id in state.party:
				var hero := _entity(state, id)
				_check(hero.get("hp", 0) > 0 and hero.position.x < 2,
					"Stranded stock company remains living on the west side")
			_check(state.outcome == "defeat",
				"A living company with no crossing or gap bypass loses when all lanes are severed")
			# The same final sabotage must not defeat a living hero already beyond the gap.
			_entity(before, "knight").position = Vector2i(6, 3)
			var far_bank := _round(before, "Final bridge cut with a hero on the far bank")
			if not far_bank.is_empty():
				_check(far_bank.outcome != "defeat",
					"A hero on the far bank retains a viable route to the exit")
			break
		if state.outcome != "ongoing":
			break
	_check(severed, "Uninterrupted saboteurs sever all three stock crossing lanes")


func _test_authored_bridge_pressure() -> void:
	var state := _bridge_opening()
	if state.is_empty():
		return
	_check(rules.deadline(state) <= 0, "Authored bridge has no fixed round deadline")
	var late := state.duplicate(true)
	_remove_bridge_enemies(late)
	late.round = 100
	var late_result := _round(late, "Bridge with enemies cleared at a late round")
	if not late_result.is_empty():
		_check(late_result.outcome == "ongoing",
			"Neither the late round nor clearing enemies ends the crossing")
	var crossing := late.duplicate(true)
	_entity(crossing, "necromancer").position = crossing.objective.exit
	var won := _round(crossing, "Bridge exit at a late round")
	if not won.is_empty():
		_check(won.outcome == "victory", "A living hero reaching the far bank wins")

	# Clear attackers between rounds to observe new arrivals independently of combat.
	var seen: Dictionary = {}
	for unit in state.units:
		if Board.team(state, unit) == "enemies":
			seen[unit.id] = true
	var arrivals := 0
	for turn in range(1, 21):
		_remove_bridge_enemies(state)
		state = _round(state, "Bridge reinforcement round %d" % turn)
		if state.is_empty():
			return
		for unit in state.units:
			if Board.team(state, unit) == "enemies" and unit.get("hp", 0) > 0 and not seen.has(unit.id):
				seen[unit.id] = true
				arrivals += 1
		if state.outcome != "ongoing":
			break
	_check(arrivals >= 2, "Cleared bridge attackers are replaced repeatedly")


func _test_bridge_sabotage() -> void:
	var state := _bridge_opening()
	if state.is_empty():
		return
	var hit_counts: Dictionary = {}
	var saw_crack := false
	var saw_drop := false
	var checked_interruption := false
	for turn in range(1, 31):
		var forecast: Dictionary = rules.preview_round(state)
		_check(forecast.get("valid", false), "Bridge sabotage forecast is valid")
		if not forecast.get("valid", false):
			return
		var hits := _bridge_hits(forecast.get("events", []))
		if not hits.is_empty() and not checked_interruption:
			var interrupted := state.duplicate(true)
			_remove_bridge_enemies(interrupted)
			var interrupted_plan: Dictionary = rules.preview_round(interrupted)
			_check(interrupted_plan.get("valid", false), "Clearing attackers still forecasts")
			if interrupted_plan.get("valid", false):
				_check(_bridge_hits(interrupted_plan.get("events", [])).is_empty(),
					"Removing attackers prevents their forecast sabotage")
			checked_interruption = true
		var result := _round(state, "Bridge sabotage round %d" % turn)
		if result.is_empty():
			return
		for hit in hits:
			var cell: Variant = hit.get("position")
			_check(cell is Vector2i, "Each observable bridge hit identifies its cell")
			if not cell is Vector2i:
				continue
			hit_counts[cell] = hit_counts.get(cell, 0) + 1
			if hit_counts[cell] == 1:
				_check(rules.tile_definition(state, cell).get("passable", false),
					"First hit targets a still-passable bridge cell")
				_check(rules.tile_definition(result, cell).get("passable", false),
					"First observable hit cracks rather than drops its bridge cell")
				saw_crack = true
			elif hit_counts[cell] == 2:
				_check(not rules.tile_definition(result, cell).get("passable", true),
					"Second hit on the same bridge cell drops it")
				saw_drop = true
		state = result
		if saw_drop or state.outcome != "ongoing":
			break
	_check(saw_crack, "An attacker produces an observable bridge hit")
	_check(saw_drop, "Repeated sabotage can drop a previously hit bridge cell")
	_check(checked_interruption, "A forecast sabotage attempt can be interrupted")


func _test_combat_untimed() -> void:
	var units := _heroes()
	units.append(_unit("enemy", "harpooner", Vector2i(8, 8)))
	var state := _fixture(_objective("defeat_all", {"team": "enemies"}), units)
	if state.is_empty():
		return
	state.round = 100
	var result := _round(state, "Conventional combat at a late round")
	if not result.is_empty():
		_check(result.outcome == "ongoing", "Conventional combat remains untimed")


func _test_noise() -> void:
	var obj := _objective("treasure_noise", {"treasure": Vector2i(4, 4),
		"noise": 3, "threshold": 6})
	var state := _fixture(obj, _heroes())
	if state.is_empty():
		return
	state = rules.choose_manual(state, "knight", "move", "1,0")
	var moved := _round(state, "Silent hero move")
	if not moved.is_empty():
		_check(_entity(moved, "knight").position == Vector2i(1, 0)
			and moved.objective.get("noise") == 2,
			"An executed move is silent and a quiet hero round reduces noise by one")
	var floor_state := _fixture(obj, _heroes())
	floor_state.objective.noise = 0
	var floor_result := _round(floor_state, "Quiet noise floor")
	if not floor_result.is_empty():
		_check(floor_result.objective.get("noise") == 0, "Quiet rounds cannot lower noise below zero")
	var aura: Dictionary = rules.choose_manual(_fixture(obj, _heroes()), "knight", "knight_aura", "")
	var guarded := _round(aura, "Silent Reflecting Aura")
	if not guarded.is_empty():
		_check(_entity(guarded, "knight").statuses.has("aura") and guarded.objective.noise == obj.noise - 1,
			"An executed Reflecting Aura is silent and still allows quiet-round reduction")
	var noisy := _fixture(obj, _heroes())
	_entity(noisy, "healer").hp = 5
	noisy = rules.choose_manual(noisy, "healer", "healer_heal", "")
	var ability_plan: Dictionary = rules.preview_round(noisy)
	_check(ability_plan.get("events", []).any(func(event: Dictionary) -> bool:
		return event.get("type") == "heal" \
			and event.get("resolved_action", {}).get("unit_id") == "healer" \
			and event.get("resolved_action", {}).get("ability_id") == "healer_heal"),
		"Noise fixture actually executes the Healer's heal")
	var ability := _round(noisy, "Hero ability noise")
	if not ability.is_empty():
		_check(ability.objective.get("noise") == 5,
			"An executed non-movement hero ability costs two and prevents quiet reduction")
	var boundary := _fixture(obj, _heroes())
	boundary.objective.noise = 4
	_entity(boundary, "healer").hp = 5
	boundary = rules.choose_manual(boundary, "healer", "healer_heal", "")
	var equal := _round(boundary, "Noise at threshold")
	if not equal.is_empty():
		_check(equal.objective.get("noise") == 6 and equal.outcome == "ongoing",
			"Equality with threshold is safe")
	var quiet := _fixture(obj, _heroes())
	if quiet.is_empty():
		return
	_entity(quiet, "knight").position = Vector2i(4, 4)
	var won := _round(quiet, "Quiet treasure")
	if not won.is_empty():
		_check(won.outcome == "victory", "Reaching treasure within budget wins")
	_test_noise_treasure_boundary(obj)
	_test_noise_enemies(obj)
	_test_noise_song()
	_test_noise_fitted_actions()


func _test_noise_treasure_boundary(obj: Dictionary) -> void:
	var defs: Dictionary = Fixture.definitions()
	defs.abilities.healer_heal.params.prefer_wounded_self = true
	defs.behaviors["fixture_heal"] = {"handler": "use_ability", "params": {"ability": "healer_heal"}}
	defs.orders["fixture_heal"] = {"label": "Heal"}
	defs.characters.healer.habits = {"fixture_heal": "fixture_heal"}
	var opening := _fixture(obj, _heroes(), "", false, defs)
	if opening.is_empty():
		return
	_entity(opening, "knight").position = obj.treasure + Vector2i.LEFT
	_entity(opening, "healer").hp = 5
	opening = rules.set_order(opening, "healer", "fixture_heal")
	opening = rules.choose_manual(opening, "knight", "move", Board.cell_id(obj.treasure))
	for excess in [0, 1]:
		var state := opening.duplicate(true)
		state.objective.noise = obj.threshold - 2 + excess
		var result := _round(state, "Reach treasure before a later standing Heal, excess=%d" % excess)
		if not result.is_empty():
			_check(_entity(result, "knight").position == obj.treasure and _entity(result, "healer").hp > 5,
				"Knight reaches treasure and the later Healer still acts")
			_check(result.objective.noise == obj.threshold + excess
				and result.outcome == ("victory" if excess == 0 else "defeat"),
				"At treasure, the exact round-end limit wins and exceeding it loses")


func _test_noise_enemies(obj: Dictionary) -> void:
	var units := _heroes()
	units.append(_unit("enemy", "harpooner", Vector2i(1, 0)))
	var state := _fixture(obj, units, "noise_enemy")
	if state.is_empty():
		return
	var plan: Dictionary = rules.preview_round(state)
	_check(plan.get("events", []).any(func(event: Dictionary) -> bool:
		return event.get("resolved_action", {}).get("unit_id") == "enemy" \
			and event.get("resolved_action", {}).get("ability_id") == "enemy_attack"),
		"Noise enemy fixture actually executes its attack")
	var attacked := _round(state, "Enemy attack in quiet hero round")
	if not attacked.is_empty():
		_check(attacked.objective.get("noise") == 3,
			"Hostile ability adds one even when quiet heroes reduce noise by one")
	var noisy := state.duplicate(true)
	_entity(noisy, "healer").hp = 5
	noisy = rules.choose_manual(noisy, "healer", "healer_heal", "")
	var combined := _round(noisy, "Hero and enemy abilities")
	if not combined.is_empty():
		_check(combined.objective.get("noise") == 6,
			"Hostile ability adds one alongside a noisy hero ability, without quiet reduction")
	var skipped := state.duplicate(true)
	_entity(skipped, "enemy").statuses["knockdown"] = {"source_id": "knight"}
	var blocked := _round(skipped, "Skipped enemy ability")
	if not blocked.is_empty():
		_check(blocked.objective.get("noise") == 2,
			"A skipped hostile action makes no noise; quiet heroes reduce noise")
	var holding := state.duplicate(true)
	_entity(holding, "enemy").position = Vector2i(11, 11)
	var held := _round(holding, "Holding enemy")
	if not held.is_empty():
		_check(held.objective.get("noise") == 2,
			"A hostile with no executed ability makes no noise")
	var approaching := state.duplicate(true)
	_entity(approaching, "enemy").position = Vector2i(4, 0)
	var move_plan: Dictionary = rules.preview_round(approaching)
	_check(move_plan.get("events", []).any(func(event: Dictionary) -> bool:
		return event.get("resolved_action", {}).get("unit_id") == "enemy" \
			and event.get("resolved_action", {}).get("ability_id") == "move"),
		"Noise enemy fixture actually approaches")
	var moved := _round(approaching, "Enemy movement")
	if not moved.is_empty():
		_check(moved.objective.get("noise") == 2,
			"Enemy movement is silent and does not prevent quiet hero reduction")


func _test_noise_song() -> void:
	var defs: Dictionary = Catalog.read_default()
	defs.characters.goblin.erase("behavior")
	defs.classes.enemy.erase("behavior")
	var state: Dictionary = rules.open_mission(defs, "dont_wake_the_giant", ["bard", "knight", "healer"])
	_check(not state.is_empty(), "Song noise stock fixture opens")
	if state.is_empty():
		return
	state.orders = {}
	state.objective.noise = 0
	state = rules.choose_manual(state, "bard", "healing_sonnet", "treasure_guard")
	var plan: Dictionary = rules.preview_round(state)
	_check(plan.get("events", []).any(func(event: Dictionary) -> bool:
		return event.get("resolved_action", {}).get("unit_id") == "bard" \
			and event.get("resolved_action", {}).get("ability_id") == "healing_sonnet"),
		"Song noise fixture executes the performance")
	var result := _round(state, "Song noise")
	if not result.is_empty():
		_check(result.objective.get("noise") == 3, "An executed hero song still costs three noise")


func _test_noise_fitted_actions() -> void:
	var defs: Dictionary = Catalog.read_default()
	defs.characters.goblin.erase("behavior")
	defs.classes.enemy.erase("behavior")
	for hero in ["knight", "bard"]:
		var party := ["blacksmith", hero, "healer"]
		var state: Dictionary = rules.open_mission(defs, "dont_wake_the_giant", party)
		_check(not state.is_empty(), "Fitted noise fixture opens for " + hero)
		if state.is_empty():
			continue
		state.orders = {}
		state.objective.noise = 0
		_entity(state, hero).fitted_by = "blacksmith"
		var ability := "knight_push" if hero == "knight" else "healing_sonnet"
		var target := "treasure_guard" if hero == "knight" else "healer"
		var alternate := "fitted_pull" if hero == "knight" else "healing_sonnet_in_tune"
		if hero == "knight":
			_entity(state, "treasure_guard").position = Vector2i(3, 1)
		else:
			_entity(state, "healer").hp = 1
		state = rules.choose_manual(state, hero, ability, target)
		_check(state.overrides.has(hero), "Fitted noise fixture stages " + ability)
		var plan: Dictionary = rules.preview_round(state)
		_check(plan.get("events", []).any(func(event: Dictionary) -> bool:
			return event.get("resolved_action", {}).get("unit_id") == hero \
				and event.get("resolved_action", {}).get("ability_id") == alternate),
			"Fitted noise fixture executes " + alternate)
		var result := _round(state, "Fitted noise " + ability)
		if result.is_empty():
			continue
		_check(not _entity(result, hero).has("fitted_by"),
			"Fitted noise action consumes the fitting")
		if hero == "knight":
			_check(_entity(result, "treasure_guard").position == Vector2i(2, 1),
				"Fitted Pull actually moves the target")
		else:
			_check(_entity(result, "healer").hp > 1, "Fitted Sonnet actually heals the target")
		_check(result.objective.get("noise") == (2 if hero == "knight" else 3),
			"Fitted %s uses its source action's noise cost" % ability)


func _test_ritual() -> void:
	var circles := [Vector2i(3, 3), Vector2i(4, 3), Vector2i(5, 3)]
	var obj := _objective("ritual", {"circles": circles, "required_turns": 2, "held_turns": 0})
	var units := _heroes()
	units.append(_unit("enemy", "harpooner", circles[2]))
	var state := _fixture(obj, units)
	if state.is_empty():
		return
	_entity(state, "knight").position = circles[0]
	_entity(state, "healer").position = circles[1]
	var first := _round(state, "First complete ritual turn")
	if first.is_empty():
		return
	_check(first.outcome == "ongoing" and first.objective.get("held_turns") == 1,
		"Enemy occupies a circle and one complete turn is insufficient")
	var broken := first.duplicate(true)
	_entity(broken, "enemy").position = Vector2i(7, 7)
	broken = _round(broken, "Broken ritual")
	if not broken.is_empty():
		_check(broken.outcome == "ongoing" and broken.objective.get("held_turns") == 0,
			"Breaking occupancy resets consecutive-turn progress")
	var second := _round(first, "Second complete ritual turn")
	if not second.is_empty():
		_check(second.outcome == "victory", "Two consecutive fully occupied turns win")
	var all_heroes := _fixture(obj, _heroes())
	if all_heroes.is_empty():
		return
	for index in range(3):
		_entity(all_heroes, all_heroes.party[index]).position = circles[index]
	all_heroes = _round(all_heroes, "Hero-only ritual first turn")
	if not all_heroes.is_empty():
		all_heroes = _round(all_heroes, "Hero-only ritual second turn")
		if not all_heroes.is_empty():
			_check(all_heroes.outcome == "victory", "Three heroes can occupy the circles without an enemy")
	_entity(first, "enemy").hp = 0
	var corpse := _round(first, "Dead ritual occupant")
	if not corpse.is_empty():
		_check(corpse.outcome != "victory", "Dead enemy does not occupy a circle")


func _test_ritual_future_occupants() -> void:
	var obj := _objective("ritual", {"circles": [Vector2i(3, 3), Vector2i(4, 3), Vector2i(5, 3)],
		"required_turns": 2, "held_turns": 0})
	for has_wave in [true, false]:
		var waves := {"interval": 3, "placements": ["harpooner"]} if has_wave else {}
		var state := _wave_fixture(waves, obj)
		_check(not state.is_empty(), "Ritual capacity fixture opens")
		if state.is_empty():
			continue
		state.round = 2
		_entity(state, "wizard").hp = 0
		var result := _round(state, "Ritual capacity at end of round 2, wave=%s" % has_wave)
		if result.is_empty():
			continue
		if not has_wave:
			_check(result.outcome == "defeat",
				"Two non-summoning heroes and no future wave cannot fill three circles")
			continue
		var arrived: bool = result.units.any(func(unit: Dictionary) -> bool:
			return unit.character_id == "harpooner" and unit.hp > 0 and unit.position == Vector2i(5, 1))
		_check(result.outcome == "ongoing" and result.round == 3 and arrived,
			"Future enemies prevent premature ritual defeat and actually enter for round 3")
		var wiped := state.duplicate(true)
		_entity(wiped, "knight").hp = 0
		_entity(wiped, "healer").hp = 0
		var lost := _round(wiped, "Ritual party wipe before scheduled wave")
		if not lost.is_empty():
			_check(lost.outcome == "defeat", "A future ritual wave does not prevent party-wipe defeat")


func _test_wagon() -> void:
	var obj := _objective("wagon", {"subject": "wagon", "destination": Vector2i(5, 4)})
	var units := _heroes()
	units.append(_unit("wagon", "ferryman", Vector2i(3, 4)))
	units.append(_unit("enemy", "harpooner", Vector2i(3, 5)))
	var state := _fixture(obj, units)
	if state.is_empty():
		return
	var stalled := _round(state, "Enemy adjacent to wagon")
	if stalled.is_empty():
		return
	_check(_entity(stalled, "wagon").position == Vector2i(3, 4),
		"Living adjacent enemy stalls wagon")
	var pushed_state := state.duplicate(true)
	_entity(pushed_state, "knight").position = Vector2i(2, 5)
	var push: Dictionary = rules.preview(pushed_state, "knight", "knight_push", "enemy")
	_check(push.get("valid", false), "Knight can push an adjacent wagon threat")
	if push.get("valid", false):
		pushed_state = rules.apply_plan(pushed_state, push)
		var cleared := _round(pushed_state, "Push clears wagon perimeter")
		if not cleared.is_empty():
			_check(_entity(cleared, "enemy").hp > 0 and _entity(cleared, "wagon").position == Vector2i(4, 4),
				"Displacing a living enemy lets the wagon advance without elimination")
	_entity(state, "enemy").hp = 0
	var moving := _round(state, "Defeated enemy adjacent to wagon")
	if moving.is_empty():
		return
	_check(_entity(moving, "wagon").position == Vector2i(4, 4),
		"Defeated adjacent enemy does not stall wagon; wagon advances one tile")
	_check(moving.outcome == "ongoing", "Wagon has not yet reached destination")
	var arrival := _round(moving, "Wagon arrival")
	if not arrival.is_empty():
		_check(arrival.outcome == "victory", "Wagon reaching village wins")
	var destroyed := state.duplicate(true)
	_entity(destroyed, "wagon").hp = 0
	var lost := _round(destroyed, "Destroyed wagon")
	if not lost.is_empty():
		_check(lost.outcome == "defeat", "Destroying wagon fails mission")
	_test_wagon_targeting(obj)


func _test_wagon_targeting(obj: Dictionary) -> void:
	var units := _heroes()
	units.append(_unit("wagon", "ferryman", Vector2i(3, 4)))
	units.append(_unit("enemy", "harpooner", Vector2i(3, 5)))
	var state := _fixture(obj, units, "wagon_raider")
	if state.is_empty():
		return
	_entity(state, "knight").position = Vector2i(4, 5)
	# Match the authored wagon raider's civilian-only fallback and strike targeting.
	var forecast: Dictionary = rules.preview_round(state)
	_check(forecast.get("valid", false), "Wagon targeting forecast is valid")
	if not forecast.get("valid", false):
		return
	var hit_wagon := false
	for event in forecast.get("events", []):
		if event.get("type") == "damage" and event.get("source_id") == "enemy" \
				and event.get("target_id") == "wagon":
			hit_wagon = true
	_check(hit_wagon, "Civilian-targeting raider attacks wagon with a hero also adjacent")
	_round(state, "Wagon priority")


func _test_objective_knockdown() -> void:
	for kind in ["wagon", "sheep"]:
		for before_slot in [true, false]:
			_objective_knockdown_case(kind, before_slot, false)
			_objective_knockdown_case(kind, before_slot, true)


func _objective_knockdown_case(kind: String, before_slot: bool, jelly: bool) -> void:
	var start := Vector2i(4, 4)
	var obj := _objective("wagon", {"subject": "subject", "destination": Vector2i(9, 4)}) \
		if kind == "wagon" else _objective("herd_sheep", {
			"subjects": ["subject"], "pen": [Vector2i(9, 9)]})
	var wizard := _unit("wizard", "wizard", Vector2i(3, 4))
	var subject := _unit("subject", "ferryman", start)
	var units := [_unit("knight", "knight", Vector2i(0, 0)),
		_unit("healer", "healer", Vector2i(0, 1))]
	units.append_array([wizard, subject] if before_slot else [subject, wizard])
	var state := _fixture(obj, units, "sheep" if kind == "sheep" else "", true)
	if state.is_empty():
		return
	# A targeted, harmless authored knockdown makes initiative order the only variable.
	if jelly:
		_entity(state, "subject")["alchemy_statuses"] = {"jelly_knees": {"source_id": "wizard"}}
	var label := "%s knockdown %s nominal slot%s" % [
		kind, "before" if before_slot else "after", " with Jelly Knees" if jelly else ""]
	var action: Dictionary = rules.preview(state, "wizard", "wizard_blast", "subject")
	_check(action.get("valid", false) and _entity(action.get("result", state), "subject").statuses.has("knockdown"),
		label + ": fixture applies authored knockdown")
	state = rules.choose_manual(state, "wizard", "wizard_blast", "subject")
	var skipped := _round(state, label)
	if skipped.is_empty():
		return
	var recovered := _entity(skipped, "subject")
	_check(recovered.position == start, label + ": skips objective movement")
	_check(not recovered.statuses.has("knockdown")
		and not recovered.get("alchemy_statuses", {}).has("jelly_knees"),
		label + ": consumes concurrent knockdowns on that activation")
	skipped.overrides = {}
	var resumed := _round(skipped, label + " following round")
	if not resumed.is_empty():
		_check(_entity(resumed, "subject").position != start,
			label + ": resumes movement the following round")


func _test_mixed_objective_skips() -> void:
	for mode in ["guard", "hold", "guard_hit"]:
		var hit_before_objective: bool = mode == "guard_hit"
		var guard: bool = mode != "hold"
		var subject := _unit("subject", "ferryman", Vector2i(4, 4))
		subject.hp = 20
		subject.max_hp = 20
		subject.statuses = {"laughter": {"source_id": "bard"}, "knockdown": {"source_id": "wizard"}}
		var bard := _unit("bard", "bard", Vector2i(0, 3))
		bard["upgrades"] = {"fixture_laughing_fit": 1}
		var units := [bard, subject, _unit("healer", "healer", Vector2i(3, 4)),
			_unit("knight", "knight", Vector2i(0, 0)), _unit("wizard", "wizard", Vector2i(0, 2))]
		var state := _fixture(_objective("wagon", {
			"subject": "subject", "destination": Vector2i(9, 4)}), units,
			"mixed_skips" if guard else "mixed_hold")
		if state.is_empty():
			return
		if hit_before_objective:
			state = rules.choose_manual(state, "healer", "healer_bonk", "subject")
		var label: String = "Mixed skips " + mode
		var before := state.duplicate(true)
		var plan: Dictionary = rules.preview_round(state)
		_check(plan.get("valid", false) and state == before and plan == rules.preview_round(state),
			label + ": forecast is valid, pure and repeatable")
		if not plan.get("valid", false):
			continue
		var result: Dictionary = rules.commit_round(state, plan)
		_check(result == plan.get("result"), label + ": commit matches forecast")
		var recoveries := []
		var fit_grants := []
		var fit_consumptions := []
		var healer_event := -1
		for index in range(plan.events.size()):
			var event: Dictionary = plan.events[index]
			if event.get("type") == "recover" and event.get("unit_id") == "subject":
				recoveries.append({"index": index, "ids": event.get("status_ids", [])})
			if event.get("type") == "status" and event.get("status_id") == "laughing_fit" \
					and event.get("unit_id") == "subject":
				if str(event.get("text", "")).contains("drops their guard"):
					fit_grants.append(index)
				elif str(event.get("text", "")).contains("increases the hit"):
					fit_consumptions.append(index)
				else:
					_check(false, label + ": unexpected Laughing Fit status event")
			if (event.get("unit_id") == "healer" and event.get("type") == "wait") \
					or (event.get("source_id") == "healer" and event.get("type") == "damage"):
				healer_event = index
		_check(recoveries.size() == 1 and healer_event >= 0, label + ": one actual activation is skipped")
		if recoveries.size() == 1 and healer_event >= 0:
			_check("laughter" in recoveries[0].ids and "knockdown" in recoveries[0].ids
				and ((recoveries[0].index < healer_event) == guard),
				label + ": both effects are credited at the next real activation")
		_check(fit_grants.size() == 1 and recoveries.size() == 1
			and fit_grants[0] == recoveries[0].index + 1,
			label + ": Laughing Fit is granted and reported once at that activation")
		_check(fit_consumptions.size() == (1 if hit_before_objective else 0)
			and (not hit_before_objective or fit_consumptions[0] < healer_event),
			label + ": intervening hit reports one consumption and no duplicate")
		var after := _entity(result, "subject")
		_check(after.position == (Vector2i(5, 4) if guard else Vector2i(4, 4))
			and not after.statuses.has("aura") and not after.statuses.has("knockdown")
			and after.statuses.get("laughter", {}).has("immune_through_round"),
			label + ": only the real activation is skipped and laughter immunity retained")
		_check(after.hp == (16 if hit_before_objective else 20), label + ": intervening hit gets one bonus")
		var hit: Dictionary = rules.preview(result, "healer", "healer_bonk", "subject")
		_check(hit.get("valid", false), label + ": follow-up hit is legal")
		if hit.get("valid", false):
			var hit_fits := _fit_event_count(hit.events, "increases the hit")
			_check(hit_fits == (0 if hit_before_objective else 1),
				label + ": follow-up reports exactly the unspent consumption")
			_check(_fit_event_count(hit.events, "drops their guard") == 0,
				label + ": follow-up does not report another grant")
			var once: Dictionary = rules.apply_plan(result, hit)
			_check(_entity(once, "subject").hp == (14 if hit_before_objective else 16),
				label + ": next hit receives only any unspent bonus")
			var second: Dictionary = rules.preview(once, "healer", "healer_bonk", "subject")
			_check(second.get("valid", false), label + ": second follow-up hit is legal")
			if second.get("valid", false):
				_check(_fit_event_count(second.events, "increases the hit") == 0
					and _fit_event_count(second.events, "drops their guard") == 0,
					label + ": second follow-up reports no repeated consumption")
				_check(_entity(rules.apply_plan(once, second), "subject").hp
					== (12 if hit_before_objective else 14), label + ": no extra damage on the second hit")


func _fit_event_count(events: Array, phrase: String) -> int:
	var count := 0
	for event in events:
		if event.get("type") == "status" and event.get("status_id") == "laughing_fit" \
				and event.get("unit_id") == "subject" and str(event.get("text", "")).contains(phrase):
			count += 1
	return count


func _test_guard_objective_knockdown() -> void:
	for before_slot in [true, false]:
		var wizard := _unit("wizard", "wizard", Vector2i(3, 4))
		var subject := _unit("subject", "ferryman", Vector2i(4, 4))
		var units := [_unit("knight", "knight", Vector2i(0, 0)),
			_unit("healer", "healer", Vector2i(0, 1))]
		units.append_array([wizard, subject] if before_slot else [subject, wizard])
		var state := _fixture(_objective("wagon", {
			"subject": "subject", "destination": Vector2i(9, 4)}), units, "objective_guard", true)
		if state.is_empty():
			continue
		state = rules.choose_manual(state, "wizard", "wizard_blast", "subject")
		var label := "Guard wagon knockdown " + ("before" if before_slot else "after") + " initiative"
		var result := _round(state, label)
		if result.is_empty():
			continue
		var wagon := _entity(result, "subject")
		_check(wagon.position == (Vector2i(5, 4) if before_slot else Vector2i(4, 4))
			and wagon.statuses.has("aura") != before_slot and not wagon.statuses.has("knockdown"),
			label + ": skips exactly the next real activation, not both")


func _test_ordinary_selected_hold_recovery() -> void:
	var state := _fixture(_objective("survive", {"turns": 5}), _heroes(), "ordinary_hold")
	if state.is_empty():
		return
	state = rules.set_order(state, "knight", "order_hold")
	_check(state.orders.get("knight") == "order_hold", "Ordinary hero selects Hold")
	_entity(state, "knight").statuses = {"knockdown": {"source_id": "wizard"}}
	var plan: Dictionary = rules.preview_round(state)
	_check(plan.get("valid", false), "Ordinary selected Hold recovery forecasts")
	if not plan.get("valid", false):
		return
	var recoveries: Array = plan.events.filter(func(event: Dictionary) -> bool:
		return event.get("type") == "recover" and event.get("unit_id") == "knight" \
			and "knockdown" in event.get("status_ids", []))
	var result: Dictionary = rules.commit_round(state, plan)
	_check(recoveries.size() == 1 and not _entity(result, "knight").statuses.has("knockdown"),
		"Ordinary hero recovers at initiative even when explicitly ordered to Hold")
