extends SceneTree
## Stock story openings and committed reinforcement presentation.
## godot --headless --path games/company-of-unlikely-heroes --script res://tests/presentation/dragon_story_cast_test.gd

const Catalog = preload("res://content/catalog.gd")
const Rules = preload("res://rules/rules.gd")
const Objectives = preload("res://rules/frontier_objectives.gd")
const Cues = preload("res://presentation/cast/cast_cues.gd")
const Sprites = preload("res://presentation/cast/cast_sprites.gd")
const Playback = preload("res://presentation/cast/cast_playback.gd")
const Board = preload("res://rules/board.gd")

const OPENINGS := {
	"unreasonable_eviction": {"slayer_north": "dragon_slayer", "slayer_south": "dragon_slayer",
		"slayer_guard": "goblin"},
	"modest_retirement": {"retired_dragon": "dragon_retiree",
		"retirement_raider": "dragon_valley_raider", "retirement_guard": "goblin"},
	"empty_mountain": {"vent_guard": "mountain_vent_creature",
		"vent_north": "mountain_vent_creature", "vent_south": "mountain_vent_creature"},
	"one_last_flight": {"flight_north": "mountain_vent_creature",
		"flight_south": "mountain_vent_creature"},
}

var failures: Array[String] = []
var defs: Dictionary
var art


func _initialize() -> void:
	defs = Catalog.read_default()
	art = Sprites.new()
	art.load_manifest()
	for mission in OPENINGS:
		_opening(mission)
	_opening_round()
	_wave("empty_mountain", 3, ["vent_guard_wave_3"])
	_wave("one_last_flight", 3, ["flight_north_wave_3", "flight_south_wave_3"])
	_wave("one_last_flight", 5, ["flight_north_wave_5", "flight_south_wave_5"])
	_pack_damage()
	_roost()
	_descent()
	for failure in failures:
		push_error("FAIL: " + failure)
	if failures.is_empty():
		print("PASS: dragon story cast openings and wave emergence")
	quit(0 if failures.is_empty() else 1)


func _opening(mission: String) -> void:
	var state: Dictionary = Rules.open_mission(defs, mission, ["knight", "healer", "wizard"])
	_check(not state.is_empty(), mission + " opens")
	if state.is_empty():
		return
	if mission == "empty_mountain":
		var enemies: Array = state.units.filter(func(unit): return Board.alive(unit) \
			and Board.team(state, unit) == "enemies")
		_check(enemies.size() == OPENINGS[mission].size(), mission + " starts with exactly three enemies")
	for id in OPENINGS[mission]:
		var expected: String = OPENINGS[mission][id]
		var units: Array = state.units.filter(func(unit): return unit.id == id)
		_check(units.size() == 1, "%s contains %s" % [mission, id])
		if units.size() != 1:
			continue
		var unit: Dictionary = units[0]
		_check(unit.character_id == expected, "%s / %s retains expected character %s" % [mission, id, expected])
		_check(Cues.cast_key_for(state, unit) == expected,
			"%s / %s uses cast %s" % [mission, id, expected])
		_check(art.clip_for(expected, "ready") != null, "%s ready atlas is installed" % expected)


func _opening_round() -> void:
	var before: Dictionary = Rules.open_mission(defs, "unreasonable_eviction", ["knight", "healer", "wizard"])
	if before.is_empty():
		return
	var plan: Dictionary = Rules.new().preview_round(before)
	_check(plan.get("valid", false), "Eviction opening round resolves")
	if not plan.get("valid", false):
		return
	var cues: Array = Cues.build(before, plan.result, plan.events)
	var playback = Playback.new()
	playback.enqueue(cues, art)
	var moves := 0
	for event: Dictionary in plan.events:
		var action: Dictionary = event.get("resolved_action", {})
		var owner: String = action.get("unit_id", "")
		if owner not in ["slayer_north", "slayer_south"] or action.get("ability_id") != "slayer_move":
			continue
		if not plan.events.any(func(step): return step.get("type") == "move" and step.get("unit_id") == owner):
			continue
		moves += 1
		_check(cues.any(func(cue): return cue.get("unit_id") == owner and cue.get("cast_key") == "dragon_slayer" \
			and cue.get("clip") == "move" and cue.get("performance", {}).get("source_ability_id") == "slayer_move" \
			and cue.get("performance", {}).get("source_handler") == "move"),
			"Committed Slayer move belongs to the actual actor and slayer_move handler")
		_check(playback.snapshot().any(func(cue): return cue.get("unit_id") == owner \
			and cue.get("clip") == "move"), "Committed Slayer move enters playback")
	_check(moves > 0, "Eviction stock opening actually contains a Slayer move")


