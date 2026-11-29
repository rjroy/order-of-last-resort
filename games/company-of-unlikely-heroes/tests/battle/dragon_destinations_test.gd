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
	_test_two_cell_stock_route()
	_test_two_cell_controlled()
	_test_two_cell_contacts()
	_test_two_cell_range_and_displacement()
	_test_two_cell_direct_contact_round()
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


func _test_two_cell_stock_route() -> void:
	var defs: Dictionary = Catalog.read_default()
	var state: Dictionary = Rules.open_mission(defs, "modest_retirement", PARTY)
	_check(not state.is_empty(), "Stock two-cell retirement opens")
	if state.is_empty():
		return
	var dragon := Board.entity(state, "retired_dragon")
	_check(dragon.position == Vector2i(1, 2) \
		and Board.occupied_cells(dragon).has(Vector2i(0, 2)) \
		and Board.occupied_cells(dragon).size() == 2,
		"Stock dragon starts with head B3 and rear A3 as one unit")
	for pair in [["knight", Vector2i(1, 1)], ["healer", Vector2i(2, 2)], ["wizard", Vector2i(1, 3)]]:
		_check(Board.entity(state, pair[0]).position == pair[1], "Stock deployment remains at %s" % pair[1])
	_check(Vector2i(2, 1) in state.objective.channels and Vector2i(2, 3) in state.objective.channels,
		"Stock channels remain C2 and C4")
	var invalid := defs.duplicate(true)
	invalid.encounters.dragon_retirement.party_slots[0] = [0, 2]
	_check(not Catalog.validate(invalid).is_empty(), "Deployment on the dragon's starting rear is rejected")
	# Clear the authored front cell and leave the company alive away from the
	# route. The stock route itself and both channels are unchanged.
	for unit: Dictionary in state.units:
		if unit.id in ["retirement_raider", "retirement_guard"]:
			unit.hp = 0
	Board.entity(state, "knight").position = Vector2i(0, 0)
	Board.entity(state, "healer").position = Vector2i(1, 0)
	Board.entity(state, "wizard").position = Vector2i(2, 0)
	state.orders = {}
	for head_x in range(2, 6):
		var prior := state
		state = _round(state)
		dragon = Board.entity(state, "retired_dragon")
		_check(dragon.position == Vector2i(head_x, 2) \
			and Board.occupied_cells(dragon).has(Vector2i(head_x - 1, 2)) \
			and Board.occupied_cells(dragon).size() == 2,
			"Stock escort advances head and rear together to %s" % Board.coordinate(Vector2i(head_x, 2)))
		_check(Board.can_enter(state, Vector2i(head_x - 2, 2)),
			"Escort vacates its old rear after advancing")
		if state == prior:
			break
	_check(state.outcome == "victory" and dragon.position == Vector2i(5, 2) \
		and Board.occupies_cell(dragon, Vector2i(4, 2)),
		"Stock roost wins with head F3 and rear E3")


func _two_cell_fixture(ranged := false, with_swap := false, direct_blast := false) -> Dictionary:
	var defs := _fixture_definitions()
	if direct_blast:
		defs.abilities.wizard_blast.targeting = {"kind": "automatic", "range": 4,
			"capabilities": ["damageable"], "direct": {"help": "Choose a target"}}
	if ranged:
		defs.abilities.enemy_harpoon.targeting = {
			"kind": "entity", "range": 3, "straight_line_clear": true}
	if with_swap:
		defs.abilities["fixture_swap"] = {"label": "Swap", "help": "Swap",
			"handler": "swap_furthest", "params": {},
			"targeting": {"kind": "automatic", "direct": {"help": "Choose"}}}
		defs.classes.knight.abilities.append("fixture_swap")
		defs.events["swap"] = {"text": "swap"}
	defs.boards.fixture.locations["roost"] = [5, 2]
	defs.boards.fixture["zones"] = {
		"route": [[2, 2], [3, 2], [4, 2], [5, 2]],
		"channels": [[2, 3], [2, 4]],
	}
	defs.tiles["void"] = {"label": "Open channel", "art_key": "open", "passable": false}
	for placement: Dictionary in defs.encounters.fixture.placements:
		if placement.id == "civilian":
			placement.at = [2, 2]
	defs.missions.fixture.objective = _objective({"handler": "dragon_escort", "subject": "civilian",
		"destination": "roost", "route": "route", "channels": "channels", "trigger": 1})
	var state := rules.new_game(defs, "fixture")
	_check(not state.is_empty(), "Controlled two-cell escort opens")
	if state.is_empty():
		return state
	var dragon := _unit("civilian", "ferryman", Vector2i(2, 2))
	dragon["footprint_offsets"] = [Vector2i.LEFT]
	state.units = [_unit("knight", "knight", Vector2i(0, 0)), dragon]
	state.party = ["knight"]
	state.orders = {}
	return state


