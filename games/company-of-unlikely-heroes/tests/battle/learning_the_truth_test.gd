extends SceneTree

# Run: godot --headless --path games/company-of-unlikely-heroes --script res://tests/battle/learning_the_truth_test.gd
const Board = preload("res://rules/board.gd")
const Catalog = preload("res://content/catalog.gd")
const Rules = preload("res://rules/rules.gd")

const MISSION := "learning_the_truth"
const PARTY := ["knight", "healer", "wizard"]
const REPORT := Vector2i(6, 0)
const EXIT := Vector2i(0, 0)

var rules := Rules.new()
var failures: Array[String] = []
var bailiff_id := ""


func _initialize() -> void:
	var defs: Dictionary = Catalog.read_default()
	_check(defs.get("missions", {}).has(MISSION), "Learning the Truth is registered")
	if defs.get("missions", {}).has(MISSION):
		var opening := Rules.open_mission(defs, MISSION, PARTY)
		_check(not opening.is_empty(), "The standalone report mission opens")
		if not opening.is_empty():
			_test_opening(opening, defs)
			if not bailiff_id.is_empty():
				_test_crate_push(opening)
				_test_crate_damage(opening)
				_test_loose_report(opening)
				_test_bailiff_report(opening)
				_test_guards(opening)
	for failure in failures:
		push_error("FAIL: " + failure)
	if failures.is_empty():
		print("PASS: Learning the Truth contracts")
	quit(0 if failures.is_empty() else 1)


func _test_opening(state: Dictionary, defs: Dictionary) -> void:
	var board: Dictionary = defs.boards[state.board_id]
	_check(int(board.width) == 7 and int(board.height) == 5, "The report field is 7 by 5")
	for entry in [["knight", Vector2i(2, 4)], ["healer", Vector2i(3, 3)], ["wizard", Vector2i(4, 4)]]:
		var hero := Board.entity(state, entry[0])
		_check(Board.alive(hero) and hero.get("position") == entry[1], entry[0] + " starts at its deployed cell")
	for unit in state.units:
		if unit.id not in PARTY and Board.alive(unit) and unit.position == EXIT:
			bailiff_id = unit.id
			break
	_check(not bailiff_id.is_empty(), "The Bailiff starts alive at A1")
	for x in range(1, 6):
		var cell := Vector2i(x, 1)
		var crate := _obstacle_at(state, cell)
		_check(not crate.is_empty() and Board.capable(state, crate, "blocks_movement")
			and Board.capable(state, crate, "pushable") and Board.capable(state, crate, "damageable"),
			"A blocking pushable destructible crate starts at " + Board.coordinate(cell))


func _obstacle_at(state: Dictionary, cell: Vector2i) -> Dictionary:
	for obstacle in state.obstacles:
		if Board.alive(obstacle) and obstacle.position == cell:
			return obstacle
	return {}


func _controlled(opening: Dictionary, hold_bailiff := false) -> Dictionary:
	var state := opening.duplicate(true)
	state.orders = {}
	if hold_bailiff:
		var defs: Dictionary = opening.catalog.defs.duplicate(true)
		defs.characters[Board.entity(state, bailiff_id).character_id]["behavior"] = "hold"
		state.catalog = Catalog.FrozenCatalog.new(defs)
	return state


func _test_crate_push(opening: Dictionary) -> void:
	var state := _controlled(opening, true)
	Board.entity(state, "knight").position = Vector2i(1, 2)
	var crate := _obstacle_at(state, Vector2i(1, 1))
	if crate.is_empty():
		return
	var legal := rules.targets(state, "knight", "knight_push").any(
		func(target): return target.get("id") == crate.id)
	_check(legal, "Knight can Push the B2 crate from B3")
	if not legal:
		return
	state = rules.choose_manual(state, "knight", "knight_push", crate.id)
	var plan := _forecast(state, "Push crate")
	if not plan.is_empty():
		_check(Board.entity(plan.result, crate.id).get("position") == Vector2i(1, 0)
			and Board.can_enter(plan.result, Vector2i(1, 1))
			and not Board.can_enter(plan.result, Vector2i(1, 0)),
			"Push moves the crate from B2 to B1, opening B2 and blocking B1")
		_commit_matches(state, plan, "Push crate")


func _test_crate_damage(opening: Dictionary) -> void:
	var state := _controlled(opening, true)
	Board.entity(state, "wizard").position = Vector2i(1, 3)
	var crate := _obstacle_at(state, Vector2i(1, 1))
	if crate.is_empty():
		return
	crate.hp = 1
	var legal := rules.targets(state, "wizard", "wizard_blast").any(
		func(target): return target.get("id") == crate.id)
	_check(legal, "Wizard can Blast the B2 crate")
	if not legal:
		return
	var unit_count: int = state.units.size()
	state = rules.choose_manual(state, "wizard", "wizard_blast", crate.id)
	var plan := _forecast(state, "Destroy crate")
	if not plan.is_empty():
		_check(Board.can_enter(plan.result, Vector2i(1, 1)), "Destroying a crate opens its cell")
		_check(plan.result.units.size() == unit_count, "Damage to a crate does not call guards")
		_commit_matches(state, plan, "Destroy crate")


