extends SceneTree
## Run graphically from the repo root:
## godot --path games/company-of-unlikely-heroes --script res://tests/presentation/painted_ground_scene_test.gd
## Uses an external copy of the stock catalog to test an identical, ID-colliding custom board.

const CastSprites = preload("res://presentation/cast/cast_sprites.gd")
const Board = preload("res://rules/board.gd")
const Rules = preload("res://rules/rules.gd")
const CastCues = preload("res://presentation/cast/cast_cues.gd")
const BEGINNING_GROUND := "res://assets/boards/beginning_stair.png"
const BEGINNING_SURROUND := "res://assets/storybook-surrounds/beginning_stair.png"

var failures: Array[String] = []
var scene: Node
var board: Control
var preview: SubViewportContainer
var viewport: SubViewport
var fixture := "user://painted_ground_catalog_%d.json" % OS.get_process_id()


func _initialize() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("Painted ground scene test requires a graphical renderer.")
		quit(1)
		return
	call_deferred("_run")


func _run() -> void:
	var catalog: Dictionary = load("res://content/catalog.gd").read_default()
	var file := FileAccess.open(fixture, FileAccess.WRITE)
	if catalog.is_empty() or file == null:
		_check(false, "Can create the external catalog fixture")
		_finish()
		return
	catalog.erase("story_chains")
	preload("res://tests/fixtures/controlled_commission.gd").remove_story_reward_reports(catalog)
	for id in ["unreasonable_eviction", "modest_retirement", "empty_mountain", "one_last_flight"]:
		catalog.mission_reports.erase(id)
	file.store_string(JSON.stringify(catalog))
	file.close()

	await _launch("hold_the_line")
	var line_cells: Dictionary = board.get("_cells").duplicate()
	var line := await _render(line_cells)
	await _launch("great_sheep_escape")
	var sheep_cells: Dictionary = board.get("_cells").duplicate()
	var sheep := await _render(sheep_cells)
	_check(line_cells == sheep_cells, "The two stock missions use identical underlying terrain")
	_check(_difference(line, sheep, Rect2i(Vector2i.ZERO, line.get_size())) > 0.25,
		"Different stock board IDs show distinct painted ground even with identical terrain")

	await _launch("bridge_is_out")
	var bridge_cells: Dictionary = board.get("_cells").duplicate()
	var intact := await _render(bridge_cells)
	var marked := await _render(bridge_cells, {"selected": Vector2i(2, 2)})
	var selected_region := _cell_region(Vector2i(2, 2))
	_check(_difference(intact, marked, selected_region) > 0.01,
		"Selection remains visible on painted ground")
	_check(board.cell_at(board.cell_center(Vector2i(2, 2))) == Vector2i(2, 2),
		"Painted ground preserves grid hit testing")
	var collapsed_cells := bridge_cells.duplicate()
	collapsed_cells[Vector2i(2, 2)] = "broken"
	var collapsed := await _render(collapsed_cells)
	_check(_difference(intact, collapsed, selected_region) > 0.05,
		"A collapsed bridge cell visibly changes")
	var unchanged_region := _cell_region(Vector2i(5, 2)).grow(-5)
	_check(_difference(intact, collapsed, unchanged_region) < 0.01,
		"Collapse retains the stock painted ground outside the changed cell")

	await _launch("bridge_is_out", ProjectSettings.globalize_path(fixture))
	var custom_cells: Dictionary = board.get("_cells").duplicate()
	var custom := await _render(custom_cells)
	_check(custom_cells == bridge_cells, "Custom collision fixture preserves stock geometry and terrain")
	_check(_difference(intact, custom, Rect2i(Vector2i.ZERO, intact.get_size())) > 0.25,
		"External catalog with the same board ID uses fallback, not stock painted ground")
	_check(board.cell_at(board.cell_center(Vector2i(2, 2))) == Vector2i(2, 2),
		"Fallback preserves grid hit testing")
	await _test_beginning()
	await _test_powder_market(catalog)
	await _test_tragedy_estate(catalog)
	await _test_truth_storehouse()
	await _test_noble_stair()
	await _test_underneath_reward_road_art()
	await _test_road_bomber_blast()
	_finish()