func _wave(mission: String, round_number: int, expected_ids: Array) -> void:
	var before: Dictionary = Rules.open_mission(defs, mission, ["knight", "healer", "wizard"])
	if before.is_empty():
		return
	before.round = round_number
	var after: Dictionary = before.duplicate(true)
	var events: Array = []
	Objectives.prepare_next_round(after, events)
	var cues: Array = Cues.build(before, after, events)
	var playback = Playback.new()
	playback.enqueue(cues, art)
	for id in expected_ids:
		var arrivals := events.filter(func(event): return event.get("type") == "reserve_arrival" \
			and event.get("unit_id") == id)
		_check(arrivals.size() == 1, "%s round %d actually admits %s" % [mission, round_number, id])
		var units: Array = after.units.filter(func(unit): return unit.id == id)
		_check(units.size() == 1 and units[0].character_id == "mountain_vent_creature",
			"%s wave %s uses the vent creature identity" % [mission, id])
		var matching := cues.filter(func(cue): return cue.get("unit_id") == id \
			and cue.get("cast_key") == "mountain_vent_creature" and cue.get("clip") == "emergence")
		_check(matching.size() == 1, "%s actual arrival %s creates one emergence cue" % [mission, id])
		_check(playback.snapshot().any(func(cue): return cue.get("unit_id") == id \
			and cue.get("clip") == "emergence"), "%s emergence enters playback" % id)
	var blocked: Dictionary = before.duplicate(true)
	var cell: Vector2i = events[0].position if not events.is_empty() else Vector2i(-1, -1)
	if cell != Vector2i(-1, -1):
		blocked.units.append({"id": "test_blocker", "character_id": "knight", "position": cell,
			"hp": 1, "max_hp": 1, "statuses": {}})
		var blocked_after := blocked.duplicate(true)
		var blocked_events: Array = []
		Objectives.prepare_next_round(blocked_after, blocked_events)
		var blocked_cues: Array = Cues.build(blocked, blocked_after, blocked_events)
		_check(not blocked_events.any(func(event): return event.get("unit_id") == expected_ids[0]),
			"Blocked entry skips its scheduled wave")
		_check(not blocked_cues.any(func(cue): return cue.get("unit_id") == expected_ids[0]),
			"Blocked entry has no emergence cue")


func _pack_damage() -> void:
	var base_damage := -1
	for spec in [["goblin_mob", "goblin"], ["one_last_flight", "mountain_vent_creature"]]:
		var state: Dictionary = Rules.open_mission(defs, spec[0], ["knight", "healer", "wizard"])
		if state.is_empty():
			_check(false, "%s pack fixture opens" % spec[0])
			continue
		var pack: Array = state.units.filter(func(unit): return unit.character_id == spec[1])
		if pack.size() < 2:
			_check(false, "%s has two pack members" % spec[0])
			continue
		for unit: Dictionary in state.units:
			if unit.id != "healer":
				unit.hp = 0
		var attacker: Dictionary = pack[0]
		var helper: Dictionary = pack[1]
		attacker.hp = attacker.max_hp
		attacker.position = Vector2i(2, 2)
		helper.position = Vector2i(4, 2)
		_entity(state, "healer").position = Vector2i(3, 2)
		var lone := _jab_damage(state, attacker.id)
		helper.hp = helper.max_hp
		var crowded := _jab_damage(state, attacker.id)
		var bonus: int = defs.abilities.goblin_jab.params.surround_bonus.damage
		_check(bonus > 0 and crowded == lone + bonus, "%s living adjacent ally grants Jab bonus" % spec[1])
		helper.position = Vector2i(5, 2)
		_check(_jab_damage(state, attacker.id) == lone, "%s distant ally grants no Jab bonus" % spec[1])
		helper.position = Vector2i(4, 2)
		helper.hp = 0
		_check(_jab_damage(state, attacker.id) == lone, "%s defeated ally grants no Jab bonus" % spec[1])
		if base_damage < 0:
			base_damage = lone
		else:
			_check(lone == base_damage, "Vent and stock Goblin Jab retain the same base damage")


