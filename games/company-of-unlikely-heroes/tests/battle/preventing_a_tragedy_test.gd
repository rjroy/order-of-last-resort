extends SceneTree

# Run: godot --headless --path games/company-of-unlikely-heroes --script res://tests/battle/preventing_a_tragedy_test.gd
const Board = preload("res://rules/board.gd")
const Catalog = preload("res://content/catalog.gd")
const Rules = preload("res://rules/rules.gd")
const CastCues = preload("res://presentation/cast/cast_cues.gd")
const StockProps = preload("res://presentation/battle/stock_mission_props.gd")

const MISSION := "preventing_a_tragedy"
const PARTY := ["knight", "healer", "wizard"]
const PEOPLE := ["bomber", "noble", "guard"]
const EXIT := Vector2i(0, 2)

var rules := Rules.new()
var failures: Array[String] = []


func _initialize() -> void:
	var defs: Dictionary = Catalog.read_default()
	_check(defs.get("missions", {}).has(MISSION), "Preventing a Tragedy is registered")
	if defs.get("missions", {}).has(MISSION):
		var state := Rules.open_mission(defs, MISSION, PARTY)
		_check(not state.is_empty(), "The standalone confrontation opens")
		if not state.is_empty():
			_test_opening(state, defs)
			_test_wagon_cells(state)
			_test_intervene(state)
			_test_intervene_skips_bomber_turn(state)
			_test_exit(state)
			_test_survival(state)
			_test_no_deadline(state)
			_test_actor_priorities(state)
			_test_bomber_hero_avoidance(state)
			_test_bomber_avoids_early_trap(state)
	for failure in failures:
		push_error("FAIL: " + failure)
	if failures.is_empty():
		print("PASS: Preventing a Tragedy contracts")
	quit(0 if failures.is_empty() else 1)


func _test_opening(state: Dictionary, defs: Dictionary) -> void:
	var board: Dictionary = defs.boards[state.board_id]
	_check(int(board.width) == 7 and int(board.height) == 5, "The confrontation uses a 7 by 5 board")
	for id in PEOPLE + PARTY:
		_check(Board.alive(Board.entity(state, id)), id + " starts alive")
	if PEOPLE.any(func(id): return Board.entity(state, id).is_empty()):
		return
	for id in PEOPLE:
		var position: Vector2i = Board.entity(state, id).position
		_check(position.y in [0, 1] and position.x == (0 if id == "bomber" else 6),
			id + " starts on the specified side in row 1 or 2")
	for index in range(PARTY.size()):
		_check(Board.entity(state, PARTY[index]).position == Vector2i(3 + index, 4),
			PARTY[index] + " starts in deployment order at D5, E5, F5")
	_check(int(Board.entity(state, "noble").max_hp) == 4, "The Noble has 4 maximum HP")
	_check(CastCues.cast_key_for(state, Board.entity(state, "bomber")) == "bomber",
		"The Bomber uses the intended non-fallback cast")
	_check(CastCues.cast_key_for(state, Board.entity(state, "noble")) == "captain",
		"The Noble uses the distinct intended non-fallback cast")


func _test_wagon_cells(opening: Dictionary) -> void:
	var wagons := {
		"tragedy_wagon": Vector2i(4, 0),
		"tragedy_wagon_west": Vector2i(2, 2),
		"tragedy_wagon_east": Vector2i(6, 3),
	}
	var props: Array = StockProps.build(opening).props
	for id in wagons:
		var wagon := Board.entity(opening, id)
		var cell: Vector2i = wagons[id]
		_check(not wagon.is_empty() and wagon.position == cell, id + " occupies its authored cell")
		_check(not Board.can_enter(opening, cell), Board.coordinate(cell) + " is blocked")
		_check(Board.capable(opening, wagon, "blocks_movement")
			and not Board.capable(opening, wagon, "pushable")
			and not Board.capable(opening, wagon, "damageable"), id + " is an immovable, indestructible blocker")
		_check(props.any(func(prop): return prop.kind == "blocking_wagon" \
			and prop.cell == cell and prop.obstacle_id == id), id + " uses the centered blocking wagon art")
	_check(props.size() == 3, "Exactly three wagon props are shown")
	if props.size() == 3:
		_check(props.all(func(prop): return prop.texture == props[0].texture),
			"All three wagons reuse the same art")
	_check(Board.step_to(opening, Vector2i(3, 0),
		func(cell: Vector2i) -> bool: return cell == Vector2i(5, 0)) == Vector2i(3, 1),
		"A route from D1 to F1 goes around the E1 wagon")


