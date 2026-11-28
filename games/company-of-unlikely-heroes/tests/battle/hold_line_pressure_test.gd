extends SceneTree

# Run: godot --headless --path games/company-of-unlikely-heroes --script res://tests/battle/hold_line_pressure_test.gd
const Catalog = preload("res://content/catalog.gd")
const Board = preload("res://rules/board.gd")
const Rules = preload("res://rules/rules.gd")
const PASSIVE_TRIO := ["healer", "knight", "wizard"]

var rules := Rules.new()
var failures: Array[String] = []


func _initialize() -> void:
	var definitions: Dictionary = Catalog.read_default()
	_test_stock_waves(definitions)
	_test_reserve_lifecycle(definitions)
	_test_mixed_reserve_progress(definitions)
	for failure in failures:
		push_error("FAIL: " + failure)
	if failures.is_empty():
		print("PASS: Hold the Line pressure")
	quit(0 if failures.is_empty() else 1)


func _test_stock_waves(definitions: Dictionary) -> void:
	var state := Rules.open_mission(definitions, "hold_the_line", PASSIVE_TRIO)
	_check(not state.is_empty(), "Hold the Line opens with the stock party")
	if state.is_empty():
		return
	var opening := _lineup(Board.occupants(state, {"teams": ["enemies"]}), state.width)
	_check(opening == {"west:goblin": 2, "west:archer": 1,
		"east:goblin": 2, "east:archer": 1}, "Stock opening has two goblins and one archer per side: %s" % opening)
	var expected := {
		3: {"west:bruiser": 1, "east:bruiser": 1},
		5: {"west:archer": 2, "east:frontier_war_drummer": 1},
		7: {"west:frontier_war_drummer": 1, "east:frontier_war_drummer": 1},
	}
	var seen := {}
	for unit in Board.occupants(state, {"teams": ["enemies"]}):
		seen[unit.id] = true
	# Clear the field and hold the company in the middle before every round.
	# This tests authored scheduling and entry sides rather than combat balance.
	state.orders = {}
	for round_number in range(1, 9):
		for unit in state.units:
			if Board.team(state, unit) == "enemies":
				unit.hp = 0
		for index in range(state.party.size()):
			var hero := Board.entity(state, state.party[index])
			hero.position = Vector2i(3, index + 1)
			hero.hp = 1000
			hero.max_hp = 1000
		var plan := rules.preview_round(state)
		_check(plan.valid, "Valid forecast for round %d" % round_number)
		if not plan.valid:
			return
		var next := rules.commit_round(state, plan)
		var arrivals := []
		var arrival_ids: Array = _arrivals(plan)
		for id in arrival_ids:
			var unit := Board.entity(next, id)
			_check(not unit.is_empty() and Board.alive(unit), "Arrival %s enters the board" % id)
			_check(not seen.has(id), "Arrival %s happens only once" % id)
			seen[id] = true
			if not unit.is_empty():
				arrivals.append(unit)
		for unit in Board.occupants(next, {"teams": ["enemies"]}):
			_check(seen.has(unit.id) and unit.id in arrival_ids,
				"Every newly living enemy is announced as an arrival: %s" % unit.id)
		var actual := _lineup(arrivals, state.width)
		_check(actual == expected.get(round_number + 1, {}),
			"Arrivals preparing round %d match the requested sides and counts: %s" % [round_number + 1, actual])
		_check(next.outcome == ("victory" if round_number == 8 else "ongoing"),
			"Survival remains ongoing through round seven and wins after eight (round %d)" % round_number)
		if next.outcome != "ongoing":
			return
		state = next


func _lineup(units: Array, width: int) -> Dictionary:
	var counts := {}
	for unit in units:
		var side := "west" if unit.position.x * 2 < width - 1 else (
			"east" if unit.position.x * 2 > width - 1 else "center")
		var key: String = side + ":" + unit.character_id
		counts[key] = counts.get(key, 0) + 1
	return counts


