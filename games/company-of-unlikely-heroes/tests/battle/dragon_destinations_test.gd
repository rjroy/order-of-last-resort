extends SceneTree

# Run: godot --headless --path games/company-of-unlikely-heroes --script res://tests/battle/dragon_destinations_test.gd
const Board = preload("res://rules/board.gd")
const Catalog = preload("res://content/catalog.gd")
const Fixture = preload("res://tests/fixtures/rules_catalog.gd")
const FrontierObjectives = preload("res://rules/frontier_objectives.gd")
const Movement = preload("res://rules/movement.gd")
const Rules = preload("res://rules/rules.gd")

const MISSIONS := ["unreasonable_eviction", "modest_retirement", "empty_mountain", "one_last_flight"]
const PARTY := ["knight", "healer", "wizard"]
const CIRCLES := [Vector2i(3, 3), Vector2i(4, 3), Vector2i(3, 4)]

var rules := Rules.new()
var failures: Array[String] = []


func _initialize() -> void:
	_test_stock_openings()
	_test_story_mission_paths()
	_test_slayer_movement()
	_test_two_step_pressure_gate()
	_test_invalid_finite_wave()
	_test_retirement_single_wave()
	_test_shelter_deadline()
	_test_dragon_route_and_channels()
	_test_dragon_waves()
	_test_warning_recovery()
	_test_aura_noise()
	_test_ritual_holds()
	for failure in failures:
		push_error("FAIL: " + failure)
	if failures.is_empty():
		print("PASS: dragon destination contracts")
	quit(0 if failures.is_empty() else 1)


func _test_stock_openings() -> void:
	var defs: Dictionary = Catalog.read_default()
	_check(not defs.is_empty(), "Stock catalog loads")
	for id in MISSIONS:
		if not defs.get("missions", {}).has(id):
			_check(false, id + " is registered in the stock manifest")
			continue
		_check(not defs.get("mission_reports", {}).get(id, {}).get("destination_descriptors", []).is_empty(),
			id + " has a destination report for story and replay")
		var default_party: Array = defs.missions[id].get("default_party", []).duplicate()
		default_party.sort()
		_check(default_party == ["healer", "knight", "wizard"], id + " has the starting trio as its default party")
		var state := Rules.open_mission(defs, id, PARTY)
		_check(not state.is_empty(), id + " opens with the starting trio")
		if state.is_empty():
			continue
		_check(state.party == PARTY, id + " deploys the selected starting trio")
		_round(state)


func _test_story_mission_paths() -> void:
	var manifest = JSON.parse_string(FileAccess.get_file_as_string("res://content/catalog.json"))
	_check(manifest is Dictionary and manifest.get("parts", []) is Array, "Stock manifest has parts")
	if not manifest is Dictionary or not manifest.get("parts", []) is Array:
		return
	for id in MISSIONS:
		var path: String = "missions/story/the_dragon_who_retired/%s.json" % id
		_check(manifest.parts.count(path) == 1, id + " has one story hierarchy manifest entry")
		_check(FileAccess.file_exists("res://content/" + path), id + " exists at its story path")
		_check(not manifest.parts.has("missions/destinations/%s.json" % id),
			id + " no longer uses the old manifest path")


func _test_slayer_movement() -> void:
	var defs: Dictionary = Catalog.read_default()
	var state := Rules.open_mission(defs, "unreasonable_eviction", PARTY)
	_check(not state.is_empty(), "Slayer movement scenario opens")
	if state.is_empty():
		return
	state.units = [_unit("knight", "knight", Vector2i(0, 0)),
		_unit("cave_door", "dragon_cave_door", Vector2i(0, 2)),
		_unit("slayer_north", "dragon_slayer", Vector2i(6, 2))]
	state.party = ["knight"]
	state.orders = {}
	var result := _round(state)
	var position: Vector2i = Board.entity(result, "slayer_north").position
	_check(position == Vector2i(4, 2),
		"An Eviction slayer traverses two clear legal tiles toward the door in one turn")


