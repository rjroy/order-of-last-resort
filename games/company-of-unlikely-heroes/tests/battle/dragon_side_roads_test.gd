extends SceneTree

# Run: godot --headless --path games/company-of-unlikely-heroes --script res://tests/battle/dragon_side_roads_test.gd
const Catalog = preload("res://content/catalog.gd")
const Board = preload("res://rules/board.gd")
const Fixture = preload("res://tests/fixtures/rules_catalog.gd")
const FrontierObjectives = preload("res://rules/frontier_objectives.gd")
const FrontierCombat = preload("res://rules/frontier_combat.gd")
const Rules = preload("res://rules/rules.gd")

const TIERS := {
	"slayers_yard_sale": 1,
	"ditch_right_of_way": 2,
	"knock_before_opening": 3,
	"scree_run": 4,
	"make_an_example": 5,
}
const REQUIRED_CHAPTERS := {
	"slayers_yard_sale": "unreasonable_eviction",
	"ditch_right_of_way": "modest_retirement",
	"knock_before_opening": "empty_mountain",
	"scree_run": "one_last_flight",
	"make_an_example": "one_last_flight",
}
const PARTY := ["knight", "healer", "wizard"]

var failures: Array[String] = []
var rules := Rules.new()


func _initialize() -> void:
	var defs: Dictionary = Catalog.read_default()
	_check(not defs.is_empty(), "Default catalog loads")
	if not defs.is_empty():
		_check_missions(defs)
		_test_schedule_validation(defs)
		_test_stock_hunt_caller_death(defs)
		_test_stock_slayer_guards(defs)
	_test_guard_formation()
	_test_ford_closure()
	_test_finite_entries()
	_test_rockfall()
	_test_forced_shelf_entry()
	_test_hunt_call()
	for failure in failures:
		push_error("FAIL: " + failure)
	if failures.is_empty():
		print("PASS: dragon side roads standalone catalog boundary")
	quit(0 if failures.is_empty() else 1)


func _check_missions(defs: Dictionary) -> void:
	for id in TIERS:
		var reports: Dictionary = defs.get("mission_reports", {})
		_check(reports.has(id), id + " has a gated road report")
		if reports.has(id):
			var report: Dictionary = reports[id]
			_check(report.get("requires_chapter_win") == REQUIRED_CHAPTERS[id],
				id + " requires its canonical chapter victory")
			_check(report.get("destination_descriptors", []).is_empty(),
				id + " is not a commission destination")
		for chain in defs.get("story_chains", {}).values():
			for chapter in chain.get("chapters", []):
				_check(chapter.get("destination_id") != id,
					id + " is not a story chapter")
		if not defs.get("missions", {}).has(id):
			_check(false, id + " is registered in the default standalone catalog")
			continue
		var mission: Dictionary = defs.missions[id]
		_check(mission.get("tier") == TIERS[id], id + " has its intended tier")
		_check(mission.get("objective", {}).get("handler") == "defeat_all",
			id + " uses the normal defeat-all objective")
		var wipe := false
		for failure in mission.get("failures", []):
			if failure.get("handler") == "party_wiped":
				wipe = true
		_check(wipe, id + " loses when the party is wiped")
		var party: Array = mission.get("default_party", [])
		_check(party.size() == 3, id + " has an authored standalone party")
		if party.size() != 3:
			continue
		var state: Dictionary = Rules.open_mission(defs, id, party)
		_check(not state.is_empty(), id + " opens with its standalone party")
		if not state.is_empty():
			_check(state.party == party, id + " deploys its standalone party")
			_check_terminal_outcomes(state, id)
		var alternative: Dictionary = Rules.open_mission(defs, id, PARTY)
		_check(not alternative.is_empty(), id + " accepts the starting company")


func _check_terminal_outcomes(opening: Dictionary, id: String) -> void:
	var cleared := opening.duplicate(true)
	for unit in cleared.units:
		if Board.team(cleared, unit) == "enemies":
			unit.hp = 0
	_check_round_outcome(cleared, id, "victory", "clearing the enemies wins")

	var wiped := cleared.duplicate(true)
	for unit in wiped.units:
		if unit.id in wiped.party:
			unit.hp = 0
	_check_round_outcome(wiped, id, "defeat",
		"a simultaneous party wipe takes priority over clearing the enemies")


