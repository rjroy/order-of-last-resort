extends RefCounted
## Selects the registered physical cues for the four built-in dragon battles.
## Nothing here supplies terrain, occupants, or outcomes to the rules.

const Board := preload("res://rules/board.gd")
const Objectives := preload("res://rules/frontier_objectives.gd")
const CastSprites := preload("res://presentation/cast/cast_sprites.gd")

const ART_DIR := "res://assets/dragon-tactical/"
const ENTRY_ART := {
	"unreasonable_eviction": ["siege_pennant", "entry_eviction", [Vector2i(6, 0), Vector2i(6, 4)]],
	"modest_retirement": ["orchard_stile", "entry_retirement", [Vector2i(6, 0)]],
	"empty_mountain": ["ash_fissure", "entry_empty_mountain", [Vector2i(6, 0)]],
	"one_last_flight": ["steam_vent", "entry_last_flight",
		[Vector2i(0, 0), Vector2i(0, 4), Vector2i(6, 0), Vector2i(6, 4)]],
}
const TAB_INK := Color("#30241e")
const TAB_PAPER := Color("#edce96")
const TAB_BLOCKED := Color("#e9b69c")


static func build(state: Dictionary, forecast: Dictionary) -> Dictionary:
	var mission: String = state.mission_id
	var objective: Variant = state.get("objective")
	if not ENTRY_ART.has(mission) or not objective is Dictionary:
		return {}
	var view := {"props": [], "entries": [], "badges": [], "suppressed_markers": [],
		"door": {}, "channels": {}}
	# A battle can retain its chapter ID while replacing its objective.
	var handler: Variant = objective.get("handler")
	match mission:
		"unreasonable_eviction":
			if handler != "protect_shelter" or not objective.get("subject") is String \
					or not objective.get("turns") is int:
				return {}
			var door := Board.entity(state, objective.subject)
			if door.get("character_id") != "dragon_cave_door" or not door.get("position") is Vector2i \
					or not door.get("hp") is int or not door.get("max_hp") is int:
				return {}
			view.door = door_at_hp({"kind": "door", "id": door.id, "cells": [door.position],
				"cell": door.position, "max_hp": door.max_hp, "label": Board.display_name(state, door),
				"tactical_statuses": door.get("statuses", {}),
				"objective": true}, door.hp)
			if not view.door.is_empty():
				view.props.append(view.door)
		"modest_retirement":
			if handler != "dragon_escort" or not objective.get("destination") is Vector2i \
					or not _cell_list(objective.get("channels"), 2):
				return {}
			for cell: Vector2i in objective.channels:
				# An occupied pending channel is still the intact, walkable cover.
				var intact := Board.passable(state, cell)
				var channel := _prop(view, "channel", [cell], "intact" if intact else "broken",
					"irrigation_intact" if intact else "irrigation_breached", cell)
				if not channel.is_empty():
					view.channels[cell] = true
			var roost: Vector2i = objective.destination
			_prop(view, "roost", [roost + Vector2i.LEFT, roost], "intact", "dragon_roost", roost)
		"empty_mountain":
			if handler != "warning_bell" or not objective.get("treasure") is Vector2i:
				return {}
			_prop(view, "bell", [objective.treasure], "intact", "warning_bell", objective.treasure)
		"one_last_flight":
			if handler != "ritual" or not _cell_list(objective.get("circles"), 3):
				return {}
			for cell: Vector2i in objective.circles:
				var status := "pressed" if Board.living_character_at(state, cell) else "vacant"
				_prop(view, "vent_plate", [cell], status, "vent_plate_" + status, cell)
	var art: Array = ENTRY_ART[mission]
	for cell: Vector2i in art[2]:
		var entry := _textured({"kind": art[0], "cell": cell}, art[1])
		if not entry.is_empty():
			view.entries.append(entry)
	_add_wave(view, state, forecast)
	return view


static func _cell_list(cells: Variant, count: int) -> bool:
	return cells is Array and cells.size() == count and cells.all(func(cell): return cell is Vector2i)


static func door_at_hp(row: Dictionary, hp: int) -> Dictionary:
	var status := "broken" if hp <= 0 else ("damaged" if hp < row.max_hp else "intact")
	var visual := row.merged({"hp": hp, "state": status}, true)
	return _textured(visual, "cave_door_" + status)