func _test_two_step_pressure_gate() -> void:
	var defs := _fixture_definitions()
	defs.abilities.move.params["steps"] = 2
	defs.boards.fixture.locations["plate"] = [1, 1]
	defs.boards.fixture.locations["gate"] = [3, 1]
	defs.missions.fixture.objective = _objective({"handler": "pressure_gate",
		"plate": "plate", "gate": "gate", "exit": "exit"})
	var state := rules.new_game(defs, "fixture")
	_check(not state.is_empty(), "Two-step pressure gate fixture opens")
	if state.is_empty():
		return
	state.units = [_unit("knight", "knight", Vector2i(1, 1))]
	state.party = ["knight"]
	state.orders = {}
	_check(Board.pressure_gate_open(state), "The moving Knight initially holds the gate open")
	var choices := rules.targets(state, "knight", "move")
	_check(not choices.any(func(choice: Dictionary) -> bool: return choice.get("id") == "3,1"),
		"A two-step move cannot offer the gate after its only holder leaves the plate")
	_check(not rules.preview(state, "knight", "move", "3,1").get("valid", false),
		"A two-step move cannot preview crossing the gate after its only holder leaves")
	_check(rules.preview(state, "knight", "move", "2,1").get("valid", false),
		"The holder can still take a legal step off the plate")
	state.units.append(_unit("healer", "healer", Vector2i(1, 1)))
	Board.entity(state, "knight").position = Vector2i(2, 0)
	_check(rules.preview(state, "knight", "move", "3,1").get("valid", false),
		"A two-step move can enter the gate while another hero holds the plate")


func _test_invalid_finite_wave() -> void:
	var defs := _fixture_definitions()
	defs.encounters.fixture["reinforcements"] = {
		"start_round": 5, "end_round": 5, "placements": ["missing_template"],
	}
	var errors := Catalog.validate(defs)
	var messages := "\n".join(errors)
	_check("reinforcements.interval" in messages,
		"A finite wave without an interval reports the missing interval")
	_check("missing_template" in messages,
		"Validation continues and reports the invalid reinforcement template")


func _test_retirement_single_wave() -> void:
	var defs: Dictionary = Catalog.read_default()
	var state := Rules.open_mission(defs, "modest_retirement", PARTY)
	_check(not state.is_empty(), "Retirement reinforcement scenario opens")
	if state.is_empty():
		return
	# Keep entry cells vacant and the escort ongoing, independently of combat balance.
	state.units = [_unit("knight", "knight", Vector2i(0, 0)),
		_unit("retired_dragon", "dragon_retiree", Vector2i(1, 2))]
	state.party = ["knight"]
	state.orders = {}
	for round_number in range(2, 5):
		state.round = round_number
		var events: Array = []
		FrontierObjectives.prepare_next_round(state, events)
		_check(events.filter(func(event: Dictionary) -> bool: return event.get("type") == "reserve_arrival").is_empty(),
			"No Retirement reinforcements before round 5")
	state.round = 5
	var arrivals: Array = []
	FrontierObjectives.prepare_next_round(state, arrivals)
	var admitted := arrivals.filter(func(event: Dictionary) -> bool: return event.get("type") == "reserve_arrival")
	_check(not admitted.is_empty(), "Retirement admits a real reinforcement wave for round 5")
	for event in admitted:
		_check(not Board.entity(state, event.unit_id).is_empty(), "A reported round 5 arrival exists on the board")
	_check("Next entry" not in str(rules.objective_progress(state).get("text", "")),
		"Retirement shows no future reinforcement preview after round 5")
	for marker in rules.objective_markers(state).values():
		_check("Enemy entry, round" not in str(marker.get("label", "")),
			"Retirement shows no future reinforcement entry marker after round 5")
	# Clear arrivals so an occupied entry cannot hide a repeated wave.
	state.units = [_unit("knight", "knight", Vector2i(0, 0)),
		_unit("retired_dragon", "dragon_retiree", Vector2i(1, 2))]
	var encounter: Dictionary = defs.encounters[defs.missions.modest_retirement.encounter]
	var interval := int(encounter.get("reinforcements", {}).get("interval", 1))
	for round_number in range(6, maxi(31, 6 + 2 * interval)):
		state.round = round_number
		var events: Array = []
		FrontierObjectives.prepare_next_round(state, events)
		_check(events.filter(func(event: Dictionary) -> bool: return event.get("type") == "reserve_arrival").is_empty(),
			"No further Retirement wave in round %d" % round_number)
		_check("Next entry" not in str(rules.objective_progress(state).get("text", "")),
			"No future Retirement entry preview in round %d" % round_number)
		for marker in rules.objective_markers(state).values():
			_check("Enemy entry, round" not in str(marker.get("label", "")),
				"No future Retirement entry marker in round %d" % round_number)


