extends "res://tests/guild/guild_full_catalog_test.gd"
## Run: godot --headless --path games/company-of-unlikely-heroes --script res://tests/presentation/guild_stay_friend_cast_test.gd

const CastSprites = preload("res://presentation/cast/cast_sprites.gd")
const CastPlayback = preload("res://presentation/cast/cast_playback.gd")


func _initialize() -> void:
	call_deferred("_run_stay_friend")


func _run_stay_friend() -> void:
	defs = Catalog.read_default()
	defs.characters.harpooner.behavior = "hold"
	defs.characters.ferryman.behavior = "hold"
	var profile := _profile()
	for id in ["recruit_necromancer", "necro_stay_friend"]:
		profile = Progression.purchased_profile(defs, profile, id)
		if profile.has("error"):
			_check(false, "Fixture purchases " + id + ": " + str(profile))
			_finish_stay_friend()
			return
	await _exercise_stay_friend(profile)
	_finish_stay_friend()


func _exercise_stay_friend(profile: Dictionary) -> void:
	var loadout := _action_loadout(profile, "necromancer", "necro_stay_friend")
	var state := _battle(profile, "necromancer", loadout)
	if state.is_empty():
		_check(false, "Stay, Friend deploys with its purchased guild kit")
		return
	state.obstacles = []
	_unit_at(state, "enemy").position = Vector2i(8, 3)
	var cell := Vector2i(2, 3)
	_check(not state.units.any(func(unit): return unit.get("character_id") == "skeleton"),
		"Fixture begins without a living skeleton or prior summon")
	var scene = load("res://main.tscn").instantiate()
	scene.configure_launch(PackedStringArray(["--mission=goblin_mob"]))
	root.add_child(scene)
	await process_frame
	await process_frame
	scene.call("_show_battle", state.duplicate(true))
	await process_frame
	var board: Node = scene.find_child("BridgeBoard", true, false)
	var driver = load("res://tests/support/storybook_driver.gd").new(self, scene)
	if not await driver.command("necromancer", "necro_stay_friend", "2,3"):
		_check(false, "Stay, Friend stages through battle controls: " + driver.error)
		scene.queue_free()
		await process_frame
		return
	var forecast: Dictionary = scene.get("_plan").duplicate(true)
	var summons: Array = forecast.get("events", []).filter(func(event):
		return event.get("type") == "summon" and event.get("unit_id") == "necromancer" \
			and event.get("ability_id") == "necro_stay_friend")
	_check(summons.size() == 1 and summons[0].get("position") == cell \
		and not summons[0].has("corpse_id"),
		"Stay, Friend forecasts one new skeleton at the chosen cell, without a corpse")
	var commit := scene.find_child("Commit", true, false) as BaseButton
	if commit == null or commit.disabled or not forecast.get("valid", false):
		_check(false, "Stay, Friend has a valid commit")
		scene.queue_free()
		await process_frame
		return
	commit.pressed.emit()
	await process_frame
	var after: Dictionary = scene.battle_snapshot()
	var skeletons: Array = after.units.filter(func(unit):
		return unit.get("character_id") == "skeleton" and unit.get("hp", 0) > 0)
	_check(after == forecast.get("result") and skeletons.size() == 1,
		"Committed Stay, Friend creates one living skeleton")
	if summons.size() != 1 or skeletons.size() != 1:
		scene.queue_free()
		await process_frame
		return
	var skeleton: Dictionary = skeletons[0]
	var skeleton_id: String = skeleton.id
	_check(skeleton_id == summons[0].get("summon_id") and skeleton.get("position") == cell \
		and skeleton.get("summoner_id") == "necromancer" and skeleton.get("stationary", false),
		"Chosen cell holds the newly summoned stationary skeleton")
	_check(not state.units.any(func(unit): return unit.get("id") == skeleton_id) \
		and rules.targets(after, "necromancer", "necro_stay_friend").is_empty(),
		"The new skeleton respects the living summon cap")
	var row: Dictionary = board.get("_units_by_id").get(skeleton_id, {})
	_check(row.get("cell") == cell and row.get("cast_key") == "skeleton",
		"Committed board has the new skeleton Ready figure without a delayed reveal requirement")
	var actions: Array = board.action_playback_snapshot().filter(func(cue):
		return cue.get("unit_id") == "necromancer" and cue.get("clip") == "summon_skeleton")
	_check(actions.size() == 1, "Committed Stay, Friend queues one Crypter summon gesture")
	if actions.size() == 1:
		var cue: Dictionary = actions[0]
		var use: Dictionary = cue.get("performance", {})
		_check(cue.get("cast_key") == "necromancer" and cue.get("target_cell") == cell \
			and use.get("source_ability_id") == "necro_stay_friend" \
			and use.get("form_id") == "necro_stay_friend" and use.get("branch") == "ordinary",
			"Summon gesture keeps Stay, Friend identity and aims at the selected cell")
		_check(cue.get("recipients", []) == [{"id": skeleton_id, "cell": cell, "kind": "summon"}],
			"Summon cue marks exactly the newly created skeleton")
		var art := CastSprites.new()
		art.load_manifest()
		var playback := CastPlayback.new()
		playback.enqueue([cue], art)
		var entries: Array = playback.get("_entries")
		_check(entries.size() == 1, "Stay, Friend plays the packaged Crypter gesture")
		if entries.size() == 1:
			var entry = entries[0]
			_check(entry.clip == art.clip_for("necromancer", "summon_skeleton") \
				and entry.gift == null and 20 in entry.clip.source_frames \
				and is_equal_approx(entry.clip.time_at_source_frame(20), 792.0) \
				and is_equal_approx(entry.impact_ms, 792.0),
				"Summon feedback uses F20 / 792 ms without a detached prop")
			playback.advance(791.0)
			_check(entry.progress() < 0.0, "Summon recipient ink cannot start before contact")
			playback.advance(2.0)
			_check(entry.progress() >= 0.0 and entry.progress() < 1.0,
				"Summon recipient ink is active just after contact")
	scene.queue_free()
	await process_frame


func _finish_stay_friend() -> void:
	if failures.is_empty():
		print("PASS: purchased Stay, Friend cast performance")
	else:
		for failure in failures:
			push_error("FAIL: " + failure)
	quit(0 if failures.is_empty() else 1)
