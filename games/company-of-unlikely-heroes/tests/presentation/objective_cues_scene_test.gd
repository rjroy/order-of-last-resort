extends SceneTree

# Run: godot --headless --path games/company-of-unlikely-heroes --script res://tests/presentation/objective_cues_scene_test.gd
# Fixed missions use the same public launch path as standalone play.
var rules = preload("res://rules/rules.gd").new()
var failures: Array[String] = []
var scene: Node


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _launch("wrong_side_of_the_door")
	if scene != null and scene.has_method("current_screen") and scene.current_screen() == "battle":
		_check_marker("plate", "plate")
	await _launch("bridge_is_out")
	if scene != null and scene.has_method("current_screen") and scene.current_screen() == "battle":
		_check_marker("exit", "exit")
		await _check_bridge_forecast()
	if failures.is_empty():
		print("PASS: objective cues scene")
	else:
		for failure in failures:
			push_error("FAIL: " + failure)
	quit(0 if failures.is_empty() else 1)


func _launch(mission: String) -> void:
	if is_instance_valid(scene):
		scene.queue_free()
		await process_frame
	scene = load("res://main.tscn").instantiate()
	if not scene.has_method("configure_launch"):
		_check(false, mission + " main scene exposes launch configuration")
		scene.free()
		scene = null
		return
	var args := PackedStringArray(["--mission=" + mission])
	if mission == "bridge_is_out":
		# Let the saboteur reach the bridge instead of the Caster blasting it.
		args.append("--loadout=wizard:order=order_cautious")
	scene.configure_launch(args)
	root.add_child(scene)
	current_scene = scene
	await process_frame
	await process_frame
	_check(scene.current_screen() == "battle", mission + " launches into battle")


func _check_marker(field: String, expected_kind: String) -> void:
	var state: Dictionary = scene.battle_snapshot()
	var cell: Vector2i = state.objective[field]
	_check_cell_marker(state, cell, expected_kind)


func _check_cell_marker(state: Dictionary, cell: Vector2i, expected_kind: String) -> void:
	var board := scene.find_child("BridgeBoard", true, false) as Control
	var markers_node := scene.find_child("ObjectiveMarkers", true, false) as Control
	var ink := scene.find_child("StorybookInk", true, false) as Control
	if board == null:
		_check(false, "Book board exposes visible objective markers")
		return
	var markers: Dictionary = rules.objective_markers(state)
	var marker: Dictionary = markers.get(cell, {})
	_check(not expected_kind.is_empty() and marker.get("kind") == expected_kind,
		"Named objective cell has the expected marker kind")
	if markers_node != null:
		_check(markers_node.is_visible_in_tree() and markers_node.get_meta("markers", {}) == markers,
			"Visible board marker layer displays the current objective markers")
	else:
		var landmarks: Array = ink.get("_cues").get("landmarks", []) if ink != null else []
		_check(ink != null and ink.is_visible_in_tree() and landmarks.any(
			func(mark: Dictionary) -> bool: return mark.get("cell") == cell and mark.get("kind") == expected_kind),
			"Visible book artwork marks the objective cell")
	board.cell_hovered.emit(cell)
	var description := _visible_text()
	_check(not str(marker.get("label", "")).is_empty()
		and str(marker.get("label", "")).to_lower() in description,
		"Inspecting the marked cell visibly explains the objective marker")


func _check_bridge_forecast() -> void:
	var commit := scene.find_child("Commit", true, false) as BaseButton
	var forecast_button := scene.find_child("ForecastDetails", true, false) as BaseButton
	if commit == null or forecast_button == null or not forecast_button.is_visible_in_tree():
		_check(false, "Book exposes forecast and commit controls")
		return
	forecast_button.pressed.emit()
	await process_frame
	var saw_crack := false
	var saw_drop := false
	# Observe the authored saboteur's forecast, then the committed bridge state.
	for attempt in range(6):
		var before: Dictionary = scene.battle_snapshot()
		var plan: Dictionary = scene.get("_plan")
		if not plan.get("valid", false):
			_check(false, "Bridge forecast is valid")
			return
		var hits: Array = plan.get("events", []).filter(func(event: Dictionary) -> bool:
			return event.get("type") == "bridge_hit")
		for hit: Dictionary in hits:
			_check(str(hit.get("text", "")).to_lower() in _visible_text()
				and not str(hit.get("text", "")).is_empty(),
				"Visible forecast names the attacked bridge cell and its result")
		_check(scene.battle_snapshot() == before, "Forecast does not commit the round")
		if commit.disabled or not commit.is_visible_in_tree():
			break
		commit.pressed.emit()
		await process_frame
		var after: Dictionary = scene.battle_snapshot()
		for hit: Dictionary in hits:
			var cell: Vector2i = hit.position
			if hit.get("dropped", false):
				_check(not rules.tile_definition(after, cell).get("passable", true),
					"Committed dropped cell is impassable")
				var tile: Dictionary = rules.tile_definition(after, cell)
				_check(scene.get("_painted_cells").get(cell) == tile.get("art_key")
					and scene.get("_tile_labels").get(cell) == tile.get("label"),
					"Board displays the dropped cell's terrain and inspection label")
				saw_drop = true
			else:
				_check(rules.tile_definition(after, cell).get("passable", false),
					"Committed cracked cell remains passable")
				_check_cell_marker(after, cell, "collapse")
				saw_crack = true
		if scene.current_screen() != "battle":
			break
		if saw_crack and saw_drop:
			break
	_check(saw_crack and saw_drop, "Bridge opening forecasts and commits a crack and a drop")


func _visible_text() -> String:
	var text := PackedStringArray()
	for control in scene.find_children("*", "Control", true, false):
		if control.is_visible_in_tree() and (control is Label or control is BaseButton):
			text.append(str(control.text).to_lower())
	return "\n".join(text)


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