func _test_road_bomber_blast() -> void:
	await _launch("one_sack_left")
	var state: Dictionary = scene.get("_state").duplicate(true)
	var bomber: Dictionary = Board.entity(state, "sack_bomber")
	var wizard: Dictionary = Board.entity(state, "wizard")
	_check(not bomber.is_empty() and not wizard.is_empty(), "Road Bomber and Caster deploy")
	if bomber.is_empty() or wizard.is_empty():
		return
	wizard.position = Vector2i(2, 2)
	var rules := Rules.new()
	var plan: Dictionary = rules.preview(state, "wizard", "wizard_blast", bomber.id, true)
	_check(plan.get("valid", false), "Caster can trigger the road Bomber's blast")
	if not plan.get("valid", false):
		return
	var blast_events: Array = plan.events.filter(func(event):
		return event.get("type") == "death_blast" and event.get("unit_id") == "sack_bomber")
	_check(blast_events.size() == 1 and blast_events[0].get("position") == bomber.position,
		"Rules report one detonation at the Bomber's source tile")
	var committed: Dictionary = rules.apply_plan(state, plan)
	_check(committed == plan.result, "Committed blast matches its preview")
	var cues: Array = CastCues.build(state, committed, plan.events, true)
	var falls: Array = cues.filter(func(cue):
		return cue.get("unit_id") == "sack_bomber" and cue.get("ordinary_role") == "defeat")
	_check(falls.size() == 1 and falls[0].get("cast_key") == "underneath_bomber" \
		and falls[0].get("clip") == "defeat", "The new Bomber retains its own body fall")
	board.set_actual_draw_capture_enabled(true)
	board.set_process(false)
	board.play_committed_actions(cues)
	board.set_process(false)
	var blast_drawn := false
	for step in range(100):
		board.call("_process", 0.05)
		board.set_process(false)
		board.get("_figures").queue_redraw()
		await process_frame
		await RenderingServer.frame_post_draw
		var drawn: Dictionary = board.actual_draw_snapshot()
		for mark in drawn.get("recipients", []):
			if mark.get("kind") == "death_blast" and mark.get("cell") == bomber.position \
					and mark.get("source_id") == "sack_bomber":
				blast_drawn = true
				break
		if blast_drawn:
			break
	_check(blast_drawn, "Committed death blast visibly marks the Bomber's source tile separately from its fall")


func _test_underneath_reward_road_art() -> void:
	# Compare the actual scene-loaded plates and surrounds, not just board IDs:
	# a road may have its own topology while reusing a registered story painting.
	var pairs: Array = []
	for mission in ["source_of_the_powder", "preventing_a_tragedy",
			"bringing_this_to_an_beginning", "learning_the_truth", "noble_villainy"]:
		await _launch(mission)
		var plate: Variant = board.get("_painting")
		var page: Variant = scene.get("_storybook_page")
		var scenery: Variant = page.get("_scenery") if page != null else null
		var surround: Texture2D = scenery.texture if scenery != null else null
		_check(plate != null and plate.texture != null and surround != null,
			mission + " provides a loaded story ground and surround")
		if plate != null and plate.texture != null and surround != null:
			pairs.append({"ground": plate.texture.get_image().get_data(), "surround": surround})
	for mission in ["one_sack_left", "a_toll_for_your_own_good", "the_long_way_round",
			"who_sent_the_collectors", "bread_at_first_bell"]:
		await _launch(mission)
		var plate: Variant = board.get("_painting")
		var page: Variant = scene.get("_storybook_page")
		var scenery: Variant = page.get("_scenery") if page != null else null
		var surround: Texture2D = scenery.texture if scenery != null else null
		var matched := false
		if plate != null and plate.texture != null and surround != null:
			var pixels: PackedByteArray = plate.texture.get_image().get_data()
			for pair in pairs:
				if pixels == pair.ground and surround == pair.surround:
					matched = true
					break
		_check(matched, mission + " renders a matched Underneath story ground and surround")
		var props: Array = board.get("_stock_mission_props").get("props", [])
		if mission == "the_long_way_round":
			_check(props.size() == 2 and props.any(func(prop):
				return prop.get("kind") == "approach" and prop.get("cell") == Vector2i(1, 0))
				and props.any(func(prop):
					return prop.get("kind") == "approach" and prop.get("cell") == Vector2i(3, 4)),
				"Long Way Round installs only its B1 and D5 approaches")
			_check(board.foreground_above_scenery(),
				"Long Way Round tactical art and figures render above scenery")
		else:
			_check(props.is_empty(), mission + " does not inherit destination tactical props")


