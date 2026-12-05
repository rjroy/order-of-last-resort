extends SceneTree

# Run: godot --headless --path games/company-of-unlikely-heroes --script res://tests/battle/bringing_this_to_an_beginning_test.gd
const Board = preload("res://rules/board.gd")
const Catalog = preload("res://content/catalog.gd")
const Rules = preload("res://rules/rules.gd")

const MISSION := "bringing_this_to_an_beginning"
const PARTY := ["knight", "healer", "wizard"]
const STAIRS := [Vector2i(0, 2), Vector2i(1, 2), Vector2i(2, 2)]
const EXIT := Vector2i(5, 0)

var rules := Rules.new()
var failures: Array[String] = []
var guards: Array[String] = []


func _initialize() -> void:
	var defs: Dictionary = Catalog.read_default()
	_check(defs.get("missions", {}).has(MISSION), "Bringing This to an Beginning is registered")
	if defs.get("missions", {}).has(MISSION):
		var opening := Rules.open_mission(defs, MISSION, PARTY)
		_check(not opening.is_empty(), "The standalone pursuit mission opens")
		if not opening.is_empty():
			_test_opening(opening, defs)
			if guards.size() == 3:
				_test_stock_stairs(opening)
				_test_occupied_stair(opening)
				_test_clear_stairs_collapse(opening)
				_test_escape_then_stop(opening)
				_test_defeat_all(opening)
				_test_all_escape(opening)
				_test_exit_blocker(opening)
				_test_approach_exit_blocker(opening)
				_test_approach_summon_blocker(opening)
				_test_wipe(opening)
	for failure in failures:
		push_error("FAIL: " + failure)
	if failures.is_empty():
		print("PASS: Bringing This to an Beginning contracts")
	quit(0 if failures.is_empty() else 1)


func _test_opening(state: Dictionary, defs: Dictionary) -> void:
	var board: Dictionary = defs.boards[state.board_id]
	_check(int(board.width) == 7 and int(board.height) == 5, "The pursuit field is 7 by 5")
	var hillside: Dictionary = defs.tiles.get("beginning_hillside", {})
	_check(hillside.get("label") == "Hillside" and hillside.get("passable") == false \
		and not hillside.has("collapse_to"), "Hillside is permanent impassable terrain")
	for y in range(5):
		for x in range(7):
			var cell := Vector2i(x, y)
			var blocked := x < 3 and y != 2
			_check(Board.passable(state, cell) != blocked,
				Board.coordinate(cell) + (" is hillside" if blocked else " remains open"))
			if blocked:
				_check(Board.tile(state, cell).get("label") == "Hillside",
					Board.coordinate(cell) + " uses hillside terrain")
	_check(state.obstacles.is_empty(), "Hillside blockers are terrain, not pushable or damageable objects")
	for entry in [["knight", Vector2i(6, 1)], ["healer", Vector2i(6, 2)], ["wizard", Vector2i(6, 3)]]:
		var hero := Board.entity(state, entry[0])
		_check(Board.alive(hero) and hero.get("position") == entry[1], entry[0] + " starts at its deployed cell")
	for cell in STAIRS:
		var found := ""
		for unit in state.units:
			if unit.id not in PARTY and Board.alive(unit) and unit.position == cell:
				found = unit.id
				break
		_check(not found.is_empty(), "A living guard starts at " + Board.coordinate(cell))
		if not found.is_empty():
			guards.append(found)
		_check(Board.passable(state, cell), Board.coordinate(cell) + " starts as passable stair")


func _controlled(opening: Dictionary, hold_guards := true) -> Dictionary:
	var state := opening.duplicate(true)
	state.orders = {}
	if hold_guards:
		var defs: Dictionary = opening.catalog.defs.duplicate(true)
		for id in guards:
			var unit := Board.entity(state, id)
			defs.characters[unit.character_id]["behavior"] = "hold"
		state.catalog = Catalog.FrozenCatalog.new(defs)
	return state


