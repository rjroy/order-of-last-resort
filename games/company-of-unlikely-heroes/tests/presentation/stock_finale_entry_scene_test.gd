extends SceneTree
## Run: godot --headless --path games/company-of-unlikely-heroes --script res://tests/presentation/stock_finale_entry_scene_test.gd
## Checks installed cue data and inspection, not rendered legibility.

const Board = preload("res://rules/board.gd")
const Objectives = preload("res://rules/frontier_objectives.gd")
const A1 := Vector2i(0, 0)
const A5 := Vector2i(0, 4)
const G1 := Vector2i(6, 0)
const G5 := Vector2i(6, 4)
const MISSIONS := ["hold_the_line", "unfortunate_ritual", "wrong_side_of_the_door",
	"company_rescue", "dont_wake_the_giant", "last_wagon", "bridge_is_out"]

var failures: Array[String] = []
var viewport: SubViewport
var scene: Node
var board: Control
var completed_fixtures := {}


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	viewport = SubViewport.new()
	viewport.size = Vector2i(1280, 820)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	for mission: String in MISSIONS:
		await _launch(mission)
		if board == null:
			continue
		var spec := _opening_spec(mission)
		_check(not spec.cells.is_empty(), mission + " has an authored opening entry")
		var kind := "saboteur" if mission == "bridge_is_out" else "scheduled"
		var rows := _cues()
		_check(rows.size() == spec.cells.size(), mission + " has exactly the opening entries")
		_expect(rows, spec.cells, kind, spec.round, null, mission)
		_inspection(rows, mission)
		if mission in ["wrong_side_of_the_door", "company_rescue"]:
			var markers: Dictionary = scene.get("_objective_markers")
			var exits := markers.keys().filter(func(cell): return markers[cell].get("kind") == "exit")
			_check(exits.size() == 1, mission + " has one native exit marker")
			if exits.size() == 1:
				_badge(exits[0], "E", mission + " native exit")
				board.cell_hovered.emit(exits[0])
				_check(str(markers[exits[0]].get("label", "")).to_lower() in \
					str(scene.get("_storybook_inspection")).to_lower(),
					mission + " native exit remains inspectable")
		if mission == "wrong_side_of_the_door":
			_check(scene.find_child("ObjectiveMarkers", true, false) == null,
				"Gate keeps its native art without an ObjectiveMarkers node")
	await _ferryman_badge_anchor()
	await _ritual_cycle()
	await _hold_waiting()
	await _hold_last_round()
	await _blocked_forecast()
	_check(completed_fixtures.get("ritual", false), "Ritual cycle fixture completed")
	_check(completed_fixtures.get("blocked", false), "Blocked forecast fixture completed")
	await _launch("goblin_mob")
	if board != null:
		_check(_cues().is_empty(), "Unrelated Goblin Mob has no finale entry cues")
	for failure in failures:
		printerr("FAIL: ", failure)
	if failures.is_empty():
		print("PASS: stock finale entry scene contracts")
	quit(0 if failures.is_empty() else 1)


func _opening_spec(mission: String) -> Dictionary:
	var state: Dictionary = scene.get("_state")
	if mission == "bridge_is_out":
		return {"cells": [state.objective.entry], "round": 0}
	if mission == "hold_the_line":
		var next_round := 0
		var cells: Array = []
		for reserve: Dictionary in state.objective.reserves:
			var due: int = reserve.reserve_round
			if due <= state.round:
				continue
			if next_round == 0 or due < next_round:
				next_round = due
				cells.clear()
			if due == next_round and reserve.position not in cells:
				cells.append(reserve.position)
		return {"cells": cells, "round": next_round}
	var wave := Objectives.next_reinforcement_wave(state)
	var cells: Array = []
	for cell: Vector2i in wave.get("cells", []):
		if cell not in cells:
			cells.append(cell)
	return {"cells": cells, "round": wave.get("round", 0)}


func _ferryman_badge_anchor() -> void:
	await _launch("company_rescue")
	if board == null or not board.has_method("tactical_badge_snapshot"):
		return
	var markers: Dictionary = scene.get("_objective_markers")
	var exits := markers.keys().filter(func(cell): return markers[cell].get("kind") == "exit")
	if exits.size() != 1:
		return
	var cell: Vector2i = exits[0]
	for dimensions: Vector2i in [Vector2i(1280, 820), Vector2i(960, 615)]:
		viewport.size = dimensions
		await process_frame
		var rows: Array = board.call("tactical_badge_snapshot")
		var matches: Array = rows.filter(func(row): return row.get("cell") == cell and row.get("glyph") == "E")
		if matches.size() != 1:
			continue
		var offset: Variant = matches[0].get("offset")
		_check(offset is Vector2, "Ferryman E exposes its actual draw anchor")
		if not offset is Vector2:
			continue
		var step: Vector2 = board.cell_center(Vector2i.ONE) - board.cell_center(Vector2i.ZERO)
		var tile_origin: Vector2 = board.cell_center(cell) - step * 0.5
		var badge_center: Vector2 = board.cell_center(cell) + step * offset
		var radius := clampf(step.y * 0.13, 5.0, 10.0) + 1.0
		# Lantern and its arrow occupy the left side of the tile in _draw_exit.
		# Native captures in visual-followup/run-093938 remain the visual evidence.
		var lantern := Rect2(tile_origin + step * Vector2(4.0 / 96.0, 10.0 / 80.0),
			step * Vector2(27.0 / 96.0, 46.0 / 80.0))
		_check(not lantern.grow(radius).has_point(badge_center),
			"Ferryman E clears the native lantern and arrow at %s" % dimensions)
	viewport.size = Vector2i(1280, 820)


