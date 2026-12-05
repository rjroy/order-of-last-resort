extends SceneTree

# Run: godot --headless --path games/company-of-unlikely-heroes --script res://tests/battle/source_of_the_powder_test.gd
const Board = preload("res://rules/board.gd")
const Catalog = preload("res://content/catalog.gd")
const Rules = preload("res://rules/rules.gd")

const MISSION := "source_of_the_powder"
const PARTY := ["healer", "knight", "wizard"]
const WATCH := Vector2i(3, 2)
const MEETING := Vector2i(4, 2)

var rules := Rules.new()
var failures: Array[String] = []
var buyer_id := ""
var guard_id := ""
var seller_id := ""


func _initialize() -> void:
	var defs: Dictionary = Catalog.read_default()
	_check(defs.get("missions", {}).has(MISSION), "The Source of the Powder is registered")
	if defs.get("missions", {}).has(MISSION):
		var opening := Rules.open_mission(defs, MISSION, PARTY)
		_check(not opening.is_empty(), "The standalone market mission opens")
		if not opening.is_empty():
			_test_opening(opening, defs)
			if not buyer_id.is_empty() and not guard_id.is_empty() and not seller_id.is_empty():
				_test_buyer_movement(opening)
				_test_displaced_buyer_returns(opening)
				_test_witness_and_failures(opening)
				_test_guard(opening)
	for failure in failures:
		push_error("FAIL: " + failure)
	if failures.is_empty():
		print("PASS: The Source of the Powder contracts")
	quit(0 if failures.is_empty() else 1)


func _test_opening(state: Dictionary, defs: Dictionary) -> void:
	var board: Dictionary = defs.boards[state.board_id]
	_check(int(board.width) == 7 and int(board.height) == 5, "The market yard is 7 by 5")
	for entry in [["healer", Vector2i(3, 4)], ["knight", Vector2i(2, 2)], ["wizard", Vector2i(1, 4)]]:
		var hero := Board.entity(state, entry[0])
		_check(Board.alive(hero) and hero.get("position") == entry[1], entry[0] + " starts in its deployment cell")
	buyer_id = _unit_at(state, Vector2i(5, 2))
	guard_id = _unit_at(state, MEETING)
	seller_id = _unit_at(state, Vector2i(4, 1))
	_check(not buyer_id.is_empty(), "The living Buyer starts at F3")
	_check(not guard_id.is_empty(), "The living Guard starts at E3")
	_check(not seller_id.is_empty(), "The living Seller starts at E2")
	if not guard_id.is_empty():
		_check(Board.entity(state, guard_id).character_id == "grunt", "The Guard uses the stock Grunt")


func _unit_at(state: Dictionary, cell: Vector2i) -> String:
	for unit in state.units:
		if Board.alive(unit) and unit.position == cell:
			return unit.id
	return ""


# A controlled clear yard, with actors held unless their movement is under test.
func _controlled(opening: Dictionary, active: Array = []) -> Dictionary:
	var state := opening.duplicate(true)
	var defs: Dictionary = opening.catalog.defs.duplicate(true)
	state.orders = {}
	state.obstacles = []
	for id in [guard_id, seller_id]:
		if id not in active:
			var unit := Board.entity(state, id)
			defs.characters[unit.character_id]["behavior"] = "hold"
	state.catalog = Catalog.FrozenCatalog.new(defs)
	Board.entity(state, "healer").position = Vector2i(0, 4)
	Board.entity(state, "knight").position = Vector2i(0, 2)
	Board.entity(state, "wizard").position = Vector2i(1, 4)
	Board.entity(state, buyer_id).position = Vector2i(5, 2)
	Board.entity(state, guard_id).position = MEETING
	Board.entity(state, seller_id).position = Vector2i(4, 1)
	return state


func _test_buyer_movement(opening: Dictionary) -> void:
	var blocked := _controlled(opening)
	blocked.round = 100
	var stalled := _forecast(blocked, "Blocked meeting")
	if not stalled.is_empty():
		_check(Board.entity(stalled.result, buyer_id).position == Vector2i(5, 2)
			and stalled.result.outcome == "ongoing", "Buyer waits at F3 while E3 is blocked, with no deadline")
		_commit_matches(blocked, stalled, "Blocked meeting")
	var clear := _controlled(opening)
	Board.entity(clear, guard_id).position = Vector2i(6, 0)
	var before_text: String = rules.objective_progress(clear).get("text", "")
	_check("buyer at e3" not in before_text.to_lower(),
		"Progress does not claim the Buyer is at E3 before arrival")
	var arrival := _forecast(clear, "Meeting arrival")
	if not arrival.is_empty():
		_check(Board.entity(arrival.result, buyer_id).position == MEETING,
			"Buyer moves into E3 when the Guard vacates")
		var arrived := _commit_matches(clear, arrival, "Meeting arrival")
		var after_text: String = rules.objective_progress(arrived).get("text", "")
		_check(not before_text.is_empty() and not after_text.is_empty() and before_text != after_text,
			"Progress distinguishes Buyer arrival from the approach")
		if arrived.get("outcome") == "ongoing":
			var still := _forecast(arrived, "Buyer remains")
			if not still.is_empty():
				_check(Board.entity(still.result, buyer_id).position == MEETING,
					"Buyer stops at E3")
				_commit_matches(arrived, still, "Buyer remains")


