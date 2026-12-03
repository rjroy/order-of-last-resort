extends SceneTree
## Graphical regression and capture from the repository root:
## godot --path games/company-of-unlikely-heroes --script res://tests/journeys/harpooner_rescue_scene_test.gd -- --output="$PWD/.lore/local/harpooner-rescue"
## Use a new empty directory. This uses the real main scene and stock rules.

const Rules = preload("res://rules/rules.gd")
const AudioTestTeardown = preload("res://tests/support/audio_test_teardown.gd")
const SIZE := Vector2i(1280, 820)
# Clear C3 so the far-bank Harpooner pursues and fires at the Ferryman. Guard
# reflects the ranged shots. Pull the Harpooner to B2 for a close thrust that
# Guard reflects back at him, then clear B3 for the Knight to escort the Ferryman.
const RESCUE_ROUTE := [
	["healer", "move", "0,3"],
	["healer", "move", "1,3"],
	["knight", "move", "2,1"],
	["knight", "knight_push", "crate"],
	["wizard", "wizard_blast", "crate"],
	["healer", "move", "1,2"],
	["healer", "healer_heal", "knight"],
	["wizard", "move", "1,1"],
	["wizard", "wizard_pull", "harpooner"],
	["knight", "move", "1,1"],
	["wizard", "wizard_pull", "near_south"],
	["healer", "move", "0,2"],
	["knight", "move", "1,2"],
	["knight", "knight_push", "civilian"],
	["knight", "move", "2,2"],
	["knight", "knight_push", "civilian"],
	["knight", "move", "3,2"],
	["knight", "knight_push", "civilian"],
	["knight", "move", "4,2"],
	["knight", "knight_push", "civilian"],
]
const CONTACT_FRAMES := {"close_thrust": 8, "ranged_cast": 11, "pursue": 9, "hit": 4, "defeat": 12}

var scene: Node
var viewport: SubViewport
var output := ""
var failures: Array[String] = []
var seen := {}
var facts := {}


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		_finish("A graphical renderer is required.")
		return
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--output=") or not output.is_empty():
			_finish("Supply exactly one --output=<absolute directory>.")
			return
		output = arg.trim_prefix("--output=").simplify_path()
	var local := ProjectSettings.globalize_path("res://../../.lore/local").simplify_path()
	if not output.is_absolute_path() or not output.begins_with(local + "/"):
		_finish("Output must be a directory under .lore/local.")
		return
	var path := local
	for part in output.trim_prefix(local + "/").split("/"):
		path = path.path_join(part)
		var parent := DirAccess.open(path.get_base_dir())
		if parent != null and parent.is_link(path.get_file()):
			_finish("Output path must not contain symbolic links.")
			return
	if DirAccess.make_dir_recursive_absolute(output) != OK:
		_finish("Cannot create output directory.")
		return
	var dir := DirAccess.open(output)
	if dir == null or not dir.get_files().is_empty() or not dir.get_directories().is_empty():
		_finish("Output directory must be empty.")
		return

	viewport = SubViewport.new()
	viewport.size = SIZE
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	scene = load("res://main.tscn").instantiate()
	scene.configure_launch(PackedStringArray(["--mission=company_rescue"]))
	scene.configure_profile_path(output.path_join("unused-profile.json"))
	viewport.add_child(scene)
	await process_frame
	await process_frame
	await _rescue()
	for fact in ["move", "close", "ranged", "reflected ranged", "hit", "defeat"]:
		_check(facts.has(fact), "Stock rules route resolves " + fact)
	for clip in CONTACT_FRAMES:
		_check(seen.has(clip), "Stock committed route displays " + clip)
	_check(not FileAccess.file_exists(output.path_join("unused-profile.json")), "No profile was written")
	_finish("")


