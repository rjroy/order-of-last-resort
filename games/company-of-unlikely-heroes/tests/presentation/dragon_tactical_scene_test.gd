extends SceneTree
## Run from the repository root:
## godot --headless --path games/company-of-unlikely-heroes --script res://tests/presentation/dragon_tactical_scene_test.gd
##
## This checks the live board's selected presentation, not rendered appearance.
## A separate graphical review must check shape, layering and legibility.

const Board = preload("res://rules/board.gd")
const Objectives = preload("res://rules/frontier_objectives.gd")

const SPECS := {
	"unreasonable_eviction": {"entry": "siege_pennant", "cells": [Vector2i(6, 0), Vector2i(6, 4)]},
	"modest_retirement": {"entry": "orchard_stile", "cells": [Vector2i(6, 0)]},
	"empty_mountain": {"entry": "ash_fissure", "cells": [Vector2i(6, 0)]},
	"one_last_flight": {"entry": "steam_vent", "cells": [
		Vector2i(0, 0), Vector2i(0, 4), Vector2i(6, 0), Vector2i(6, 4)]},
}

var failures: Array[String] = []
var viewport: SubViewport
var scene: Node
var board: Control


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	viewport = SubViewport.new()
	viewport.size = Vector2i(1280, 820)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	for mission: String in SPECS:
		await _launch(mission)
		if board == null:
			continue
		var view := _snapshot()
		_entries(mission, view)
		match mission:
			"unreasonable_eviction":
				_eviction(view)
			"modest_retirement":
				_retirement(view)
			"empty_mountain":
				_prop(view, "bell", [Vector2i(5, 2)], "intact")
				_suppressed(view, [Vector2i(5, 2)])
			"one_last_flight":
				_flight(view)
		await _schedule(mission)
	await _incompatible_eviction_inspection()
	await _launch("wrong_side_of_the_door")
	var stock := _snapshot()
	_check(stock.get("props", []).is_empty() and stock.get("entries", []).is_empty()
		and stock.get("badges", []).is_empty() and stock.get("suppressed_markers", []).is_empty(),
		"Stock Gate has no dragon-specific presentation or marker suppression")
	var markers: Dictionary = scene.get("_objective_markers")
	_check(markers.values().any(func(mark): return mark.get("kind") == "plate")
		and markers.values().any(func(mark): return mark.get("kind") == "exit"),
		"Stock Gate retains its pressure plate and exit inspection markers")
	for failure in failures:
		printerr("FAIL: ", failure)
	if failures.is_empty():
		print("PASS: dragon tactical scene presentation contracts")
	quit(0 if failures.is_empty() else 1)


func _launch(mission: String) -> void:
	if is_instance_valid(scene):
		scene.queue_free()
		await process_frame
	scene = load("res://main.tscn").instantiate()
	scene.configure_launch(PackedStringArray(["--mission=" + mission]))
	viewport.add_child(scene)
	await process_frame
	await process_frame
	board = scene.find_child("BridgeBoard", true, false) as Control
	_check(scene.current_screen() == "battle" and board != null, mission + " opens the live board")


func _snapshot() -> Dictionary:
	if board == null or not board.has_method("story_tactical_snapshot"):
		_check(false, "Live board exposes story_tactical_snapshot() for installed draw inputs")
		return {}
	var snapshot: Variant = board.call("story_tactical_snapshot")
	_check(snapshot is Dictionary, "Story tactical snapshot is a dictionary")
	return snapshot if snapshot is Dictionary else {}


func _refresh() -> Dictionary:
	scene.call("_refresh")
	return _snapshot()


func _entries(mission: String, view: Dictionary) -> void:
	var rows: Array = view.get("entries", [])
	var spec: Dictionary = SPECS[mission]
	_check(rows.size() == spec.cells.size(), mission + " has one persistent decoration per entry")
	for cell: Vector2i in spec.cells:
		var stem: String = {"siege_pennant": "entry_eviction", "orchard_stile": "entry_retirement",
			"ash_fissure": "entry_empty_mountain", "steam_vent": "entry_last_flight"}[spec.entry]
		var found := rows.filter(func(row): return row.get("cell") == cell and row.get("kind") == spec.entry \
			and row.get("texture") is Texture2D and str(row.get("texture_path", "")).get_file().get_basename() == stem)
		_check(found.size() == 1, "%s installs its themed decoration at %s" % [mission, cell])