func _jab_damage(state: Dictionary, actor: String) -> int:
	var rules := Rules.new()
	var before := state.duplicate(true)
	var plan: Dictionary = rules.preview(state, actor, "goblin_jab", "healer")
	_check(plan.get("valid", false) and state == before, "Jab previews without mutating the controlled board")
	if not plan.get("valid", false):
		return -10000
	_check(rules.apply_plan(state, plan) == plan.result, "Jab commits its forecast")
	for event: Dictionary in plan.events:
		if event.get("type") == "damage" and event.get("source_id") == actor and event.get("target_id") == "healer":
			return int(event.amount)
	_check(false, "Jab produces damage from its actor to the target")
	return -10000


func _roost() -> void:
	var state: Dictionary = Rules.open_mission(defs, "modest_retirement", ["knight", "healer", "wizard"])
	if state.is_empty():
		_check(false, "Retirement opens for final escort step")
		return
	for unit: Dictionary in state.units:
		if unit.character_id in ["dragon_valley_raider", "goblin"]:
			unit.hp = 0
	_entity(state, "retired_dragon").position = Vector2i(4, 2)
	state.objective.route_index = state.objective.route.find(Vector2i(4, 2))
	state.objective.channels_triggered = true
	state.objective.pending_channels = []
	_entity(state, "knight").position = Vector2i(0, 0)
	_entity(state, "healer").position = Vector2i(0, 1)
	_entity(state, "wizard").position = Vector2i(0, 3)
	state.orders = {}
	var rules := Rules.new()
	var plan: Dictionary = rules.preview_round(state)
	if not plan.get("valid", false):
		_check(false, "Final escort step forecasts")
		return
	var committed: Dictionary = rules.commit_round(state, plan)
	_check(rules.is_committed_terminal(committed) and committed.outcome == "victory",
		"Final escort step commits a real victory")
	_check(plan.events.any(func(event): return event.get("type") == "move" \
		and event.get("unit_id") == "retired_dragon" and event.get("position") == Vector2i(5, 2)),
		"Dragon actually moves to the roost before victory")
	var cues: Array = Cues.build(state, committed, plan.events, true)
	var moves := cues.filter(func(cue): return cue.get("unit_id") == "retired_dragon" \
		and cue.get("ordinary_role") == "dragon_advance")
	var roosts := cues.filter(func(cue): return cue.get("unit_id") == "retired_dragon" \
		and cue.get("ordinary_role") == "dragon_roost" and cue.get("clip") == "roost")
	_check(moves.size() == 1 and roosts.size() == 1 and cues.find(moves[0]) < cues.find(roosts[0]),
		"Final real movement precedes the dragon's roost cue")
	if moves.size() == 1:
		_check(moves[0].get("source_cell") == Vector2i(4, 2) \
			and moves[0].get("actor_cell") == Vector2i(5, 2),
			"Final escort playback follows the head from E3 to F3")
	var playback = Playback.new()
	playback.enqueue(cues, art)
	var entries: Array = playback.get("_entries")
	var move_entries := entries.filter(func(entry): return entry.cue.get("ordinary_role") == "dragon_advance")
	var roost_entries := entries.filter(func(entry): return entry.cue.get("ordinary_role") == "dragon_roost")
	if move_entries.size() == 1 and roost_entries.size() == 1:
		_check(-roost_entries[0].elapsed_ms >= -move_entries[0].elapsed_ms + move_entries[0].impact_ms,
			"Roost playback waits for the final step's landing")
	else:
		_check(false, "Final step and roost both enter playback")
	var dragon := _entity(committed, "retired_dragon")
	_check(Cues.held_clip_for(committed, dragon, Cues.presentation_for(committed, dragon)) == "roost",
		"Living dragon holds roost after victory playback")


