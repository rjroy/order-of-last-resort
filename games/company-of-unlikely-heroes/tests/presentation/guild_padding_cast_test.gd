extends "res://tests/guild/guild_full_catalog_test.gd"
## Run: godot --headless --path games/company-of-unlikely-heroes --script res://tests/presentation/guild_padding_cast_test.gd

const CastSprites = preload("res://presentation/cast/cast_sprites.gd")
const CastPlayback = preload("res://presentation/cast/cast_playback.gd")
const CastCues = preload("res://presentation/cast/cast_cues.gd")


func _initialize() -> void:
	call_deferred("_run_padding")


func _run_padding() -> void:
	defs = Catalog.read_default()
	defs.characters.harpooner.behavior = "hold"
	defs.characters.ferryman.behavior = "hold"
	var profile := Progression.purchased_profile(defs, _profile(), "healer_apply_padding")
	if profile.has("error"):
		_check(false, "Fixture purchases Apply Padding: " + str(profile))
		_finish_padding()
		return
	await _exercise_padding(profile, "patient", "ally_heal")
	await _exercise_padding(profile, "healer", "self_heal")
	_moving_patient(profile)
	# Let the headless audio mixer release stopped playback before engine exit.
	await create_timer(0.1).timeout
	_finish_padding()


func _exercise_padding(profile: Dictionary, target_id: String, clip_id: String) -> void:
	var loadout := _action_loadout(profile, "healer", "healer_apply_padding")
	var state := _battle(profile, "healer", loadout)
	if state.is_empty():
		_check(false, "Apply Padding deploys with its purchased guild kit")
		return
	_unit_at(state, "patient").position = Vector2i(1, 3)
	state.obstacles = []
	var original: Dictionary = _unit_at(state, target_id)
	var target_cell: Vector2i = original.position
	var scene = load("res://main.tscn").instantiate()
	scene.configure_launch(PackedStringArray(["--mission=goblin_mob"]))
	root.add_child(scene)
	await process_frame
	await process_frame
	scene.call("_show_battle", state.duplicate(true))
	await process_frame
	var board: Node = scene.find_child("BridgeBoard", true, false)
	var driver = load("res://tests/support/storybook_driver.gd").new(self, scene)
	if not await driver.command("healer", "healer_apply_padding", target_id):
		_check(false, "Apply Padding stages for " + target_id + ": " + driver.error)
		scene.queue_free()
		await process_frame
		return
	var forecast: Dictionary = scene.get("_plan").duplicate(true)
	var commits: Array = forecast.get("events", []).filter(func(event):
		return event.get("type") == "status" and event.get("unit_id") == "healer" \
			and event.get("target_id") == target_id and event.get("status_id") == "padding" \
			and event.get("ability_id") == "healer_apply_padding")
	_check(commits.size() == 1 and int(commits[0].get("amount", 0)) > 0,
		"Forecast contains one positive Padding grant for " + target_id)
	var commit := scene.find_child("Commit", true, false) as BaseButton
	if commit == null or commit.disabled or not forecast.get("valid", false):
		_check(false, "Apply Padding can commit on " + target_id)
		scene.queue_free()
		await process_frame
		return
	var impacts: Array[String] = []
	var effects: Node = scene.get_node_or_null("SoundEffects")
	_check(effects != null, "Apply Padding scene has the shared sound service")
	if effects != null:
		effects.volume = 1.0
		effects.master_volume = 1.0
		effects.sound_requested.connect(func(kind: String, unit_id: String, ability_id: String,
				cue_id: String, _gain: float):
			if kind == "impact" and unit_id == "healer" and ability_id == "healer_apply_padding":
				var player := effects.get_child(-1) as AudioStreamPlayer
				_check(player != null and player.playing and player.stream != null,
					"Apply Padding impact starts an actual audio player for " + target_id)
				impacts.append(cue_id))
	board.set_process(false)
	commit.pressed.emit()
	board.set_process(false)
	await process_frame
	var after: Dictionary = scene.battle_snapshot()
	var protected: Dictionary = _unit_at(after, target_id)
	_check(after == forecast.get("result") and protected.get("hp") == original.get("hp") \
		and int(protected.get("statuses", {}).get("padding", {}).get("amount", 0)) > 0,
		"Committed Padding protects " + target_id + " without restoring HP")
	var actions: Array = board.action_playback_snapshot().filter(func(cue):
		return cue.get("unit_id") == "healer" and cue.get("clip") == clip_id)
	_check(actions.size() == 1, "Committed Padding queues one " + clip_id + " for " + target_id)
	if actions.size() == 1:
		var cue: Dictionary = actions[0]
		_check(cue.get("cast_key") == "healer" and cue.get("target_id") == target_id \
			and cue.get("target_cell") == target_cell,
			"Padding gesture aims at its actual recipient " + target_id)
		_check(cue.get("recipients", []) == [{"id": target_id, "cell": target_cell, "kind": "guard"}],
			"Padding has one guard recipient, with no heal or hit ink")
		var art := CastSprites.new()
		art.load_manifest()
		var playback := CastPlayback.new()
		playback.enqueue([cue], art)
		var entries: Array = playback.get("_entries")
		_check(entries.size() == 1, "Padding plays one packaged Healer gesture")
		if entries.size() == 1:
			var entry = entries[0]
			_check(entry.clip == art.clip_for("healer", clip_id) and entry.gift == null \
				and 17 in entry.clip.source_frames \
				and is_equal_approx(entry.clip.time_at_source_frame(17), 667.0) \
				and is_equal_approx(entry.impact_ms, 667.0),
				"Padding guard feedback uses F17 contact without a projectile")
	board.call("_process", 10.0)
	board.set_process(false)
	_check(not board.action_playback_pending() and impacts == ["dressing"],
		"Apply Padding playback drains with one dressing impact for " + target_id)
	for player in scene.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
	scene.queue_free()
	await process_frame