func _test_shelter_deadline() -> void:
	var defs := _fixture_definitions()
	defs.encounters.fixture.placements.append({"id": "door", "character": "ferryman", "at": [3, 2]})
	defs.missions.fixture.objective = _objective({"handler": "protect_shelter", "subject": "door", "turns": 2})
	defs.abilities.wizard_blast.targeting.merge({"range": 4, "direct": {"help": "Choose a target."}}, true)
	var state := rules.new_game(defs, "fixture")
	_check(not state.is_empty(), "Controlled shelter fixture opens")
	if state.is_empty():
		return
	state.units = [_unit("wizard", "wizard", Vector2i(4, 2)),
		_unit("door", "ferryman", Vector2i(3, 2))]
	state.party = ["wizard"]
	state.orders = {}
	_check(Movement.blocks_forced(state, Board.entity(state, "door"), []),
		"The shelter resists forced displacement, including swaps")
	_check(not Movement.blocks_forced(state, Board.entity(state, "wizard"), []),
		"Shelter displacement protection does not immobilize unrelated heroes")
	var first := _round(state)
	_check(first.outcome == "ongoing" and Board.alive(Board.entity(first, "door")),
		"An intact shelter remains ongoing before the deadline")
	_check(_round(first).outcome == "victory", "An intact shelter wins at the deadline")

	var breaking := first.duplicate(true)
	Board.entity(breaking, "door").hp = 1
	_check(rules.preview(breaking, "wizard", "wizard_blast", "door", true).get("valid", false),
		"Controlled final-round blast can target the shelter")
	breaking = rules.choose_manual(breaking, "wizard", "wizard_blast", "door")
	var lost := _round(breaking)
	_check(not Board.alive(Board.entity(lost, "door")) and lost.outcome == "defeat",
		"Breaking the shelter on the deadline defeats the company instead of winning")


func _test_dragon_route_and_channels() -> void:
	var defs := _fixture_definitions()
	defs.boards.fixture.locations["roost"] = [5, 2]
	defs.boards.fixture["zones"] = {
		"route": [[2, 2], [3, 2], [4, 2], [5, 2]],
		"channels": [[2, 3], [2, 4]],
	}
	defs.tiles["void"] = {"label": "Open channel", "art_key": "open", "passable": false}
	for placement in defs.encounters.fixture.placements:
		if placement.id == "civilian":
			placement.at = [2, 2]
	defs.missions.fixture.objective = _objective({"handler": "dragon_escort", "subject": "civilian",
		"destination": "roost", "route": "route", "channels": "channels", "trigger": 1})
	_test_escort_catalog_validation(defs)
	var state := rules.new_game(defs, "fixture")
	_check(not state.is_empty(), "Controlled dragon escort fixture opens")
	if state.is_empty():
		return
	state.units = [_unit("knight", "knight", Vector2i(2, 3)),
		_unit("wizard", "wizard", Vector2i(1, 2)), _unit("civilian", "ferryman", Vector2i(2, 2))]
	state.party = ["knight", "wizard"]
	state.orders = {}

	var pull := rules.preview(state, "wizard", "wizard_pull", "civilian")
	_check(pull.get("valid", false), "A legal Pull can attempt to displace the dragon")
	if pull.get("valid", false):
		_check(Board.entity(pull.result, "civilian").position == Vector2i(2, 2),
			"Attempted forced movement does not displace the dragon")

	var first := _round(state)
	_check(Board.entity(first, "civilian").position == Vector2i(3, 2),
		"Dragon advances exactly one authored waypoint")
	_check(Vector2i(2, 3) in first.objective.pending_channels and Board.passable(first, Vector2i(2, 3)),
		"Occupied channel remains passable and pending")
	_check(not Board.passable(first, Vector2i(2, 4)), "Vacant channel opens at the trigger")
	first = rules.choose_manual(first, "knight", "move", "1,3")
	var second := _round(first)
	_check(Board.entity(second, "civilian").position == Vector2i(4, 2),
		"Dragon follows the next waypoint, not a free path toward the destination")
	_check(Vector2i(2, 3) not in second.objective.pending_channels and not Board.passable(second, Vector2i(2, 3)),
		"Pending channel opens after its occupant moves away")
	_check(_round(second).outcome == "victory", "Living dragon reaches the final waypoint and wins")