func _test_noble_stair() -> void:
	var ground_path := "res://assets/boards/noble_stair.png"
	var surround_path := "res://assets/storybook-surrounds/noble_stair.png"
	var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/boards/manifest.json"))
	var boards: Dictionary = manifest.get("boards", {}) if manifest is Dictionary else {}
	var entry: Dictionary = boards.get("noble_stair", {})
	_check(entry.get("file") == "noble_stair.png", "Noble Stair registers its dedicated ground file")
	var fit: Dictionary = entry.get("registration", {})
	_check(_numeric_pair(entry.get("board_dimensions"), Vector2(7, 5))
		and _numeric_pair(entry.get("pixels"), Vector2(1536, 1024))
		and _numeric_pair(fit.get("a1_center_px"), Vector2(272, 176))
		and _numeric_pair(fit.get("column_px"), Vector2(184, 18))
		and _numeric_pair(fit.get("row_px"), Vector2(-28, 146)),
		"Noble Stair uses the 7 by 5 Line registration")
	_check_art(ground_path, Vector2i(1536, 1024), false)
	_check_art(surround_path, Vector2i(1280, 820), true)

	await _launch("noble_villainy")
	var painting: Variant = board.get("_painting")
	_check(board.get("_painting_board_id") == "noble_stair" and painting != null,
		"Stock Noble Villainy loads its dedicated ground")
	var page: Variant = scene.get("_storybook_page")
	var scenery: Variant = page.get("_scenery") if page != null else null
	var stock_surround: Texture2D = scenery.texture if scenery != null else null
	var expected_surround: Texture2D = CastSprites.load_texture(surround_path) if FileAccess.file_exists(surround_path) else null
	_check(expected_surround != null and stock_surround == expected_surround,
		"Stock Noble Villainy uses its dedicated surround")
	var props: Array = board.get("_stock_mission_props").get("props", [])
	_check(props.size() == 2 and props.any(func(prop):
		return prop.get("kind") == "holding_place" and prop.get("cell") == Vector2i(3, 2))
		and props.any(func(prop):
			return prop.get("kind") == "passage" and prop.get("cells") == [
				Vector2i(4, 2), Vector2i(5, 2), Vector2i(6, 2)]),
		"Noble Villainy installs its D3 holding place and continuous E3–G3 passage")
	_check(board.foreground_above_scenery(),
		"Noble Villainy tactical art and figures render above scenery")
	var cells: Dictionary = board.get("_cells").duplicate()
	_check(board.cell_at(board.cell_center(Vector2i(3, 2))) == Vector2i(3, 2),
		"Noble Villainy retains control-cell hit testing")

	await _launch("noble_villainy", ProjectSettings.globalize_path(fixture))
	_check(board.get("_cells") == cells and board.get("_painting") == null,
		"External ID-colliding Noble Stair keeps its terrain without stock ground")
	_check(board.get("_stock_mission_props").get("props", []).is_empty(),
		"External ID-colliding Noble Stair receives no stock tactical props")
	page = scene.get("_storybook_page")
	scenery = page.get("_scenery") if page != null else null
	_check(expected_surround == null or scenery == null or scenery.texture != expected_surround,
		"External ID-colliding Noble Stair does not receive the stock surround")


