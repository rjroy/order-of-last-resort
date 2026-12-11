extends RefCounted
## Selects stock objective artwork without changing rules or inspection markers.

const CastSprites := preload("res://presentation/cast/cast_sprites.gd")
const Board := preload("res://rules/board.gd")
const Objectives := preload("res://rules/frontier_objectives.gd")
const ContentObjectives := preload("res://content/objectives.gd")

const ART_DIR := "res://assets/stock-mission-props/"
const TRAGEDY_WAGON := "res://assets/underneath-tactical/tragedy-estate/wagon.png"
const TRUTH_BOOKCASE := "res://assets/underneath-tactical/truth-storehouse/bookcase.png"
const TRUTH_REPORT := "res://assets/underneath-tactical/truth-storehouse/report-scrolls.png"
const TRUTH_BOOKCASE_IDS := ["truth_crate_b", "truth_crate_c", "truth_crate_d", "truth_crate_e", "truth_crate_f"]
const GOAL := Vector2i(6, 2)
const CIRCLES := [Vector2i(2, 1), Vector2i(3, 2), Vector2i(2, 3)]
const PEN := [Vector2i(5, 1), Vector2i(5, 2), Vector2i(5, 3),
	Vector2i(6, 0), Vector2i(6, 1), Vector2i(6, 2), Vector2i(6, 3), Vector2i(6, 4)]
const NOBLE_CONTROL := Vector2i(3, 2)
const NOBLE_PASSAGE := [Vector2i(4, 2), Vector2i(5, 2), Vector2i(6, 2)]
const ENTRY_HANDLERS := {
	"hold_the_line": "survive",
	"unfortunate_ritual": "ritual",
	"wrong_side_of_the_door": "pressure_gate",
	"company_rescue": "escort",
	"dont_wake_the_giant": "treasure_noise",
	"last_wagon": "wagon",
	"bridge_is_out": "sabotaged_bridge",
}

## The bell belongs to the committed corpse, not to its forecast or tile occupancy.
static func pending_corpse_rise(state: Dictionary) -> Dictionary:
	if state.get("mission_id") != "empty_helmets" or state.get("outcome") != "ongoing":
		return {}
	var objective: Dictionary = state.get("objective", {})
	var bell: Dictionary = objective.get("corpse_bell", {})
	var cell: Variant = bell.get("position")
	var id: Variant = bell.get("corpse_id")
	var due: Variant = bell.get("due_round")
	if objective.get("handler") != "defeat_all" or bell.get("spent", false) \
			or not cell is Vector2i or not id is String or id.is_empty() \
			or not due is int or due < state.get("round", 0):
		return {}
	if not Board.corpses(state, {}).any(func(corpse: Dictionary) -> bool:
			return corpse.id == id and corpse.position == cell):
		return {}
	return {"cell": cell, "corpse_id": id, "round": due,
		"detail": "Bell pending: a soldier may rise from this corpse at the end of round %d if the corpse remains and the tile is clear." % due}


## Separate from objective markers: entries never change terrain or inspection targets.
static func entry_cues(state: Dictionary, forecast: Dictionary) -> Array:
	var mission: String = state.get("mission_id", "")
	var objective: Dictionary = state.get("objective", {})
	if state.get("outcome") != "ongoing" or not ENTRY_HANDLERS.has(mission) \
			or objective.get("handler") != ENTRY_HANDLERS[mission]:
		return []
	var rows: Array = []
	if mission == "bridge_is_out":
		var entry: Variant = objective.get("entry")
		if entry is Vector2i:
			rows.append({"cell": entry, "kind": "saboteur", "round": 0, "blocked": false,
				"detail": "Saboteur approach: enters when eligible and the entry is clear."})
		return rows
	if mission == "hold_the_line":
		if state.round >= objective.turns:
			return rows
		var next_round := 0
		for reserve: Dictionary in objective.get("reserves", []):
			var due: int = reserve.reserve_round
			if due <= state.round:
				_add_entry(rows, reserve.position, "waiting", 0, false)
			elif due <= objective.turns and (next_round == 0 or due < next_round):
				next_round = due
		for reserve: Dictionary in objective.get("reserves", []):
			if reserve.reserve_round == next_round:
				_add_entry(rows, reserve.position, "scheduled", next_round, false)
		return rows
	var wave := Objectives.next_reinforcement_wave(state)
	if wave.is_empty():
		return rows
	var result: Dictionary = forecast.get("result", {})
	var attempted: bool = forecast.get("valid", false) and wave.round == state.round + 1 \
		and result.get("outcome") == "ongoing" and result.get("round") == wave.round \
		and result.get("reinforcement_round") == wave.round
	for cell: Vector2i in wave.cells:
		var blocked := false
		if attempted:
			var arrived: bool = forecast.get("events", []).any(func(event: Dictionary) -> bool:
				return event.get("type") == "reserve_arrival" and event.get("round") == wave.round \
					and event.get("position") == cell)
			blocked = not arrived and not Board.is_vacant(result, cell)
		_add_entry(rows, cell, "scheduled", wave.round, blocked)
	return rows