func _check_round_outcome(state: Dictionary, id: String, expected: String, description: String) -> void:
	var before := state.duplicate(true)
	var plan := rules.preview_round(state)
	_check(plan.get("valid", false), id + ": terminal round forecasts")
	_check(state == before, id + ": forecast does not mutate its input")
	if not plan.get("valid", false):
		return
	_check(plan.result.get("outcome") == expected, id + ": " + description)
	var committed := rules.commit_round(state, plan)
	committed.erase("_terminal_commit")
	_check(committed == plan.result, id + ": committed terminal round matches forecast")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _test_schedule_validation(stock: Dictionary) -> void:
	var defs := stock.duplicate(true)
	_check(Catalog.validate(defs).is_empty(), "Stock story waves without schedule override remain valid")
	var encounter_id: String = defs.missions.empty_mountain.encounter
	var waves: Dictionary = defs.encounters[encounter_id].reinforcements
	var entries: Dictionary = waves.entries.duplicate(true)
	waves.erase("entries")
	waves["entry_cycle"] = [entries, entries.duplicate(true)]
	waves["end_round"] = int(waves.start_round) + int(waves.interval)
	_check(Catalog.validate(defs).is_empty(),
		"Finite alternating story wave validates without schedule override")
	waves["show_schedule"] = true
	var errors := "\n".join(Catalog.validate(defs))
	_check("reinforcements.show_schedule" in errors and "defeat_all" in errors,
		"Non-defeat-all reinforcement schedule override is rejected at reinforcements.show_schedule")


func _test_stock_hunt_caller_death(stock: Dictionary) -> void:
	if not stock.missions.has("make_an_example"):
		return
	var defs := stock.duplicate(true)
	var encounter_id: String = defs.missions.make_an_example.encounter
	var encounter: Dictionary = defs.encounters[encounter_id]
	var hunt: Dictionary = encounter.hunt_call
	defs.boards[encounter.board] = {"width": 12, "height": 12, "default_tile": "stone",
		"tiles": [], "locations": {}}
	encounter.party_slots = [[3, 5], [5, 4], [7, 6]]
	encounter.placements[0].at = [5, 5]
	encounter.placements[1].at = [7, 5]
	encounter.placements[2].at = [8, 6]
	var state := Rules.open_mission(defs, "make_an_example", ["wizard", "knight", "healer"])
	_check(not state.is_empty(), "Controlled stock pursue hunt opens")
	if state.is_empty():
		return
	state.orders = {}
	Board.entity(state, hunt.caller).hp = 1
	_check(rules.hunt_mark(state) == "knight", "Caller initially marks the nearest Knight")
	state = rules.choose_manual(state, "wizard", "wizard_blast", hunt.caller)
	var plan := _forecast(state, "Caller defeated before stock pursue flankers act")
	if not plan.get("valid", false):
		return
	_check(not Board.alive(Board.entity(plan.result, hunt.caller)), "Wizard defeats the caller during the round")
	for flanker in hunt.flankers:
		var attacks: Array = plan.events.filter(func(event: Dictionary) -> bool:
			return event.get("type") == "damage" and event.get("source_id") == flanker \
				and event.get("target_id") == "healer")
		_check(not attacks.is_empty(), flanker + " immediately pursues the nearer Healer after caller falls")


func _fixture(encounter_fields: Dictionary = {}, guards := false) -> Dictionary:
	var defs := Fixture.definitions()
	if guards:
		defs.characters["archer_test"] = {"class": "enemy", "label": "Archer"}
		defs.characters["guard_test"] = {"class": "enemy", "label": "Guard",
			"traits": [{"kind": "adjacent_guard", "protects": "archer_test", "reduction": 1}]}
	for profile in defs.classes.values():
		profile.erase("behavior")
	defs.missions.fixture.objective = {"handler": "defeat_all", "team": "enemies",
		"text": "Clear", "victory_text": "Victory", "defeat_text": "Defeat",
		"victory_event": "Victory"}
	defs.missions.fixture.failures = [{"handler": "party_wiped", "event": "Wiped"}]
	defs.boards.fixture["zones"] = {"ford": [[2, 2], [2, 3]],
		"shelf": [[3, 2]], "rockfall_strip": [[4, 2], [4, 3]]}
	defs.tiles["water"] = {"label": "Water", "art_key": "open", "passable": false}
	defs.encounters.fixture.merge(encounter_fields, true)
	if encounter_fields.has("hunt_call"):
		defs.characters["flanker"] = {"class": "enemy", "label": "Flanker",
			"behavior": "threat"}
		defs.encounters.fixture.placements = [
			{"id": "knight", "character": "knight", "at": [4, 5]},
			{"id": "healer", "character": "healer", "at": [6, 5]},
			{"id": "caller", "character": "harpooner", "at": [5, 5]},
			{"id": "left", "character": "flanker", "at": [3, 5]},
			{"id": "right", "character": "flanker", "at": [4, 4]},
		]
	var state := rules.new_game(defs, "fixture")
	_check(not state.is_empty(), "Controlled encounter opens")
	if state.is_empty():
		return {}
	if encounter_fields.has("hunt_call"):
		state.party = ["knight", "healer"]
		state.orders = {}
		return state
	state.units = [_unit("knight", "knight", Vector2i(1, 2)),
		_unit("healer", "healer", Vector2i(0, 2)),
		_unit("enemy", "harpooner", Vector2i(8, 8))]
	state.party = ["knight", "healer"]
	state.orders = {}
	return state


