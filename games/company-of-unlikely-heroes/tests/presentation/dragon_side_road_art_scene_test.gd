extends SceneTree
## Run: godot --headless --path games/company-of-unlikely-heroes --script res://tests/presentation/dragon_side_road_art_scene_test.gd
## Checks installed draw inputs in the real standalone battle. Graphical review
## is still needed for registration, layering, legibility, and animation feel.

const Board = preload("res://rules/board.gd")
const Road = preload("res://rules/road_wrinkles.gd")
const Objectives = preload("res://rules/frontier_objectives.gd")
const SideRoadArt = preload("res://presentation/battle/side_road_art.gd")
const CastCues = preload("res://presentation/cast/cast_cues.gd")
const CastPlayback = preload("res://presentation/cast/cast_playback.gd")
const CastSprites = preload("res://presentation/cast/cast_sprites.gd")
const Catalog = preload("res://content/catalog.gd")

const NORTH := Vector2i(6, 0)
const SOUTH := Vector2i(6, 4)
const STRIP := [Vector2i(2, 2), Vector2i(3, 2), Vector2i(4, 2)]
var failures: Array[String] = []
var viewport: SubViewport
var scene: Node
var board: Control
var missing_snapshot_reported := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	viewport = SubViewport.new()
	viewport.size = Vector2i(1280, 820)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	await _launch("slayers_yard_sale")
	_yard()
	await _launch("ditch_right_of_way")
	_ford()
	await _launch("knock_before_opening")
	_grates()
	await _launch("scree_run")
	_rockfall_multi_victim_timing()
	_rockfall()
	await _launch("make_an_example")
	_hunt()
	await _custom_catalog_boundaries()
	for mission in ["wrong_side_of_the_door", "empty_mountain"]:
		await _launch(mission)
		var view := _snapshot()
		_check(view.get("props", []).is_empty() and view.get("effects", []).is_empty(),
			mission + " has no side-road art")
		var story: Dictionary = board.call("story_tactical_snapshot")
		if mission == "wrong_side_of_the_door":
			var markers: Dictionary = scene.get("_objective_markers")
			_check(markers.values().any(func(row): return row.get("kind") == "plate")
				and markers.values().any(func(row): return row.get("kind") == "exit"),
				"Stock gate retains its plate and exit cues")
		else:
			_check(not story.get("entries", []).is_empty() and not story.get("props", []).is_empty(),
				"Dragon finale retains its installed entries and bell")
	for failure in failures:
		printerr("FAIL: ", failure)
	if failures.is_empty():
		print("PASS: dragon side-road art scene contracts")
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
	if board == null or not board.has_method("side_road_art_snapshot"):
		if not missing_snapshot_reported:
			_check(false, "Live board exposes side_road_art_snapshot() for installed draw rows")
			missing_snapshot_reported = true
		return {}
	var view: Variant = board.call("side_road_art_snapshot")
	_check(view is Dictionary, "Side-road draw snapshot is a dictionary")
	return view if view is Dictionary else {}


func _refresh() -> Dictionary:
	scene.call("_refresh")
	return _snapshot()


func _rows(view: Dictionary, collection: String, kind: String) -> Array:
	return view.get(collection, []).filter(func(row): return row.get("kind") == kind)


func _art(view: Dictionary, collection: String, kind: String, cell: Vector2i, state: Variant) -> Dictionary:
	var found := _rows(view, collection, kind).filter(func(row):
		return row.get("cell") == cell and row.get("state") == state \
			and row.get("texture") is Texture2D and not str(row.get("texture_path", "")).is_empty())
	_check(found.size() == 1, "%s %s at %s has one installed texture" % [kind, state, cell])
	if found.size() == 1:
		var stems := {"shield": ["yard_sale_shield"], "ford": ["ford_" + str(state)],
			"grate": ["roadside_grate"], "steam": ["roadside_early_puff", "roadside_steam"],
			"shelf": ["scree_shelf"], "warning": ["scree_strip_edge"],
			"rockfall": ["rockfall_spray", "rockfall_fall", "rockfall_settle"],
			"hunt_mark": ["enemy_order_mark"]}
		_check(str(found[0].texture_path).get_file().get_basename() in stems.get(kind, []),
			kind + " uses the approved installed image")
	return found[0] if found.size() == 1 else {}