func _prop(view: Dictionary, kind: String, cells: Array, state: String) -> void:
	var rows: Array = view.get("props", [])
	var stems := {"door": "cave_door_" + state, "channel": "irrigation_" + ("breached" if state == "broken" else "intact"),
		"roost": "dragon_roost", "bell": "warning_bell", "vent_plate": "vent_plate_" + state}
	var found := rows.filter(func(row): return row.get("kind") == kind and row.get("cells") == cells \
		and row.get("state") == state and row.get("texture") is Texture2D \
		and str(row.get("texture_path", "")).get_file().get_basename() == stems[kind])
	_check(found.size() == 1, "%s %s has one installed %s prop over %s" % [kind, state, kind, cells])


func _suppressed(view: Dictionary, cells: Array) -> void:
	for cell in cells:
		_check(cell in view.get("suppressed_markers", []), "Replaced story cue suppresses letter badge at %s" % cell)


func _eviction(view: Dictionary) -> void:
	var cell := Vector2i(0, 2)
	_prop(view, "door", [cell], "intact")
	var units: Array = board.get("_units")
	_check(not units.any(func(unit): return unit.get("id") == "cave_door"),
		"Door is not also drawn as the hooded objective actor")
	var state: Dictionary = scene.get("_state")
	var door := Board.entity(state, "cave_door")
	door.hp = maxi(1, int(door.max_hp) - 1)
	_prop(_refresh(), "door", [cell], "damaged")
	door.hp = 0
	_prop(_refresh(), "door", [cell], "broken")


func _retirement(view: Dictionary) -> void:
	var north := Vector2i(2, 1)
	var south := Vector2i(2, 3)
	_prop(view, "channel", [north], "intact")
	_prop(view, "channel", [south], "intact")
	_prop(view, "roost", [Vector2i(4, 2), Vector2i(5, 2)], "intact")
	_suppressed(view, [north, south, Vector2i(5, 2)])
	var state: Dictionary = scene.get("_state")
	# A real objective round triggers the channels with a character on C2.
	for unit: Dictionary in state.units:
		if unit.id in ["retirement_raider", "retirement_guard"]:
			unit.hp = 0
	Board.entity(state, "knight").position = north
	Board.entity(state, "retired_dragon").position = Vector2i(3, 2)
	state.objective.route_index = state.objective.trigger
	var events: Array = []
	Objectives.finish_round(state, events)
	_check(north in state.objective.pending_channels and Board.passable(state, north)
		and not Board.passable(state, south), "Real channel trigger leaves occupied cover pending and opens vacant channel")
	var after := _refresh()
	_prop(after, "channel", [north], "intact")
	_prop(after, "channel", [south], "broken")
	Board.entity(state, "knight").position = Vector2i(0, 0)
	Objectives.finish_round(state, [])
	_check(not Board.passable(state, north), "Vacating the pending channel commits its breach")
	_prop(_refresh(), "channel", [north], "broken")


func _flight(view: Dictionary) -> void:
	var cells := [Vector2i(2, 1), Vector2i(3, 2), Vector2i(2, 3)]
	for cell in cells:
		_prop(view, "vent_plate", [cell], "vacant")
	_suppressed(view, cells)
	var state: Dictionary = scene.get("_state")
	Board.entity(state, "knight").position = cells[0]
	_prop(_refresh(), "vent_plate", [cells[0]], "pressed")
	Board.entity(state, "knight").hp = 0
	_prop(_refresh(), "vent_plate", [cells[0]], "vacant")


func _schedule(mission: String) -> void:
	var state: Dictionary = scene.get("_state")
	# Restore opening state after controlled objective cases.
	await _launch(mission)
	state = scene.get("_state")
	var initial := _snapshot()
	var expected: Array = [Vector2i(0, 0), Vector2i(0, 4)] if mission == "one_last_flight" else SPECS[mission].cells
	_badges(initial, expected, 5 if mission == "modest_retirement" else 3)
	state.round = 3 if mission == "one_last_flight" else (5 if mission == "modest_retirement" else 6)
	var next := _refresh()
	_entries(mission, next)
	if mission == "one_last_flight":
		_badges(next, [Vector2i(6, 0), Vector2i(6, 4)], 5)
		await _blocked_projection()
	elif mission == "unreasonable_eviction":
		_badges(next, expected, 9)
		state.round = int(state.objective.turns)
		_check(_refresh().get("badges", []).is_empty(), mission + " shows no wave beyond the deadline")
	elif mission == "modest_retirement":
		_check(next.get("badges", []).is_empty(), mission + " has no past schedule tabs")
		_expect_entry_glyphs(SPECS[mission].cells, [], mission + " consumed wave")


