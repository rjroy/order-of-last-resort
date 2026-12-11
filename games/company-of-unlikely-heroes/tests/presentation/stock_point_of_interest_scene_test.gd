extends SceneTree
## Run: godot --headless --path games/company-of-unlikely-heroes --script res://tests/presentation/stock_point_of_interest_scene_test.gd
## Checks installed draw inputs and rules, not the legibility of the artwork.

const Board = preload("res://rules/board.gd")
const Rules = preload("res://rules/rules.gd")
const CastSprites = preload("res://presentation/cast/cast_sprites.gd")

const SHELF_ART := "res://assets/dragon-side-roads/scree_shelf.png"
const CONTROL := Vector2i(3, 2)
const PASSAGE := [Vector2i(4, 2), Vector2i(5, 2), Vector2i(6, 2)]

var failures: Array[String] = []
var viewport: SubViewport
var scene: Node
var board: Control
var star_icon: Texture2D


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	viewport = SubViewport.new()
	viewport.size = Vector2i(1280, 820)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	for spec in [
		["bread_at_first_bell", Vector2i(2, 1)],
		["scree_run", Vector2i(3, 1)],
	]:
		await _launch(spec[0])
		if board != null:
			_check_shelf(spec[0], spec[1])
	await _launch("noble_villainy")
	if board != null:
		_check_noble()
		await _check_noble_headline()
	await _launch("the_long_way_round")
	if board != null:
		_check_approaches()
	for failure in failures:
		printerr("FAIL: ", failure)
	if failures.is_empty():
		print("PASS: stock point-of-interest scene contracts")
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


func _props() -> Array:
	var rows: Array = []
	for property in ["_side_road_art", "_stock_mission_props"]:
		var view: Variant = board.get(property)
		_check(view is Dictionary, "Board exposes applied " + property)
		if view is Dictionary:
			rows.append_array(view.get("props", []))
	return rows


func _badges() -> Array:
	if not board.has_method("tactical_badge_snapshot"):
		_check(false, "Board exposes tactical badge draw inputs")
		return []
	var rows: Variant = board.call("tactical_badge_snapshot")
	_check(rows is Array, "Tactical badge draw inputs are an array")
	return rows if rows is Array else []


func _at(rows: Array, cell: Vector2i) -> Array:
	return rows.filter(func(row): return row is Dictionary and row.get("cell") == cell)


func _star(rows: Array, cell: Vector2i, label: String) -> void:
	var found := _at(rows, cell)
	_check(found.size() == 1 and found[0].get("icon") is Texture2D
		and str(found[0].get("glyph", "")).is_empty(),
		label + ": one picture star, not a letter or hazard, is drawn at the point")
	if found.size() == 1 and found[0].get("icon") is Texture2D:
		if star_icon == null:
			star_icon = found[0].icon
		else:
			_check(found[0].icon == star_icon, label + ": uses the shared point-of-interest icon")


func _check_shelf(mission: String, trigger: Vector2i) -> void:
	var state: Dictionary = scene.get("_state")
	var fall: Dictionary = state.get("rockfall", {})
	_check(fall.get("trigger", []) == [trigger], mission + ": trigger remains on its authored cell")
	var shelf_rows: Array = _props().filter(func(row):
		return row is Dictionary and row.get("kind") == "shelf" and row.get("cell") == trigger)
	var shelf_texture := CastSprites.load_texture(SHELF_ART)
	_check(shelf_rows.size() == 1 and shelf_texture != null
		and shelf_rows[0].get("texture") == shelf_texture,
		mission + ": the actual shelf prop uses the existing Scree texture at the trigger")
	var badges := _badges()
	_star(badges, trigger, mission)
	var strip: Array = fall.get("strip", [])
	_check(not strip.is_empty() and trigger not in strip, mission + ": hazard strip is distinct from trigger")
	for cell: Vector2i in strip:
		var rows := _at(badges, cell)
		_check(rows.size() == 1 and rows[0].get("glyph") == "!",
			"%s: hazard strip %s has one ! badge" % [mission, cell])
	_check(Board.passable(state, trigger), mission + ": shelf remains passable")
	fall["status"] = "spent"
	scene.call("_refresh")
	badges = _badges()
	for cell: Vector2i in [trigger] + strip:
		_check(_at(badges, cell).is_empty(),
			"%s: spent rockfall removes the badge at %s" % [mission, cell])


