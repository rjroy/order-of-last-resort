extends SceneTree

# Run: godot --headless --path games/company-of-unlikely-heroes --script res://tests/battle/learning_the_truth_test.gd
const Board = preload("res://rules/board.gd")
const Catalog = preload("res://content/catalog.gd")
const Rules = preload("res://rules/rules.gd")
const Cues = preload("res://presentation/cast/cast_cues.gd")

const MISSION := "learning_the_truth"
const PARTY := ["knight", "healer", "wizard"]
const REPORT := Vector2i(6, 0)
const EXIT := Vector2i(0, 2)
const BAILIFF_START := Vector2i(0, 0)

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
				_test_bailiff_chases_carrier(opening)
				_test_fallen_hero_carrier(opening)
				_test_guards(opening)
	for failure in failures:
		push_error("FAIL: " + failure)
	if failures.is_empty():
		print("PASS: Learning the Truth contracts")
	quit(0 if failures.is_empty() else 1)


func _test_opening(state: Dictionary, defs: Dictionary) -> void:
	var board: Dictionary = defs.boards[state.board_id]
	_check(int(board.width) == 7 and int(board.height) == 5, "The report field is 7 by 5")
	for entry in [["knight", Vector2i(4, 3)], ["healer", Vector2i(3, 4)], ["wizard", Vector2i(5, 4)]]:
		var hero := Board.entity(state, entry[0])
		_check(Board.alive(hero) and hero.get("position") == entry[1], entry[0] + " starts at its deployed cell")
	for unit in state.units:
		if unit.id not in PARTY and Board.alive(unit) and unit.position == BAILIFF_START:
			bailiff_id = unit.id
			break
	_check(not bailiff_id.is_empty(), "The Bailiff starts alive at A1")
	_check(state.objective.get("exit") == EXIT, "The shared exit is A3")
	var bookcases: Array = []
	for x in range(1, 6):
		var cell := Vector2i(x, 1)
		var crate := _obstacle_at(state, cell)
		_check(not crate.is_empty() and Board.capable(state, crate, "blocks_movement")
			and Board.capable(state, crate, "pushable") and Board.capable(state, crate, "damageable"),
			"A blocking pushable destructible crate starts at " + Board.coordinate(cell))
		bookcases.append(crate)
	var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/boards/manifest.json"))
	var registered: Dictionary = manifest.get("boards", {}) if manifest is Dictionary else {}
	if registered.has("truth_storehouse"):
		_check(bookcases.all(func(item): return item.get("object_id") == "truth_bookcase"),
			"All five report-room blockers use the mission-local Bookcase")
		_check(defs.get("objects", {}).has("truth_bookcase"), "Mission-local Bookcase definition exists")
	if registered.has("truth_storehouse") and defs.get("objects", {}).has("truth_bookcase"):
		var actual: Dictionary = defs.objects.truth_bookcase.duplicate(true)
		var original: Dictionary = defs.objects.crate.duplicate(true)
		_check(actual.get("label") == "Bookcase", "The report-room blocker is labelled Bookcase")
		actual.erase("label")
		original.erase("label")
		actual.erase("art_key")
		original.erase("art_key")
		_check(actual == original, "Bookcase retains the crate's complete mechanical profile")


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
		_check(Board.entity(reach.result, "knight").position == REPORT and reach.result.outcome == "ongoing",
			"Taking the loose report does not immediately win")
		var carried := _commit_matches(state, reach, "Reach loose report")
		if carried.outcome == "ongoing":
			Board.entity(carried, "healer").position = EXIT
			var other := _forecast(carried, "Noncarrier at exit")
			if not other.is_empty():
				_check(other.result.outcome == "ongoing", "A noncarrier at A3 cannot extract the report")
				carried = _commit_matches(carried, other, "Noncarrier at exit")
			Board.entity(carried, "healer").position = Vector2i(0, 3)
			Board.entity(carried, "knight").position = Vector2i(1, 2)
			carried = rules.choose_manual(carried, "knight", "move", Board.cell_id(EXIT))
			var extracted := _forecast(carried, "Carrier exits")
			if not extracted.is_empty():
				_check(Board.entity(extracted.result, "knight").position == EXIT
					and extracted.result.outcome == "victory", "Living report carrier reaches A3 and wins")
				_commit_matches(carried, extracted, "Carrier exits")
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
			< Board.distance(REPORT, EXIT), "Bailiff heads toward A3 after claiming the report")
		_commit_matches(claimed, returning, "Bailiff returns")
	var escape := claimed.duplicate(true)
	Board.entity(escape, bailiff_id).position = Vector2i(1, 2)
	var lost := _forecast(escape, "Bailiff escapes")
	if not lost.is_empty():
		_check(Board.entity(lost.result, bailiff_id).position == EXIT and lost.result.outcome == "defeat",
			"Living Bailiff carrying the report to A3 causes defeat")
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
	var fallen := _forecast(recover, "Defeat Bailiff carrier")
	if not fallen.is_empty():
		_check(not Board.alive(Board.entity(fallen.result, bailiff_id)) and fallen.result.outcome == "ongoing",
			"Defeating the Bailiff carrier drops the report without winning or transferring it")
		var dropped := _commit_matches(recover, fallen, "Defeat Bailiff carrier")
		if dropped.outcome != "ongoing":
			return
		_keep_original_units(dropped)
		Board.entity(dropped, "healer").position = Vector2i(6, 1)
		dropped = rules.choose_manual(dropped, "healer", "move", Board.cell_id(REPORT))
		var pickup := _forecast(dropped, "Pick up Bailiff drop")
		if not pickup.is_empty():
			_check(Board.entity(pickup.result, "healer").position == REPORT and pickup.result.outcome == "ongoing",
				"Hero picks up the report from the fallen Bailiff's cell without winning")
			dropped = _commit_matches(dropped, pickup, "Pick up Bailiff drop")
			_assert_hero_extraction(dropped, "healer", "Bailiff drop")


