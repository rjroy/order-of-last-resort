extends SceneTree

# Run: godot --headless --path games/company-of-unlikely-heroes --script res://tests/battle/noble_villainy_test.gd
const Board = preload("res://rules/board.gd")
const Catalog = preload("res://content/catalog.gd")
const Rules = preload("res://rules/rules.gd")

const MISSION := "noble_villainy"
const PARTY := ["knight", "healer", "wizard"]
const CONTROL := Vector2i(1, 2)
const PASSAGE := [Vector2i(4, 2), Vector2i(5, 2)]

var rules := Rules.new()
var failures: Array[String] = []


func _initialize() -> void:
	var defs: Dictionary = Catalog.read_default()
	_check(defs.get("missions", {}).has(MISSION), "Noble Villainy is registered")
	if defs.get("missions", {}).has(MISSION):
		var opening := Rules.open_mission(defs, MISSION, PARTY)
		_check(not opening.is_empty(), "The standalone stair mission opens")
		if not opening.is_empty():
			_test_opening(opening, defs)
			_test_contested_reset(opening)
			_test_holder_reset_and_replacement(opening)
			_test_eligible_holder(opening)
			_test_dead_enemy_and_wipe(opening)
	for failure in failures:
		push_error("FAIL: " + failure)
	if failures.is_empty():
		print("PASS: Noble Villainy contracts")
	quit(0 if failures.is_empty() else 1)


func _test_opening(state: Dictionary, defs: Dictionary) -> void:
	var board: Dictionary = defs.boards[state.board_id]
	_check(int(board.width) == 7 and int(board.height) == 5, "The stair field is 7 by 5")
	_check(state.objective.get("control") is Vector2i, "The control location resolves to a cell")
	var passage: Variant = state.objective.get("passage")
	_check(passage is Array and not passage.is_empty(), "The public passage resolves to a nonempty zone")
	_check(int(state.objective.get("required_turns", 0)) == 2, "The stair requires two consecutive round ends")


# Override only the geometry and participants in this controlled rules fixture.
# Its clear cells deliberately do not depend on the stock mission's tuning.
func _fixture(opening: Dictionary) -> Dictionary:
	var state := opening.duplicate(true)
	var defs: Dictionary = opening.catalog.defs.duplicate(true)
	defs.characters["grunt"]["behavior"] = "hold"
	defs.characters["skeleton"]["behavior"] = "hold"
	state.catalog = Catalog.FrozenCatalog.new(defs)
	state.units = state.units.filter(func(unit): return unit.id in PARTY)
	state.obstacles = []
	state.terrain = []
	state.orders = {}
	state.objective["control"] = CONTROL
	state.objective["passage"] = PASSAGE.duplicate()
	state.objective["required_turns"] = 2
	Board.entity(state, "knight").position = CONTROL
	Board.entity(state, "healer").position = Vector2i(1, 4)
	Board.entity(state, "wizard").position = Vector2i(2, 4)
	state.units.append({"id": "test_retainer", "character_id": "grunt", "position": Vector2i(6, 0),
		"hp": 4, "max_hp": 4, "statuses": {}})
	return state


func _test_contested_reset(opening: Dictionary) -> void:
	var state := _fixture(opening)
	state = _round(state, "First clear end")
	if state.is_empty():
		return
	_check(state.outcome == "ongoing", "One clear end is not yet victory")
	Board.entity(state, "test_retainer").position = PASSAGE[0]
	state = _round(state, "Contested end")
	if state.is_empty():
		return
	_check(state.outcome == "ongoing", "A living enemy in the passage contests rather than loses")
	Board.entity(state, "test_retainer").position = Vector2i(6, 0)
	state = _round(state, "First clear end after contest")
	if state.is_empty():
		return
	_check(state.outcome == "ongoing", "Contesting resets the consecutive streak")
	state = _round(state, "Second clear end after contest")
	if not state.is_empty():
		_check(state.outcome == "victory", "Two new clear ends secure the stair")