func _test_truth_storehouse() -> void:
	var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/boards/manifest.json"))
	var boards: Dictionary = manifest.get("boards", {}) if manifest is Dictionary else {}
	_check(boards.has("truth_storehouse"), "Truth has dedicated registered records-room ground")
	if not boards.has("truth_storehouse"):
		return
	var entry: Dictionary = boards.truth_storehouse
	_check(entry.get("file") == "truth_storehouse.png", "Truth registers its dedicated ground file")
	_check(_numeric_pair(entry.get("board_dimensions"), Vector2(7, 5)),
		"Records-room ground uses the existing 7 by 5 field")
	var fit: Dictionary = entry.get("registration", {})
	_check(_numeric_pair(fit.get("a1_center_px"), Vector2(272, 176))
		and _numeric_pair(fit.get("column_px"), Vector2(184, 18))
		and _numeric_pair(fit.get("row_px"), Vector2(-28, 146)), "Records-room ground uses Line registration")
	_check_art("res://assets/boards/truth_storehouse.png", Vector2i(1536, 1024), false)
	var surround_path := "res://assets/storybook-surrounds/truth_storehouse.png"
	var bookcase_path := "res://assets/underneath-tactical/truth-storehouse/bookcase.png"
	_check_art(surround_path, Vector2i(1280, 820), true)
	_check_art(bookcase_path, Vector2i(288, 240), true)

	await _launch("learning_the_truth")
	_check(board.get("_painting_board_id") == "truth_storehouse" and board.get("_painting") != null,
		"Stock Truth loads its registered records-room ground")
	var page: Variant = scene.get("_storybook_page")
	var scenery: Variant = page.get("_scenery") if page != null else null
	var surround: Texture2D = scenery.texture if scenery != null else null
	_check(surround != null and surround == CastSprites.load_texture(surround_path)
		and surround != CastSprites.load_texture("res://assets/storybook-surrounds/village_square.png"),
		"Stock Truth uses its own records-room surround")
	_check(board.foreground_above_scenery(), "Records-room tactical art and figures render above scenery")
	var bookcase := CastSprites.load_texture(bookcase_path)
	var props: Array = board.get("_stock_mission_props").get("props", [])
	var ids := ["truth_crate_b", "truth_crate_c", "truth_crate_d", "truth_crate_e", "truth_crate_f"]
	_check(props.filter(func(prop): return prop.get("kind") == "bookcase").size() == ids.size(),
		"Records room has exactly five bookcase props")
	for index in range(ids.size()):
		_check(_truth_prop_at(props, ids[index], Vector2i(index + 1, 1), bookcase),
			ids[index] + " uses the shared bookcase texture on its occupied cell")
	var state: Dictionary = scene.get("_state")
	var moved := Board.entity(state, ids[0])
	var destroyed := Board.entity(state, ids[1])
	if not moved.is_empty() and not destroyed.is_empty():
		moved.position = Vector2i(1, 0)
		destroyed.hp = 0
		scene.call("_refresh")
		props = board.get("_stock_mission_props").get("props", [])
		_check(_truth_prop_at(props, ids[0], Vector2i(1, 0), bookcase)
			and not _truth_prop_at(props, ids[0], Vector2i(1, 1), bookcase),
			"Bookcase artwork follows its moved object")
		_check(not props.any(func(prop): return prop.get("obstacle_id") == ids[1]),
			"Destroyed bookcase no longer has artwork")
	var cells: Dictionary = board.get("_cells").duplicate()
	var stock := await _render(cells)
	await _launch("learning_the_truth", ProjectSettings.globalize_path(fixture))
	var custom_cells: Dictionary = board.get("_cells").duplicate()
	_check(board.get("_stock_mission_props").get("props", []).is_empty(),
		"External ID-colliding records room does not receive stock bookcase props")
	var custom := await _render(custom_cells)
	_check(custom_cells == cells and board.get("_painting") == null,
		"External ID-colliding records room keeps geometry without stock ground")
	_check(_difference(stock, custom, Rect2i(Vector2i.ZERO, stock.get_size())) > 0.05,
		"Stock records-room ground differs from custom fallback")
	page = scene.get("_storybook_page")
	scenery = page.get("_scenery") if page != null else null
	_check(surround == null or scenery == null or scenery.texture != surround,
		"External ID-colliding records room does not receive stock surround")