func _blocked_projection() -> void:
	await _launch("one_last_flight")
	var state: Dictionary = scene.get("_state")
	state.round = 2
	state.orders = {}
	Board.entity(state, "knight").position = Vector2i(0, 0)
	var before: Dictionary = scene.battle_snapshot().duplicate(true)
	var view := _refresh()
	var plan: Dictionary = scene.get("_plan")
	var result: Dictionary = plan.get("result", {})
	var blocker := Board.entity(result, "knight") if not result.is_empty() else {}
	_check(plan.get("valid", false) and Board.alive(blocker) and blocker.position == Vector2i(0, 0)
		and not plan.get("events", []).any(func(event): return event.get("type") == "reserve_arrival" \
			and event.get("position") == Vector2i(0, 0)),
		"Real next-round forecast keeps A1 occupied and skips its scheduled arrival")
	var rows: Array = view.get("badges", [])
	var blocked := rows.filter(func(row): return row.get("cell") == Vector2i(0, 0))
	var other := rows.filter(func(row): return row.get("cell") == Vector2i(0, 4))
	_check(blocked.size() == 1 and blocked[0].get("blocked") == true,
		"Projected blocked entry is indicated on its scheduled tab")
	_check(other.size() == 1 and other[0].get("blocked") == false,
		"An unblocked scheduled entry is not marked blocked")
	_check(scene.battle_snapshot() == before, "Forecast and badge selection do not commit the round")


func _incompatible_eviction_inspection() -> void:
	await _launch("unreasonable_eviction")
	if board == null:
		return
	# Match the story journey's controlled victory fixture without changing the authored mission.
	var state: Dictionary = scene.battle_snapshot().duplicate(true)
	state.units = state.units.filter(func(unit): return unit.get("id") in state.party)
	state.objective = {"handler": "defeat_all", "team": "__fixture_no_such_team__"}
	scene.set("_state", state)
	scene.set("_planned_state", state.duplicate(true))
	scene.call("_sync_actors")
	var view := _refresh()
	_check(view.get("props", []).is_empty() and view.get("entries", []).is_empty()
		and view.get("badges", []).is_empty() and view.get("suppressed_markers", []).is_empty(),
		"Eviction with an incompatible objective has no story tactical overlay")
	scene.set("_storybook_inspection", "stale inspection")
	board.tooltip_text = "stale inspection"
	var cell: Vector2i = Board.entity(state, "knight").position
	board.cell_hovered.emit(cell)
	var inspection: String = scene.get("_storybook_inspection")
	_check("C2" in inspection and "HP" in inspection and inspection == board.tooltip_text
		and "cave door" not in inspection.to_lower(),
		"Hovering the Knight on C2 gives normal inspection without cave-door text for defeat-all")


func _badges(view: Dictionary, cells: Array, round_number: int) -> void:
	var rows: Array = view.get("badges", [])
	_expect_entry_glyphs(SPECS[scene.get("_state").mission_id].cells, cells, "Dragon wave")
	_check(rows.size() == cells.size(), "Only the next schedule has tabs for round %d" % round_number)
	for cell: Vector2i in cells:
		var matches := rows.filter(func(row): return row.get("cell") == cell and row.get("round") == round_number)
		_check(matches.size() == 1, "Next round %d has a tab at %s" % [round_number, cell])
		if matches.size() != 1:
			continue
		var row: Dictionary = matches[0]
		_check(row.get("direction") == (Vector2i.RIGHT if cell.x == 0 else Vector2i.LEFT),
			"Scheduled tab points inward at %s" % cell)
		_check(row.get("blocked") == false, "Future schedule is not asserted blocked from current occupancy")


func _expect_entry_glyphs(all_cells: Array, active_cells: Array, context: String) -> void:
	if not board.has_method("tactical_badge_snapshot"):
		_check(false, context + " exposes installed tactical badges")
		return
	var rows: Variant = board.call("tactical_badge_snapshot")
	_check(rows is Array, context + " badge snapshot is an Array")
	if not rows is Array:
		return
	for cell: Vector2i in all_cells:
		var matching: Array = rows.filter(func(row): return row is Dictionary \
			and row.get("cell") == cell and row.get("glyph") == "E")
		_check(matching.size() == (1 if cell in active_cells else 0),
			"%s has exactly one E at each active entry and none at inactive %s" % [context, cell])


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