func _unit(id: String, character: String, position: Vector2i) -> Dictionary:
	return {"id": id, "character_id": character, "position": position,
		"hp": 10, "max_hp": 10, "statuses": {}}


func _forecast(state: Dictionary, description: String) -> Dictionary:
	var before := state.duplicate(true)
	var plan := rules.preview_round(state)
	_check(plan.get("valid", false), description + ": round forecasts")
	_check(state == before, description + ": forecast leaves input unchanged")
	if plan.get("valid", false):
		var committed := rules.commit_round(state, plan)
		committed.erase("_terminal_commit")
		_check(committed == plan.result, description + ": commit matches forecast")
	return plan


func _events(plan: Dictionary, kind: String) -> Array:
	return plan.get("events", []).filter(func(event: Dictionary) -> bool: return event.get("type") == kind)


func _test_guard_formation() -> void:
	var state := _fixture({}, true)
	if state.is_empty():
		return
	state.units = [_unit("archer", "archer_test", Vector2i(4, 4)),
		_unit("guard_a", "guard_test", Vector2i(4, 3)),
		_unit("guard_b", "guard_test", Vector2i(4, 5))]
	var events: Array = []
	var protected := FrontierCombat.reduce_damage(state, Board.entity(state, "archer"), 3, events)
	Board.entity(state, "guard_a").position = Vector2i(8, 8)
	var separated := FrontierCombat.reduce_damage(state, Board.entity(state, "archer"), 3, [])
	Board.entity(state, "guard_b").position = Vector2i(8, 9)
	var exposed := FrontierCombat.reduce_damage(state, Board.entity(state, "archer"), 3, [])
	_check(protected == 1 and separated == 2 and exposed == 3,
		"Each adjacent guard independently reduces Archer damage; separation removes its protection")
	_check(events.filter(func(event: Dictionary) -> bool: return event.get("type") == "adjacent_guard").size() == 2,
		"Both adjacent guards report their protection")


func _test_stock_slayer_guards(defs: Dictionary) -> void:
	var state := Rules.open_mission(defs, "slayers_yard_sale", PARTY)
	_check(not state.is_empty(), "Slayers' Yard Sale guard scenario opens")
	if state.is_empty():
		return
	var guards: Array = state.units.filter(func(unit: Dictionary) -> bool:
		return unit.get("character_id") == "sale_shield_slayer")
	var archers: Array = state.units.filter(func(unit: Dictionary) -> bool:
		return unit.get("character_id") == "archer")
	_check(guards.size() == 2 and archers.size() == 1, "The opening has two Shield Slayers and an Archer")
	if guards.size() != 2 or archers.size() != 1:
		return
	var archer: Dictionary = archers[0]
	for guard in guards:
		_check(Board.distance(guard.position, archer.position) == 1,
			guard.id + " starts adjacent to the Archer")
		var isolated := state.duplicate(true)
		for other in guards:
			if other.id != guard.id:
				Board.entity(isolated, other.id).hp = 0
		_check(FrontierCombat.reduce_damage(isolated, Board.entity(isolated, archer.id), 5, []) == 3,
			guard.id + " prevents 2 damage on its own")
	_check(FrontierCombat.reduce_damage(state, archer, 5, []) == 1,
		"Both Shield Slayers together prevent 4 damage")
	var separated := state.duplicate(true)
	Board.entity(separated, guards[0].id).position = Vector2i(0, 0)
	_check(FrontierCombat.reduce_damage(separated, Board.entity(separated, archer.id), 5, []) == 3,
		"Separating a Shield Slayer removes its 2-point protection")
	Board.entity(separated, guards[1].id).hp = 0
	_check(FrontierCombat.reduce_damage(separated, Board.entity(separated, archer.id), 5, []) == 5,
		"A separated and a defeated Shield Slayer leave the Archer unprotected")