func _truth_prop_at(props: Array, id: String, cell: Vector2i, texture: Texture2D) -> bool:
	if texture == null:
		return false
	for prop: Dictionary in props:
		if prop.get("obstacle_id") == id and prop.get("cell") == cell and prop.get("texture") == texture:
			return true
	return false


func _test_tragedy_estate(catalog: Dictionary) -> void:
	var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/boards/manifest.json"))
	var boards: Dictionary = manifest.get("boards", {}) if manifest is Dictionary else {}
	_check(boards.has("tragedy_estate"), "Tragedy has dedicated registered estate ground")
	if not boards.has("tragedy_estate"):
		return
	var entry: Dictionary = boards.tragedy_estate
	_check(entry.get("file") == "tragedy_estate.png", "Estate registers its dedicated ground file")
	_check(_numeric_pair(entry.get("board_dimensions"), Vector2(7, 5)),
		"Estate ground is registered for the existing 7 by 5 field")
	var fit: Dictionary = entry.get("registration", {})
	_check(_numeric_pair(fit.get("a1_center_px"), Vector2(272, 176))
		and _numeric_pair(fit.get("column_px"), Vector2(184, 18))
		and _numeric_pair(fit.get("row_px"), Vector2(-28, 146)), "Estate ground uses Line registration")
	_check_art("res://assets/boards/tragedy_estate.png", Vector2i(1536, 1024), false)
	var surround_path := "res://assets/storybook-surrounds/tragedy_estate.png"
	var wagon_path := "res://assets/underneath-tactical/tragedy-estate/wagon.png"
	_check_art(surround_path, Vector2i(1280, 820), true)
	_check_art(wagon_path, Vector2i(288, 240), true)
	var encounter: Dictionary = catalog.encounters.get("tragedy_confrontation", {})
	_check(encounter.get("board") == "tragedy_estate", "Tragedy encounter uses its dedicated estate board")
	var estate: Dictionary = catalog.boards.get("tragedy_estate", {})
	var village: Dictionary = catalog.boards.get("village_square", {})
	_check(estate.get("width") == village.get("width") and estate.get("height") == village.get("height")
		and estate.get("default_tile") == village.get("default_tile") and estate.get("tiles") == village.get("tiles")
		and _numeric_pair(estate.get("locations", {}).get("tragedy_exit"), Vector2(0, 2)),
		"Estate retains the village field terrain and A3 exit")

	await _launch("unwelcome_guest")
	var village_painting: Variant = board.get("_painting")
	var village_page: Variant = scene.get("_storybook_page")
	var village_scenery: Variant = village_page.get("_scenery") if village_page != null else null
	var village_surround: Texture2D = village_scenery.texture if village_scenery != null else null
	var village_cells: Dictionary = board.get("_cells").duplicate()
	var village_image := await _render(village_cells)

	await _launch("preventing_a_tragedy")
	var painting: Variant = board.get("_painting")
	_check(board.get("_painting_board_id") == "tragedy_estate" and painting != null,
		"Stock Tragedy actually loads its registered estate ground")
	var page: Variant = scene.get("_storybook_page")
	var scenery: Variant = page.get("_scenery") if page != null else null
	var stock_surround: Texture2D = scenery.texture if scenery != null else null
	_check(stock_surround != null and stock_surround == CastSprites.load_texture(surround_path)
		and stock_surround != village_surround,
		"Stock Tragedy uses its own surround, not the village square")
	_check(board.foreground_above_scenery(), "Estate tactical marks and figures render above scenery")
	var props: Array = board.get("_stock_mission_props").get("props", [])
	var wagons := {"tragedy_wagon": Vector2i(4, 0), "tragedy_wagon_west": Vector2i(2, 2),
		"tragedy_wagon_east": Vector2i(6, 3)}
	_check(props.size() == wagons.size(), "Estate retains exactly three wagon props")
	for id: String in wagons:
		var found := false
		for prop: Dictionary in props:
			if prop.get("kind") == "blocking_wagon" and prop.get("obstacle_id") == id \
					and prop.get("cell") == wagons[id] and prop.get("texture") is Texture2D:
				found = true
				break
		_check(found, id + " retains its wagon art and cell")
	if props.size() == 3:
		var wagon_texture := CastSprites.load_texture(wagon_path)
		_check(wagon_texture != null and props.all(func(prop): return prop.get("texture") == wagon_texture),
			"Estate wagons share the dedicated wagon texture")
	var cells: Dictionary = board.get("_cells").duplicate()
	var stock := await _render(cells)
	_check(cells == village_cells and village_painting != null and painting != null
		and _difference(stock, village_image, Rect2i(Vector2i.ZERO, stock.get_size())) > 0.05,
		"Estate renders distinct ground while retaining the village terrain")
	_check(board.cell_at(board.cell_center(Vector2i(0, 2))) == Vector2i(0, 2),
		"Estate retains A3 exit hit testing")

	await _launch("preventing_a_tragedy", ProjectSettings.globalize_path(fixture))
	var custom_cells: Dictionary = board.get("_cells").duplicate()
	_check(custom_cells == cells and board.get("_painting") == null,
		"External ID-colliding estate retains geometry without stock ground")
	page = scene.get("_storybook_page")
	scenery = page.get("_scenery") if page != null else null
	_check(stock_surround == null or scenery == null or scenery.texture != stock_surround,
		"External ID-colliding estate does not receive the stock surround")