# Controlled positions isolate outcome rules, not stock deployment or balance.
# Holding NPCs prevents unrelated attacks or movement from hiding each case.
func _controlled(opening: Dictionary, moving: Array = []) -> Dictionary:
	var state := opening.duplicate(true)
	var defs: Dictionary = opening.catalog.defs.duplicate(true)
	state.orders = {}
	for id in PEOPLE:
		if id not in moving:
			var unit := Board.entity(state, id)
			defs.characters[unit.character_id]["behavior"] = "hold"
	state.catalog = Catalog.FrozenCatalog.new(defs)
	# Keep these isolated rule cases independent of the authored puzzle layout.
	Board.entity(state, "tragedy_wagon").position = Vector2i(3, 0)
	Board.entity(state, "tragedy_wagon_west").position = Vector2i(0, 4)
	Board.entity(state, "tragedy_wagon_east").position = Vector2i(6, 4)
	Board.entity(state, "knight").position = Vector2i(2, 2)
	Board.entity(state, "healer").position = Vector2i(2, 4)
	Board.entity(state, "wizard").position = Vector2i(5, 4)
	Board.entity(state, "bomber").position = Vector2i(3, 2)
	Board.entity(state, "noble").position = Vector2i(5, 1)
	Board.entity(state, "guard").position = Vector2i(6, 0)
	return state


func _test_intervene(opening: Dictionary) -> void:
	var state := _controlled(opening)
	var option := _intervene(state, "knight")
	_check(not option.is_empty(), "A deployed hero is offered Intervene")
	if option.is_empty():
		return
	var ability: String = option.id
	_check(_has_target(state, "knight", ability, "bomber"), "Adjacent bomber is a legal target")
	_check(not _has_target(state, "knight", ability, "noble"), "Noble is not an Intervene target")
	_check(not _has_target(state, "knight", ability, "guard"), "Guard is not an Intervene target")
	for position in [Vector2i(1, 2), Vector2i(2, 1)]:
		var far := state.duplicate(true)
		Board.entity(far, "knight").position = position
		_check(not _has_target(far, "knight", ability, "bomber"), "Intervene requires cardinal adjacency")
	for hero in PARTY:
		var sample := _controlled(opening)
		if hero != "knight":
			Board.entity(sample, "knight").position = Vector2i(0, 3)
		Board.entity(sample, hero).position = Vector2i(2, 2)
		var hero_option := _intervene(sample, hero)
		_check(not hero_option.is_empty() and _has_target(sample, hero, hero_option.get("id", ""), "bomber"),
			hero + " can legally Intervene")
	state = rules.choose_manual(state, "knight", ability, "bomber")
	_check(state.overrides.size() == 1, "Intervene consumes the one direct command")
	var plan := _forecast(state, "Intervene")
	if not plan.is_empty():
		_check(plan.result.get("outcome") == "victory" and _everyone_alive(plan.result),
			"Intervene wins with everyone alive")
		_check(plan.events.any(func(event): return event.get("type") == "intervene"),
			"Forecast reports intervention")
		_commit_matches(state, plan, "Intervene")
	var with_fallen_summon := state.duplicate(true)
	with_fallen_summon.units.append({"id": "test_summon", "character_id": "skeleton",
		"position": Vector2i(0, 0), "hp": 0, "max_hp": 1, "statuses": {},
		"summoner_id": "knight", "summon_priority": 0})
	var summon_plan := _forecast(with_fallen_summon, "Fallen summon")
	if not summon_plan.is_empty():
		_check(summon_plan.result.get("outcome") == "victory",
			"A fallen transient summon is not a protected deployed hero")
		_commit_matches(with_fallen_summon, summon_plan, "Fallen summon")
	_test_intervene_then_fall(opening)