func _hero_carrier(opening: Dictionary) -> Dictionary:
	var state := _controlled(opening, true)
	state.obstacles = []
	Board.entity(state, "knight").position = Vector2i(6, 1)
	state = rules.choose_manual(state, "knight", "move", Board.cell_id(REPORT))
	var plan := _forecast(state, "Hero takes report")
	if plan.is_empty():
		return {}
	_check(Board.entity(plan.result, "knight").position == REPORT and plan.result.outcome == "ongoing",
		"Hero carries the report after taking it without ending the mission")
	if plan.result.outcome != "ongoing" or Board.entity(plan.result, "knight").position != REPORT:
		return {}
	return _commit_matches(state, plan, "Hero takes report")


func _test_bailiff_chases_carrier(opening: Dictionary) -> void:
	var state := _hero_carrier(opening)
	if state.is_empty():
		return
	state.catalog = opening.catalog
	Board.entity(state, bailiff_id).position = Vector2i(4, 0)
	Board.entity(state, "healer").position = Vector2i(4, 1)
	var pursuit := _forecast(state, "Bailiff pursues carrier")
	if not pursuit.is_empty():
		var position: Vector2i = Board.entity(pursuit.result, bailiff_id).position
		_check(Board.distance(position, REPORT) < 2
			and not _damaged_by(pursuit.events, bailiff_id, "healer"),
			"Bailiff pursues the carrier rather than the adjacent noncarrier")
		_commit_matches(state, pursuit, "Bailiff pursues carrier")
	var strike := state.duplicate(true)
	Board.entity(strike, bailiff_id).position = Vector2i(5, 0)
	Board.entity(strike, "healer").position = Vector2i(5, 1)
	Board.entity(strike, "knight").hp = 100
	Board.entity(strike, "knight").max_hp = 100
	var attack := _forecast(strike, "Bailiff strikes carrier")
	if not attack.is_empty():
		_check(_damaged_by(attack.events, bailiff_id, "knight")
			and not _damaged_by(attack.events, bailiff_id, "healer")
			and Board.entity(attack.result, bailiff_id).position == Vector2i(5, 0),
			"Bailiff prioritizes a legal adjacent strike on the carrier")
		_commit_matches(strike, attack, "Bailiff strikes carrier")
	var fatal_exit := state.duplicate(true)
	Board.entity(fatal_exit, "knight").position = Vector2i(1, 2)
	Board.entity(fatal_exit, "knight").hp = 1
	Board.entity(fatal_exit, bailiff_id).position = Vector2i(0, 3)
	Board.entity(fatal_exit, "healer").hp = 0
	Board.entity(fatal_exit, "wizard").hp = 0
	fatal_exit = rules.choose_manual(fatal_exit, "knight", "move", Board.cell_id(EXIT))
	var fatal := _forecast(fatal_exit, "Fatal extraction")
	if not fatal.is_empty():
		_check(not Board.alive(Board.entity(fatal.result, "knight")) and fatal.result.outcome == "defeat",
			"Carrier falling at A3 and wiping the company overrides extraction")
		_commit_matches(fatal_exit, fatal, "Fatal extraction")