static func _prop(view: Dictionary, kind: String, cells: Array, state: String,
		stem: String, marker_cell: Vector2i) -> Dictionary:
	var row := _textured({"kind": kind, "cells": cells, "state": state}, stem)
	if not row.is_empty():
		view.props.append(row)
		view.suppressed_markers.append(marker_cell)
	return row


static func _textured(row: Dictionary, stem: String) -> Dictionary:
	var path := ART_DIR + stem + ".png"
	var texture := CastSprites.load_texture(path)
	if texture == null:
		return {}
	row["texture_path"] = path
	row["texture"] = texture
	return row


static func _add_wave(view: Dictionary, state: Dictionary, forecast: Dictionary) -> void:
	var wave := Objectives.next_dragon_wave(state)
	if wave.is_empty():
		return
	var result: Dictionary = forecast.get("result", {})
	var forecast_attempted: bool = forecast.get("valid", false) and wave.round == state.round + 1 \
		and result.get("outcome") == "ongoing" and result.get("round") == wave.round \
		and result.get("reinforcement_round") == wave.round
	var cells_seen := {}
	for cell: Vector2i in wave.cells:
		if cells_seen.has(cell):
			continue
		cells_seen[cell] = true
		var blocked := false
		if forecast_attempted:
			# An admitted reserve occupies its entry in the result too. Only a
			# non-admission with a real obstruction is evidence for this mark.
			var arrived: bool = forecast.get("events", []).any(func(event: Dictionary) -> bool:
				return event.get("type") == "reserve_arrival" and event.get("round") == wave.round \
					and event.get("position") == cell)
			blocked = not arrived and not Board.is_vacant(result, cell)
		var inward := Vector2i.RIGHT if cell.x < state.width / 2.0 else Vector2i.LEFT
		view.badges.append({"cell": cell, "round": wave.round, "direction": inward, "blocked": blocked})
		if cell not in view.suppressed_markers:
			view.suppressed_markers.append(cell)


static func draw_pressed_rim(canvas: CanvasItem, center: Vector2) -> void:
	# Flanking compression marks sit outside both the figure and selection ring.
	for side: float in [-1.0, 1.0]:
		var tick := PackedVector2Array([center + Vector2(side * 41, 10),
			center + Vector2(side * 36, 17), center + Vector2(side * 41, 24)])
		canvas.draw_polyline(tick, Color("#4c3428"), 5.6, true)
		canvas.draw_polyline(tick, Color("#f3cf8e"), 3.0, true)


static func draw_wave_badge(canvas: CanvasItem, row: Dictionary, origin: Vector2) -> void:
	var facing: float = row.direction.x
	var ink := TAB_BLOCKED if row.blocked else TAB_PAPER
	var label := str(row.round)
	var font := ThemeDB.fallback_font
	const FONT_SIZE := 16
	var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	var extra := maxf(0.0, width - 20.0)
	# The pointed edge faces the board. Figures mirror, but the number never does.
	var points: Array[Vector2] = [Vector2(-27, -9), Vector2(20 + extra, -9)]
	if row.blocked:
		# Replace the arrowhead with a chamfer and a solid stop across its end.
		points.append_array([Vector2(24 + extra, -6), Vector2(24 + extra, 6)])
	else:
		points.append(Vector2(29 + extra, 0))
	points.append_array([Vector2(20 + extra, 9), Vector2(-27, 9), Vector2(-27, -9)])
	var outline := PackedVector2Array()
	for point in points:
		outline.append(origin + Vector2(point.x * facing, point.y))
	canvas.draw_colored_polygon(outline, ink)
	canvas.draw_polyline(outline, TAB_INK, 2.0, true)
	_draw_runner(canvas, origin + Vector2(-19 * facing, 0), facing, 0.82)
	_draw_runner(canvas, origin + Vector2(-9 * facing, 0), facing, 1.0)
	canvas.draw_string(font, origin + Vector2((9 + extra * 0.5) * facing - width * 0.5, 5), label,
		HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, TAB_INK)
	if row.blocked:
		var stop := origin + Vector2((24 + extra) * facing, 0)
		canvas.draw_line(stop - Vector2(0, 10.5), stop + Vector2(0, 10.5), TAB_INK, 4.2, true)