func _test_loose_report(opening: Dictionary) -> void:
	var state := _controlled(opening, true)
	state.obstacles = []
	Board.entity(state, bailiff_id).hp = 0
	state.round = 100
	var wait := _forecast(state, "Bailiff defeated without report")
	if not wait.is_empty():
		_check(wait.result.outcome == "ongoing", "Bailiff defeated without the report does not win, even late")
		_commit_matches(state, wait, "Bailiff defeated without report")
	Board.entity(state, "knight").position = Vector2i(6, 1)
	state = rules.choose_manual(state, "knight", "move", Board.cell_id(REPORT))
	var reach := _forecast(state, "Reach loose report")
	if not reach.is_empty():
		_check(Board.entity(reach.result, "knight").position == REPORT and reach.result.outcome == "victory",
			"Living deployed hero reaches the loose report and wins")
		_commit_matches(state, reach, "Reach loose report")
	var wiped := _controlled(opening, true)
	wiped.obstacles = []
	Board.entity(wiped, "knight").position = REPORT
	for id in PARTY:
		Board.entity(wiped, id).hp = 0
	var lost := _forecast(wiped, "Wipe at report")
	if not lost.is_empty():
		_check(lost.result.outcome == "defeat", "Company wipe takes precedence at the report")
		_commit_matches(wiped, lost, "Wipe at report")


# Set up the race just before collection without relying on an internal carrier flag.
func _with_claimed_report(opening: Dictionary) -> Dictionary:
	var state := _controlled(opening)
	state.obstacles = []
	Board.entity(state, bailiff_id).position = Vector2i(5, 0)
	var claim := _forecast(state, "Bailiff claims report")
	if claim.is_empty():
		return {}
	_check(Board.entity(claim.result, bailiff_id).position == REPORT and claim.result.outcome == "ongoing",
		"Bailiff moves to G1 to claim the report")
	if Board.entity(claim.result, bailiff_id).position != REPORT or claim.result.outcome != "ongoing":
		return {}
	return _commit_matches(state, claim, "Bailiff claims report")


func _test_bailiff_report(opening: Dictionary) -> void:
	var claimed := _with_claimed_report(opening)
	if claimed.is_empty():
		return
	var returning := _forecast(claimed, "Bailiff returns")
	if not returning.is_empty():
		_check(Board.distance(Board.entity(returning.result, bailiff_id).position, EXIT)
			< Board.distance(REPORT, EXIT), "Bailiff heads back toward A1 after claiming the report")
		_commit_matches(claimed, returning, "Bailiff returns")
	var escape := claimed.duplicate(true)
	Board.entity(escape, bailiff_id).position = Vector2i(1, 0)
	var lost := _forecast(escape, "Bailiff escapes")
	if not lost.is_empty():
		_check(Board.entity(lost.result, bailiff_id).position == EXIT and lost.result.outcome == "defeat",
			"Living Bailiff carrying the report to A1 causes defeat")
		_commit_matches(escape, lost, "Bailiff escapes")
	var recover := claimed.duplicate(true)
	Board.entity(recover, "wizard").position = Vector2i(6, 2)
	Board.entity(recover, bailiff_id).hp = 1
	var legal := rules.targets(recover, "wizard", "wizard_blast").any(
		func(target): return target.get("id") == bailiff_id)
	_check(legal, "Wizard can strike the report-carrying Bailiff")
	if not legal:
		return
	recover = rules.choose_manual(recover, "wizard", "wizard_blast", bailiff_id)
	var win := _forecast(recover, "Recover carried report")
	if not win.is_empty():
		_check(not Board.alive(Board.entity(win.result, bailiff_id)) and win.result.outcome == "victory",
			"Defeating the carrier recovers the report immediately without reaching G1")
		_commit_matches(recover, win, "Recover carried report")


func _test_guards(opening: Dictionary) -> void:
	var state := _controlled(opening, true)
	state.obstacles = []
	Board.entity(state, "wizard").position = Vector2i(2, 0)
	var bailiff := Board.entity(state, bailiff_id)
	bailiff.hp = 100
	bailiff.max_hp = 100
	var original_count: int = state.units.size()
	state = rules.choose_manual(state, "wizard", "wizard_blast", bailiff_id)
	var hit := _forecast(state, "First Bailiff hit")
	if hit.is_empty():
		return
	_check(Board.entity(hit.result, bailiff_id).hp < 100, "The control actually damages the Bailiff")
	_check(hit.result.units.size() > original_count, "First HP loss to Bailiff calls guards")
	state = _commit_matches(state, hit, "First Bailiff hit")
	if state.outcome != "ongoing":
		return
	var called_count: int = state.units.size()
	state = rules.choose_manual(state, "wizard", "wizard_blast", bailiff_id)
	var again := _forecast(state, "Later Bailiff hit")
	if not again.is_empty():
		_check(again.result.units.size() <= called_count, "Later damage does not call guards again")
		_commit_matches(state, again, "Later Bailiff hit")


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