func _test_fallen_hero_carrier(opening: Dictionary) -> void:
	var state := _hero_carrier(opening)
	if state.is_empty():
		return
	state.catalog = opening.catalog
	Board.entity(state, bailiff_id).position = Vector2i(5, 0)
	Board.entity(state, "knight").hp = 1
	var fall := _forecast(state, "Hero carrier falls")
	if fall.is_empty():
		return
	_check(_damaged_by(fall.events, bailiff_id, "knight")
		and not Board.alive(Board.entity(fall.result, "knight")) and fall.result.outcome == "ongoing",
		"A fallen hero carrier drops the report without ending the mission")
	var dropped := _commit_matches(state, fall, "Hero carrier falls")
	if Board.alive(Board.entity(dropped, "knight")) or dropped.outcome != "ongoing":
		return
	var pursuit := dropped.duplicate(true)
	Board.entity(pursuit, bailiff_id).position = Vector2i(4, 0)
	var chase := _forecast(pursuit, "Bailiff pursues dropped report")
	if not chase.is_empty():
		_check(Board.distance(Board.entity(chase.result, bailiff_id).position, REPORT) < 2,
			"Living Bailiff pursues the report dropped by a fallen hero")
		_commit_matches(pursuit, chase, "Bailiff pursues dropped report")
	var defs: Dictionary = opening.catalog.defs.duplicate(true)
	defs.characters[Board.entity(dropped, bailiff_id).character_id]["behavior"] = "hold"
	dropped.catalog = Catalog.FrozenCatalog.new(defs)
	Board.entity(dropped, bailiff_id).position = BAILIFF_START
	Board.entity(dropped, "healer").position = Vector2i(6, 1)
	dropped = rules.choose_manual(dropped, "healer", "move", Board.cell_id(REPORT))
	var pickup := _forecast(dropped, "Pick up fallen hero drop")
	if not pickup.is_empty():
		_check(Board.entity(pickup.result, "healer").position == REPORT and pickup.result.outcome == "ongoing",
			"Another hero recovers the report at the fallen carrier's cell")
		dropped = _commit_matches(dropped, pickup, "Pick up fallen hero drop")
		_assert_hero_extraction(dropped, "healer", "Hero drop")


func _damaged_by(events: Array, source: String, target: String) -> bool:
	for event in events:
		if event.get("type") == "damage" and event.get("source_id") == source and event.get("target_id") == target:
			return true
	return false


func _keep_original_units(state: Dictionary) -> void:
	state.units = state.units.filter(func(unit): return unit.id in PARTY or unit.id == bailiff_id)


