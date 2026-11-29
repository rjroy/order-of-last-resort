extends "res://tests/guild/guild_full_catalog_test.gd"
## Run: godot --headless --path games/company-of-unlikely-heroes --script res://tests/presentation/knight_shield_wall_cast_test.gd

const RulesBoard = preload("res://rules/board.gd")
const CastCues = preload("res://presentation/cast/cast_cues.gd")
const CastSprites = preload("res://presentation/cast/cast_sprites.gd")
const CastPlayback = preload("res://presentation/cast/cast_playback.gd")


func _initialize() -> void:
	call_deferred("_run_wall")


func _run_wall() -> void:
	defs = Catalog.read_default()
	defs.characters.harpooner.behavior = "hold"
	defs.characters.ferryman.behavior = "hold"
	var profile := Progression.purchased_profile(defs, _profile(), "knight_shield_wall")
	_check(not profile.has("error"), "Shield Wall petition can be purchased")
	if not profile.has("error"):
		var loadout := _action_loadout(profile, "knight", "knight_shield_wall")
		_check(loadout.get("slots", {}).get("utility") == "knight_shield_wall",
			"Purchased Shield Wall is equipped in the utility slot")
		if not loadout.is_empty():
			for mode in ["ordinary", "thrown", "fallback"]:
				await _exercise(profile, loadout, mode)
	# Let the headless audio mixer release stopped playback before engine exit.
	await create_timer(0.1).timeout
	for failure in failures:
		push_error("FAIL: " + failure)
	if failures.is_empty():
		print("PASS: Knight Shield Wall presentation")
	quit(0 if failures.is_empty() else 1)


func _exercise(profile: Dictionary, loadout: Dictionary, mode: String) -> void:
	var state := _battle(profile, "knight", loadout)
	_unit_at(state, "enemy").position = Vector2i(9, 9)
	if mode != "ordinary":
		state.units.append(_unit("smith", "blacksmith", Vector2i(8, 8), 20))
		_unit_at(state, "knight")["fitted_by"] = "smith"
	if mode == "fallback":
		# Occupy all possible throw centers without obstructing the adjacent east span.
		for cell in [Vector2i(5, 3), Vector2i(1, 3), Vector2i(3, 1)]:
			state.obstacles.append({"id": "block_%s" % RulesBoard.cell_id(cell),
				"object_id": "crate", "position": cell, "hp": 10, "max_hp": 10, "statuses": {}})
	var center := Vector2i(5, 3) if mode == "thrown" else Vector2i(4, 3)
	var cells := [center, center + Vector2i.UP, center + Vector2i.DOWN]
	var scene = load("res://main.tscn").instantiate()
	scene.configure_launch(PackedStringArray(["--mission=goblin_mob"]))
	root.add_child(scene)
	await process_frame
	await process_frame
	scene.call("_show_battle", state.duplicate(true))
	await process_frame
	var board: Node = scene.find_child("BridgeBoard", true, false)
	var driver = load("res://tests/support/storybook_driver.gd").new(self, scene)
	var staged: bool = await driver.command("knight", "knight_shield_wall", RulesBoard.cell_id(center))
	var commit := scene.find_child("Commit", true, false) as BaseButton
	_check(staged and commit != null and not commit.disabled,
		mode + " stages a legal purchased Shield Wall: " + driver.error)
	if staged and commit != null and not commit.disabled:
		var forecast: Dictionary = scene.get("_plan").duplicate(true)
		var impacts: Array[String] = []
		if mode == "ordinary":
			_check_scrambled_marker(state, forecast)
			var effects: Node = scene.get_node_or_null("SoundEffects")
			_check(effects != null, "Shield Wall scene has the shared sound service")
			if effects != null:
				effects.volume = 1.0
				effects.master_volume = 1.0
				effects.sound_requested.connect(func(kind: String, unit_id: String, ability_id: String,
						cue_id: String, _gain: float):
					if kind == "impact" and unit_id == "knight" and ability_id == "knight_shield_wall":
						var player := effects.get_child(-1) as AudioStreamPlayer
						_check(player != null and player.playing and player.stream != null,
							"Shield Wall impact starts an actual audio player")
						impacts.append(cue_id))
		board.set_process(false)
		commit.pressed.emit()
		board.set_process(false)
		var result: Dictionary = scene.battle_snapshot()
		_check(result == forecast.get("result"), mode + " commits its forecast")
		var walls: Array = result.obstacles.filter(func(obstacle):
			return obstacle.get("object_id") == "shield_wall")
		_check(walls.size() == 1, mode + " places one shared wall")
		if walls.size() == 1:
			var wall: Dictionary = walls[0]
			_check(wall.position == center and wall.hp > 0 and wall.hp == wall.max_hp \
				and RulesBoard.occupied_cells(wall).size() == 3 \
				and cells.all(func(cell): return cell in RulesBoard.occupied_cells(wall)),
				mode + " places the complete three-cell shared-HP footprint")
			_check(not _unit_at(result, "knight").has("shield_position"),
				mode + " keeps the Knight's shield carried")
			if mode != "ordinary":
				_check(_unit_at(result, "knight").has("fitted_by") == (mode == "fallback"),
					mode + " spends the fitting only for the thrown conversion")
			_check_mounted(board, wall, center, cells, mode)
			if mode == "ordinary":
				_check(impacts == ["fitted_shield_seat"], "Shield Wall plays its placement sound at contact")
				board.call("_process", 10.0)
				board.set_process(false)
				_check(not board.action_playback_pending() and impacts.size() == 1,
					"Shield Wall playback drains without a duplicate impact")
	for player in scene.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
	scene.queue_free()
	await process_frame


