extends RefCounted
## Registered artwork for the five stock dragon side roads. No gameplay state is written here.

const Board := preload("res://rules/board.gd")
const Objectives := preload("res://rules/frontier_objectives.gd")
const Road := preload("res://rules/road_wrinkles.gd")
const CastSprites := preload("res://presentation/cast/cast_sprites.gd")

const ART_DIR := "res://assets/dragon-side-roads/"
const SHIELD := Vector2i(5, 2)
const IRRIGATION_BOARD := "road_irrigation_board"
const FORD := Vector2i(3, 2)
const GRATES := [Vector2i(6, 0), Vector2i(6, 4)]
const SHELF := Vector2i(3, 1)
const STRIP := [Vector2i(2, 2), Vector2i(3, 2), Vector2i(4, 2)]
const FALL_STEMS := ["rockfall_spray", "rockfall_fall", "rockfall_settle"]
const FALL_BEAT_ENDS_MS := [130.0, 300.0, 480.0]
const FALL_DURATION_MS := 480.0
## y, center x, water half-width, opacity. Coordinates are relative to D1.
## The stone-lined artwork meets these approaches at the ends of D2 and D4.
const CHANNEL_SECTIONS := [
	Vector4(-20, 53, 23, 0), Vector4(-5, 51, 26, 0.52),
	Vector4(15, 48, 28, 1), Vector4(38, 45, 28, 1), Vector4(63, 47, 31, 1),
	Vector4(81, 49, 18, 1), Vector4(99, 48, 16, 1), Vector4(143, 46, 17, 1),
	Vector4(160, 46, 18, 1), Vector4(185, 47, 18, 1), Vector4(215, 47, 18, 1),
	Vector4(240, 45, 18, 1), Vector4(285, 43, 18, 1), Vector4(306, 43, 18, 1),
	Vector4(321, 43, 21, 1), Vector4(347, 48, 27, 1), Vector4(374, 47, 28, 1),
	Vector4(398, 45, 27, 1), Vector4(414, 46, 25, 0.56), Vector4(426, 48, 22, 0),
]
## Source pixel guides for the playable waist, identical in both registered images.
const FORD_WAIST_X := Vector2(64, 229)
const FORD_SOURCE_ROWS := [0.0, 90.0, 140.0, 240.0]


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
			if state.board_id == IRRIGATION_BOARD and state.get("ford_closure", {}).get("cells") == [FORD]:
				var dry := Board.passable(state, FORD)
				if dry or Board.tile(state, FORD).art_key == "water":
					var condition := "dry" if dry else "flooded"
					_add(view.props, "ford", FORD, condition, "ford_" + condition)
		"knock_before_opening":
			if _has_grate_entries(state):
				_add_grates(view, state, forecast)
		"scree_run":
			if _has_registered_scree(state):
				_add(view.props, "shelf", SHELF, "static", "scree_shelf")
				var strike := _strike_index(state, forecast.get("events", [])) if forecast.get("valid", false) else -1
				if strike >= 0:
					for cell: Vector2i in forecast.events[strike].positions:
						_add(view.effects, "warning", cell, "forecast", "scree_strip_edge")
		"bread_at_first_bell":
			var shelf := Vector2i(2, 1)
			var fall: Dictionary = state.get("rockfall", {})
			if state.encounter_id == "road_bread_at_first_bell" and state.board_id == "bread_delivery_lane" \
					and fall.get("trigger") == [shelf] and _is_strip(fall.get("strip", [])) \
					and Board.passable(state, shelf):
				_add(view.props, "shelf", shelf, "static", "scree_shelf")
		"make_an_example":
			if state.board_id == "frontier_field" and state.has("hunt_call"):
				var hero := Road.hunt_mark(state)
				if not hero.is_empty() and _add(view.effects, "hunt_mark", hero.position,
						"active", "enemy_order_mark", {"unit_id": hero.id}):
					view.suppressed_markers.append(hero.position)
	return view