func _descent() -> void:
	var state: Dictionary = Rules.open_mission(defs, "one_last_flight", ["knight", "healer", "wizard"])
	if state.is_empty():
		_check(false, "Finale opens for terminal presentation")
		return
	for unit: Dictionary in state.units:
		if unit.character_id == "mountain_vent_creature":
			unit.hp = 0
	_entity(state, "knight").position = Vector2i(2, 1)
	_entity(state, "healer").position = Vector2i(3, 2)
	_entity(state, "wizard").position = Vector2i(2, 3)
	state.orders = {}
	state.objective.held_turns = state.objective.required_turns - 1
	var rules := Rules.new()
	var plan: Dictionary = rules.preview_round(state)
	if not plan.get("valid", false):
		_check(false, "Final plate hold forecasts")
		return
	var committed: Dictionary = rules.commit_round(state, plan)
	_check(rules.is_committed_terminal(committed) and committed.outcome == "victory" \
		and plan.events.back().get("type") == "victory", "Final plate hold commits actual terminal victory")
	var cues: Array = Cues.build(state, committed, plan.events, true)
	var descent := cues.filter(func(cue): return cue.get("ordinary_role") == "dragon_descent")
	_check(descent.size() == 1 and descent[0].get("unit_id") == "@last_flight_descent" \
		and descent[0].get("clip") == "descent" and descent[0].get("after_round", false),
		"Victory produces one presentation-only descent after the round")
	if descent.size() == 1:
		_check_descent_landing(committed, descent[0], "Clear finale")
		_check(descent[0].get("actor_cell") == Vector2i(5, 2),
			"Clear finale prefers F3, separated from the D3 holder")
	# Exercise only presentation selection against the same terminal victory:
	# relocate an existing creature in a copy of its final snapshot, without
	# inventing another event, combat actor, or gameplay journey.
	var blocked_final := committed.duplicate(true)
	var blocker := _entity(blocked_final, "flight_north")
	blocker.hp = blocker.max_hp
	blocker.position = Vector2i(5, 2)
	var alternate := Cues.build(state, blocked_final, plan.events, true).filter(
		func(cue): return cue.get("ordinary_role") == "dragon_descent")
	_check(alternate.size() == 1, "Occupied F3 still permits one presentation-only descent")
	if alternate.size() == 1:
		_check_descent_landing(blocked_final, alternate[0], "Occupied F3 fallback")
		_check(alternate[0].get("actor_cell") != Vector2i(5, 2),
			"Occupied F3 selects another landing")
	_check(not committed.units.any(func(unit): return unit.character_id == "dragon_retiree" \
		or unit.id == "@last_flight_descent"), "Descent does not add a combat unit")
	var playback = Playback.new()
	playback.enqueue(cues, art)
	var entries: Array = playback.get("_entries")
	var descent_entries := entries.filter(func(entry): return entry.cue.get("ordinary_role") == "dragon_descent")
	if descent_entries.size() == 1:
		var entry = descent_entries[0]
		_check(entry.clip != null and not entry.clip.loop and 56 in entry.clip.source_frames \
			and is_equal_approx(entry.impact_ms, entry.clip.time_at_source_frame(56)),
			"Descent playback uses the authored touchdown frame")
	else:
		_check(false, "Victory descent enters playback")
	var interrupted := state.duplicate(true)
	_entity(interrupted, "wizard").position = Vector2i(0, 4)
	var not_won: Dictionary = rules.preview_round(interrupted)
	_check(not_won.get("valid", false) and not_won.result.outcome == "ongoing",
		"Vacant plate does not win")
	if not_won.get("valid", false):
		_check(not Cues.build(interrupted, not_won.result, not_won.events, true).any(
			func(cue): return cue.get("ordinary_role") == "dragon_descent"),
			"No descent plays on an incomplete plate hold")
	var defeated := state.duplicate(true)
	for id in defeated.party:
		_entity(defeated, id).hp = 0
	var loss: Dictionary = rules.preview_round(defeated)
	if loss.get("valid", false):
		_check(loss.result.outcome == "defeat" and not Cues.build(defeated, loss.result, loss.events, true).any(
			func(cue): return cue.get("ordinary_role") == "dragon_descent"),
			"Party defeat never plays descent")
	else:
		_check(false, "Party defeat forecasts")


func _check_descent_landing(state: Dictionary, cue: Dictionary, label: String) -> void:
	var cell: Variant = cue.get("actor_cell")
	_check(cell is Vector2i and cue.get("source_cell") == cell,
		"%s descent uses one valid fixed presentation anchor" % label)
	if not cell is Vector2i:
		return
	_check(cell.x >= 0 and cell.x < state.width and cell.y >= 0 and cell.y < state.height,
		"%s descent anchor is on the board" % label)
	_check(cell not in state.objective.circles, "%s descent stays off all required plates" % label)
	_check(not state.units.any(func(unit): return Board.alive(unit) and Board.occupies_cell(unit, cell)),
		"%s descent does not land on a living unit" % label)


func _entity(state: Dictionary, id: String) -> Dictionary:
	for unit: Dictionary in state.units:
		if unit.id == id:
			return unit
	_check(false, "Missing unit " + id)
	return {}


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