func _test_escort_catalog_validation(defs: Dictionary) -> void:
	_check(Catalog.validate(defs).is_empty(), "The controlled escort catalog is valid")
	var invalid := defs.duplicate(true)
	invalid.boards.fixture.zones.route[-1] = [6, 2]
	_check(not Catalog.validate(invalid).is_empty(), "Escort route must end at the destination")
	invalid = defs.duplicate(true)
	invalid.boards.fixture.zones.route[0] = [1, 3]
	_check(not Catalog.validate(invalid).is_empty(), "Escort route must start at the subject")
	invalid = defs.duplicate(true)
	invalid.boards.fixture.zones.route[1] = [7, 2]
	_check(not Catalog.validate(invalid).is_empty(), "Escort route must not jump between waypoints")
	invalid = defs.duplicate(true)
	invalid.boards.fixture.zones.channels = [[3, 2]]
	_check(not Catalog.validate(invalid).is_empty(), "Channels must not intersect the escort route")
	invalid = defs.duplicate(true)
	invalid.objects["route_blocker"] = {"label": "Blocker", "art_key": "crate", "max_hp": 1,
		"capabilities": ["blocks_movement"]}
	invalid.encounters.fixture.placements.append({"id": "route_blocker", "object": "route_blocker", "at": [3, 2]})
	_check(not Catalog.validate(invalid).is_empty(), "An immovable indestructible object cannot block a waypoint")
	invalid.objects.route_blocker.capabilities.append("mobile")
	_check(not Catalog.validate(invalid).is_empty(), "A mobile object still cannot move itself off a waypoint")
	invalid.objects.route_blocker.capabilities.erase("mobile")
	invalid.objects.route_blocker.capabilities.append("damageable")
	_check(Catalog.validate(invalid).is_empty(), "A damageable waypoint blocker remains a valid tactical obstacle")
	invalid = defs.duplicate(true)
	invalid.tiles.erase("void")
	_check(not Catalog.validate(invalid).is_empty(), "Escort catalog requires the open-channel tile")
	invalid = defs.duplicate(true)
	invalid.tiles.void.passable = true
	_check(not Catalog.validate(invalid).is_empty(), "Open-channel terrain must be impassable")