func _test_powder_market(catalog: Dictionary) -> void:
	var definition: Dictionary = catalog.boards.get("powder_market", {})
	var blocked: Array = []
	for tile in definition.get("tiles", []):
		if not catalog.tiles.get(tile.get("type", ""), {}).get("passable", true):
			blocked.append(tile.get("at"))
	var expected := [Vector2(5, 0), Vector2(6, 0), Vector2(5, 4), Vector2(6, 4)]
	_check(_same_numeric_cells(blocked, expected),
		"Powder Market has exactly the four building blockers F1, G1, F5 and G5")
	var exits: Array = definition.get("zones", {}).get("seller_exits", [])
	var expected_exits := [Vector2(6, 1), Vector2(6, 2), Vector2(6, 3)]
	_check(_same_numeric_cells(exits, expected_exits),
		"Powder Market retains exactly the three Seller exits G2, G3 and G4")

	var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/boards/manifest.json"))
	var boards: Dictionary = manifest.get("boards", {}) if manifest is Dictionary else {}
	_check(boards.has("powder_market"), "Powder Market has dedicated registered ground")
	if not boards.has("powder_market"):
		return
	var entry: Dictionary = boards.powder_market
	var ground_path := "res://assets/boards/powder_market.png"
	_check(entry.get("file") == "powder_market.png", "Powder Market registers its dedicated ground file")
	_check(_numeric_pair(entry.get("board_dimensions"), Vector2(7, 5)),
		"Powder Market ground is registered for its 7 by 5 board")
	var fit: Dictionary = entry.get("registration", {})
	_check(_numeric_pair(fit.get("a1_center_px"), Vector2(272, 176))
		and _numeric_pair(fit.get("column_px"), Vector2(184, 18))
		and _numeric_pair(fit.get("row_px"), Vector2(-28, 146)), "Powder Market uses Line registration")
	_check_art(ground_path, Vector2i(1536, 1024), false)
	var surround_path := "res://assets/storybook-surrounds/powder_market.png"
	_check_art(surround_path, Vector2i(1280, 820), true)
	var tactical_path := "res://assets/underneath-tactical/powder-market/"
	for name in ["north-shop", "south-shop"]:
		_check_art(tactical_path + name + ".png", Vector2i(576, 240), true)
	_check_art(tactical_path + "exit-sill.png", Vector2i(288, 240), true)

	await _launch("source_of_the_powder")
	var painting: Variant = board.get("_painting")
	_check(board.get("_painting_board_id") == "powder_market" and painting != null,
		"Stock Powder Market actually loads its registered ground")
	var page: Variant = scene.get("_storybook_page")
	var scenery: Variant = page.get("_scenery") if page != null else null
	var stock_surround: Texture2D = scenery.texture if scenery != null else null
	_check(stock_surround != null and stock_surround == CastSprites.load_texture(surround_path)
		and stock_surround != CastSprites.load_texture("res://assets/storybook-surrounds/village_square.png"),
		"Stock Powder Market uses its own surround, not the generic village square")
	_check(board.foreground_above_scenery(), "Powder Market tactical marks and figures render above scenery")
	var cells: Dictionary = board.get("_cells").duplicate()
	var stock := await _render(cells)
	_check(board.cell_at(board.cell_center(Vector2i(6, 2))) == Vector2i(6, 2),
		"Powder Market retains exit hit testing")

	await _launch("source_of_the_powder", ProjectSettings.globalize_path(fixture))
	var custom_cells: Dictionary = board.get("_cells").duplicate()
	var custom := await _render(custom_cells)
	_check(custom_cells == cells and board.get("_painting") == null,
		"External ID-colliding Powder Market keeps its geometry without stock ground")
	_check(_difference(stock, custom, Rect2i(Vector2i.ZERO, stock.get_size())) > 0.25,
		"Stock Powder Market paints distinct ground rather than the custom fallback")
	page = scene.get("_storybook_page")
	scenery = page.get("_scenery") if page != null else null
	_check(stock_surround == null or scenery == null or scenery.texture != stock_surround,
		"External ID-colliding Powder Market does not receive the stock surround")