func _assert_hero_extraction(state: Dictionary, hero: String, label: String) -> void:
	if state.outcome != "ongoing":
		return
	Board.entity(state, hero).position = Vector2i(1, 2)
	state = rules.choose_manual(state, hero, "move", Board.cell_id(EXIT))
	var plan := _forecast(state, label + " extraction")
	if not plan.is_empty():
		_check(Board.entity(plan.result, hero).position == EXIT and plan.result.outcome == "victory",
			label + ": recovering hero must carry the report to A3")
		_commit_matches(state, plan, label + " extraction")


func _test_guards(opening: Dictionary) -> void:
	var state := _controlled(opening, true)
	state.obstacles = []
	Board.entity(state, "wizard").position = Vector2i(2, 0)
	var bailiff := Board.entity(state, bailiff_id)
	bailiff.hp = 100
	bailiff.max_hp = 100
	var original_count: int = state.units.size()
	state = rules.choose_manual(state, "wizard", "wizard_blast", bailiff_id)
	var blocked := state.duplicate(true)
	Board.entity(blocked, "healer").position = Vector2i(6, 4)
	var blocked_plan := _forecast(blocked, "First Bailiff hit with G5 occupied")
	if not blocked_plan.is_empty():
		var blocked_events: Array = blocked_plan.events.filter(func(event): return event.get("type") == "reserve_blocked")
		var arrived: Array = blocked_plan.events.filter(func(event): return event.get("type") == "reserve_arrival")
		_check(blocked_events.size() == 1 and blocked_events[0].get("position") == Vector2i(6, 4)
			and arrived.size() == 1 and arrived[0].get("position") == Vector2i(0, 4),
			"Occupied G5 skips that guard while the A5 guard arrives")
		_commit_matches(blocked, blocked_plan, "First Bailiff hit with G5 occupied")
	var hit := _forecast(state, "First Bailiff hit")
	if hit.is_empty():
		return
	_check(Board.entity(hit.result, bailiff_id).hp < 100, "The control actually damages the Bailiff")
	_check(hit.result.units.size() > original_count, "First HP loss to Bailiff calls guards")
	var arrivals: Array = hit.events.filter(func(event): return event.get("type") == "reserve_arrival")
	_check(arrivals.size() == 2 and arrivals.any(func(event): return event.get("position") == Vector2i(0, 4))
		and arrivals.any(func(event): return event.get("position") == Vector2i(6, 4)),
		"First Bailiff damage calls exactly one guard to each of A5 and G5")
	var household := true
	for event: Dictionary in arrivals:
		var guard: Dictionary = Board.entity(hit.result, event.get("unit_id", ""))
		if guard.is_empty() or Cues.cast_key_for(hit.result, guard) != "noble_spear_guard":
			household = false
	_check(arrivals.size() == 2 and household, "Both actually arriving guards select the household spear cast")
	if household and arrivals.size() == 2:
		for event: Dictionary in arrivals:
			var guard: Dictionary = Board.entity(hit.result, event.unit_id)
			var presentation: Dictionary = Cues.presentation_for(hit.result, guard)
			var actions: Dictionary = presentation.get("actions", {})
			var strike: Dictionary = actions.get("grunt_strike", {})
			_check(actions.get("move", {}).get("handler") == "move" \
				and actions.get("move", {}).get("clip") == "advance" \
				and strike.get("handler") == "attack" and strike.get("clip") == "close_strike" \
				and strike.get("impact_frame") == 10 and presentation.get("hit") == "hit" \
				and presentation.get("defeat") == "defeat",
				"Arriving guard maps movement, strike contact F10, hit and defeat")
			var actual: Dictionary = Catalog.profile(hit.result.catalog.defs, guard.character_id)
			var original: Dictionary = Catalog.profile(hit.result.catalog.defs, "grunt")
			for field in ["art_key", "art_variant", "cast_key", "cast_art_key", "cast_variant", "cast_team", "cast_presentation"]:
				actual.erase(field)
				original.erase(field)
			_check(actual == original, "Arriving household guard retains the grunt gameplay profile")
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