func _test_displaced_buyer_returns(opening: Dictionary) -> void:
	var state := _controlled(opening)
	Board.entity(state, "healer").position = Vector2i(0, 0)
	Board.entity(state, guard_id).position = Vector2i(6, 0)
	var arrival := _forecast(state, "Return setup arrival")
	if arrival.is_empty():
		return
	state = _commit_matches(state, arrival, "Return setup arrival")
	if Board.entity(state, buyer_id).position != MEETING or state.outcome != "ongoing":
		_check(false, "Return setup reaches E3 without a witness")
		return
	Board.entity(state, "knight").position = WATCH
	var legal := rules.targets(state, "wizard", "wizard_pull").any(
		func(target): return target.get("id") == buyer_id)
	_check(legal, "Wizard can legally Pull the Buyer away from E3")
	if not legal:
		return
	state = rules.choose_manual(state, "wizard", "wizard_pull", buyer_id)
	var pulled := _forecast(state, "Pull Buyer")
	if pulled.is_empty():
		return
	var pull_seen := false
	for event in pulled.events:
		if event.get("type") == "pull" and event.get("target_id") == buyer_id:
			pull_seen = event.get("position") == Vector2i(1, 4)
	_check(pull_seen, "Pull displaces the Buyer from E3 to B5")
	var position: Vector2i = Board.entity(pulled.result, buyer_id).position
	_check(Board.distance(position, Vector2i(1, 4)) <= 1 and pulled.result.outcome == "ongoing",
		"Displaced Buyer does not teleport or win away from E3")
	state = _commit_matches(state, pulled, "Pull Buyer")
	for index in range(10):
		var previous: Vector2i = Board.entity(state, buyer_id).position
		if previous == MEETING or state.outcome != "ongoing":
			break
		var next := _forecast(state, "Buyer return %d" % index)
		if next.is_empty():
			return
		position = Board.entity(next.result, buyer_id).position
		var stepped := Board.distance(previous, position) == 1
		_check(stepped, "Displaced Buyer resumes legal steps toward E3")
		_check(position == MEETING or next.result.outcome == "ongoing",
			"Buyer cannot win while away from E3")
		state = _commit_matches(state, next, "Buyer return %d" % index)
		if not stepped:
			return
	_check(Board.entity(state, buyer_id).position == MEETING and state.outcome == "victory",
		"Returning Buyer can be witnessed at E3 to win")


func _test_witness_and_failures(opening: Dictionary) -> void:
	var ready := _controlled(opening)
	Board.entity(ready, buyer_id).position = MEETING
	Board.entity(ready, guard_id).position = Vector2i(6, 0)
	Board.entity(ready, "knight").position = WATCH
	var win := _forecast(ready, "Witnessed meeting")
	if not win.is_empty():
		_check(win.result.outcome == "victory", "A living deployed hero watches the living Buyer at E3 to win")
		_commit_matches(ready, win, "Witnessed meeting")
	var absent := ready.duplicate(true)
	Board.entity(absent, "knight").position = Vector2i(0, 2)
	var no_witness := _forecast(absent, "No witness")
	if not no_witness.is_empty():
		_check(no_witness.result.outcome == "ongoing", "Buyer at E3 alone does not win")
		_commit_matches(absent, no_witness, "No witness")
	var fallen_witness := ready.duplicate(true)
	Board.entity(fallen_witness, "knight").hp = 0
	var fallen := _forecast(fallen_witness, "Fallen witness")
	if not fallen.is_empty():
		_check(fallen.result.outcome == "ongoing", "A fallen hero at D3 does not witness the meeting")
		_commit_matches(fallen_witness, fallen, "Fallen witness")
	var dead_buyer := ready.duplicate(true)
	Board.entity(dead_buyer, buyer_id).hp = 0
	var lost := _forecast(dead_buyer, "Buyer fallen")
	if not lost.is_empty():
		_check(lost.result.outcome == "defeat", "Buyer death overrides a witness at D3")
		_commit_matches(dead_buyer, lost, "Buyer fallen")
	var wiped := ready.duplicate(true)
	for id in PARTY:
		Board.entity(wiped, id).hp = 0
	var wipe := _forecast(wiped, "Company wiped")
	if not wipe.is_empty():
		_check(wipe.result.outcome == "defeat", "A company wipe defeats the mission")
		_commit_matches(wiped, wipe, "Company wiped")
	var summon := absent.duplicate(true)
	summon.units.append({"id": "test_summon", "character_id": "skeleton", "position": WATCH,
		"hp": 1, "max_hp": 1, "statuses": {}, "summoner_id": "knight", "summon_priority": 0})
	var defs: Dictionary = summon.catalog.defs.duplicate(true)
	defs.characters["skeleton"]["behavior"] = "hold"
	summon.catalog = Catalog.FrozenCatalog.new(defs)
	var summon_plan := _forecast(summon, "Summon witness")
	if not summon_plan.is_empty():
		_check(summon_plan.result.outcome == "ongoing", "A summon at D3 is not a deployed hero witness")
		_commit_matches(summon, summon_plan, "Summon witness")


func _test_guard(opening: Dictionary) -> void:
	var state := _controlled(opening, [guard_id])
	Board.entity(state, "knight").position = WATCH
	var plan := _forecast(state, "Guard target")
	if not plan.is_empty():
		var hit_knight := false
		var hit_buyer := false
		for event in plan.events:
			if event.get("type") == "damage" and event.get("source_id") == guard_id:
				hit_knight = hit_knight or event.get("target_id") == "knight"
				hit_buyer = hit_buyer or event.get("target_id") == buyer_id
		_check(hit_knight, "Guard attacks an adjacent hero")
		_check(not hit_buyer, "Guard does not attack the adjacent Buyer")
		_commit_matches(state, plan, "Guard target")


func _forecast(state: Dictionary, label: String) -> Dictionary:
	var before := state.duplicate(true)
	var plan := rules.preview_round(state)
	_check(state == before, label + ": Forecast leaves the live state unchanged")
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