func _test_reserve_lifecycle(definitions: Dictionary) -> void:
	var custom := definitions.duplicate(true)
	var encounter: Dictionary = custom.encounters.frontier_line
	encounter.placements = [
		{"id": "necromancer_skeleton", "character": "archer", "at": [2, 1]},
		{"id": "unblocked_archer", "character": "archer", "at": [4, 3]},
	]
	var objective: Dictionary = custom.missions.hold_the_line.objective
	objective.erase("reserve_waves")
	objective.reserve_placements = ["necromancer_skeleton", "unblocked_archer"]
	objective.reserve_round = 2
	var state := Rules.open_mission(custom, "hold_the_line", ["necromancer", "knight", "wizard"])
	_check(not state.is_empty(), "Controlled survival encounter with custom reserve IDs opens")
	if state.is_empty():
		return
	var reserve_id := "necromancer_skeleton"
	var entry := Vector2i(2, 1)
	_check(Board.entity(state, reserve_id).is_empty() and not rules.can_act(state, reserve_id),
		"A reserve is off-board and cannot act before arrival")
	_check(Board.occupants(state, {"teams": ["enemies"]}).is_empty()
		and Board.corpses(state, {"teams": ["enemies"]}).is_empty()
		and not rules.preview(state, "wizard", "wizard_pull", "unblocked_archer").valid,
		"Off-board reserves are neither living targets nor raiseable corpses")
	_check(Board.is_vacant(state, entry), "A waiting reserve does not block its entry cell")
	_check("round 2 at C2, E4" in str(rules.objective_progress(state).get("text", "")),
		"Opening progress telegraphs the authored arrival round and entry cells")
	var summon := rules.preview(state, "necromancer", "summon_skeleton", "2,1")
	_check(summon.valid and not Board.entity(summon.result, reserve_id + "_2").is_empty(),
		"Summon may occupy the waiting reserve's tile, but must not reuse its custom ID")

	# The Necromancer uses the entry tile, then vacates it on the following round.
	state = rules.choose_manual(state, "necromancer", "move", "2,1")
	var before := state.duplicate(true)
	var plan := rules.preview_round(state)
	_check(state == before and plan == rules.preview_round(state), "Reserve forecast leaves source state unchanged")
	_check(_arrivals(plan) == ["unblocked_archer"], "Only the vacant entry receives a reserve for round two")
	_check(not _acted(plan, "unblocked_archer"), "The arriving enemy cannot act in the previous round")
	state = rules.commit_round(state, plan)
	_check(Board.entity(state, "necromancer").position == entry and Board.entity(state, reserve_id).is_empty(),
		"A blocked reserve waits without displacing the hero")
	_check(rules.preview(state, "wizard", "wizard_pull", "unblocked_archer").valid,
		"An arrived reserve becomes a normal action target")
	_check("waiting for C2 to clear" in str(rules.objective_progress(state).get("text", "")),
		"Progress identifies which entry is still blocked")
	state = rules.choose_manual(state, "necromancer", "move", "3,1")
	plan = rules.preview_round(state)
	_check(_arrivals(plan) == [reserve_id], "The deferred reserve enters once its tile is clear")
	_check(_acted(plan, "unblocked_archer") and not _acted(plan, reserve_id),
		"Only the reserve already on the board takes a turn")
	state = rules.commit_round(state, plan)
	_check(Board.alive(Board.entity(state, reserve_id)) and state.objective.reserves.is_empty(),
		"Each admitted actor moves from the reserve roster to the active roster exactly once")

	var wipe := before.duplicate(true)
	for id in wipe.party:
		Board.entity(wipe, id).hp = 0
	plan = rules.preview_round(wipe)
	_check(plan.result.outcome == "defeat" and _arrivals(plan).is_empty(),
		"Party wipe resolves without announcing reserves for a round that never starts")


func _test_mixed_reserve_progress(definitions: Dictionary) -> void:
	var custom := definitions.duplicate(true)
	custom.encounters.frontier_line.placements = [
		{"id": "blocked", "character": "archer", "at": [2, 1]},
		{"id": "later_west", "character": "archer", "at": [0, 0]},
		{"id": "later_east", "character": "archer", "at": [6, 4]},
	]
	custom.missions.hold_the_line.objective.reserve_waves = [
		{"round": 2, "placements": ["blocked"]},
		{"round": 5, "placements": ["later_west", "later_east"]},
	]
	var state := Rules.open_mission(custom, "hold_the_line", PASSIVE_TRIO)
	_check(not state.is_empty(), "Mixed reserve progress encounter opens")
	if state.is_empty():
		return
	state.orders = {}
	Board.entity(state, "knight").position = Vector2i(2, 1)
	for round_number in range(1, 3):
		var plan := rules.preview_round(state)
		_check(plan.valid and _arrivals(plan).is_empty(),
			"Occupied early entry waits while future wave remains scheduled in round %d" % round_number)
		if not plan.valid:
			return
		state = rules.commit_round(state, plan)
	_check(state.outcome == "ongoing" and state.round == 3 and state.objective.reserves.size() == 3,
		"One blocked and two future reserves remain after round two")
	var text := str(rules.objective_progress(state).get("text", ""))
	_check(text == "2 / 8 rounds survived · Blocked: C2 · Next R5: A1, G5",
		"Mixed progress compactly identifies the blocked cell and next wave: " + text)


func _arrivals(plan: Dictionary) -> Array:
	return plan.events.filter(func(event: Dictionary) -> bool: return event.type == "reserve_arrival").map(
		func(event: Dictionary) -> String: return event.unit_id)


func _acted(plan: Dictionary, actor: String) -> bool:
	return plan.events.any(func(event: Dictionary) -> bool:
		return event.has("ability_id") and actor in [event.get("unit_id"), event.get("source_id")])


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