func _test_ford_closure() -> void:
	var state := _fixture({"ford_closure": {"round": 3, "cells": "ford", "closed_tile": "water"}})
	if state.is_empty():
		return
	state.round = 3
	Board.entity(state, "knight").position = Vector2i(2, 2)
	var first := _forecast(state, "Ford closure")
	if not first.get("valid", false):
		return
	var result: Dictionary = first.result
	_check(Board.passable(result, Vector2i(2, 2)) and not Board.passable(result, Vector2i(2, 3)),
		"Occupied ford stays passable while vacant ford closes")
	_check(Board.entity(result, "knight").hp == 10, "Flood does not damage its occupant")
	_check(_events(first, "ford_closure_pending").size() == 1, "Occupied ford reports one pending cell")
	var closed := _events(first, "ford_closed")
	_check(closed.size() == 1 and closed[0].get("position") == Vector2i(2, 3)
		and closed[0].get("round") == 3, "Empty ford reports its closing position and round")
	result = rules.choose_manual(result, "knight", "move", "1,2")
	var second := _forecast(result, "Evacuating ford")
	if not second.get("valid", false):
		return
	_check(Board.entity(second.result, "knight").position == Vector2i(1, 2)
		and Board.entity(second.result, "knight").hp == 10, "Occupant can leave normally without damage")
	_check(not Board.passable(second.result, Vector2i(2, 2)), "Pending ford closes after evacuation")
	_check(_events(second, "ford_closure_pending").is_empty(), "Pending notice is not repeated")
	var later := _events(second, "ford_closed")
	_check(later.size() == 1 and later[0].get("position") == Vector2i(2, 2),
		"Evacuated ford reports the closing position")


func _test_finite_entries() -> void:
	var state := _fixture({"reinforcements": {"start_round": 2, "end_round": 6,
		"interval": 2, "placements": ["harpooner"], "entry_cycle": [
			{"harpooner": [6, 2]}, {"harpooner": [6, 3]}], "show_schedule": true}})
	if state.is_empty():
		return
	var next: Dictionary = rules.next_reinforcement_wave(state)
	_check(next.get("round") == 2 and Vector2i(6, 2) in next.get("cells", []),
		"Visible next entry names the scheduled round and entry cell")
	var cleared := state.duplicate(true)
	Board.entity(cleared, "enemy").hp = 0
	_check_round_outcome(cleared, "Finite entries", "victory", "clearing before the next wave wins")
	for n in range(2, 9, 2):
		state.round = n
		state.units = [_unit("knight", "knight", Vector2i(1, 1))]
		if n == 4:
			state.units.append(_unit("blocker", "healer", Vector2i(6, 3)))
		var events: Array = []
		FrontierObjectives.prepare_next_round(state, events)
		var arrivals := events.filter(func(e: Dictionary) -> bool: return e.get("type") == "reserve_arrival")
		if n in [2, 6]:
			_check(arrivals.size() == 1 and arrivals[0].get("position") == Vector2i(6, 2)
				and not Board.entity(state, arrivals[0].get("unit_id", "")).is_empty(),
				"Finite wave admits a real unit at alternating entry in round %d" % n)
		elif n == 4:
			var blocked := events.filter(func(e: Dictionary) -> bool: return e.get("type") == "reserve_blocked")
			_check(arrivals.is_empty() and blocked.size() == 1
				and blocked[0].get("position") == Vector2i(6, 3) and blocked[0].get("round") == n,
				"Blocked alternating entry is reported and skipped")
		else:
			_check(arrivals.is_empty(), "Finite entries stop after their end round")