func _same_numeric_cells(actual: Array, expected: Array) -> bool:
	if actual.size() != expected.size():
		return false
	for cell: Vector2 in expected:
		if not actual.any(func(value): return _numeric_pair(value, cell)):
			return false
	return true


func _check_art(path: String, dimensions: Vector2i, transparent: bool) -> void:
	if not FileAccess.file_exists(path):
		_check(false, "Artwork exists: " + path)
		return
	var image := Image.load_from_file(path)
	_check(image != null and not image.is_empty() and image.get_size() == dimensions,
		"Artwork has the registered dimensions: " + path)
	if image != null and not image.is_empty() and transparent:
		_check(image.detect_alpha() != Image.ALPHA_NONE and image.get_used_rect().has_area(),
			"Layer contains visible pixels and transparency: " + path)


func _test_beginning() -> void:
	var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/boards/manifest.json"))
	var boards: Dictionary = manifest.get("boards", {}) if manifest is Dictionary else {}
	_check(boards.has("beginning_stair"), "Beginning hillside ground is registered")
	if not boards.has("beginning_stair"):
		return
	var entry: Dictionary = boards.beginning_stair
	_check(entry.get("file") == "beginning_stair.png" and _numeric_pair(entry.get("board_dimensions"), Vector2(7, 5)),
		"Beginning uses its own registered 7 by 5 hillside ground")
	var fit: Dictionary = entry.get("registration", {})
	_check(_numeric_pair(fit.get("a1_center_px"), Vector2(272, 176))
		and _numeric_pair(fit.get("column_px"), Vector2(184, 18))
		and _numeric_pair(fit.get("row_px"), Vector2(-28, 146)), "Beginning ground uses the approved Line registration")
	var ground_exists := FileAccess.file_exists(BEGINNING_GROUND)
	var surround_exists := FileAccess.file_exists(BEGINNING_SURROUND)
	_check(ground_exists, "Registered Beginning ground exists")
	_check(surround_exists, "Beginning hillside surround exists")
	if not ground_exists or not surround_exists:
		return
	await _launch("bringing_this_to_an_beginning")
	var painting: Variant = board.get("_painting")
	_check(board.get("_painting_board_id") == "beginning_stair" and painting != null,
		"Beginning's actual board uses its registered ground")
	var page: Variant = scene.get("_storybook_page")
	var scenery: Variant = page.get("_scenery") if page != null else null
	_check(scenery != null and scenery.texture == CastSprites.load_texture(BEGINNING_SURROUND),
		"Beginning's actual page uses its own hillside surround")
	_check(board.foreground_above_scenery(), "Beginning's tactical board and figures render above its surround")
	var cells: Dictionary = board.get("_cells").duplicate()
	var intact := await _render(cells)
	for x in range(3):
		var cell := Vector2i(x, 2)
		var changed := cells.duplicate()
		changed[cell] = "broken"
		var collapsed := await _render(changed)
		_check(_difference(intact, collapsed, _cell_region(cell)) > 0.01,
			"Beginning stair %s visibly changes when its own cell collapses" % str(x + 1))
		_check(_difference(intact, collapsed, _cell_region(Vector2i(6, 4)).grow(-5)) < 0.01,
			"Beginning stair collapse leaves the distant board unchanged")
	_check(board.cell_at(board.cell_center(Vector2i(0, 2))) == Vector2i(0, 2),
		"Beginning painted ground preserves stair hit testing")


