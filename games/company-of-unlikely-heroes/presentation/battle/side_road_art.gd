extends RefCounted
## Registered artwork for the five stock dragon side roads. No gameplay state is written here.

const Board := preload("res://rules/board.gd")
const Objectives := preload("res://rules/frontier_objectives.gd")
const Road := preload("res://rules/road_wrinkles.gd")
const CastSprites := preload("res://presentation/cast/cast_sprites.gd")

const ART_DIR := "res://assets/dragon-side-roads/"
const SHIELD := Vector2i(5, 2)
const FORD := Vector2i(3, 2)
const GRATES := [Vector2i(6, 0), Vector2i(6, 4)]
const SHELF := Vector2i(3, 1)
const STRIP := [Vector2i(2, 2), Vector2i(3, 2), Vector2i(4, 2)]
const FALL_STEMS := ["rockfall_spray", "rockfall_fall", "rockfall_settle"]
const FALL_BEAT_ENDS_MS := [130.0, 300.0, 480.0]
const FALL_DURATION_MS := 480.0


static func build(state: Dictionary, forecast: Dictionary) -> Dictionary:
	if state.objective.handler != "defeat_all":
		return {}
	var view := {"props": [], "effects": [], "suppressed_markers": []}
	match state.mission_id:
		"slayers_yard_sale":
			if state.encounter_id == "road_slayers_yard_sale" and state.board_id == "frontier_field" \
					and Board.passable(state, SHIELD):
				_add(view.props, "shield", SHIELD, "static", "yard_sale_shield")
		"ditch_right_of_way":
			if state.board_id == "road_irrigation_board" and state.get("ford_closure", {}).get("cells") == [FORD]:
				var dry := Board.passable(state, FORD)
				if dry or Board.tile(state, FORD).art_key == "water":
					var condition := "dry" if dry else "flooded"
					_add(view.props, "ford", FORD, condition, "ford_" + condition)
		"knock_before_opening":
			if _has_grate_entries(state):
				_add_grates(view, state, forecast)
		"scree_run":
			if _has_registered_scree(state):
				if _add(view.props, "shelf", SHELF, "static", "scree_shelf"):
					view.suppressed_markers.append(SHELF)
				var strike := _strike_index(state, forecast.get("events", [])) if forecast.get("valid", false) else -1
				if strike >= 0:
					for cell: Vector2i in forecast.events[strike].positions:
						_add(view.effects, "warning", cell, "forecast", "scree_strip_edge")
		"make_an_example":
			if state.board_id == "frontier_field" and state.has("hunt_call"):
				var hero := Road.hunt_mark(state)
				if not hero.is_empty() and _add(view.effects, "hunt_mark", hero.position,
						"active", "enemy_order_mark", {"unit_id": hero.id}):
					view.suppressed_markers.append(hero.position)
	return view


static func _has_grate_entries(state: Dictionary) -> bool:
	if state.board_id != "dragon_empty_mountain_board" or not Objectives.shows_reinforcement_schedule(state):
		return false
	var waves: Dictionary = state.catalog.defs.encounters[state.encounter_id].reinforcements
	var thresholds := {}
	for entries: Dictionary in waves.entry_cycle:
		for coordinates: Array in entries.values():
			var cell := Vector2i(int(coordinates[0]), int(coordinates[1]))
			if cell not in GRATES or not Board.passable(state, cell):
				return false
			thresholds[cell] = true
	return thresholds.size() == GRATES.size()


static func _add_grates(view: Dictionary, state: Dictionary, forecast: Dictionary) -> void:
	var grates := {}
	for cell: Vector2i in GRATES:
		if _add(view.props, "grate", cell, "calm", "roadside_grate"):
			grates[cell] = true
	var wave := Objectives.next_reinforcement_wave(state)
	for cell: Vector2i in wave.get("cells", []):
		if not grates.has(cell):
			continue
		var arrival: bool = wave.round == state.round + 1 and forecast.get("valid", false) \
			and forecast.events.any(func(event: Dictionary) -> bool:
				return event.type == "reserve_arrival" and event.get("position") == cell \
					and event.get("round") == wave.round)
		_add(view.effects, "steam", cell, "active", "roadside_steam" if arrival else "roadside_early_puff")


static func _has_registered_scree(state: Dictionary) -> bool:
	var fall: Dictionary = state.get("rockfall", {})
	return state.mission_id == "scree_run" and state.board_id == "road_scree_board" \
		and state.objective.handler == "defeat_all" and fall.get("trigger") == [SHELF] \
		and _is_strip(fall.get("strip", [])) and Board.passable(state, SHELF)


static func _is_strip(cells: Array) -> bool:
	return cells.size() == STRIP.size() and STRIP.all(func(cell): return cell in cells)


static func _strike_index(state: Dictionary, events: Array) -> int:
	for index in events.size():
		var event: Dictionary = events[index]
		if event.type == "rockfall_strike" and event.get("round") == state.round \
				and _is_strip(event.get("positions", [])):
			return index
	return -1


## The board effect enters the cast queue at the rules event, not at Commit or a redraw.
static func committed_beats(state: Dictionary, events: Array) -> Dictionary:
	if not _has_registered_scree(state):
		return {}
	var index := _strike_index(state, events)
	if index < 0 or FALL_STEMS.any(func(stem): return _texture(stem) == null):
		return {}
	return {index: {"kind": "side_road_rockfall", "target_id": "", "timing": "round_end",
		"positions": events[index].positions.duplicate()}}


static func rockfall_rows(cells: Array, elapsed_ms: float) -> Array:
	var rows := []
	for beat in FALL_BEAT_ENDS_MS.size():
		if elapsed_ms < FALL_BEAT_ENDS_MS[beat]:
			for cell: Vector2i in cells:
				_add(rows, "rockfall", cell, beat, FALL_STEMS[beat])
			break
	return rows


static func _add(rows: Array, kind: String, cell: Vector2i, state: Variant, stem: String,
		extras: Dictionary = {}) -> bool:
	var texture := _texture(stem)
	if texture == null:
		return false
	rows.append({"kind": kind, "cell": cell, "state": state,
		"texture_path": ART_DIR + stem + ".png", "texture": texture}.merged(extras))
	return true


static func _texture(stem: String) -> Texture2D:
	var path := ART_DIR + stem + ".png"
	return CastSprites.load_texture(path) if ResourceLoader.exists(path, "Texture2D") or FileAccess.file_exists(path) else null