func _launch(mission: String) -> void:
	if is_instance_valid(scene):
		scene.queue_free()
		await process_frame
	scene = load("res://main.tscn").instantiate()
	var args := PackedStringArray(["--mission=" + mission])
	if mission == "company_rescue":
		args.append("--party=knight,healer,wizard")
	scene.configure_launch(args)
	viewport.add_child(scene)
	await process_frame
	await process_frame
	board = scene.find_child("BridgeBoard", true, false) as Control
	_check(scene.current_screen() == "battle" and board != null, mission + " opens the live board")


func _cues() -> Array:
	# Property lookup remains safe before the implementation exists, so RED
	# reports missing contract assertions rather than aborting the test.
	var exists := board.get_property_list().any(func(p): return p.name == "_finale_entry_cues")
	_check(exists, "BridgeBoard exposes _finale_entry_cues")
	if not exists:
		return []
	var value: Variant = board.get("_finale_entry_cues")
	_check(value is Array, "_finale_entry_cues is an Array")
	return value if value is Array else []


func _expect(rows: Array, cells: Array, kind: String, round_number: int, blocked: Variant, context: String) -> void:
	for row in rows:
		_check(row is Dictionary, context + " cue is a dictionary")
	for cell: Vector2i in cells:
		var found := rows.filter(func(row): return row is Dictionary and row.get("cell") == cell \
			and row.get("kind") == kind)
		_check(found.size() == 1, "%s has one %s cue at %s" % [context, kind, cell])
		if found.size() != 1:
			continue
		var cue: Dictionary = found[0]
		_badge(cell, "E", context + " entry")
		_check(cue.get("round", 0) is int and cue.get("round", 0) == round_number,
			"%s %s has round %d" % [context, cell, round_number])
		_check(cue.get("blocked") is bool and (blocked == null or cue.get("blocked") == blocked),
			"%s %s has correct blocked status" % [context, cell])
		_check(cue.get("detail") is String and not str(cue.get("detail", "")).strip_edges().is_empty(),
			"%s %s has readable inspection detail" % [context, cell])


func _badge(cell: Vector2i, glyph: String, context: String) -> void:
	# Snapshot describes installed draw inputs, not just rule markers. A native
	# screenshot is still needed to verify legibility and placement.
	if not board.has_method("tactical_badge_snapshot"):
		_check(false, context + " exposes installed tactical badges")
		return
	var rows: Variant = board.call("tactical_badge_snapshot")
	_check(rows is Array, context + " badge snapshot is an Array")
	if rows is Array:
		var matching: Array = rows.filter(func(row): return row is Dictionary \
			and row.get("cell") == cell and row.get("glyph") == glyph)
		_check(matching.size() == 1, "%s has exactly one %s badge at %s" % [context, glyph, cell])


func _inspection(rows: Array, context: String) -> void:
	for cue in rows:
		if not cue is Dictionary or not cue.get("cell") is Vector2i:
			continue
		var detail := str(cue.get("detail", ""))
		if detail.is_empty():
			continue
		board.cell_hovered.emit(cue.cell)
		var inspection: String = scene.get("_storybook_inspection")
		_check(detail in inspection and detail in board.tooltip_text,
			"%s entry detail appears in inspection and tooltip at %s" % [context, cue.cell])


func _ritual_cycle() -> void:
	await _launch("unfortunate_ritual")
	if board == null:
		return
	var state: Dictionary = scene.get("_state")
	var first := Objectives.next_reinforcement_wave(state)
	_check(not first.is_empty() and first.get("cells", []).size() == 2,
		"Ritual has an authored opening pair")
	if first.is_empty() or first.get("cells", []).size() != 2:
		return
	state.round = first.round
	var second := Objectives.next_reinforcement_wave(state)
	_check(not second.is_empty() and second.get("cells", []).size() == 2
		and second.get("cells") != first.cells, "Ritual's next authored wave changes sides")
	if second.is_empty() or second.get("cells", []).size() != 2:
		return
	scene.call("_refresh")
	var rows := _cues()
	_check(rows.size() == 2, "Ritual shows only the next pair")
	_expect(rows, second.cells, "scheduled", second.round, false, "Ritual second wave")
	state.round = second.round
	var third := Objectives.next_reinforcement_wave(state)
	_check(not third.is_empty() and third.get("cells") == first.cells,
		"Ritual's third authored wave returns to its first side")
	if third.is_empty():
		return
	scene.call("_refresh")
	rows = _cues()
	_check(rows.size() == 2, "Ritual shows only the returning pair")
	_expect(rows, third.cells, "scheduled", third.round, false, "Ritual third wave")
	completed_fixtures["ritual"] = true