## Map the actual crossing to D3 and project the original banks across its neighbors.
## The three UV bands cover the image exactly once. Only the waist switches
## texture; the two permanently wet arms share the flooded art in both states.
static func draw_irrigation_ford(canvas: CanvasItem, crossing: Texture2D, flooded: bool, tile: Vector2) -> void:
	var wet := crossing if flooded else _texture("ford_flooded")
	var pixels := crossing.get_size()
	var has_wet_arms := wet != null and wet.get_size() == pixels
	var width_per_pixel := tile.x / (FORD_WAIST_X.y - FORD_WAIST_X.x)
	var left := -FORD_WAIST_X.x * width_per_pixel
	var right := (pixels.x - FORD_WAIST_X.x) * width_per_pixel
	for band in range(FORD_SOURCE_ROWS.size() - 1):
		# Without registered wet art, leave the ribbon visible in D2 and D4.
		if band != 1 and not has_wet_arms:
			continue
		var top := tile.y * (band + 1)
		var bottom := top + tile.y
		var v0: float = FORD_SOURCE_ROWS[band] / pixels.y
		var v1: float = FORD_SOURCE_ROWS[band + 1] / pixels.y
		var texture := crossing if band == 1 else wet
		canvas.draw_polygon(PackedVector2Array([Vector2(left, top), Vector2(right, top),
			Vector2(right, bottom), Vector2(left, bottom)]), PackedColorArray([Color.WHITE]),
			PackedVector2Array([Vector2(0, v0), Vector2(1, v0), Vector2(1, v1), Vector2(0, v1)]), texture)


## Paint the continuous channel beneath the ford, deck and grid.
static func draw_irrigation_ribbon(canvas: CanvasItem, flooded: bool) -> void:
	var previous := PackedVector2Array()
	var previous_colors := PackedColorArray()
	for section: Vector4 in CHANNEL_SECTIONS:
		var y := section.x
		var center := section.y
		var radius := section.z
		var bank := 59.0 + sin(y * 0.057) * 3.0
		var distance_to_crossing := absf(y - 200.0)
		# Even the banks let the orchard path pass through at the ford's waist.
		var bank_alpha := smoothstep(10.0, 42.0, distance_to_crossing) * section.w
		# Keep the channel unchanged outside D3. The underlay fades beneath the
		# dry crossing, with no tint showing through its walkable center.
		var water_alpha := section.w if flooded else smoothstep(15.0, 40.0, distance_to_crossing) * section.w
		var points := PackedVector2Array([
			Vector2(center - bank, y), Vector2(center - bank + 15, y),
			Vector2(center - radius, y), Vector2(center - radius + 4, y),
			Vector2(center, y),
			Vector2(center + radius - 4, y), Vector2(center + radius, y),
			Vector2(center + bank - 13, y), Vector2(center + bank, y),
		])
		var colors := PackedColorArray([
			Color("#b19a60", 0), Color("#af9860", 0.40 * bank_alpha),
			Color("#6d6947", 0.66 * bank_alpha), Color("#4c6668", 0.93 * water_alpha),
			Color("#658484", 0.89 * water_alpha),
			Color("#4f686b", 0.93 * water_alpha), Color("#70704d", 0.63 * bank_alpha),
			Color("#a0955b", 0.38 * bank_alpha), Color("#b09a62", 0),
		])
		if not previous.is_empty():
			for i in range(1, points.size()):
				canvas.draw_polygon(PackedVector2Array([previous[i - 1], previous[i], points[i], points[i - 1]]),
					PackedColorArray([previous_colors[i - 1], previous_colors[i], colors[i], colors[i - 1]]))
		previous = points
		previous_colors = colors
	_draw_irrigation_current(canvas)


static func _draw_irrigation_current(canvas: CanvasItem) -> void:
	# Broken wash lines follow the channel; let the ford supply its own texture.
	for i in range(1, CHANNEL_SECTIONS.size()):
		var section: Vector4 = CHANNEL_SECTIONS[i - 1].lerp(CHANNEL_SECTIONS[i], 0.55)
		if section.w < 0.62 or (section.x > 80 and section.x < 320):
			continue
		var center := Vector2(section.y + sin(i * 2.3) * 6.0, section.x)
		var span := section.z * (0.35 + 0.08 * (i % 3))
		var shape := PackedVector2Array([center + Vector2(-span, 0), center + Vector2(-span * 0.4, -1),
			center + Vector2(span * 0.4, 0.5), center + Vector2(span, 0)])
		canvas.draw_polyline(shape, Color("#dbe0b8", 0.27), 1.1, true)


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