func _test_stock_stairs(opening: Dictionary) -> void:
	var state := _controlled(opening, false)
	for index in range(2):
		var plan := _forecast(state, "Stock stair round %d" % (index + 1))
		if plan.is_empty():
			return
		var result: Dictionary = plan.result
		for stair_index in range(STAIRS.size()):
			var cell: Vector2i = STAIRS[stair_index]
			for id in guards:
				var guard := Board.entity(result, id)
				if Board.alive(guard) and guard.position.y == cell.y and guard.position.x <= cell.x:
					_check(Board.passable(result, cell),
						"Stair %s stays passable under or ahead of trailing %s" % [Board.coordinate(cell), id])
			if stair_index > 0 and not Board.passable(result, cell):
				_check(not Board.passable(result, STAIRS[stair_index - 1]),
					"Stair collapse proceeds from A3 toward C3")
		state = _commit_matches(state, plan, "Stock stair round %d" % (index + 1))
		if state.outcome != "ongoing":
			break


func _test_occupied_stair(opening: Dictionary) -> void:
	var state := _controlled(opening)
	Board.entity(state, "knight").position = STAIRS[0]
	Board.entity(state, guards[0]).position = Vector2i(3, 2)
	state.round = 100
	var plan := _forecast(state, "Occupied stair at a late round")
	if not plan.is_empty():
		_check(Board.passable(plan.result, STAIRS[0]) and plan.result.outcome == "ongoing",
			"An occupied rear stair does not collapse and there is no deadline")
		_commit_matches(state, plan, "Occupied stair at a late round")


func _test_clear_stairs_collapse(opening: Dictionary) -> void:
	var state := _controlled(opening)
	for index in range(guards.size()):
		Board.entity(state, guards[index]).position = Vector2i(3 + index, 2)
	for index in range(4):
		var plan := _forecast(state, "Vacated stair round %d" % (index + 1))
		if plan.is_empty():
			return
		var result: Dictionary = plan.result
		for stair_index in range(1, STAIRS.size()):
			if not Board.passable(result, STAIRS[stair_index]):
				_check(not Board.passable(result, STAIRS[stair_index - 1]),
					"Vacated stairs collapse from A3 toward C3")
		state = _commit_matches(state, plan, "Vacated stair round %d" % (index + 1))
		if state.outcome != "ongoing":
			return
		if STAIRS.all(func(cell): return not Board.passable(state, cell)):
			break
	_check(STAIRS.all(func(cell): return not Board.passable(state, cell)),
		"Vacant stairs behind every guard eventually collapse")


func _test_escape_then_stop(opening: Dictionary) -> void:
	var state := _controlled(opening)
	Board.entity(state, guards[0]).position = EXIT
	var escaped := _forecast(state, "First guard escapes")
	if escaped.is_empty():
		return
	_check(_escape_event(escaped.events, guards[0]) and escaped.result.outcome == "ongoing",
		"One guard escapes alive at F1 without ending the mission")
	state = _commit_matches(state, escaped, "First guard escapes")
	if state.outcome != "ongoing":
		return
	Board.entity(state, guards[1]).position = Vector2i(5, 3)
	Board.entity(state, guards[1]).hp = 1
	var legal := rules.targets(state, "wizard", "wizard_blast").any(
		func(target): return target.get("id") == guards[1])
	_check(legal, "Wizard can strike a remaining guard")
	if not legal:
		return
	state = rules.choose_manual(state, "wizard", "wizard_blast", guards[1])
	var stopped := _forecast(state, "Stop another guard")
	if not stopped.is_empty():
		_check(not Board.alive(Board.entity(stopped.result, guards[1])) and stopped.result.outcome == "ongoing",
			"Stopping one guard remains ongoing while another is active")
		_check_no_reveal(state, stopped.events, "First stopped guard")
		state = _commit_matches(state, stopped, "Stop another guard")
		if state.outcome != "ongoing":
			return
		Board.entity(state, guards[2]).position = EXIT
		var last := _forecast(state, "Last active guard escapes")
		if not last.is_empty():
			_check(_escape_event(last.events, guards[2]) and last.result.outcome == "victory",
				"Last active guard escaping ends the chase in victory when one was stopped")
			_check_no_reveal(state, last.events, "Final escape Forecast")
			_commit_matches(state, last, "Last active guard escapes")