func _yard() -> void:
	var state: Dictionary = scene.get("_state")
	var cell := Vector2i(5, 2)
	_art(_snapshot(), "props", "shield", cell, "static")
	_check(Board.passable(state, cell) and Board.is_vacant(state, cell),
		"Sale shield is decoration on the playable open F3, not an obstruction")


func _ford() -> void:
	var state: Dictionary = scene.get("_state")
	var cell := Vector2i(3, 2)
	var bridge := Vector2i(3, 4)
	var original_bridge := Board.passable(state, bridge)
	var dry := _art(_snapshot(), "props", "ford", cell, "dry")
	var markers: Dictionary = scene.get("_objective_markers")
	_check(markers.get(cell, {}).get("kind") == "ford", "Dry Ford has a live inspection marker")
	board.cell_hovered.emit(cell)
	_check("ford" in str(scene.get("_storybook_inspection")).to_lower()
		and "ford" in board.tooltip_text.to_lower(), "Dry Ford remains named in inspection and tooltip")
	if not board.has_method("tactical_badge_snapshot"):
		_check(false, "Ford exposes installed tactical badges")
	else:
		var badges: Variant = board.call("tactical_badge_snapshot")
		_check(badges is Array, "Ford badge snapshot is an Array")
		if badges is Array:
			_check(not badges.any(func(row): return row is Dictionary \
				and row.get("cell") == cell and row.get("glyph") == "F"),
				"Live Ford marker does not draw a generic F badge")
	state.round = 3
	Board.entity(state, "knight").position = cell
	Road.finish_round(state, [])
	_check(Board.passable(state, cell) and state.ford_closure.pending.has(cell),
		"Occupied D3 is still passable and pending")
	var pending := _art(_refresh(), "props", "ford", cell, "dry")
	_check(not dry.is_empty() and not pending.is_empty() and dry.texture == pending.texture,
		"Pending ford uses the identical dry texture")
	Board.entity(state, "knight").position = Vector2i(1, 1)
	state.round = 4
	Road.finish_round(state, [])
	var flooded := _art(_refresh(), "props", "ford", cell, "flooded")
	_check(not Board.passable(state, cell) and not flooded.is_empty() and not dry.is_empty()
		and flooded.texture != dry.texture, "Committed closure swaps to flooded artwork")
	_check(original_bridge and Board.passable(state, bridge), "D5 bridge stays passable")


func _grates() -> void:
	var state: Dictionary = scene.get("_state")
	for cell in [NORTH, SOUTH]:
		_art(_snapshot(), "props", "grate", cell, "calm")
		_check(Board.passable(state, cell), "Grate %s remains passable" % cell)
	var wave: Dictionary = Objectives.next_reinforcement_wave(state)
	_check(wave.get("round") == 3 and wave.get("cells") == [NORTH], "Opening schedule remains G1 round 3")
	_art(_snapshot(), "effects", "steam", NORTH, "active")
	_check(not _rows(_snapshot(), "effects", "steam").any(func(row): return row.get("cell") == SOUTH),
		"Only the scheduled grate steams")
	state.round = 3
	var next := _refresh()
	wave = Objectives.next_reinforcement_wave(state)
	_check(wave.get("round") == 5 and wave.get("cells") == [SOUTH], "Next schedule rotates to G5 round 5")
	for cell in [NORTH, SOUTH]:
		_art(next, "props", "grate", cell, "calm")
	_art(next, "effects", "steam", SOUTH, "active")
	_check(not _rows(next, "effects", "steam").any(func(row): return row.get("cell") == NORTH),
		"Past entry no longer steams")
	state.round = 4
	state.orders = {}
	Board.entity(state, "knight").position = SOUTH
	var before: Dictionary = scene.battle_snapshot().duplicate(true)
	_refresh()
	var plan: Dictionary = scene.get("_plan")
	_check(plan.get("valid", false) and not plan.get("events", []).any(func(event):
		return event.get("type") == "reserve_arrival" and event.get("position") == SOUTH),
		"Occupied G5 still skips its scheduled arrival")
	_check(scene.battle_snapshot() == before, "Schedule forecast does not commit the round")