func _test_two_cell_controlled() -> void:
	var state := _two_cell_fixture()
	if state.is_empty():
		return
	var dragon := Board.entity(state, "civilian")
	for cell in [Vector2i(2, 2), Vector2i(1, 2)]:
		_check(not Board.can_enter(state, cell) and not Board.is_vacant(state, cell),
			"Both dragon cells block movement and placement at %s" % cell)
	_check(Movement.blocks_forced(state, dragon, []), "Two-cell subject retains forced-displacement immunity")
	var forward_blocked := state.duplicate(true)
	forward_blocked.units.append(_unit("blocker", "knight", Vector2i(3, 2)))
	var stalled := _round(forward_blocked)
	_check(Board.entity(stalled, "civilian").position == Vector2i(2, 2),
		"A living blocker at the leading cell stalls the whole footprint")
	var blocked_roost := state.duplicate(true)
	Board.entity(blocked_roost, "civilian").position = Vector2i(4, 2)
	blocked_roost.objective.route_index = 2
	blocked_roost.units.append(_unit("blocker", "knight", Vector2i(5, 2)))
	var not_roosted := _round(blocked_roost)
	_check(not_roosted.outcome == "ongoing" and Board.entity(not_roosted, "civilian").position == Vector2i(4, 2),
		"Blocked final leading cell cannot produce a roost victory")
	var rear_threat := state.duplicate(true)
	rear_threat.units.append(_unit("enemy", "harpooner", Vector2i(1, 1)))
	stalled = _round(rear_threat)
	_check(Board.entity(stalled, "civilian").position == Vector2i(2, 2),
		"An enemy adjacent only to the rear stalls the dragon")
	var advanced := _round(state)
	dragon = Board.entity(advanced, "civilian")
	_check(dragon.position == Vector2i(3, 2) and Board.occupies_cell(dragon, Vector2i(2, 2)) \
		and Board.can_enter(advanced, Vector2i(1, 2)),
		"Next rear may overlap the dragon's own old head; old rear opens")
	# A controlled terrain mutation probes the next rear, not an impossible
	# external blocker on the dragon's currently occupied head.
	var bad_rear := state.duplicate(true)
	Board.set_tile(bad_rear, Vector2i(2, 2), "void")
	stalled = _round(bad_rear)
	_check(Board.entity(stalled, "civilian").position == Vector2i(2, 2),
		"An impassable next rear prevents advancing even when the leading cell is clear")


func _test_two_cell_contacts() -> void:
	for sample in [[Vector2i(0, 2), Vector2i(1, 2)], [Vector2i(3, 2), Vector2i(2, 2)]]:
		var state := _two_cell_fixture()
		if state.is_empty():
			return
		var attacker := _unit("enemy", "harpooner", sample[0])
		state.units.append(attacker)
		var choices: Array = rules.targets(state, "enemy", "enemy_attack")
		var targets := choices.filter(func(choice): return choice.get("id") == "civilian")
		_check(targets.size() == 1 and targets[0].get("position") == sample[1],
			"Adjacent attack offers one dragon target at the nearest contact %s" % sample[1])
		var before := state.duplicate(true)
		var plan: Dictionary = rules.preview(state, "enemy", "enemy_attack", "civilian")
		_check(plan.get("valid", false) and state == before,
			"Attack from %s previews without mutating the board" % sample[0])
		if not plan.get("valid", false):
			continue
		var result: Dictionary = rules.apply_plan(state, plan)
		var hits: Array = plan.events.filter(func(event): return event.get("type") == "damage" \
			and event.get("source_id") == "enemy" and event.get("target_id") == "civilian")
		_check(result == plan.result and hits.size() == 1 \
			and hits[0].get("impact_position") == sample[1] \
			and Board.entity(result, "civilian").hp == Board.entity(state, "civilian").hp - 2,
			"One shared HP hit at %s commits the forecast with the correct impact cell" % sample[1])


