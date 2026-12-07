extends SceneTree

# Run: godot --headless --path games/company-of-unlikely-heroes --script res://tests/battle/source_of_the_powder_test.gd
const Board = preload("res://rules/board.gd")
const Catalog = preload("res://content/catalog.gd")
const Rules = preload("res://rules/rules.gd")

const MISSION := "source_of_the_powder"
const PARTY := ["knight", "healer", "wizard"]
const EXITS := [Vector2i(6, 1), Vector2i(6, 2), Vector2i(6, 3)]
const CORNERS := [Vector2i(5, 0), Vector2i(6, 0), Vector2i(5, 4), Vector2i(6, 4)]

var rules := Rules.new()
var failures: Array[String] = []
var seller_id := ""


func _initialize() -> void:
	var defs: Dictionary = Catalog.read_default()
	_check(defs.get("missions", {}).has(MISSION), "The Source of the Powder is registered")
	if defs.get("missions", {}).has(MISSION):
		var opening := Rules.open_mission(defs, MISSION, PARTY)
		_check(not opening.is_empty(), "The standalone seller chase opens")
		if not opening.is_empty():
			_test_opening(opening, defs)
			if not seller_id.is_empty():
				_test_exit_losses(opening)
				_test_alternative_exit(opening)
				_test_unreachable_exits_with_open_step(opening)
				_test_hold_is_not_trapped(opening)
				_test_trap_and_failures(opening)
				_test_opened_trap(opening)
				_test_push_to_exit(opening)
				_test_pull_into_trap(opening)
	for failure in failures:
		push_error("FAIL: " + failure)
	if failures.is_empty():
		print("PASS: The Source of the Powder chase contracts")
	quit(0 if failures.is_empty() else 1)


func _test_opening(state: Dictionary, defs: Dictionary) -> void:
	var board: Dictionary = defs.boards[state.board_id]
	_check(int(board.width) == 7 and int(board.height) == 5, "The seller chase uses a 7 by 5 field")
	_check(defs.missions[MISSION].title == "The Source of the Powder", "The existing mission title is retained")
	for entry in [["knight", Vector2i(2, 4)], ["healer", Vector2i(3, 4)], ["wizard", Vector2i(4, 4)]]:
		var hero := Board.entity(state, entry[0])
		_check(Board.alive(hero) and hero.get("position") == entry[1], entry[0] + " starts at its chase deployment cell")
	for unit in state.units:
		if unit.id not in PARTY and Board.alive(unit) and unit.position == Vector2i(0, 2):
			seller_id = unit.id
			break
	_check(not seller_id.is_empty(), "The living Seller starts at A3")
	var nonparty: Array = state.units.filter(func(unit): return unit.id not in PARTY and Board.alive(unit))
	_check(nonparty.size() == 1, "The Seller is the only living nonparty character in the chase")
	for cell in CORNERS:
		_check(not Board.can_enter(state, cell), Board.coordinate(cell) + " is a blocked building corner")


# Isolate the pursuit from stock tuning while keeping actual characters and rules.
func _controlled(opening: Dictionary) -> Dictionary:
	var state := opening.duplicate(true)
	state.units = state.units.filter(func(unit): return unit.id in PARTY or unit.id == seller_id)
	state.orders = {}
	state.terrain = []
	state.obstacles = []
	for index in range(CORNERS.size()):
		state.obstacles.append({"id": "fixture_corner_%d" % index, "object_id": "crate",
			"position": CORNERS[index], "hp": 10, "max_hp": 10, "statuses": {}})
	Board.entity(state, "knight").position = Vector2i(1, 4)
	Board.entity(state, "healer").position = Vector2i(2, 4)
	Board.entity(state, "wizard").position = Vector2i(3, 4)
	Board.entity(state, seller_id).position = Vector2i(2, 2)
	return state


func _test_exit_losses(opening: Dictionary) -> void:
	for exit in EXITS:
		var state := _controlled(opening)
		Board.entity(state, seller_id).position = exit
		var plan := _forecast(state, "Seller at " + Board.coordinate(exit))
		if not plan.is_empty():
			_check(plan.result.outcome == "defeat", "Living Seller at " + Board.coordinate(exit) + " escapes and defeats")
			_commit_matches(state, plan, "Seller at " + Board.coordinate(exit))