func _test_intervene_skips_bomber_turn(opening: Dictionary) -> void:
	var state := _controlled(opening, ["bomber"])
	Board.entity(state, "noble").position = Vector2i(4, 2)
	var control := _forecast(state, "Bomber strike control")
	if not control.is_empty():
		_check(_event_index(control.events, "damage", "bomber", "noble") >= 0,
			"Without Intervene the Bomber strikes the adjacent Noble")
		_commit_matches(state, control, "Bomber strike control")
	var option := _intervene(state, "knight")
	_check(not option.is_empty() and _has_target(state, "knight", option.get("id", ""), "bomber"),
		"Knight can Intervene before the Bomber's turn")
	if option.is_empty():
		return
	state = rules.choose_manual(state, "knight", option.id, "bomber")
	var plan := _forecast(state, "Intervene skips Bomber")
	if not plan.is_empty():
		_check(Board.entity(plan.result, "bomber").position == Vector2i(3, 2)
			and _event_index(plan.events, "damage", "bomber", "noble") < 0,
			"Intervene prevents the Bomber's action on its turn")
		_commit_matches(state, plan, "Intervene skips Bomber")
	var pursuit := _controlled(opening, ["bomber"])
	var pursuit_control := _forecast(pursuit, "Bomber pursuit control")
	if not pursuit_control.is_empty():
		_check(Board.entity(pursuit_control.result, "bomber").position != Vector2i(3, 2),
			"Without Intervene the Bomber moves toward the Noble")
		_commit_matches(pursuit, pursuit_control, "Bomber pursuit control")
	pursuit = rules.choose_manual(pursuit, "knight", option.id, "bomber")
	var stopped := _forecast(pursuit, "Intervene stops pursuit")
	if not stopped.is_empty():
		_check(Board.entity(stopped.result, "bomber").position == Vector2i(3, 2),
			"Intervene prevents the Bomber's movement on its turn")
		_commit_matches(pursuit, stopped, "Intervene stops pursuit")


func _test_intervene_then_fall(opening: Dictionary) -> void:
	# Real Wizard standing Blast acts after the Knight's intervention.
	var state := _controlled(opening)
	state.orders = {"wizard": "order_blast"}
	Board.entity(state, "wizard").position = Vector2i(4, 2)
	Board.entity(state, "bomber").hp = 1
	var option := _intervene(state, "knight")
	if option.is_empty():
		return
	state = rules.choose_manual(state, "knight", option.id, "bomber")
	var plan := _forecast(state, "Intervene then fall")
	if plan.is_empty():
		return
	var intervention := _event_index(plan.events, "intervene", "knight", "bomber")
	var damage := _event_index(plan.events, "damage", "wizard", "bomber")
	_check(intervention >= 0 and damage > intervention, "Wizard damages Bomber after intervention")
	_check(not Board.alive(Board.entity(plan.result, "bomber")) and plan.result.get("outcome") == "defeat",
		"A later fall defeats even after intervention")
	_commit_matches(state, plan, "Intervene then fall")