func _check_scrambled_marker(state: Dictionary, forecast: Dictionary) -> void:
	var cues := CastCues.build(state, forecast.result, forecast.events, true)
	var owners := cues.filter(func(cue): return cue.get("unit_id") == "knight" \
		and cue.get("action_beat", false))
	_check(owners.size() == 1, "Scrambled marker fixture has one real committed placement cue")
	if owners.size() != 1:
		return
	var art := CastSprites.new()
	art.load_manifest()
	var original = art.clip_for("knight", "shield_wall")
	if original == null:
		_check(false, "Scrambled marker fixture has the packaged Shield Wall clip")
		return
	# Copy the clip: the production manifest and the shared loaded object stay untouched.
	var clip := CastSprites.Clip.new()
	clip.path = original.path
	clip.anchor = original.anchor
	clip.scale = original.scale
	clip.loop = original.loop
	clip.total_ms = original.total_ms
	clip.frames = original.frames.duplicate()
	clip.frame_ends = original.frame_ends.duplicate()
	clip.source_frames = original.source_frames.duplicate()
	var contact := clip.source_frames.find(14)
	var later := clip.source_frames.find(17)
	if contact < 0 or later < 0:
		_check(false, "Scrambled marker fixture has F14 and F17")
		return
	var frame := clip.frames[contact]
	clip.frames[contact] = clip.frames[later]
	clip.frames[later] = frame
	clip.source_frames[contact] = 17
	clip.source_frames[later] = 14
	_check(is_equal_approx(clip.time_at_source_frame(14), 542.0) \
		and clip.source_frames[clip.frame_index(542.0)] == 17 \
		and 14 in clip.source_frames,
		"Scrambled fixture fools the threshold lookup while showing F17 at 542 ms")
	art.set("_actors", {"knight": {"shield_wall": clip}})
	var playback := CastPlayback.new()
	playback.enqueue([owners[0]], art)
	var entries: Array = playback.get("_entries")
	_check(entries.size() == 1, "Scrambled marker retains one committed placement beat")
	if entries.size() != 1:
		return
	var entry = entries[0]
	_check(entry.cue.get("clip") == "" and entry.cue.get("silent_action", false) \
		and is_equal_approx(entry.impact_ms, 144.0) and entry.gift == null,
		"Out-of-order plant marker falls back to the clipless 144 ms beat")
	playback.advance(143.0)
	_check(playback.presentation_beats().is_empty(), "Fallback wall remains absent before its beat")
	playback.advance(2.0)
	var beats: Array = playback.presentation_beats()
	_check(beats.size() == 1 and beats[0].get("effects", []).any(func(effect):
		return effect.get("kind") == "shield_wall_placed" and effect.get("cell") == Vector2i(4, 3)),
		"Fallback still emits the resolved placement effect at its beat")