## Stock finale tabs live in gutters and do not replace objective markers.
static func draw_finale_badge(canvas: CanvasItem, row: Dictionary, origin: Vector2, direction: Vector2i) -> void:
	var fill := TAB_BLOCKED if row.blocked else TAB_PAPER
	var vertical := direction.y != 0
	var special: bool = row.kind == "saboteur"
	var half_width := 13.0 if special else (19.0 if vertical else 25.0)
	var half_height := 12.0 if vertical else 9.0
	var points := PackedVector2Array()
	if vertical:
		var sign_y: float = direction.y
		points = PackedVector2Array([Vector2(-half_width, -9 * sign_y), Vector2(half_width, -9 * sign_y),
			Vector2(half_width, 5 * sign_y), Vector2(0, half_height * sign_y),
			Vector2(-half_width, 5 * sign_y), Vector2(-half_width, -9 * sign_y)])
	else:
		var sign_x: float = direction.x
		var tip := half_width - 5.0 if row.blocked or special else half_width
		points = PackedVector2Array([Vector2(-half_width * sign_x, -half_height),
			Vector2((half_width - 7) * sign_x, -half_height), Vector2(tip * sign_x, 0),
			Vector2((half_width - 7) * sign_x, half_height), Vector2(-half_width * sign_x, half_height),
			Vector2(-half_width * sign_x, -half_height)])
	for i in range(points.size()):
		points[i] += origin
	canvas.draw_colored_polygon(points, fill)
	canvas.draw_polyline(points, TAB_INK, 2.0, true)
	if special:
		_draw_runner(canvas, origin + Vector2(3, 0), -1.0, 0.9)
		# An open notch, not a stop bar or a numbered promise.
		canvas.draw_line(origin + Vector2(-10, -4), origin + Vector2(-6, 0), TAB_INK, 2.0, true)
		canvas.draw_line(origin + Vector2(-6, 0), origin + Vector2(-10, 4), TAB_INK, 2.0, true)
		return
	if row.kind == "waiting":
		_draw_runner(canvas, origin + Vector2(-8, -1), 1.0, 0.75)
		for x in [5.0, 10.0]:
			canvas.draw_line(origin + Vector2(x, -5), origin + Vector2(x, 5), TAB_INK, 3.0, true)
		return
	var label := "R%d" % row.round
	var font := ThemeDB.fallback_font
	var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	var label_x := -width / 2.0
	if not vertical:
		_draw_runner(canvas, origin + Vector2(-16 * direction.x, 0), direction.x, 0.7)
		label_x += 4 * direction.x
	canvas.draw_string(font, origin + Vector2(label_x, 4), label,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 13, TAB_INK)
	if row.blocked:
		if vertical:
			var y := origin.y + 8 * direction.y
			canvas.draw_line(Vector2(origin.x - 12, y), Vector2(origin.x + 12, y), TAB_INK, 3.0, true)
		else:
			var x := origin.x + (half_width - 5) * direction.x
			canvas.draw_line(Vector2(x, origin.y - 8), Vector2(x, origin.y + 8), TAB_INK, 3.0, true)


static func _draw_runner(canvas: CanvasItem, center: Vector2, facing: float, scale: float) -> void:
	# Lean, bent arm, and split stride read as an approaching figure, not a pawn.
	var stride := PackedVector2Array()
	for point: Vector2 in [Vector2(-4, 6), Vector2(-2, 2), Vector2(-0.5, 0),
			Vector2(0.7, -3), Vector2(2.4, -1), Vector2(4.5, -1), Vector2(4.5, 0.5),
			Vector2(2.0, 0.5), Vector2(1.2, 2), Vector2(3.5, 3), Vector2(4.4, 6),
			Vector2(2.7, 6), Vector2(1.7, 4.5), Vector2(-0.5, 3.7), Vector2(-2.5, 6)]:
		stride.append(center + Vector2(point.x * facing, point.y) * scale)
	canvas.draw_colored_polygon(stride, TAB_INK)
	canvas.draw_circle(center + Vector2(1.7 * facing, -5.1) * scale, 2.15 * scale,
		TAB_INK, true, -1.0, true)