func _rockfall_multi_victim_timing() -> void:
	# Use the live mission's real cast and rules, but own every victim position.
	var opening: Dictionary = scene.get("_state").duplicate(true)
	for unit: Dictionary in opening.units:
		unit.position = Vector2i(0, 0)
	var vent := Board.entity(opening, "scree_vent_north")
	var other := Board.entity(opening, "scree_vent_center")
	vent.position = STRIP[0]
	other.position = STRIP[1]
	vent.hp = 5
	other.hp = 5
	opening.rockfall.status = "armed"
	var after := opening.duplicate(true)
	var events: Array = []
	Road.finish_round(after, events)
	var damage := events.filter(func(event): return event.get("type") == "damage" \
		and event.get("target_id") in [vent.id, other.id])
	_check(damage.size() == 2 and Board.entity(after, vent.id).hp == 3 \
		and Board.entity(after, other.id).hp == 3, "Fixture produces two real rockfall HP writes")
	var board_beats := SideRoadArt.committed_beats(opening, events)
	var cues := CastCues.build(opening, after, events, true, board_beats)
	var art := CastSprites.new()
	art.load_manifest()
	_check(art.clip_for("mountain_vent_creature", "hit") != null \
		and cues.any(func(cue): return cue.get("unit_id") == vent.id \
			and cue.get("cast_key") == "mountain_vent_creature" \
			and cue.get("clip") == "hit"), "Fixture includes the packaged vent hit reaction")
	var playback := CastPlayback.new()
	playback.enqueue(cues, art)
	playback.advance(8000.0)
	var times := {}
	for beat: Dictionary in playback.presentation_beats():
		for effect: Dictionary in beat.get("effects", []):
			if effect.get("kind") == "side_road_rockfall":
				times["art"] = beat.offset
			elif effect.get("kind") == "damage" and effect.get("target_id") in [vent.id, other.id] \
					and not effect.get("hp_superseded", false):
				times[effect.target_id] = beat.offset
	_check(times.has("art") and times.has(vent.id) and times.has(other.id),
		"Playback emits the fall and both victim HP writes")
	if times.has("art") and times.has(vent.id) and times.has(other.id):
		_check(is_equal_approx(float(times.art), float(times[vent.id])) \
			and is_equal_approx(float(times.art), float(times[other.id])),
			"Both rockfall HP writes occur at the shared art onset: %s" % times)