func _test_alternative_exit(opening: Dictionary) -> void:
	var state := _controlled(opening)
	Board.entity(state, seller_id).position = Vector2i(5, 2)
	Board.entity(state, "knight").position = Vector2i(6, 2)
	Board.entity(state, "healer").position = Vector2i(0, 0)
	Board.entity(state, "wizard").position = Vector2i(1, 0)
	for index in range(5):
		var before: Vector2i = Board.entity(state, seller_id).position
		var plan := _forecast(state, "Alternative exit %d" % index)
		if plan.is_empty():
			return
		var after: Vector2i = Board.entity(plan.result, seller_id).position
		_check(after != Vector2i(6, 2), "Seller cannot enter the hero-blocked exit")
		_check(after != before and Board.distance(before, after) == 1,
			"Seller keeps moving toward an available alternative exit")
		state = _commit_matches(state, plan, "Alternative exit %d" % index)
		if state.outcome != "ongoing":
			_check(state.outcome == "defeat" and after in [EXITS[0], EXITS[2]],
				"An unblocked alternative exit lets the Seller escape")
			return
	_check(false, "Seller reaches an unblocked alternative exit")


func _test_unreachable_exits_with_open_step(opening: Dictionary) -> void:
	var state := _controlled(opening)
	for index in range(EXITS.size()):
		state.obstacles.append({"id": "fixture_exit_block_%d" % index, "object_id": "crate",
			"position": EXITS[index], "hp": 10, "max_hp": 10, "statuses": {}})
	var before: Vector2i = Board.entity(state, seller_id).position
	var plan := _forecast(state, "All exits blocked but movement open")
	if not plan.is_empty():
		var after: Vector2i = Board.entity(plan.result, seller_id).position
		_check(plan.result.outcome == "ongoing" and Board.distance(before, after) == 1
			and Board.can_enter(state, after),
			"Seller makes a legal fallback step when every exit is unreachable but movement remains")
		_commit_matches(state, plan, "All exits blocked but movement open")


func _test_hold_is_not_trapped(opening: Dictionary) -> void:
	var state := _controlled(opening)
	var defs: Dictionary = opening.catalog.defs.duplicate(true)
	defs.characters[Board.entity(state, seller_id).character_id]["behavior"] = "hold"
	state.catalog = Catalog.FrozenCatalog.new(defs)
	state.round = 100
	var plan := _forecast(state, "Held Seller with open steps")
	if not plan.is_empty():
		_check(plan.result.outcome == "ongoing", "Holding with legal movement available is not a trap or deadline")
		_commit_matches(state, plan, "Held Seller with open steps")
	var stunned := _controlled(opening)
	Board.entity(stunned, seller_id).statuses["knockdown"] = {"source_id": "knight"}
	var skipped := _forecast(stunned, "Knocked-down Seller with open steps")
	if not skipped.is_empty():
		_check(skipped.result.outcome == "ongoing", "A skipped turn with legal movement available is not a trap")
		_commit_matches(stunned, skipped, "Knocked-down Seller with open steps")


func _trapped(opening: Dictionary) -> Dictionary:
	var state := _controlled(opening)
	Board.entity(state, seller_id).position = Vector2i(0, 2)
	Board.entity(state, "knight").position = Vector2i(0, 1)
	Board.entity(state, "healer").position = Vector2i(0, 3)
	Board.entity(state, "wizard").position = Vector2i(1, 2)
	return state


func _test_trap_and_failures(opening: Dictionary) -> void:
	var state := _trapped(opening)
	var seller := Board.entity(state, seller_id)
	for direction in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
		_check(not Board.can_enter(state, seller.position + direction), "Trap has no legal neighboring cell")
	var plan := _forecast(state, "Seller trapped")
	if not plan.is_empty():
		_check(Board.alive(Board.entity(plan.result, seller_id)) and plan.result.outcome == "victory",
			"Living Seller unable to move on its turn is caught")
		_check_no_reveal(state, plan.events)
		_commit_matches(state, plan, "Seller trapped")
	var lethal := _trapped(opening)
	Board.entity(lethal, seller_id).hp = 1
	var legal := rules.targets(lethal, "wizard", "wizard_blast").any(
		func(target): return target.get("id") == seller_id)
	_check(legal, "Wizard can target the trapped Seller")
	if legal:
		lethal = rules.choose_manual(lethal, "wizard", "wizard_blast", seller_id)
		var lost := _forecast(lethal, "Seller falls")
		if not lost.is_empty():
			_check(not Board.alive(Board.entity(lost.result, seller_id)) and lost.result.outcome == "defeat",
				"Seller death overrides catching the Seller")
			_commit_matches(lethal, lost, "Seller falls")
	var wiped := _trapped(opening)
	for id in PARTY:
		Board.entity(wiped, id).hp = 0
	var wipe := _forecast(wiped, "Company wiped")
	if not wipe.is_empty():
		_check(wipe.result.outcome == "defeat", "A company wipe defeats the chase")
		_commit_matches(wiped, wipe, "Company wiped")