func _test_holder_reset_and_replacement(opening: Dictionary) -> void:
	var state := _fixture(opening)
	state = _round(state, "First held end")
	if state.is_empty():
		return
	state = rules.choose_manual(state, "knight", "move", Board.cell_id(Vector2i(1, 3)))
	state = _round(state, "Holder leaves")
	if state.is_empty():
		return
	_check(Board.entity(state, "knight").position == Vector2i(1, 3) and state.outcome == "ongoing",
		"A holder leaving during the round resets rather than wins")
	Board.entity(state, "knight").position = CONTROL
	state = _round(state, "First end after holder leaves")
	if state.is_empty():
		return
	_check(state.outcome == "ongoing", "Missing the holder resets the consecutive streak")
	Board.entity(state, "knight").position = Vector2i(0, 2)
	Board.entity(state, "healer").position = CONTROL
	state = _round(state, "Replacement holder")
	if not state.is_empty():
		_check(state.outcome == "victory", "A different deployed hero may hold the second clear end")


func _test_eligible_holder(opening: Dictionary) -> void:
	var state := _fixture(opening)
	state.round = 100
	Board.entity(state, "knight").position = Vector2i(0, 2)
	state.units.append({"id": "test_summon", "character_id": "skeleton", "position": CONTROL,
		"hp": 1, "max_hp": 1, "statuses": {}, "summoner_id": "knight", "summon_priority": 0})
	state = _round(state, "Summon alone first end")
	if state.is_empty():
		return
	state = _round(state, "Summon alone second end")
	if not state.is_empty():
		_check(state.outcome == "ongoing", "A summon cannot hold the gate control, even late")
	var civilian := _fixture(opening)
	Board.entity(civilian, "knight").position = Vector2i(0, 2)
	var defs: Dictionary = civilian.catalog.defs.duplicate(true)
	defs.characters["ferryman"]["behavior"] = "hold"
	civilian.catalog = Catalog.FrozenCatalog.new(defs)
	civilian.units.append({"id": "test_civilian", "character_id": "ferryman", "position": CONTROL,
		"hp": 4, "max_hp": 4, "statuses": {}})
	civilian = _round(civilian, "Civilian alone first end")
	if civilian.is_empty():
		return
	civilian = _round(civilian, "Civilian alone second end")
	if not civilian.is_empty():
		_check(civilian.outcome == "ongoing", "A civilian cannot hold the gate control")
	var fallen := _fixture(opening)
	Board.entity(fallen, "knight").hp = 0
	fallen = _round(fallen, "Fallen holder first end")
	if fallen.is_empty():
		return
	fallen = _round(fallen, "Fallen holder second end")
	if not fallen.is_empty():
		_check(fallen.outcome == "ongoing", "A fallen deployed hero cannot hold the gate control")


func _test_dead_enemy_and_wipe(opening: Dictionary) -> void:
	var state := _fixture(opening)
	Board.entity(state, "test_retainer").position = PASSAGE[0]
	Board.entity(state, "test_retainer").hp = 0
	Board.entity(state, "knight").position = Vector2i(0, 2)
	state = _round(state, "Enemies defeated without holder")
	if state.is_empty():
		return
	_check(state.outcome == "ongoing", "Defeating enemies alone does not secure the stair")
	Board.entity(state, "knight").position = CONTROL
	state = _round(state, "Dead retainer first clear end")
	if state.is_empty():
		return
	_check(state.outcome == "ongoing", "A dead retainer does not skip the first required end")
	var near_win := state.duplicate(true)
	state = _round(state, "Dead retainer second clear end")
	if not state.is_empty():
		_check(state.outcome == "victory", "A dead retainer in the passage does not obstruct control")
	for id in PARTY:
		Board.entity(near_win, id).hp = 0
	var wiped := _round(near_win, "Company wiped during hold")
	if not wiped.is_empty():
		_check(wiped.outcome == "defeat", "Company wipe takes precedence over securing the stair")


func _round(state: Dictionary, label: String) -> Dictionary:
	if state.get("outcome") != "ongoing":
		_check(false, label + ": expected an ongoing battle")
		return {}
	var before := state.duplicate(true)
	var plan := rules.preview_round(state)
	_check(state == before, label + ": Forecast leaves live state unchanged")
	_check(plan.get("valid", false), label + ": round forecasts")
	if not plan.get("valid", false):
		return {}
	var result := rules.commit_round(state, plan)
	var comparable := result.duplicate(true)
	comparable.erase("_terminal_commit")
	_check(comparable == plan.result, label + ": Commit agrees with Forecast")
	return result


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