func _test_defeat_all(opening: Dictionary) -> void:
	var state := _controlled(opening)
	for index in range(guards.size()):
		var guard := Board.entity(state, guards[index])
		guard.position = Vector2i(5, 3)
		guard.hp = 1
		var legal := rules.targets(state, "wizard", "wizard_blast").any(
			func(target): return target.get("id") == guards[index])
		_check(legal, "Wizard can strike guard %d" % (index + 1))
		if not legal:
			return
		state = rules.choose_manual(state, "wizard", "wizard_blast", guards[index])
		var plan := _forecast(state, "Defeat guard %d" % (index + 1))
		if plan.is_empty():
			return
		_check(not Board.alive(Board.entity(plan.result, guards[index]))
			and plan.result.outcome == ("victory" if index == guards.size() - 1 else "ongoing"),
			"Defeating all guards wins only after the last active guard falls")
		_check_no_reveal(state, plan.events, "Defeat guard Forecast %d" % (index + 1))
		state = _commit_matches(state, plan, "Defeat guard %d" % (index + 1))
		if index < guards.size() - 1 and state.outcome != "ongoing":
			return


func _check_no_reveal(state: Dictionary, events: Array, label: String) -> void:
	var reveal: String = state.catalog.defs.missions[MISSION].objective.victory_text
	var leaked := false
	for event in events:
		if not reveal.is_empty() and reveal in str(event.get("text", "")):
			leaked = true
	_check(not leaked, label + ": Forecast does not reveal the employer")


func _test_all_escape(opening: Dictionary) -> void:
	var state := _controlled(opening)
	for index in range(guards.size()):
		var guard := Board.entity(state, guards[index])
		if guard.is_empty():
			_check(false, "Unescaped guard remains available")
			return
		guard.position = EXIT
		var plan := _forecast(state, "Escape %d" % (index + 1))
		if plan.is_empty():
			return
		_check(_escape_event(plan.events, guards[index]), "Guard %d escapes at F1" % (index + 1))
		_check(plan.result.outcome == ("defeat" if index == guards.size() - 1 else "ongoing"),
			"Only all three escapes cause defeat")
		state = _commit_matches(state, plan, "Escape %d" % (index + 1))
		if index < guards.size() - 1 and state.outcome != "ongoing":
			return


func _test_exit_blocker(opening: Dictionary) -> void:
	var state := _controlled(opening, false)
	Board.entity(state, "knight").position = EXIT
	Board.entity(state, guards[0]).position = Vector2i(5, 1)
	var plan := _forecast(state, "Guard meets exit blocker")
	if not plan.is_empty():
		var attacked := false
		for event in plan.events:
			if event.get("type") == "damage" and event.get("source_id") == guards[0] \
					and event.get("target_id") == "knight":
				attacked = true
		_check(attacked, "A guard in reach attacks the hero blocking F1")
		_commit_matches(state, plan, "Guard meets exit blocker")


func _approach_fixture(opening: Dictionary) -> Dictionary:
	var state := _controlled(opening, false)
	var defs: Dictionary = opening.catalog.defs.duplicate(true)
	# Hold only the other guards so they cannot obscure the approaching guard.
	for index in range(1, guards.size()):
		var other := Board.entity(state, guards[index])
		var fixture_character := "held_guard_%d" % index
		defs.characters[fixture_character] = defs.characters[other.character_id].duplicate(true)
		defs.characters[fixture_character]["behavior"] = "hold"
		other.character_id = fixture_character
	defs.characters["skeleton"]["behavior"] = "hold"
	state.catalog = Catalog.FrozenCatalog.new(defs)
	Board.entity(state, guards[0]).position = Vector2i(3, 2)
	return state