func _hold_waiting() -> void:
	await _launch("hold_the_line")
	if board == null:
		return
	var state: Dictionary = scene.get("_state")
	# Give this test its own reserve schedule, independent of stock tuning.
	var template: Dictionary = state.objective.reserves[0].duplicate(true)
	state.objective.turns = 9
	state.round = 3
	state.objective.reserves = [
		_reserve(template, "fixture_waiting", A1, 3),
		_reserve(template, "fixture_future_one", Vector2i(1, 0), 5),
		_reserve(template, "fixture_future_two", Vector2i(2, 0), 5),
		_reserve(template, "fixture_future_three", G5, 5),
		_reserve(template, "fixture_after_end", G1, 10),
	]
	scene.call("_refresh")
	var rows := _cues()
	_check(rows.size() == 4, "Hold shows one overdue reserve alongside all three R5 entries")
	_expect(rows, [A1], "waiting", 0, false, "Hold waiting")
	_expect(rows, [Vector2i(1, 0), Vector2i(2, 0), G5], "scheduled", 5, false, "Hold R5")
	var progress: String = Objectives.progress(state).text
	_check("Blocked: A1" in progress and "Next R5: B1, C1, G5" in progress,
		"Hold progress identifies waiting and upcoming reserves before the last round")
	state.objective.reserves = state.objective.reserves.filter(
		func(reserve): return reserve.id in ["fixture_waiting", "fixture_after_end"])
	scene.call("_refresh")
	rows = _cues()
	_check(rows.size() == 1, "Hold excludes reserves scheduled after the objective ends")
	_expect(rows, [A1], "waiting", 0, false, "Hold waiting without an eligible future wave")
	progress = Objectives.progress(state).text
	_check("Enemy reserves waiting for A1 to clear" in progress and "R10" not in progress,
		"Hold progress still identifies a valid waiting reserve without a future wave")


func _hold_last_round() -> void:
	await _launch("hold_the_line")
	if board == null:
		return
	var state: Dictionary = scene.get("_state")
	var template: Dictionary = state.objective.reserves[0].duplicate(true)
	state.objective.turns = 9
	state.round = state.objective.turns
	state.objective.reserves = [_reserve(template, "fixture_waiting", A1, 3)]
	Board.entity(state, "knight").position = A1
	_check(state.objective.reserves.size() == 1,
		"Hold fixture has one blocked overdue reserve on the last round")
	scene.call("_refresh")
	_check(_cues().is_empty(), "Hold has no entries after the last admission opportunity")
	var survived := "%d / %d rounds survived" % [state.round - 1, state.objective.turns]
	_check(Objectives.progress(state).text == survived,
		"Hold final-round progress shows only rounds survived, not expired reserves")


func _reserve(template: Dictionary, id: String, position: Vector2i, round_number: int) -> Dictionary:
	var reserve := template.duplicate(true)
	reserve.id = id
	reserve.position = position
	reserve.reserve_round = round_number
	return reserve


func _blocked_forecast() -> void:
	await _launch("wrong_side_of_the_door")
	if board == null:
		return
	var state: Dictionary = scene.get("_state")
	var wave := Objectives.next_reinforcement_wave(state)
	_check(not wave.is_empty() and wave.get("cells", []).size() == 2 and wave.get("round", 0) > 2,
		"Gate has two authored entries with time to compare future and imminent forecasts")
	if wave.is_empty() or wave.get("cells", []).size() != 2 or wave.get("round", 0) <= 2:
		return
	var blocked_cell: Vector2i = wave.cells[0]
	var clear_cell: Vector2i = wave.cells[1]
	var due: int = wave.round
	state.round = due - 1
	state.orders = {}
	Board.entity(state, "knight").position = blocked_cell
	var before: Dictionary = scene.battle_snapshot().duplicate(true)
	scene.call("_refresh")
	var plan: Dictionary = scene.get("_plan")
	var result: Dictionary = plan.get("result", {})
	var blocker := Board.entity(result, "knight") if not result.is_empty() else {}
	_check(plan.get("valid", false) and Board.alive(blocker) and blocker.position == blocked_cell
		and not plan.get("events", []).any(func(event): return event.get("type") == "reserve_arrival" \
			and event.get("position") == blocked_cell), "Forecast proves the occupied entry is skipped")
	_check(plan.get("events", []).any(func(event): return event.get("type") == "reserve_arrival" \
		and event.get("position") == clear_cell), "Forecast proves the other entry arrives")
	var rows := _cues()
	_expect(rows, [blocked_cell], "scheduled", due, true, "Forecast blocked")
	_expect(rows, [clear_cell], "scheduled", due, false, "Forecast clear")
	_check(scene.battle_snapshot() == before, "Forecast and cues do not commit the round")
	# Occupancy alone must not predict a skip for a wave beyond the next commit.
	state.round = due - 2
	scene.call("_refresh")
	_expect(_cues(), [blocked_cell], "scheduled", due, false, "Future occupied entry")
	completed_fixtures["blocked"] = true


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