func _test_dragon_waves() -> void:
	var defs: Dictionary = Catalog.read_default()
	if not defs.get("missions", {}).has("unreasonable_eviction"):
		return
	var encounter_id: String = defs.missions.unreasonable_eviction.encounter
	var encounter: Dictionary = defs.encounters[encounter_id]
	var waves: Dictionary = encounter.reinforcements
	waves.interval = 2
	waves.start_round = 2
	var fallback_cells: Array[Vector2i] = []
	for id in waves.placements:
		for placement in encounter.placements:
			if placement.id == id:
				fallback_cells.append(Vector2i(int(placement.at[0]), int(placement.at[1])))
	waves.erase("entries")
	for partial in [false, true]:
		var custom := defs.duplicate(true)
		if partial:
			custom.encounters[encounter_id].reinforcements["entries"] = {waves.placements[0]: [6, 0]}
		_check(Catalog.validate(custom).is_empty(), "A wave with missing entry overrides is a valid custom catalog")
		var state := Rules.open_mission(custom, "unreasonable_eviction", PARTY)
		_check(not state.is_empty(), "Custom shelter wave opens")
		if state.is_empty():
			continue
		var markers := rules.objective_markers(state)
		var progress := str(rules.objective_progress(state).get("text", ""))
		var expected := fallback_cells.duplicate()
		if partial:
			expected[0] = Vector2i(6, 0)
		for cell in expected:
			_check(markers.has(cell) and Board.coordinate(cell) in progress,
				"Wave marker and progress use override or placement fallback at " + Board.coordinate(cell))

	var bounded := defs.duplicate(true)
	bounded.encounters[encounter_id].reinforcements["entries"] = {
		waves.placements[0]: [6, 0], waves.placements[1]: [6, 4],
	}
	bounded.missions.unreasonable_eviction.objective.turns = 3
	var final_wave := Rules.open_mission(bounded, "unreasonable_eviction", PARTY)
	_check(not final_wave.is_empty(), "Controlled finite siege opens")
	if final_wave.is_empty():
		return
	final_wave.round = 2
	var markers := rules.objective_markers(final_wave)
	var progress := str(rules.objective_progress(final_wave).get("text", ""))
	_check("Next entry" not in progress, "Siege progress omits waves after the deadline")
	_check(not markers.has(Vector2i(6, 0)) and not markers.has(Vector2i(6, 4)),
		"Siege markers omit entries after the deadline")


func _test_warning_recovery() -> void:
	var defs := _fixture_definitions()
	defs.classes.enemy["behavior"] = "threat"
	defs.missions.fixture.objective = _objective({"handler": "warning_bell", "treasure": "exit", "threshold": 2})
	var state := rules.new_game(defs, "fixture")
	_check(not state.is_empty(), "Controlled warning bell fixture opens")
	if state.is_empty():
		return
	state.units = [_unit("healer", "healer", Vector2i(9, 9)),
		_unit("enemy", "harpooner", Vector2i(9, 8))]
	state.party = ["healer"]
	state.orders = {}
	state.objective.noise = 1
	state = rules.choose_manual(state, "healer", "healer_bonk", "enemy")
	var noisy := _round(state)
	_check(noisy.outcome == "ongoing" and noisy.objective.noise == 3,
		"Hero ability leaves the occupied bell one above threshold without defeat or victory")
	var before_hp: int = Board.entity(noisy, "healer").hp
	var quiet := _round(noisy)
	_check(Board.entity(quiet, "healer").hp < before_hp, "Hostile actually attacks on the quiet hero round")
	_check(quiet.objective.noise == 2 and quiet.outcome == "victory",
		"Hostile attack does not prevent quiet recovery to the exact winning threshold")


func _test_aura_noise() -> void:
	for handler in ["treasure_noise", "warning_bell"]:
		var defs := _fixture_definitions()
		defs.missions.fixture.objective = _objective({"handler": handler, "treasure": "exit", "threshold": 10})
		defs.orders["fixture_guard"] = {"label": "Guard"}
		defs.behaviors["fixture_guard"] = {"handler": "use_ability", "params": {"ability": "knight_aura"}}
		defs.classes.knight.habits = {"fixture_guard": "fixture_guard"}
		# A different apply_status action ensures the exception is specific to aura.
		defs.abilities["fixture_active_status"] = defs.abilities.knight_aura.duplicate(true)
		defs.abilities.fixture_active_status.params.status = "knockdown"
		defs.classes.knight.abilities.append("fixture_active_status")
		var state := rules.new_game(defs, "fixture")
		_check(not state.is_empty(), handler + " aura noise fixture opens")
		if state.is_empty():
			continue
		state.units = [_unit("knight", "knight", Vector2i(1, 1))]
		state.party = ["knight"]
		state.orders = {}
		state.objective.noise = 3
		for direct in [true, false]:
			var selected: Dictionary
			if direct:
				selected = rules.choose_manual(state, "knight", "knight_aura")
			else:
				selected = rules.set_order(state, "knight", "fixture_guard")
			var result := _round(selected)
			var label: String = handler + (" direct aura" if direct else " standing Guard")
			_check(Board.entity(result, "knight").statuses.has("aura"), label + " actually applies aura")
			_check(result.objective.noise == 2, label + " is silent and allows quiet decay")
		var active := rules.choose_manual(state, "knight", "fixture_active_status")
		var noisy := _round(active)
		_check(Board.entity(noisy, "knight").statuses.has("knockdown"),
			handler + " distinct active status actually resolves")
		_check(noisy.objective.noise == 5, handler + " distinct active status remains noisy")