func _rescue() -> void:
	var board := scene.find_child("BridgeBoard", true, false)
	if board == null:
		_check(false, "Stock rescue battle did not open")
		return
	var figure: Dictionary = board.get("_units_by_id").get("harpooner", {})
	_check(figure.get("cast_key") == "harpooner", "Runtime Harpooner uses authored art")
	await _check_ready_is_not_placeholder(board)
	await _capture("rescue-00-ready.png")
	var driver = load("res://tests/support/storybook_driver.gd").new(self, scene)
	for round_number in range(1, RESCUE_ROUTE.size() + 1):
		var before: Dictionary = scene.battle_snapshot()
		if before.get("outcome") != "ongoing":
			_check(false, "Stock rescue ended before round %d" % round_number)
			return
		var command: Array = RESCUE_ROUTE[round_number - 1]
		if not await driver.command(command[0], command[1], command[2]):
			_check(false, "Rescue round %d command unavailable: %s" % [round_number, driver.error])
			return
		var plan: Dictionary = scene.get("_plan").duplicate(true)
		_check(plan.get("valid", false), "Round %d has a valid forecast" % round_number)
		if not plan.get("valid", false):
			return
		var expected := _observe_rules(round_number, before, plan)
		_check(scene.battle_snapshot() == before, "Forecast leaves the battle uncommitted")
		_check(board.call("action_playback_snapshot").is_empty(), "Forecast does not play clips")
		var button := scene.find_child("Commit", true, false) as BaseButton
		if button == null or button.disabled:
			_check(false, "Round %d can be committed" % round_number)
			return
		button.pressed.emit()
		board.set_process(false)
		var committed: Dictionary = scene.battle_snapshot()
		if plan.result.outcome != "ongoing":
			_check(Rules.new().is_committed_terminal(committed), "Terminal forecast is sealed on commit")
			committed.erase("_terminal_commit")
		_check(committed == plan.result, "Round %d commit matches the stock forecast" % round_number)
		_check(scene.get("_last_events") == plan.events, "Commit plays the forecast's ordered rule events")
		_check(committed != before, "Committed round advances the battle")
		await _check_playback(board, round_number, expected, plan.events)
		# Advance the actual board timeline to completion without sleeping, then
		# inspect the next forecast and capture its returned-to-rest state.
		board.call("_process", 30.0)
		board.set_process(false)
		_check((board.call("action_playback_snapshot") as Array).is_empty(), "Committed playback finishes")
		await _capture("rescue-%02d-rest.png" % round_number)
	_check(scene.battle_snapshot().get("outcome") == "victory", "Stock rescue reaches an authored victory")


func _check_playback(board: Node, round_number: int, expected: Dictionary, events: Array) -> void:
	var cues: Array = board.call("action_playback_snapshot").filter(
		func(cue): return cue.get("unit_id") == "harpooner")
	for clip in expected:
		_check(cues.any(func(cue): return cue.get("cast_key") == "harpooner" and cue.get("clip") == clip),
			"Rescue round %d committed %s plays its own cue" % [round_number, clip])
	for cue: Dictionary in cues:
		var clip := str(cue.get("clip", ""))
		_check(cue.get("cast_key") == "harpooner", "Cue belongs to the authored Harpooner")
		if clip in ["close_thrust", "ranged_cast"]:
			_check_attack_cue(cue, expected, events)
		if not CONTACT_FRAMES.has(clip):
			continue
		var entries: Array = board.get("_playback").get("_entries").filter(
			func(entry): return entry.cue == cue)
		_check(entries.size() == 1, "Rescue round %d schedules %s" % [round_number, clip])
		if entries.size() != 1:
			continue
		# Seek through the actual queue to the authored contact/release frame.
		var entry = entries[0]
		var at_ms: float = entry.clip.time_at_source_frame(CONTACT_FRAMES[clip])
		board.call("_process", maxf(0.0, at_ms - entry.elapsed_ms) / 1000.0 + 0.001)
		board.set_process(false)
		_check(entry.elapsed_ms >= at_ms and entry.elapsed_ms < entry.duration_ms,
			"Rescue round %d samples %s during its active clip" % [round_number, clip])
		seen[clip] = true
		await _capture("rescue-%02d-%s.png" % [round_number, clip])
		if clip == "ranged_cast":
			_check(entry.gift != null, "Ranged release has a detached projectile")
			if entry.gift == null:
				continue
			board.call("_process", 0.15)
			board.set_process(false)
			_check(entry.gift_from is Vector2 and entry.gift_to is Vector2
				and entry.flight_progress() > 0.0 and entry.flight_progress() < 1.0,
				"Released harpoon flies from the actor toward the actual target")
			await _capture("rescue-%02d-flight.png" % round_number)


func _check_attack_cue(cue: Dictionary, expected: Dictionary, events: Array) -> void:
	var clip: String = cue.clip
	var source: Variant = cue.get("source_cell")
	var target: Variant = cue.get("target_cell")
	_check(source is Vector2i and target is Vector2i, clip + " records real action geometry")
	if source is Vector2i and target is Vector2i:
		var distance: int = absi(source.x - target.x) + absi(source.y - target.y)
		_check(distance == (1 if clip == "close_thrust" else 2), clip + " matches actual target distance")
		_check(target == expected.get(clip), clip + " aims at the actual attack target")
	var reflected := false
	var attacked := false
	for event: Dictionary in events:
		var action: Dictionary = event.get("resolved_action", {})
		if action.get("unit_id") == "harpooner" and action.get("ability_id") == "enemy_harpoon":
			attacked = true
			reflected = event.type == "reflect"
	_check(attacked, clip + " comes from a committed stock harpoon attack")
	if clip == "ranged_cast" and reflected:
		_check(cue.get("recipients", []).any(func(recipient):
			return recipient.get("kind") == "guard" and recipient.get("cell") == target),
			"Reflected harpoon marks the ward at projectile impact")