func _moving_patient(profile: Dictionary) -> void:
	var loadout := _action_loadout(profile, "healer", "healer_apply_padding")
	var state := _battle(profile, "healer", loadout)
	if state.is_empty():
		_check(false, "Moving Padding fixture deploys")
		return
	# The Knight advances before the Healer's direct order in this round.
	var patient: Dictionary = _unit_at(state, "patient")
	patient.position = Vector2i(1, 3)
	_unit_at(state, "enemy").position = Vector2i(5, 3)
	state.obstacles = []
	state.units.erase(patient)
	state.units.push_front(patient)
	state = rules.set_order(state, "patient", "order_advance")
	_check(state.orders.get("patient") == "order_advance", "Patient can advance before Padding")
	var staged: Dictionary = rules.choose_manual(state, "healer", "healer_apply_padding", "patient")
	var plan: Dictionary = rules.preview_round(staged)
	if not plan.get("valid", false):
		_check(false, "Moving Padding round has a valid forecast")
		return
	var events: Array = plan.get("events", [])
	var move_index := -1
	var grant_index := -1
	for index in events.size():
		var event: Dictionary = events[index]
		if event.get("type") == "move" and event.get("unit_id") == "patient":
			move_index = index
		if event.get("type") == "status" and event.get("unit_id") == "healer" \
				and event.get("target_id") == "patient" and event.get("status_id") == "padding":
			grant_index = index
	_check(move_index >= 0 and grant_index > move_index,
		"Actual round moves the patient before the Padding grant")
	if move_index < 0 or grant_index <= move_index:
		return
	var grant_cell: Vector2i = events[move_index].position
	var after: Dictionary = rules.commit_round(staged, plan)
	_check(after == plan.result and grant_cell != patient.position \
		and _unit_at(after, "patient").get("statuses", {}).has("padding"),
		"Committed round grants Padding after the patient leaves the opening cell")
	var cues: Array = CastCues.build(staged, after, events, true)
	var pads: Array = cues.filter(func(cue):
		return cue.get("unit_id") == "healer" and cue.get("clip") == "ally_heal")
	_check(pads.size() == 1, "Moving patient has one Padding performer")
	if pads.size() == 1:
		_check(pads[0].get("target_id") == "patient" and pads[0].get("target_cell") == grant_cell \
			and pads[0].get("recipients", []) == [{"id": "patient", "cell": grant_cell, "kind": "guard"}],
			"Padding targets the patient's grant-time cell, not its opening cell")
	# A later real attack consumes the buffer; it must not replay the grant.
	var attack_state := after.duplicate(true)
	var target: Dictionary = _unit_at(attack_state, "patient")
	_unit_at(attack_state, "enemy").position = target.position + Vector2i(0, 1)
	var hit: Dictionary = rules.preview(attack_state, "enemy", "enemy_attack", "patient", true)
	_check(hit.get("valid", false), "Attacker can strike the padded patient")
	if not hit.get("valid", false):
		return
	var absorbed: Array = hit.get("events", []).filter(func(event):
		return event.get("type") == "status" and event.get("status_id") == "padding" \
			and event.get("unit_id") == "patient")
	_check(not absorbed.is_empty(), "Real incoming attack consumes Padding")
	var hit_cues: Array = CastCues.build(attack_state, rules.apply_plan(attack_state, hit), hit.events, true)
	_check(not hit_cues.any(func(cue): return cue.get("unit_id") == "healer" \
		and cue.get("clip") in ["ally_heal", "self_heal"]),
		"Padding absorption does not replay the Healer's grant gesture")


func _finish_padding() -> void:
	if failures.is_empty():
		print("PASS: purchased Apply Padding cast performances")
	else:
		for failure in failures:
			push_error("FAIL: " + failure)
	quit(0 if failures.is_empty() else 1)