func _test_approach_exit_blocker(opening: Dictionary) -> void:
	var state := _approach_fixture(opening)
	Board.entity(state, "knight").position = EXIT
	Board.entity(state, "knight").hp = 100
	Board.entity(state, "knight").max_hp = 100
	var attacked := false
	for index in range(8):
		var before: Vector2i = Board.entity(state, guards[0]).position
		var plan := _forecast(state, "Approach blocked exit %d" % (index + 1))
		if plan.is_empty():
			return
		for event in plan.events:
			if event.get("type") == "damage" and event.get("source_id") == guards[0] \
					and event.get("target_id") == "knight":
				attacked = true
		var after: Vector2i = Board.entity(plan.result, guards[0]).position
		if index == 0:
			_check(after != before, "Guard at D3 advances toward the hero blocking F1")
		if after != before:
			_check(Board.distance(before, after) == 1, "Guard approaches the blocked exit by legal steps")
		state = _commit_matches(state, plan, "Approach blocked exit %d" % (index + 1))
		if attacked or after == before or state.outcome != "ongoing":
			break
	_check(attacked, "Guard approaching from D3 eventually strikes the F1 blocker")


func _test_approach_summon_blocker(opening: Dictionary) -> void:
	var state := _approach_fixture(opening)
	state.units.append({"id": "test_summon", "character_id": "skeleton", "position": EXIT,
		"hp": 100, "max_hp": 100, "statuses": {}, "summoner_id": "knight", "summon_priority": 0})
	var attacked := false
	for index in range(8):
		var before: Vector2i = Board.entity(state, guards[0]).position
		var plan := _forecast(state, "Approach summon blocker %d" % (index + 1))
		if plan.is_empty():
			return
		for event in plan.events:
			if event.get("type") == "damage" and event.get("source_id") == guards[0] \
					and event.get("target_id") == "test_summon":
				attacked = true
		var after: Vector2i = Board.entity(plan.result, guards[0]).position
		if index == 0:
			_check(after != before, "Guard at D3 advances toward the summon blocking F1")
		if after != before:
			_check(Board.distance(before, after) == 1, "Guard approaches the summon by legal steps")
		state = _commit_matches(state, plan, "Approach summon blocker %d" % (index + 1))
		if attacked or after == before or state.outcome != "ongoing":
			break
	_check(attacked, "Guard approaching from D3 eventually strikes the F1 summon")


func _test_wipe(opening: Dictionary) -> void:
	var state := _controlled(opening)
	for id in PARTY:
		Board.entity(state, id).hp = 0
	var plan := _forecast(state, "Company wiped")
	if not plan.is_empty():
		_check(plan.result.outcome == "defeat", "Company wipe loses the pursuit")
		_commit_matches(state, plan, "Company wiped")


func _escape_event(events: Array, id: String) -> bool:
	for event in events:
		if "escap" in str(event.get("type", "")).to_lower() \
				and event.get("unit_id", event.get("target_id")) == id:
			return true
	return false


func _forecast(state: Dictionary, label: String) -> Dictionary:
	var before := state.duplicate(true)
	var plan := rules.preview_round(state)
	_check(state == before, label + ": Forecast leaves live state unchanged")
	_check(plan.get("valid", false), label + ": round forecasts")
	return plan if plan.get("valid", false) else {}


func _commit_matches(state: Dictionary, plan: Dictionary, label: String) -> Dictionary:
	var result := rules.commit_round(state, plan)
	var comparable := result.duplicate(true)
	comparable.erase("_terminal_commit")
	_check(comparable == plan.result, label + ": Commit agrees with Forecast")
	return result


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
