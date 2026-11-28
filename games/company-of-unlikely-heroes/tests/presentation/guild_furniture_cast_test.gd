extends "res://tests/guild/guild_full_catalog_test.gd"
## Run: godot --headless --path games/company-of-unlikely-heroes --script res://tests/presentation/guild_furniture_cast_test.gd

const CastCues = preload("res://presentation/cast/cast_cues.gd")
const CastSprites = preload("res://presentation/cast/cast_sprites.gd")
const CastPlayback = preload("res://presentation/cast/cast_playback.gd")
const RulesBoard = preload("res://rules/board.gd")


func _initialize() -> void:
	call_deferred("_run_furniture")


func _run_furniture() -> void:
	defs = Catalog.read_default()
	defs.characters.harpooner.behavior = "hold"
	defs.characters.ferryman.behavior = "hold"
	var profile := _profile()
	for id in ["recruit_rogue", "rogue_blame_furniture"]:
		profile = Progression.purchased_profile(defs, profile, id)
		if profile.has("error"):
			_check(false, "Fixture purchases " + id + ": " + str(profile))
			_finish_furniture()
			return
	await _blame_furniture_cast(profile)
	_finish_furniture()


func _blame_furniture_cast(profile: Dictionary) -> void:
	var loadout := _action_loadout(profile, "rogue", "rogue_blame_furniture")
	var state := _battle(profile, "rogue", loadout)
	if state.is_empty():
		_check(false, "Blame the Furniture deploys with its purchased guild kit")
		return
	_unit_at(state, "enemy").position = Vector2i(4, 3)
	_unit_at(state, "patient").position = Vector2i(5, 3)
	state.obstacles = [{"id": "crate", "object_id": "crate", "position": Vector2i(4, 4),
		"hp": 20, "max_hp": 20, "statuses": {}}]
	var scene = load("res://main.tscn").instantiate()
	scene.configure_launch(PackedStringArray(["--mission=goblin_mob"]))
	root.add_child(scene)
	await process_frame
	await process_frame
	scene.call("_show_battle", state.duplicate(true))
	await process_frame
	var scene_board: Node = scene.find_child("BridgeBoard", true, false)
	var driver = load("res://tests/support/storybook_driver.gd").new(self, scene)
	if not await driver.command("rogue", "rogue_blame_furniture", "enemy"):
		_check(false, "Blame the Furniture stages through battle controls: " + driver.error)
		scene.queue_free()
		await process_frame
		return
	var forecast: Dictionary = scene.get("_plan").duplicate(true)
	var commit := scene.find_child("Commit", true, false) as BaseButton
	if commit == null or commit.disabled or not forecast.get("valid", false):
		_check(false, "Blame the Furniture can commit a valid forecast")
		scene.queue_free()
		await process_frame
		return
	commit.pressed.emit()
	await process_frame
	var marked: Dictionary = scene.battle_snapshot()
	_check(marked == forecast.get("result") \
		and _unit_at(marked, "enemy").get("statuses", {}).has("furniture_misdirected"),
		"Committed guild action marks the chosen enemy")
	_check(RulesBoard.entity(marked, "crate").get("hp") == RulesBoard.entity(state, "crate").get("hp"),
		"Marking alone does not damage the furniture")
	var performances: Array = scene_board.action_playback_snapshot().filter(
		func(cue): return cue.get("unit_id") == "rogue" and cue.get("clip") == "misdirect")
	_check(performances.size() == 1, "Committed furniture mark queues one Dodger misdirect")
	if performances.size() == 1:
		var cue: Dictionary = performances[0]
		var enemy_cell: Vector2i = _unit_at(state, "enemy").position
		_check(cue.get("cast_key") == "rogue" and cue.get("target_id") == "enemy" \
			and cue.get("target_cell") == enemy_cell,
			"Dodger misdirect faces the marked enemy, not the furniture")
		_check(cue.get("recipients", []) == [{"id": "enemy", "cell": enemy_cell, "kind": "status"}],
			"Furniture mark has one enemy status recipient and no premature crate feedback")
		var art := CastSprites.new()
		art.load_manifest()
		var playback := CastPlayback.new()
		playback.enqueue([cue], art)
		var entries: Array = playback.get("_entries")
		_check(entries.size() == 1, "Furniture mark plays one packaged performer clip")
		if entries.size() == 1:
			var entry = entries[0]
			_check(entry.clip == art.clip_for("rogue", "misdirect") \
				and 14 in entry.clip.source_frames \
				and is_equal_approx(entry.clip.time_at_source_frame(14), 542.0) \
				and is_equal_approx(entry.impact_ms, 542.0),
				"Furniture status feedback is timed to misdirect F14 at 542 ms")
	scene.queue_free()
	await process_frame
	var hit: Dictionary = rules.preview(marked, "enemy", "enemy_attack", "patient", true)
	if not hit.get("valid", false):
		_check(false, "The marked enemy can attack the patient")
		return
	var after: Dictionary = rules.apply_plan(marked, hit)
	_check(after == hit.result \
		and RulesBoard.entity(after, "crate").get("hp", 0) < RulesBoard.entity(marked, "crate").get("hp", 0) \
		and _unit_at(after, "patient").hp == _unit_at(marked, "patient").hp,
		"Later committed attack damages the adjacent crate instead of the patient")
	var hit_cues: Array = CastCues.build(marked, after, hit.events, true)
	var attacks: Array = hit_cues.filter(func(cue): return cue.get("unit_id") == "enemy" \
		and cue.get("clip") == "close_thrust")
	_check(attacks.size() == 1 and attacks[0].get("target_id") == "crate" \
		and attacks[0].get("recipients", []) == [{"id": "crate", "cell": Vector2i(4, 4), "kind": "hit"}],
		"Later enemy attack alone carries the furniture hit feedback")


func _finish_furniture() -> void:
	if failures.is_empty():
		print("PASS: purchased furniture cast performance")
	else:
		for failure in failures:
			push_error("FAIL: " + failure)
	quit(0 if failures.is_empty() else 1)
