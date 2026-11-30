extends RefCounted
## Selects stock objective artwork without changing rules or inspection markers.

const CastSprites := preload("res://presentation/cast/cast_sprites.gd")

const ART_DIR := "res://assets/stock-mission-props/"
const GOAL := Vector2i(6, 2)
const CIRCLES := [Vector2i(2, 1), Vector2i(3, 2), Vector2i(2, 3)]
const PEN := [Vector2i(5, 1), Vector2i(5, 2), Vector2i(5, 3),
	Vector2i(6, 0), Vector2i(6, 1), Vector2i(6, 2), Vector2i(6, 3), Vector2i(6, 4)]


static func build(state: Dictionary) -> Dictionary:
	var view := {"props": [], "suppressed_markers": []}
	var objective: Variant = state.get("objective")
	if not objective is Dictionary:
		return view
	match state.get("mission_id"):
		"dont_wake_the_giant":
			if state.get("board_id") == "frontier_treasure_board" \
					and objective.get("handler") == "treasure_noise" and objective.get("treasure") == GOAL:
				_add_goal(view, "treasure", GOAL, "treasure")
		"unfortunate_ritual":
			if state.get("board_id") == "frontier_ritual_board" \
					and objective.get("handler") == "ritual" and _same_cells(objective.get("circles"), CIRCLES):
				for cell: Vector2i in CIRCLES:
					_add_goal(view, "ritual", cell, "ritual")
		"last_wagon":
			if state.get("board_id") == "frontier_wagon_board" \
					and objective.get("handler") == "wagon" and objective.get("destination") == GOAL:
				_add_goal(view, "village", GOAL, "village")
		"great_sheep_escape":
			if state.get("board_id") == "frontier_sheep_board" \
					and objective.get("handler") == "herd_sheep" and _same_cells(objective.get("pen"), PEN):
				_add_pen(view)
		"bridge_is_out":
			if state.get("board_id") == "frontier_bridge_board" \
					and objective.get("handler") == "sabotaged_bridge" and objective.get("exit") == GOAL:
				_add_goal(view, "far_shore", GOAL, "far-shore")
	return view


static func _same_cells(value: Variant, expected: Array) -> bool:
	return value is Array and value.size() == expected.size() \
		and value.all(func(cell): return cell is Vector2i and cell in expected) \
		and expected.all(func(cell): return cell in value)


static func _row(kind: String, cell: Vector2i, stem: String) -> Dictionary:
	var path := ART_DIR + stem + ".png"
	var texture := CastSprites.load_texture(path)
	if texture == null:
		return {}
	return {"kind": kind, "cell": cell, "texture": texture, "texture_path": path}


static func _add_goal(view: Dictionary, kind: String, cell: Vector2i, stem: String) -> void:
	var row := _row(kind, cell, stem)
	if not row.is_empty():
		view.props.append(row)
		view.suppressed_markers.append(cell)


static func _add_pen(view: Dictionary) -> void:
	var fence := _row("pen_fence", Vector2i(6, 0), "pen-fence")
	if fence.is_empty():
		return
	view.props.append(fence)
	view.suppressed_markers.append_array(PEN)