func _capture(name: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	_check(viewport.get_texture().get_image().save_png(output.path_join(name)) == OK,
		"Saved " + name)


func _check_ready_is_not_placeholder(board: Node) -> void:
	board.set_process(false)
	await process_frame
	await RenderingServer.frame_post_draw
	var authored := viewport.get_texture().get_image()
	var cells: Dictionary = board.get("_cells").duplicate(true)
	var units: Array = board.get("_units").duplicate(true)
	var overlay: Dictionary = board.get("_overlay").duplicate(true)
	var fallback: Array = units.duplicate(true)
	for unit: Dictionary in fallback:
		if unit.get("id") == "harpooner":
			unit.erase("cast_key")
	_check(fallback.size() == units.size(), "Ready comparison preserves all board occupants")
	for index in units.size():
		if units[index].get("id") != "harpooner":
			_check(fallback[index] == units[index], "Ready comparison preserves other actors and geometry")
		else:
			var restored: Dictionary = fallback[index].duplicate(true)
			restored["cast_key"] = units[index].get("cast_key")
			_check(restored == units[index], "Only the Harpooner's cast binding changes")
	board.call("set_render_state", cells, fallback, overlay)
	board.set_process(false)
	await process_frame
	await RenderingServer.frame_post_draw
	var placeholder := viewport.get_texture().get_image()
	var changed := 0
	for y in authored.get_height():
		for x in authored.get_width():
			var delta := authored.get_pixel(x, y) - placeholder.get_pixel(x, y)
			if maxf(absf(delta.r), maxf(absf(delta.g), absf(delta.b))) > 4.0 / 255.0:
				changed += 1
	_check(changed > 100, "Authored ready visibly differs from the fallback figure")
	board.call("set_render_state", cells, units, overlay)
	board.set_process(false)


func _observe_rules(round_number: int, before: Dictionary, plan: Dictionary) -> Dictionary:
	var positions := {}
	var expected := {}
	for entity in before.units + before.obstacles:
		positions[entity.id] = entity.position
	for event: Dictionary in plan.events:
		var action: Dictionary = event.get("resolved_action", {})
		if action.get("unit_id") == "harpooner":
			if action.get("ability_id") == "move":
				facts["move"] = true
				expected["pursue"] = event.position
			elif action.get("ability_id") == "enemy_harpoon":
				var target := str(event.get("ward_id", event.get("target_id", "")))
				if positions.has(target):
					var source: Vector2i = action.source_cell
					var destination: Vector2i = positions[target]
					var distance := absi(source.x - destination.x) + absi(source.y - destination.y)
					if distance in [1, 2]:
						var kind := "close" if distance == 1 else "ranged"
						facts[kind] = true
						if distance == 2 and event.type == "reflect":
							facts["reflected ranged"] = true
						expected["close_thrust" if distance == 1 else "ranged_cast"] = destination
						print("Rescue round %d: stock %s attack %s -> %s at distance %d" % [
							round_number, kind, source, destination, distance])
		if event.get("type") == "damage" and event.get("target_id") == "harpooner" and event.get("amount", 0) > 0:
			var hp := -1
			for unit in plan.result.units:
				if unit.id == "harpooner":
					hp = int(unit.hp)
			var kind := "defeat" if hp <= 0 else "hit"
			facts[kind] = true
			expected[kind] = positions.get("harpooner")
			print("Rescue round %d: stock %s, resulting HP %d" % [round_number, kind, hp])
		match event.type:
			"move":
				positions[event.unit_id] = event.position
			"push", "repel", "pull":
				positions[event.target_id] = event.position
				if event.has("recoil_position"):
					positions[event.unit_id] = event.recoil_position
			"swap":
				positions[event.unit_id] = event.position
				positions[event.target_id] = event.target_position
	return expected


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _finish(error: String) -> void:
	if not error.is_empty():
		failures.append(error)
	call_deferred("_finish_after_teardown")


func _finish_after_teardown() -> void:
	if not await AudioTestTeardown.free_and_drain(self, viewport):
		failures.append("Audio teardown timed out after 500 ms; playback remains live.")
	if failures.is_empty():
		print("PASS: stock rescue Harpooner; captures in " + output)
	else:
		for failure in failures:
			push_error("FAIL: " + failure)
	quit(0 if failures.is_empty() else 1)