func _check_noble() -> void:
	var state: Dictionary = scene.get("_state")
	var objective: Dictionary = state.get("objective", {})
	_check(objective.get("handler") == "stair_control" and objective.get("control") == CONTROL
		and objective.get("passage") == PASSAGE, "Noble retains the D3 control and E3–G3 passage")
	var before: Dictionary = state.duplicate(true)
	var rules := Rules.new()
	var targets: Array = rules.targets(state, "knight", "knight_push")
	var passable := {}
	for cell: Vector2i in [CONTROL] + PASSAGE:
		passable[cell] = Board.passable(state, cell)
	scene.call("_refresh")
	var props := _props()
	var footing: Array = props.filter(func(row):
		return row is Dictionary and row.get("kind") == "holding_place" \
			and row.get("cell") == CONTROL and row.get("texture") is Texture2D)
	_check(footing.size() == 1, "Noble draws one textured holding-place footing at D3")
	var passage: Array = props.filter(func(row):
		return row is Dictionary and row.get("kind") == "passage" \
			and row.get("cells") == PASSAGE and row.get("texture") is Texture2D)
	_check(passage.size() == 1, "Noble draws one registered continuous E3–G3 passage")
	var badges := _badges()
	_star(badges, CONTROL, "Noble D3")
	for cell: Vector2i in PASSAGE:
		_check(not _at(badges, cell).any(func(row): return row.get("glyph") == "D"),
			"Noble passage %s has no individual D badge" % cell)
		_check(Board.passable(state, cell) == passable[cell], "Noble passage passability unchanged at %s" % cell)
	_check(Board.passable(state, CONTROL) == passable[CONTROL], "Noble control passability unchanged")
	_check(state == before and rules.targets(state, "knight", "knight_push") == targets,
		"Noble presentation refresh leaves state, progress and direct targets unchanged")


func _check_noble_headline() -> void:
	var state: Dictionary = scene.get("_state")
	var knight := Board.entity(state, "knight")
	var archer := Board.entity(state, "stair_archer")
	_check(not knight.is_empty() and not archer.is_empty(), "Noble headline fixture has its Knight and Archer")
	if knight.is_empty() or archer.is_empty():
		return
	knight.position = CONTROL
	state.objective.held_turns = 0
	var page: Control = scene.get("_storybook_page")
	var headline: Label = page.get("_objective")
	var read_button: Button = page.get("_objective_read")
	_check(headline != null and read_button != null, "Noble exposes its live objective headline and reader")
	if headline == null or read_button == null:
		return
	for dimensions: Vector2i in [Vector2i(1280, 820), Vector2i(960, 615)]:
		viewport.size = dimensions
		for blocked: bool in [true, false]:
			# The Archer occupies F3 only in the contested fixture.
			archer.position = Vector2i(5, 2) if blocked else Vector2i(5, 3)
			scene.set("_planned_state", state.duplicate(true))
			scene.call("_refresh")
			await process_frame
			await process_frame
			var condition := "blocked" if blocked else "clear"
			var text := headline.text
			_check(headline.is_visible_in_tree() and "0/2" in text \
				and "Control held" in text and condition in text,
				"Noble %s at %s exposes the committed count, held control and passage state" % [condition, dimensions])
			var font := headline.get_theme_font("font")
			var font_size := headline.get_theme_font_size("font_size")
			var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			_check(headline.size.x > 0.0 and width <= headline.size.x,
				"Noble %s at %s fits the entire headline and live status (%.1f / %.1f px)" \
					% [condition, dimensions, width, headline.size.x])
			_check(read_button.is_visible_in_tree() and not page.is_objective_reader_open(),
				"Noble %s at %s keeps full objective reading opt-in" % [condition, dimensions])
	read_button.pressed.emit()
	await process_frame
	_check(page.is_objective_reader_open(), "Noble full objective opens on request")
	var copy: Label = page.get("_objective_copy")
	_check(copy != null and "two consecutive" in copy.text.to_lower(),
		"Noble reader retains the full two-round condition")
	page.call("_close_objective_reader")
	viewport.size = Vector2i(1280, 820)


func _check_approaches() -> void:
	var state: Dictionary = scene.get("_state")
	var props := _props()
	var badges := _badges()
	for spec in [[Vector2i(1, 0), "top"], [Vector2i(3, 4), "bottom"]]:
		var cell: Vector2i = spec[0]
		var rows: Array = props.filter(func(row):
			return row is Dictionary and row.get("kind") == "approach" \
				and row.get("cell") == cell and row.get("edge") == spec[1] \
				and row.get("texture") is Texture2D)
		_check(rows.size() == 1, "Long Way Round %s draws an approach facing the %s boundary" % [cell, spec[1]])
		var entries: Array = _at(badges, cell).filter(func(row): return row.get("glyph") == "E")
		_check(entries.size() == 1, "Long Way Round %s retains one E badge" % cell)
		_check(Board.passable(state, cell), "Long Way Round %s remains passable" % cell)


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