func _rockfall() -> void:
	var state: Dictionary = scene.get("_state")
	var view := _snapshot()
	_art(view, "props", "shelf", Vector2i(3, 1), "static")
	_check(_rows(view, "effects", "rockfall").is_empty(), "Opening has no committed rockfall")
	# Stage the real direct move, not a synthetic strike event.
	state.orders = {}
	Board.entity(state, "knight").position = Vector2i(2, 1)
	var rules: Variant = scene.get("_rules")
	var planned: Dictionary = rules.choose_manual(state, "knight", "move", "3,1")
	scene.set("_planned_state", planned)
	var forecast := _refresh()
	var plan: Dictionary = scene.get("_plan")
	_check(plan.get("valid", false) and plan.get("events", []).any(func(event):
		return event.get("type") == "rockfall_strike"), "Shelf move forecasts a real strike")
	for cell in STRIP:
		_art(forecast, "effects", "warning", cell, "forecast")
	_check(_rows(forecast, "effects", "rockfall").is_empty(), "Forecast does not play the fall")
	scene.call("_commit")
	var beats := []
	# Small deterministic steps sample the board's actual playback, not a shadow timeline.
	for step in range(160):
		var rows := _rows(_snapshot(), "effects", "rockfall")
		for row in rows:
			if row.get("state") in [0, 1, 2] and row.get("state") not in beats:
				beats.append(row.get("state"))
			_check(row.get("cell") in STRIP and row.get("texture") is Texture2D,
				"Rockfall beat is textured and confined to C3–E3")
			if row.get("state") in [0, 1, 2]:
				var stems := ["rockfall_spray", "rockfall_fall", "rockfall_settle"]
				_check(str(row.get("texture_path", "")).get_file().get_basename() == stems[row.state],
					"Rockfall beat uses its approved drawing")
		board.call("_process", 0.05)
	_check(beats == [0, 1, 2], "One committed strike plays all three beats in order")
	_check(_rows(_snapshot(), "effects", "rockfall").is_empty(), "Rockfall clears after playback")
	var committed: Dictionary = scene.get("_state")
	for cell in STRIP:
		_check(Board.passable(committed, cell), "Rockfall leaves %s passable" % cell)
	_check(committed.rockfall.status == "spent", "Committed fall spends the single-use hazard")
	_art(_snapshot(), "props", "shelf", Vector2i(3, 1), "static")


func _hunt() -> void:
	var state: Dictionary = scene.get("_state")
	var target := Road.hunt_mark(state)
	_check(not target.is_empty(), "Caller designates a living hero")
	if target.is_empty():
		return
	var view := _snapshot()
	var mark := _art(view, "effects", "hunt_mark", target.position, "active")
	_check(_rows(view, "effects", "hunt_mark").size() == 1 and mark.get("unit_id") == target.id,
		"One mark names the designated hero")
	target.position = Vector2i(0, 0)
	mark = _art(_refresh(), "effects", "hunt_mark", target.position, "active")
	_check(mark.get("unit_id") == target.id, "Mark follows its hero")
	target.hp = 0
	_check(_rows(_refresh(), "effects", "hunt_mark").is_empty(), "Marked hero death clears the mark")
	target.hp = 1
	Board.entity(state, state.hunt_call.caller).hp = 0
	_check(_rows(_refresh(), "effects", "hunt_mark").is_empty(), "Caller death clears the mark")


