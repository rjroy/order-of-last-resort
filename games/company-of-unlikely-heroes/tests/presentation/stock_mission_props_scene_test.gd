extends SceneTree
## Run: godot --headless --path games/company-of-unlikely-heroes --script res://tests/presentation/stock_mission_props_scene_test.gd
## Checks applied board inputs, rules, and objective reader layout, not rendered legibility.

const Board = preload("res://rules/board.gd")
const Objectives = preload("res://rules/frontier_objectives.gd")
const CastSprites = preload("res://presentation/cast/cast_sprites.gd")

const G3 := Vector2i(6, 2)
const REPORT_ART := "res://assets/underneath-tactical/truth-storehouse/report-scrolls.png"
const CIRCLES := [Vector2i(2, 1), Vector2i(3, 2), Vector2i(2, 3)]
const PEN := [Vector2i(5, 1), Vector2i(5, 2), Vector2i(5, 3),
	Vector2i(6, 0), Vector2i(6, 1), Vector2i(6, 2), Vector2i(6, 3), Vector2i(6, 4)]
const SPECS := {
	"dont_wake_the_giant": {"cells": [G3], "marker": "treasure"},
	"unfortunate_ritual": {"cells": CIRCLES, "marker": "ritual"},
	"last_wagon": {"cells": [G3], "marker": "destination"},
	"great_sheep_escape": {"cells": PEN, "marker": "pen"},
	"bridge_is_out": {"cells": [G3], "marker": "exit"},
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
		_check_mission(mission)
		if mission == "great_sheep_escape":
			_check_pen()
		elif mission == "unfortunate_ritual":
			_check_ritual_occupancy()
		elif mission == "bridge_is_out":
			_check_bridge_hazard()
	for mission in ["wrong_side_of_the_door", "empty_mountain", "slayers_yard_sale"]:
		await _launch(mission)
		if board == null:
			continue
		var view := _view()
		_check(view.get("props", []).is_empty() and view.get("suppressed_markers", []).is_empty(),
			mission + " has no stock mission props or suppression")
	await _launch("learning_the_truth")
	if board != null:
		_check_truth_report()
		await _check_truth_reader_legend()
	for failure in failures:
		printerr("FAIL: ", failure)
	if failures.is_empty():
		print("PASS: stock mission props scene contracts")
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


func _view() -> Dictionary:
	var value: Variant = board.get("_stock_mission_props")
	_check(value is Dictionary, "Board exposes applied _stock_mission_props dictionary")
	return value if value is Dictionary else {}


func _same_cells(actual: Array, expected: Array) -> bool:
	return actual.size() == expected.size() and actual.all(func(cell): return cell in expected)


func _check_mission(mission: String) -> void:
	var spec: Dictionary = SPECS[mission]
	var state: Dictionary = scene.get("_state")
	var markers: Dictionary = scene.get("_objective_markers")
	var view := _view()
	var props: Array = view.get("props", [])
	var suppressed: Array = view.get("suppressed_markers", [])
	_check(not props.is_empty(), mission + " installs textured props")
	for row in props:
		_check(row is Dictionary and row.get("cell") is Vector2i
			and row.get("cell") in spec.cells and row.get("texture") is Texture2D
			and not str(row.get("kind", "")).is_empty(),
			mission + " has only textured, named props on objective cells")
	if mission != "great_sheep_escape":
		_check(props.size() == spec.cells.size(), mission + " has one prop per objective cell")
		for cell: Vector2i in spec.cells:
			_check(props.any(func(row): return row.get("cell") == cell and row.get("texture") is Texture2D),
				"%s installs art on %s" % [mission, cell])
	_check(_same_cells(suppressed, spec.cells), mission + " suppresses exactly the replaced glyphs")
	var cues: Control = scene.find_child("ObjectiveMarkers", true, false) as Control
	_check(cues != null, mission + " retains the objective cue layer")
	if cues != null:
		var applied: Array = cues.get("_suppressed")
		for cell: Vector2i in spec.cells:
			_check(cell in applied, "%s applies glyph suppression at %s" % [mission, cell])
		_check(cues.get_meta("markers", {}) == markers, mission + " keeps marker data on cue layer")
	for cell: Vector2i in spec.cells:
		var marker: Dictionary = markers.get(cell, {})
		_check(marker.get("kind") == spec.marker and not str(marker.get("label", "")).is_empty(),
			"%s retains the rule marker and label at %s" % [mission, cell])
		_check(Board.passable(state, cell), "%s leaves %s passable" % [mission, cell])
		board.cell_hovered.emit(cell)
		var inspection: String = scene.get("_storybook_inspection")
		_check(str(marker.get("label", "")).to_lower() in inspection.to_lower()
			and not str(marker.get("label", "")).is_empty(),
			"%s retains inspection at %s" % [mission, cell])


func _check_pen() -> void:
	var state: Dictionary = scene.get("_state")
	var zone: Dictionary = board.get("_pen_zone")
	_check(_same_cells(zone.keys(), PEN), "Pen wash and perimeter retain exactly the eight-cell zone")
	var markers: Dictionary = scene.get("_objective_markers")
	var pen_markers := markers.keys().filter(func(cell): return markers[cell].get("kind") == "pen")
	_check(_same_cells(pen_markers, PEN), "Pen has exactly the eight original inspection markers")
	var props: Array = _view().get("props", [])
	_check(props.size() == 1, "Pen uses one connected fence rather than isolated rail stamps")
	if props.size() == 1:
		var fence: Dictionary = props[0]
		var texture: Variant = fence.get("texture")
		var approved := CastSprites.load_texture("res://assets/stock-mission-props/pen-fence.png")
		_check(fence.get("kind") == "pen_fence" and fence.get("cell") == Vector2i(6, 0)
			and texture is Texture2D and approved != null and texture == approved,
			"Connected pen_fence at G1 uses the approved pen-fence texture")
	# Every in-bounds edge between the pen and the rest of the board remains
	# traversable terrain, including the two steps at each end of the opening.
	var crossings := [
		[Vector2i(5, 1), Vector2i(4, 1)],
		[Vector2i(5, 2), Vector2i(4, 2)],
		[Vector2i(5, 3), Vector2i(4, 3)],
		[Vector2i(5, 1), Vector2i(5, 0)],
		[Vector2i(6, 0), Vector2i(5, 0)],
		[Vector2i(5, 3), Vector2i(5, 4)],
		[Vector2i(6, 4), Vector2i(5, 4)],
	]
	for crossing in crossings:
		_check(Board.passable(state, crossing[0]) and Board.passable(state, crossing[1]),
			"Pen boundary crossing %s to %s retains passable terrain" % [crossing[0], crossing[1]])


func _check_ritual_occupancy() -> void:
	var state: Dictionary = scene.get("_state")
	Board.entity(state, "knight").position = CIRCLES[0]
	scene.call("_refresh")
	var markers: Dictionary = scene.get("_objective_markers")
	_check("occupied" in str(markers.get(CIRCLES[0], {}).get("label", "")).to_lower(),
		"Occupied ritual circle retains its occupancy inspection semantics")
	_check(Objectives.markers(state).get(CIRCLES[0], {}).get("kind") == "ritual",
		"Occupied ritual circle remains a rules marker")


func _check_bridge_hazard() -> void:
	var state: Dictionary = scene.get("_state")
	var crack := Vector2i(3, 2)
	state.objective.hits[crack] = 1
	scene.call("_refresh")
	var markers: Dictionary = scene.get("_objective_markers")
	var cues: Control = scene.find_child("ObjectiveMarkers", true, false) as Control
	_check(Board.passable(state, crack) and markers.get(crack, {}).get("kind") == "collapse",
		"Cracked bridge remains passable and retains its collapse warning")
	if cues != null:
		_check(crack not in cues.get("_suppressed"), "Lantern does not suppress the bridge hazard glyph")
	_check(_same_cells(_view().get("suppressed_markers", []), [G3]),
		"Bridge art suppresses only the far-bank glyph after a crack")


func _check_truth_report() -> void:
	var state: Dictionary = scene.get("_state")
	var objective: Dictionary = state.objective
	var opening := Vector2i(6, 0)
	var dropped := Vector2i(5, 2)
	_check(objective.get("report_position") == opening and objective.get("report_carrier") == "",
		"Truth opens with the loose report at G1")
	_check_truth_report_view(state, opening, true, "Opening")
	objective.report_position = dropped
	_check_truth_report_view(state, dropped, true, "Moved loose report")
	for carrier_id in ["knight", str(objective.subject)]:
		objective.report_carrier = carrier_id
		_check_truth_report_view(state, dropped, false, "Carried by " + carrier_id)
		Board.entity(state, carrier_id).position = Vector2i(3, 3)
		_check_truth_report_view(state, dropped, false, "Moved carrier " + carrier_id)
	objective.report_carrier = ""
	_check_truth_report_view(state, dropped, true, "Dropped report")
	objective.report_position = objective.exit
	_check_truth_report_view(state, objective.exit, true, "Loose at exit")
	objective.report_carrier = "knight"
	Board.entity(state, "knight").position = objective.exit
	_check_truth_report_view(state, objective.exit, false, "Carried at exit")


func _check_truth_report_view(state: Dictionary, cell: Vector2i, loose: bool, label: String) -> void:
	var objective_before: Dictionary = state.objective.duplicate(true)
	var units_before: Array = state.units.duplicate(true)
	var obstacles_before: Array = state.obstacles.duplicate(true)
	var passable := Board.passable(state, cell)
	scene.call("_refresh")
	var view := _view()
	var props: Array = view.get("props", []).filter(
		func(row): return row.get("texture_path") == REPORT_ART)
	_check(props.size() == (1 if loose else 0), label + ": only a loose report has one floor prop")
	if loose and props.size() == 1:
		var texture: Variant = props[0].get("texture")
		_check(props[0].get("cell") == cell and texture is Texture2D
			and texture == CastSprites.load_texture(REPORT_ART),
			label + ": floor prop uses the shared report texture at the committed position")
	var markers: Dictionary = scene.get("_objective_markers")
	_check(markers == Objectives.markers(state), label + ": rule markers remain independent of the art")
	var marker_cell := cell
	if not loose:
		marker_cell = Board.entity(state, state.objective.report_carrier).position
	var marker: Dictionary = markers.get(marker_cell, {})
	var at_exit: bool = marker_cell == state.objective.exit
	_check(marker.get("kind") == ("exit" if at_exit else "treasure")
		and ("Loose report" if loose else "Report carried by") in str(marker.get("label", "")),
		label + ": existing report or carrier marker remains")
	_check(marker_cell not in view.get("suppressed_markers", []),
		label + ": report marker is not suppressed")
	board.cell_hovered.emit(marker_cell)
	var inspection: String = scene.get("_storybook_inspection")
	_check("report" in inspection.to_lower() and "report" in board.tooltip_text.to_lower(),
		label + ": inspection and tooltip retain the report text")
	if at_exit:
		_check("exit" in inspection.to_lower(), label + ": inspection also identifies the exit")
	_check_truth_badge(marker_cell, at_exit, label)
	_check(state.objective == objective_before and state.units == units_before
		and state.obstacles == obstacles_before and Board.passable(state, cell) == passable,
		label + ": presentation creates no entities or rules and collision changes")


func _check_truth_badge(cell: Vector2i, at_exit: bool, label: String) -> void:
	var page: Control = scene.get("_storybook_page")
	if page == null:
		_check(false, label + ": objective page exists")
		return
	var reader: Node = page.find_child("ObjectiveReader", true, false)
	var icon_view: TextureRect = null
	if reader != null:
		icon_view = reader.find_child("ReportBadgeIcon", true, false) as TextureRect
	_check(icon_view != null and icon_view.visible and icon_view.texture is Texture2D
		and icon_view.accessibility_name == "Report",
		label + ": objective reader contains the visible, accessible Report icon")
	# This snapshot describes installed draw inputs, not rules marker kinds.
	var badges: Variant = null
	if board.has_method("tactical_badge_snapshot"):
		badges = board.call("tactical_badge_snapshot")
	_check(badges is Array, label + ": board exposes tactical badge draw inputs")
	if badges is Array:
		var on_cell: Array = badges.filter(func(row): return row is Dictionary and row.get("cell") == cell)
		_check(on_cell.size() == 1, label + ": exactly one primary badge occupies the report cell")
		if on_cell.size() == 1:
			var badge: Dictionary = on_cell[0]
			if at_exit:
				_check(badge.get("glyph") == "E",
					label + ": exit E takes precedence over the report badge")
			else:
				var icon: Variant = badge.get("icon")
				_check(badge.get("kind") == "report" and badge.get("glyph", "") != "T",
					label + ": report uses a distinct picture badge rather than T")
				_check(icon is Texture2D and icon_view != null and icon == icon_view.texture,
					label + ": board and objective reader use the same report icon")
		var elsewhere: Array = badges.filter(func(row): return row is Dictionary \
			and row.get("kind") == "report" and row.get("cell") != cell)
		_check(elsewhere.is_empty(), label + ": no stale report badge remains at an earlier position")
	var objective_copy: Variant = page.get("_objective_copy")
	_check(objective_copy is Label and "report" in objective_copy.text.to_lower(),
		label + ": objective reader preserves a text equivalent for the report")


func _check_truth_reader_legend() -> void:
	var page: Control = scene.get("_storybook_page")
	var button: Button = page.find_child("ReadObjective", true, false) as Button
	_check(button != null, "Report objective reader button exists")
	if button == null:
		return
	button.pressed.emit()
	await process_frame
	for viewport_size: Vector2i in [Vector2i(1280, 820), Vector2i(960, 615)]:
		viewport.size = viewport_size
		await process_frame
		await process_frame
		var reader: Control = page.find_child("ObjectiveReader", true, false) as Control
		var panel: Control = page.get("_objective_panel")
		var icon: TextureRect = reader.find_child("ReportBadgeIcon", true, false) as TextureRect \
			if reader != null else null
		_check(reader != null and reader.is_visible_in_tree(), "%s: objective reader opens" % viewport_size)
		_check(icon != null and icon.is_visible_in_tree(), "%s: report icon is visible" % viewport_size)
		if icon == null or panel == null:
			continue
		var legend: Label = null
		for child in icon.get_parent().get_children():
			if child is Label and child.text == "Report":
				legend = child
				break
		_check(legend != null and legend.is_visible_in_tree(),
			"%s: visible Report label accompanies the icon" % viewport_size)
		if legend == null or not legend.is_visible_in_tree():
			continue
		var text_width: float = legend.get_theme_font("font").get_string_size(
			legend.text, HORIZONTAL_ALIGNMENT_LEFT, -1, legend.get_theme_font_size("font_size")).x
		var icon_rect: Rect2 = icon.get_global_rect()
		var legend_rect: Rect2 = legend.get_global_rect()
		_check(legend_rect.size.x + 0.5 >= text_width,
			"%s: Report label has room for its full text" % viewport_size)
		_check(legend_rect.position.x >= icon_rect.end.x and panel.get_global_rect().encloses(legend_rect),
			"%s: Report label fits beside the icon inside the reader" % viewport_size)


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