static func _add_entry(rows: Array, cell: Vector2i, kind: String, round_number: int, blocked: bool) -> void:
	if rows.any(func(row): return row.cell == cell and row.kind == kind):
		return
	var detail := "Enemy reserve waiting for this entry to clear."
	if kind == "scheduled":
		detail = "Enemy entry in round %d if clear." % round_number
		if blocked:
			detail = "Enemy entry in round %d: forecast blocked; this arrival is skipped." % round_number
	rows.append({"cell": cell, "kind": kind, "round": round_number, "blocked": blocked, "detail": detail})


static func build(state: Dictionary, forecast: Dictionary = {}) -> Dictionary:
	var view := {"props": [], "suppressed_markers": []}
	var objective: Variant = state.get("objective")
	if not objective is Dictionary:
		return view
	match state.get("mission_id"):
		"noble_villainy":
			if state.get("encounter_id") == "noble_stair" and state.get("board_id") == "noble_stair" \
					and objective.get("handler") == "stair_control" \
					and objective.get("control") == NOBLE_CONTROL \
					and objective.get("passage") == NOBLE_PASSAGE \
					and Board.passable(state, NOBLE_CONTROL) \
					and NOBLE_PASSAGE.all(func(cell): return Board.passable(state, cell)):
				var footing := _row("holding_place", NOBLE_CONTROL, "noble-villainy-d3-footing")
				if not footing.is_empty():
					view.props.append(footing)
				var passage := _row("passage", NOBLE_PASSAGE[0], "noble-villainy-e3-g3-passage-edge")
				if not passage.is_empty():
					passage["cells"] = NOBLE_PASSAGE.duplicate()
					view.props.append(passage)
					view.suppressed_markers.append_array(NOBLE_PASSAGE)
		"the_long_way_round":
			if _has_detour_approaches(state, objective):
				for spec in [[Vector2i(1, 0), "top"], [Vector2i(3, 4), "bottom"]]:
					var approach := _row("approach", spec[0], "long-way-round-approach")
					if not approach.is_empty():
						approach["edge"] = spec[1]
						view.props.append(approach)
		"bringing_this_to_an_beginning":
			if state.get("board_id") == "beginning_stair" and objective.get("handler") == "stair_pursuit":
				# Retain the inspection markers, but don't stamp every solid stair with "!".
				view.suppressed_markers.append_array(objective.stairs)
				var predicted: Array[Vector2i] = []
				if state.get("outcome") == "ongoing" and forecast.get("valid", false):
					for event: Dictionary in forecast.get("events", []):
						if event.get("type") == "collapse" and event.get("position") in objective.stairs:
							predicted.append(event.position)
				view["forecast_stair_breaks"] = predicted
		"preventing_a_tragedy":
			if state.get("board_id") == "tragedy_estate" and objective.get("handler") == "intervention":
				_add_tragedy_wagons(view, state)
		"learning_the_truth":
			if state.get("board_id") == "truth_storehouse" and objective.get("handler") == "report_race":
				_add_truth_bookcases(view, state)
				var cell: Variant = objective.get("report_position")
				if objective.get("report_carrier") == "" and cell is Vector2i:
					var texture := CastSprites.load_texture(TRUTH_REPORT)
					if texture != null:
						view.props.append({"kind": "truth_report", "cell": cell, "texture": texture,
							"texture_path": TRUTH_REPORT})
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


static func _has_detour_approaches(state: Dictionary, objective: Dictionary) -> bool:
	if state.get("encounter_id") != "road_the_long_way_round" or state.get("board_id") != "frontier_field" \
			or objective.get("handler") != "defeat_all":
		return false
	var encounter: Dictionary = state.catalog.defs.get("encounters", {}).get("road_the_long_way_round", {})
	var waves: Dictionary = encounter.get("reinforcements", {})
	var cycle: Array = waves.get("entry_cycle", [])
	if not waves.get("show_schedule", false) or cycle.size() != 1:
		return false
	var entries: Dictionary = cycle[0]
	if entries.size() != 2 or not entries.has("detour_grunt") or not entries.has("detour_archer"):
		return false
	# Catalog validation requires in-bounds integer coordinates, including JSON floats.
	return ContentObjectives.position(entries.detour_grunt) == Vector2i(1, 0) \
		and ContentObjectives.position(entries.detour_archer) == Vector2i(3, 4) \
		and Board.passable(state, Vector2i(1, 0)) and Board.passable(state, Vector2i(3, 4))


static func _add_tragedy_wagons(view: Dictionary, state: Dictionary) -> void:
	var texture := CastSprites.load_texture(TRAGEDY_WAGON)
	if texture == null:
		return
	for id in ["tragedy_wagon", "tragedy_wagon_west", "tragedy_wagon_east"]:
		var wagon := Board.entity(state, id)
		if Board.alive(wagon):
			view.props.append({"kind": "blocking_wagon", "cell": wagon.position, "texture": texture,
				"texture_path": TRAGEDY_WAGON, "obstacle_id": wagon.id})


static func _add_truth_bookcases(view: Dictionary, state: Dictionary) -> void:
	var texture := CastSprites.load_texture(TRUTH_BOOKCASE)
	if texture == null:
		return
	for id in TRUTH_BOOKCASE_IDS:
		var bookcase := Board.entity(state, id)
		if Board.alive(bookcase) and bookcase.get("object_id") == "truth_bookcase":
			view.props.append({"kind": "bookcase", "cell": bookcase.position, "texture": texture,
				"texture_path": TRUTH_BOOKCASE, "obstacle_id": bookcase.id})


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