func _test_exit(opening: Dictionary) -> void:
	var state := _controlled(opening, ["noble"])
	Board.entity(state, "noble").position = Vector2i(1, 2)
	Board.entity(state, "knight").position = Vector2i(2, 4)
	var plan := _forecast(state, "Noble exit")
	if not plan.is_empty():
		_check(Board.entity(plan.result, "noble").position == EXIT
			and plan.result.get("outcome") == "victory" and _everyone_alive(plan.result),
			"Noble reaching A3 wins without intervention when everyone lives")
		_commit_matches(state, plan, "Noble exit")
	# Guard acts after the Noble. It can still kill the Bomber in the same round.
	var danger := _controlled(opening, ["noble", "guard"])
	Board.entity(danger, "noble").position = Vector2i(1, 2)
	Board.entity(danger, "knight").position = Vector2i(2, 4)
	Board.entity(danger, "bomber").position = Vector2i(5, 3)
	Board.entity(danger, "bomber").hp = 1
	Board.entity(danger, "guard").position = Vector2i(6, 3)
	var lost := _forecast(danger, "Exit then fall")
	if not lost.is_empty():
		_check(Board.entity(lost.result, "noble").position == EXIT,
			"Noble reaches A3 in the fatal round")
		_check(not Board.alive(Board.entity(lost.result, "bomber")) and lost.result.get("outcome") == "defeat",
			"A same-round fall defeats even when Noble reaches the exit")
		_commit_matches(danger, lost, "Exit then fall")


func _test_survival(opening: Dictionary) -> void:
	for victim in PEOPLE + PARTY:
		var state := _controlled(opening)
		Board.entity(state, victim).hp = 0
		var plan := _forecast(state, victim + " fallen")
		if not plan.is_empty():
			_check(plan.result.get("outcome") == "defeat", victim + " falling alone loses")
			_commit_matches(state, plan, victim + " fallen")


func _test_no_deadline(opening: Dictionary) -> void:
	var state := _controlled(opening)
	# A deliberately stalled late round isolates time from all other pressure.
	state.round = 100
	var plan := _forecast(state, "Late stalled round")
	if not plan.is_empty():
		_check(plan.result.get("outcome") == "ongoing" and _everyone_alive(plan.result),
			"No arbitrary deadline defeats a stalled living company")
		_commit_matches(state, plan, "Late stalled round")


func _test_actor_priorities(opening: Dictionary) -> void:
	for attacker in ["bomber", "guard"]:
		var target := "noble" if attacker == "bomber" else "bomber"
		var state := _controlled(opening, [attacker])
		Board.entity(state, attacker).position = Vector2i(3, 2)
		Board.entity(state, target).position = Vector2i(4, 2)
		Board.entity(state, "knight").position = Vector2i(3, 3)
		Board.entity(state, "healer").position = Vector2i(0, 3)
		Board.entity(state, "wizard").position = Vector2i(5, 4)
		var other := "guard" if attacker == "bomber" else "noble"
		Board.entity(state, other).position = Vector2i(6, 0)
		var plan := _forecast(state, attacker + " target")
		if not plan.is_empty():
			_check(_event_index(plan.events, "damage", attacker, target) >= 0,
				attacker + " attacks only its named target despite another adjacent victim")
			_check(_event_index(plan.events, "damage", attacker, "knight") < 0,
				attacker + " does not attack the adjacent hero")
			_commit_matches(state, plan, attacker + " target")
		var pursuit := state.duplicate(true)
		Board.entity(pursuit, target).position = Vector2i(5, 2)
		var chase := _forecast(pursuit, attacker + " pursuit")
		if not chase.is_empty():
			var next_position: Vector2i = Board.entity(chase.result, attacker).position
			_check(Board.distance(next_position, Vector2i(5, 2)) < 2
				and _event_index(chase.events, "damage", attacker, "knight") < 0,
				attacker + " pursues its named target rather than the closer hero")
			_commit_matches(pursuit, chase, attacker + " pursuit")
	var noble := _controlled(opening, ["noble"])
	Board.entity(noble, "noble").position = Vector2i(4, 2)
	Board.entity(noble, "knight").position = Vector2i(4, 3)
	Board.entity(noble, "bomber").position = Vector2i(6, 1)
	var plan := _forecast(noble, "Noble movement")
	if not plan.is_empty():
		var position: Vector2i = Board.entity(plan.result, "noble").position
		_check(Board.distance(position, EXIT) < 4,
			"Noble moves closer to A3")
		_check(not plan.events.any(func(event): return event.get("type") == "damage" and event.get("source_id") == "noble"),
			"Noble does not attack an adjacent hero")
		_commit_matches(noble, plan, "Noble movement")