func _check_mounted(board: Node, wall: Dictionary, center: Vector2i, cells: Array, mode: String) -> void:
	var playback = board.get("_playback")
	var entries: Array = playback.get("_entries").filter(func(entry):
		return entry.cue.get("unit_id") == "knight" and entry.cue.get("action_beat", false))
	_check(entries.size() == 1, mode + " mounts one Knight action")
	if entries.size() != 1:
		return
	var entry = entries[0]
	var cue: Dictionary = entry.cue
	var use: Dictionary = cue.get("performance", {})
	var converted := mode == "thrown"
	_check(use.get("source_ability_id") == "knight_shield_wall" \
		and use.get("form_id") == ("thrown_shield_wall" if converted else "knight_shield_wall") \
		and use.get("branch") == ("converted" if converted else ("fallback" if mode == "fallback" else "ordinary")) \
		and use.get("shield_away") == false and use.get("aim", {}).get("cell") == center,
		mode + " keeps the committed form, shield and chosen center")
	_check(entry.gift == null and entry.clip.release_ms < 0.0,
		mode + " never releases the personal shield")
	if converted:
		_check(cue.get("clip") == "" and cue.get("silent_action", false) \
			and is_equal_approx(entry.impact_ms, 144.0),
			"Thrown Shield Wall remains a separate clipless 144 ms action")
	else:
		_check(cue.get("clip") == "shield_wall" and not cue.get("silent_action", false) \
			and cue.get("target_cell") == center and 14 in entry.clip.source_frames \
			and is_equal_approx(entry.clip.time_at_source_frame(14), 542.0) \
			and is_equal_approx(entry.impact_ms, 542.0),
			mode + " mounts the carried-shield planting clip aimed at the center, F14/542 ms")
	var effects: Array = use.get("effects", []).filter(func(effect):
		return effect.get("kind") == "shield_wall_placed" and effect.get("target_id") == wall.id)
	_check(effects.size() == 1 and effects[0].get("cell") == center \
		and effects[0].get("hp_after") == wall.hp and effects[0].get("cells", []).size() == 3 \
		and cells.all(func(cell): return cell in effects[0].get("cells", [])),
		mode + " schedules one complete resolved wall effect")
	var contact_ms := 144.0 if converted else 542.0
	board.call("_process", (contact_ms - entry.elapsed_ms - 1.0) / 1000.0)
	board.set_process(false)
	_check(_visible_wall(board, wall.id).is_empty(), mode + " wall is hidden before contact")
	board.call("_process", 0.002)
	board.set_process(false)
	var visible := _visible_wall(board, wall.id)
	_check(not visible.is_empty() and visible.get("hp") == wall.hp \
		and visible.get("position") == center and visible.get("cells", []).size() == 3 \
		and cells.all(func(cell): return cell in visible.get("cells", [])),
		mode + " shows the entire shared wall at contact")


func _visible_wall(board: Node, id: String) -> Dictionary:
	# Uses the actual tactical drawing projection and visibility predicate, not a screenshot.
	for obstacle: Dictionary in board.call("_presentation_obstacles"):
		if obstacle.get("id") == id and board.call("_obstacle_position", obstacle) != null:
			return obstacle
	return {}