func _fixture_definitions() -> Dictionary:
	var defs := Fixture.definitions()
	for profile in defs.classes.values():
		profile.erase("behavior")
	defs.missions.fixture.failures = [{"handler": "party_wiped", "event": "Party lost"}]
	return defs


func _objective(fields: Dictionary) -> Dictionary:
	var result := {"text": "Fixture objective", "victory_text": "Victory",
		"defeat_text": "Defeat", "victory_event": "Victory"}
	result.merge(fields, true)
	return result


func _test_ritual_holds() -> void:
	var state := _ritual_fixture()
	if state.is_empty():
		return
	var first := _round(state)
	_check(first.get("outcome") == "ongoing" and first.objective.held_turns == 1,
		"Two heroes and an enemy together hold all three plates for the first round")
	var broken := first.duplicate(true)
	Board.entity(broken, "enemy").position = Vector2i(6, 6)
	broken = _round(broken)
	_check(broken.get("outcome") == "ongoing" and broken.objective.held_turns == 0,
		"One vacant plate resets the streak even when the enemy remains alive")
	Board.entity(broken, "enemy").position = CIRCLES[2]
	broken = _round(broken)
	_check(broken.get("outcome") == "ongoing" and broken.objective.held_turns == 1,
		"Reoccupying the plate starts a new streak")
	_check(_round(broken).get("outcome") == "victory", "The second consecutive hold wins")

	var wiped := first.duplicate(true)
	for id in wiped.party:
		Board.entity(wiped, id).hp = 0
	wiped.units.append(_unit("enemy_2", "harpooner", CIRCLES[0]))
	wiped.units.append(_unit("enemy_3", "harpooner", CIRCLES[1]))
	_check(_round(wiped).get("outcome") == "defeat", "Party wipe takes precedence over a final hold")


func _ritual_fixture() -> Dictionary:
	var defs := Fixture.definitions()
	for profile in defs.classes.values():
		profile.erase("behavior")
	var objective: Dictionary = defs.missions.fixture.objective
	objective.erase("subject")
	objective.erase("destination")
	objective.merge({"handler": "ritual", "circles": "circles", "required_turns": 2}, true)
	defs.missions.fixture.failures = [{"handler": "party_wiped", "event": "Party lost"}]
	defs.boards.fixture["zones"] = {"circles": [[3, 3], [4, 3], [3, 4]]}
	var state := rules.new_game(defs, "fixture")
	_check(not state.is_empty(), "Controlled ritual fixture opens")
	if state.is_empty():
		return state
	state.units = [
		_unit("knight", "knight", CIRCLES[0]),
		_unit("healer", "healer", CIRCLES[1]),
		_unit("enemy", "harpooner", CIRCLES[2]),
	]
	state.party = ["knight", "healer"]
	state.orders = {}
	return state


func _unit(id: String, character: String, position: Vector2i) -> Dictionary:
	return {"id": id, "character_id": character, "position": position, "hp": 10, "max_hp": 10, "statuses": {}}


func _round(state: Dictionary) -> Dictionary:
	var before := state.duplicate(true)
	var plan := rules.preview_round(state)
	_check(plan.get("valid", false), "Round forecasts")
	if not plan.get("valid", false):
		return state
	_check(state == before, "Forecast does not mutate its input")
	var result := rules.commit_round(state, plan)
	var comparable := result.duplicate(true)
	comparable.erase("_terminal_commit")
	_check(comparable == plan.result, "Commit agrees with forecast")
	return result


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