func _test_bomber_hero_avoidance(opening: Dictionary) -> void:
	# Both routes reach striking range in two steps. The old right-first route
	# ends its first step beside the Knight; the downward route avoids him.
	var state := _controlled(opening, ["bomber"])
	Board.entity(state, "bomber").position = Vector2i(2, 2)
	Board.entity(state, "noble").position = Vector2i(4, 3)
	Board.entity(state, "knight").position = Vector2i(3, 1)
	Board.entity(state, "healer").position = Vector2i(0, 3)
	_check(Board.step_toward(state, Board.entity(state, "bomber"), Vector2i(4, 3), 1)
		== Vector2i(3, 2), "Unweighted pursuit chooses the exposed tie")
	var plan := _forecast(state, "Bomber safe route")
	if not plan.is_empty():
		_check(Board.entity(plan.result, "bomber").position == Vector2i(2, 3),
			"Bomber chooses the equally short route away from the hero")
		_commit_matches(state, plan, "Bomber safe route")

	# Both available first steps are adjacent to the Knight. Avoidance is a
	# cost, not a ban that strands the Bomber.
	var forced := _controlled(opening, ["bomber"])
	Board.entity(forced, "bomber").position = Vector2i(0, 0)
	Board.entity(forced, "noble").position = Vector2i(4, 1)
	Board.entity(forced, "knight").position = Vector2i(1, 1)
	var forced_plan := _forecast(forced, "Bomber exposed route")
	if not forced_plan.is_empty():
		var position: Vector2i = Board.entity(forced_plan.result, "bomber").position
		_check(position in [Vector2i(1, 0), Vector2i(0, 1)]
			and Board.distance(position, Vector2i(1, 1)) == 1,
			"Bomber still pursues when every first step is exposed")
		_commit_matches(forced, forced_plan, "Bomber exposed route")


func _test_bomber_avoids_early_trap(opening: Dictionary) -> void:
	# C1 and B2 begin equal-cost routes to the Noble. C1 has no safe
	# non-return exit because the wagon blocks D1; B2 can continue via A2.
	var state := _controlled(opening, ["bomber"])
	Board.entity(state, "bomber").position = Vector2i(1, 0)
	Board.entity(state, "knight").position = Vector2i(2, 2)
	Board.entity(state, "noble").position = Vector2i(6, 2)
	var plan := _forecast(state, "Bomber early route choice")
	if not plan.is_empty():
		_check(Board.entity(plan.result, "bomber").position == Vector2i(1, 1),
			"Bomber chooses B2 over C1 when B2 has a safe onward exit")
		_commit_matches(state, plan, "Bomber early route choice")


func _everyone_alive(state: Dictionary) -> bool:
	return (PEOPLE + PARTY).all(func(id): return Board.alive(Board.entity(state, id)))


func _has_target(state: Dictionary, hero: String, ability: String, target_id: String) -> bool:
	return rules.targets(state, hero, ability).any(func(target): return target.get("id") == target_id)


func _intervene(state: Dictionary, hero: String) -> Dictionary:
	for option in rules.options(state, hero):
		if str(option.get("label", "")).to_lower() == "intervene":
			return option
	return {}


func _event_index(events: Array, kind: String, source: String, target: String) -> int:
	for index in range(events.size()):
		var event: Dictionary = events[index]
		if event.get("type") == kind and event.get("target_id") == target \
				and event.get("source_id", event.get("unit_id")) == source:
			return index
	return -1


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