func _test_rockfall() -> void:
	var state := _fixture({"rockfall": {"trigger": "shelf", "strip": "rockfall_strip", "damage": 2}})
	if state.is_empty():
		return
	Board.entity(state, "knight").position = Vector2i(2, 2)
	Board.entity(state, "healer").position = Vector2i(4, 2)
	Board.entity(state, "enemy").position = Vector2i(4, 3)
	state = rules.choose_manual(state, "knight", "move", "3,2")
	var plan := _forecast(state, "Stepping onto shelf")
	if not plan.get("valid", false):
		return
	var armed := _events(plan, "rockfall_armed")
	_check(armed.size() == 1 and armed[0].get("unit_id") == "knight"
		and armed[0].get("position") == Vector2i(3, 2) and armed[0].get("round") == 1,
		"Walking onto shelf reports the actor, location and round")
	var strikes := _events(plan, "rockfall_strike")
	_check(strikes.size() == 1 and strikes[0].get("round") == 1
		and Vector2i(4, 2) in strikes[0].get("positions", [])
		and Vector2i(4, 3) in strikes[0].get("positions", []),
		"Rockfall reports the previously marked strip")
	for id in ["healer", "enemy"]:
		_check(Board.entity(plan.result, id).hp == 8, "Rockfall hits %s once" % id)
		_check(Board.entity(plan.result, id).statuses.is_empty(), "Rockfall does not knock down %s" % id)
	for cell in [Vector2i(4, 2), Vector2i(4, 3)]:
		_check(Board.passable(plan.result, cell), "Rockfall leaves its strip passable")
	var again: Dictionary = plan.result.duplicate(true)
	Board.entity(again, "knight").position = Vector2i(2, 2)
	again = rules.choose_manual(again, "knight", "move", "3,2")
	var repeat := _forecast(again, "Re-entering spent shelf")
	if repeat.get("valid", false):
		_check(_events(repeat, "rockfall_strike").is_empty(), "Rockfall fires only once")
		_check(Board.entity(repeat.result, "healer").hp == 8, "Re-entry deals no second hit")


func _test_hunt_call() -> void:
	var state := _fixture({"hunt_call": {"caller": "caller", "flankers": ["left", "right"]}})
	if state.is_empty():
		return
	_check(rules.hunt_mark(state) == "knight",
		"Opening mark uses the authored positions and deployment-order tie break")
	var plan := _forecast(state, "Hunt call")
	if not plan.get("valid", false):
		return
	var calls := _events(plan, "hunt_mark")
	_check(calls.size() == 1 and calls[0].get("unit_id") == "caller"
		and calls[0].get("target_id") == "knight"
		and calls[0].get("position") == Vector2i(4, 5) and calls[0].get("round") == 1,
		"Caller marks nearest hero, breaking equal-distance ties by deployment order")
	for flanker in ["left", "right"]:
		var attacks: Array = plan.events.filter(func(event: Dictionary) -> bool:
			return event.get("type") == "damage" and event.get("source_id") == flanker \
				and event.get("target_id") == "knight")
		_check(not attacks.is_empty(), flanker + " follows the shared mark")
	var called: Dictionary = plan.result.duplicate(true)
	Board.entity(called, "caller").hp = 0
	_check(rules.hunt_mark(called) == "", "A dead caller immediately frees the flankers")
	var marked_dead: Dictionary = plan.result.duplicate(true)
	Board.entity(marked_dead, "knight").hp = 0
	_check(rules.hunt_mark(marked_dead) == "", "A dead marked hero does not cause an immediate retarget")


func _test_forced_shelf_entry() -> void:
	var state := _fixture({"rockfall": {"trigger": "shelf", "strip": "rockfall_strip", "damage": 2}})
	if state.is_empty():
		return
	Board.entity(state, "knight").position = Vector2i(1, 2)
	Board.entity(state, "enemy").position = Vector2i(2, 2)
	Board.entity(state, "healer").position = Vector2i(4, 2)
	state = rules.choose_manual(state, "knight", "knight_push", "enemy")
	var plan := _forecast(state, "Pushing onto shelf")
	if not plan.get("valid", false):
		return
	_check(Board.entity(plan.result, "enemy").position == Vector2i(3, 2),
		"Push actually lands the enemy on the shelf")
	var armed := _events(plan, "rockfall_armed")
	_check(armed.size() == 1 and armed[0].get("unit_id") == "enemy"
		and armed[0].get("position") == Vector2i(3, 2),
		"Forced entry arms the shelf for the moved body")
	_check(Board.entity(plan.result, "healer").hp == 8,
		"Forced shelf entry triggers the same strip damage")