func _numeric_pair(value: Variant, expected: Vector2) -> bool:
	if not value is Array or value.size() != 2:
		return false
	if not (value[0] is int or value[0] is float) or not (value[1] is int or value[1] is float):
		return false
	return float(value[0]) == expected.x and float(value[1]) == expected.y


func _launch(mission: String, content := "") -> void:
	if is_instance_valid(preview):
		preview.queue_free()
	if is_instance_valid(scene):
		scene.queue_free()
		await process_frame
	scene = load("res://main.tscn").instantiate()
	var args := PackedStringArray(["--mission=" + mission])
	if not content.is_empty():
		args.append("--content=" + content)
	scene.configure_launch(args)
	root.add_child(scene)
	current_scene = scene
	await process_frame
	await process_frame
	board = scene.find_child("BridgeBoard", true, false) as Control
	_check(scene.current_screen() == "battle" and board != null, mission + " launches its battle board")
	if board == null:
		_finish()
		return
	# Retain the actual scene-configured board but give every capture the same extent.
	preview = SubViewportContainer.new()
	viewport = SubViewport.new()
	viewport.size = Vector2i(734, 468)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	preview.add_child(viewport)
	root.add_child(preview)
	board.reparent(viewport)
	board.position = Vector2.ZERO
	board.size = Vector2(viewport.size)


func _render(cells: Dictionary, overlay: Dictionary = {}) -> Image:
	board.set_render_state(cells, [], overlay)
	await process_frame
	await RenderingServer.frame_post_draw
	return viewport.get_texture().get_image()


func _cell_region(cell: Vector2i) -> Rect2i:
	var center: Vector2 = board.cell_center(cell)
	var scale_factor: float = board.get("_map_scale")
	var extent := Vector2(96, 80) * scale_factor
	return Rect2i(Vector2i(center - extent * 0.5), Vector2i(extent))


func _difference(first: Image, second: Image, region: Rect2i) -> float:
	if first.get_size() != second.get_size() or region.get_area() <= 0:
		_check(false, "Compared board images have equal, nonempty dimensions")
		return 0.0
	var changed := 0
	for y in range(region.position.y, region.end.y):
		for x in range(region.position.x, region.end.x):
			var delta := first.get_pixel(x, y) - second.get_pixel(x, y)
			if maxf(absf(delta.r), maxf(absf(delta.g), absf(delta.b))) > 8.0 / 255.0:
				changed += 1
	return float(changed) / region.get_area()


func _finish() -> void:
	if FileAccess.file_exists(fixture):
		_check(DirAccess.remove_absolute(ProjectSettings.globalize_path(fixture)) == OK,
			"Temporary catalog fixture was removed")
	for failure in failures:
		printerr("FAIL: ", failure)
	if failures.is_empty():
		print("PASS: stock painted ground, fallback, grid overlays, and collapse")
	quit(0 if failures.is_empty() else 1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