func _custom_catalog_boundaries() -> void:
	# The custom catalog deliberately reuses stock IDs. Its ford is relocated,
	# and its Dragon wave is not announced unless show_schedule says so.
	var data: Dictionary = Catalog.read_default()
	data.erase("story_chains")
	preload("res://tests/fixtures/controlled_commission.gd").remove_story_reward_reports(data)
	for id in ["unreasonable_eviction", "modest_retirement", "empty_mountain", "one_last_flight"]:
		data.mission_reports.erase(id)
	data.boards.road_irrigation_board.zones.ford = [[2, 2]]
	data.missions.ditch_right_of_way.objective.text = "Defeat every opponent. The ford at C3 closes at the end of round 3."
	data.missions.unreasonable_eviction.objective = data.missions.ditch_right_of_way.objective.duplicate(true)
	data.missions.unreasonable_eviction.objective.text = "Defeat every opponent."
	for placement: Dictionary in data.encounters.dragon_eviction.placements:
		if placement.id in ["slayer_north", "slayer_south"]:
			placement.character = "goblin"
	var waves: Dictionary = data.encounters.dragon_eviction.reinforcements
	waves.erase("entries")
	waves.entry_cycle = [{"slayer_north": [6, 0], "slayer_south": [6, 4]}]
	waves.end_round = 9
	waves.show_schedule = false
	var path := ProjectSettings.globalize_path("user://ef_custom_%d_%d.json" % [
		OS.get_process_id(), Time.get_ticks_usec()])
	if not _write_catalog(path, data):
		return
	await _launch_custom("ditch_right_of_way", path)
	if board != null:
		var cell := Vector2i(2, 2)
		var state: Dictionary = scene.get("_state")
		var markers: Dictionary = scene.get("_objective_markers")
		_check(not scene.get("_uses_builtin_catalog"), "Ford fixture uses custom catalog")
		_check(markers.get(cell, {}).get("kind") == "ford" and Board.passable(state, cell),
			"Custom C3 has a live walkable ford marker")
		_check(_rows(_snapshot(), "props", "ford").is_empty(), "Custom ford has no stock ford artwork")
		board.cell_hovered.emit(cell)
		_check("ford" in str(scene.get("_storybook_inspection")).to_lower()
			and "ford" in board.tooltip_text.to_lower(), "Custom ford remains inspectable")
		if board.has_method("tactical_badge_snapshot"):
			var badges: Array = board.call("tactical_badge_snapshot")
			_check(badges.any(func(row): return row.get("cell") == cell and row.get("glyph") == "F"),
				"Custom ford without artwork retains its F badge")
		else:
			_check(false, "Custom ford exposes installed tactical badges")
	await _launch_custom("unreasonable_eviction", path)
	_check_custom_wave(false)
	waves.show_schedule = true
	if _write_catalog(path, data):
		await _launch_custom("unreasonable_eviction", path)
		_check_custom_wave(true)
	_check(DirAccess.remove_absolute(path) == OK, "Remove custom E/F catalog fixture")


func _write_catalog(path: String, data: Dictionary) -> bool:
	var errors := Catalog.validate(data)
	_check(errors.is_empty(), "Custom E/F fixture validates: " + "\n".join(errors))
	if not errors.is_empty():
		return false
	var file := FileAccess.open(path, FileAccess.WRITE)
	_check(file != null, "Write custom E/F catalog fixture")
	if file == null:
		return false
	file.store_string(JSON.stringify(data))
	file.close()
	return true


func _launch_custom(mission: String, path: String) -> void:
	if is_instance_valid(scene):
		scene.queue_free()
		await process_frame
	scene = load("res://main.tscn").instantiate()
	scene.configure_launch(PackedStringArray(["--mission=" + mission, "--content=" + path]))
	viewport.add_child(scene)
	await process_frame
	await process_frame
	board = scene.find_child("BridgeBoard", true, false) as Control
	_check(scene.current_screen() == "battle" and board != null, mission + " custom catalog opens")


func _check_custom_wave(announced: bool) -> void:
	if board == null:
		return
	var state: Dictionary = scene.get("_state")
	_check(not scene.get("_uses_builtin_catalog"), "Dragon same-ID fixture uses custom catalog")
	var wave := Objectives.next_reinforcement_wave(state)
	_check(wave.get("cells") == [NORTH, SOUTH] and wave.get("round") == 3,
		"Custom fixture owns a real upcoming wave at G1 and G5")
	_check(Objectives.shows_reinforcement_schedule(state) == announced,
		"Custom wave schedule visibility matches the fixture")
	var badges: Array = board.call("tactical_badge_snapshot") if board.has_method("tactical_badge_snapshot") else []
	for cell: Vector2i in [NORTH, SOUTH]:
		var found := badges.any(func(row): return row.get("cell") == cell and row.get("glyph") == "E")
		_check(found == announced, "Custom %s wave E visibility at %s" % ["announced" if announced else "unannounced", cell])
		board.cell_hovered.emit(cell)
		var inspection := str(scene.get("_storybook_inspection")).to_lower()
		var tooltip := board.tooltip_text.to_lower()
		_check(("enemy entry" in inspection) == announced and ("enemy entry" in tooltip) == announced,
			"Custom %s wave inspection and tooltip at %s" % ["announced" if announced else "unannounced", cell])


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