func _test_two_cell_range_and_displacement() -> void:
	var state := _two_cell_fixture(true)
	if state.is_empty():
		return
	var attacker := _unit("enemy", "harpooner", Vector2i(1, 0))
	state.units.append(attacker)
	var obstacle := {"id": "lane_blocker", "object_id": "crate", "position": Vector2i(1, 1),
		"hp": 10, "max_hp": 10, "statuses": {}}
	state.obstacles.append(obstacle)
	_check(not rules.targets(state, "enemy", "enemy_harpoon").any(
		func(choice): return choice.get("id") == "civilian"),
		"Blocked line to the rear does not target the off-line head")
	obstacle.position = Vector2i(0, 1)
	var choices: Array = rules.targets(state, "enemy", "enemy_harpoon").filter(
		func(choice): return choice.get("id") == "civilian")
	_check(choices.size() == 1 and choices[0].get("position") == Vector2i(1, 2),
		"Clear ranged line can target the rear while the head is off-line")
	var distant := state.duplicate(true)
	Board.entity(distant, "enemy").position = Vector2i(1, 6)
	_check(not rules.targets(distant, "enemy", "enemy_harpoon").any(
		func(choice): return choice.get("id") == "civilian"), "Neither half is targetable beyond range")

	for spec in [["knight", "knight_push"], ["wizard", "wizard_pull"]]:
		var attempt := _two_cell_fixture()
		if attempt.is_empty():
			return
		if spec[0] == "knight":
			Board.entity(attempt, "knight").position = Vector2i(3, 2)
		else:
			attempt.units.append(_unit("wizard", "wizard", Vector2i(3, 2)))
		var preview: Dictionary = rules.preview(attempt, spec[0], spec[1], "civilian")
		_check(preview.get("valid", false), "%s can attempt to displace the dragon" % spec[1])
		if preview.get("valid", false):
			var committed: Dictionary = rules.apply_plan(attempt, preview)
			_check(committed == preview.result and Board.entity(committed, "civilian").position == Vector2i(2, 2) \
				and Board.occupies_cell(Board.entity(committed, "civilian"), Vector2i(1, 2)),
				"%s cannot displace either dragon cell in forecast or commit" % spec[1])
			if spec[1] == "knight_push":
				_check(Board.entity(committed, "civilian").hp == Board.entity(attempt, "civilian").hp \
					and not preview.events.any(func(event): return event.get("type") == "damage" \
						and event.get("target_id") == "civilian"),
					"Push into the dragon's own rear does not cause collision damage")
	# Preserve ordinary collision damage when a real, different object blocks
	# a one-cell target. The dragon is elsewhere and is not the blocker.
	var collision := _two_cell_fixture()
	if collision.is_empty():
		return
	Board.entity(collision, "civilian").position = Vector2i(6, 6)
	Board.entity(collision, "knight").position = Vector2i(3, 2)
	collision.units.append(_unit("enemy", "harpooner", Vector2i(2, 2)))
	collision.obstacles.append({"id": "wall", "object_id": "crate", "position": Vector2i(1, 2),
		"hp": 10, "max_hp": 10, "statuses": {}})
	var blocked_push: Dictionary = rules.preview(collision, "knight", "knight_push", "enemy")
	_check(blocked_push.get("valid", false), "Push against a real external blocker forecasts")
	if blocked_push.get("valid", false):
		var result: Dictionary = rules.apply_plan(collision, blocked_push)
		var hits: Array = blocked_push.events.filter(func(event): return event.get("type") == "damage" \
			and event.get("target_id") == "enemy" and event.get("source_id") == "knight")
		_check(result == blocked_push.result and hits.size() == 1 and int(hits[0].get("amount", 0)) == 2 \
			and Board.entity(result, "enemy").hp == Board.entity(collision, "enemy").hp - 2,
			"A real external blocker still causes one ordinary collision hit")
	var swap := _two_cell_fixture(false, true)
	if swap.is_empty():
		return
	Board.entity(swap, "knight").position = Vector2i(3, 2)
	var swapped: Dictionary = rules.preview(swap, "knight", "fixture_swap", "civilian", true)
	if swapped.get("valid", false):
		var committed: Dictionary = rules.apply_plan(swap, swapped)
		_check(committed == swapped.result and Board.entity(committed, "civilian").position == Vector2i(2, 2) \
			and Board.occupies_cell(Board.entity(committed, "civilian"), Vector2i(1, 2)),
			"An attempted swap cannot displace either dragon cell")
	else:
		_check(not rules.targets(swap, "knight", "fixture_swap").any(
			func(choice): return choice.get("id") == "civilian"),
			"A dragon that cannot be swapped is not offered as a swap target")