func _test_opened_trap(opening: Dictionary) -> void:
	var state := _trapped(opening)
	state = rules.choose_manual(state, "knight", "move", Board.cell_id(Vector2i(1, 1)))
	var plan := _forecast(state, "Open the trap before Seller acts")
	if not plan.is_empty():
		_check(Board.entity(plan.result, "knight").position == Vector2i(1, 1)
			and Board.entity(plan.result, seller_id).position != Vector2i(0, 2)
			and plan.result.outcome == "ongoing",
			"Opening a neighboring cell before the Seller's turn prevents a false trap win")
		_commit_matches(state, plan, "Open the trap before Seller acts")


func _test_push_to_exit(opening: Dictionary) -> void:
	var state := _controlled(opening)
	Board.entity(state, "knight").position = Vector2i(4, 2)
	Board.entity(state, seller_id).position = Vector2i(5, 2)
	var legal := rules.targets(state, "knight", "knight_push").any(
		func(target): return target.get("id") == seller_id)
	_check(legal, "Knight can Push the Seller toward an exit")
	if not legal:
		return
	state = rules.choose_manual(state, "knight", "knight_push", seller_id)
	var plan := _forecast(state, "Push Seller to exit")
	if not plan.is_empty():
		_check(Board.entity(plan.result, seller_id).position == EXITS[1] and plan.result.outcome == "defeat",
			"Pushing the Seller onto G3 permits escape")
		_commit_matches(state, plan, "Push Seller to exit")


func _test_pull_into_trap(opening: Dictionary) -> void:
	var state := _controlled(opening)
	# Pull from D3 onto B3. Wizard recoils to A3; the other heroes and
	# test-owned blocker close C3, B2 and B4 around the Seller.
	Board.entity(state, seller_id).position = Vector2i(3, 2)
	Board.entity(state, "wizard").position = Vector2i(1, 2)
	Board.entity(state, "knight").position = Vector2i(2, 2)
	Board.entity(state, "healer").position = Vector2i(1, 1)
	state.obstacles.append({"id": "fixture_trap_block", "object_id": "crate",
		"position": Vector2i(1, 3), "hp": 10, "max_hp": 10, "statuses": {}})
	var legal := rules.targets(state, "wizard", "wizard_pull").any(
		func(target): return target.get("id") == seller_id)
	_check(legal, "Wizard can Pull the Seller into the controlled trap")
	if not legal:
		return
	state = rules.choose_manual(state, "wizard", "wizard_pull", seller_id)
	var pulled := _forecast(state, "Pull Seller into trap")
	if pulled.is_empty():
		return
	var pull_seen := false
	var got_up := false
	for event in pulled.events:
		if event.get("type") == "pull" and event.get("target_id") == seller_id \
				and event.get("position") == Vector2i(1, 2):
			pull_seen = true
		if event.get("type") == "recover" and event.get("unit_id") == seller_id:
			got_up = true
	_check(pull_seen and Board.entity(pulled.result, seller_id).position == Vector2i(1, 2),
		"Pull places the Seller in the enclosed cell")
	_check(got_up and pulled.result.outcome == "ongoing",
		"Pulled Seller spends its turn getting up without an instant trap win")
	state = _commit_matches(state, pulled, "Pull Seller into trap")
	if state.outcome != "ongoing":
		return
	var caught := _forecast(state, "Seller acts while boxed after getting up")
	if not caught.is_empty():
		_check(Board.alive(Board.entity(caught.result, seller_id)) and caught.result.outcome == "victory",
			"Seller is caught on its next normal turn if still boxed")
		_commit_matches(state, caught, "Seller acts while boxed after getting up")


func _check_no_reveal(state: Dictionary, events: Array) -> void:
	var reveal: String = state.catalog.defs.missions[MISSION].objective.victory_text
	for event in events:
		_check(reveal.is_empty() or reveal not in str(event.get("text", "")),
			"Forecast does not reveal the Seller's information")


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