func _test_two_cell_direct_contact_round() -> void:
	var state := _two_cell_fixture(false, false, true)
	if state.is_empty():
		return
	state.units.append(_unit("wizard", "wizard", Vector2i(4, 2)))
	state.party.append("wizard")
	var rear := Vector2i(1, 2)
	var choices: Array = rules.targets(state, "wizard", "wizard_blast")
	var target := choices.filter(func(choice): return choice.get("id") == "civilian")
	_check(target.size() == 1 and Vector2i(2, 2) in target[0].get("target_cells", []) \
		and rear in target[0].get("target_cells", []),
		"Direct Blast offers both head and farther rear as legal contacts")
	var staged: Dictionary = rules.choose_manual(state, "wizard", "wizard_blast", "civilian", rear)
	_check(staged.overrides.get("wizard", {}).get("target_cell") == rear,
		"Direct Blast stages the farther rear, not the nearer head")
	var plan: Dictionary = rules.preview_round(staged)
	_check(plan.get("valid", false), "Farther-contact round forecasts")
	if not plan.get("valid", false):
		return
	var hits: Array = plan.events.filter(func(event): return event.get("type") == "damage" \
		and event.get("source_id") == "wizard" and event.get("target_id") == "civilian")
	var committed: Dictionary = rules.commit_round(staged, plan)
	var comparable := committed.duplicate(true)
	comparable.erase("_terminal_commit")
	_check(comparable == plan.result and hits.size() == 1 and hits[0].get("impact_position") == rear \
		and Board.entity(committed, "civilian").hp == Board.entity(staged, "civilian").hp - 4,
		"Forecast and commit hit the selected farther rear exactly once")
	# The escort moves only at round end, after the wizard acts. Model an
	# already-staged contact becoming stale before revalidation, rather than
	# inventing an earlier dragon turn or a new gameplay hook.
	var stale := staged.duplicate(true)
	Board.entity(stale, "civilian").position = Vector2i(3, 2)
	var rejected: Dictionary = rules.preview_round(stale)
	_check(rejected.get("valid", false), "Stale-contact round forecasts")
	if not rejected.get("valid", false):
		return
	var stale_hits: Array = rejected.events.filter(func(event): return event.get("type") == "damage" \
		and event.get("source_id") == "wizard" and event.get("target_id") == "civilian")
	var stale_commit: Dictionary = rules.commit_round(stale, rejected)
	var stale_comparable := stale_commit.duplicate(true)
	stale_comparable.erase("_terminal_commit")
	_check(stale_comparable == rejected.result and stale_hits.is_empty() \
		and Board.entity(stale_commit, "civilian").hp == Board.entity(stale, "civilian").hp,
		"Stale selected rear is rejected, not silently switched to a remaining legal half")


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
