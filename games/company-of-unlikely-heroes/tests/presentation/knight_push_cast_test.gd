extends "res://tests/guild/guild_full_catalog_test.gd"
## Run: godot --headless --path games/company-of-unlikely-heroes --script res://tests/presentation/knight_push_cast_test.gd

const Cues = preload("res://presentation/cast/cast_cues.gd")
const CastSprites = preload("res://presentation/cast/cast_sprites.gd")
const Playback = preload("res://presentation/cast/cast_playback.gd")
const SoundEffects = preload("res://presentation/audio/sound_effects.gd")


func _initialize() -> void:
	call_deferred("_run_push")


func _run_push() -> void:
	# The inherited commission fixture has no story-board snapshot.
	defs = preload("res://tests/fixtures/controlled_commission.gd").ordinary_only(Catalog.read_default())
	defs.characters.harpooner.behavior = "hold"
	defs.characters.ferryman.behavior = "hold"
	# Keep collision and crate-break expectations independent of stock tuning.
	defs.abilities.knight_push.params.collision_damage = 2
	var profile := _profile()
	for blocked in [false, true]:
		for away in [false, true]:
			await _exercise(profile, blocked, away)
	for hp in [1, 5]:
		await _blocked_crate_ui(profile, hp)
	for failure in failures:
		push_error("FAIL: " + failure)
	if failures.is_empty():
		print("PASS: ordinary Knight Push")
	quit(0 if failures.is_empty() else 1)


func _exercise(profile: Dictionary, blocked: bool, away: bool) -> void:
	var label := "blocked=%s shield_away=%s" % [blocked, away]
	var state := _battle(profile, "knight", Progression.default_loadout(defs, profile, "knight"))
	if state.is_empty():
		_check(false, label + " creates a battle fixture")
		return
	_unit_at(state, "enemy").position = Vector2i(2, 3)
	if away:
		_unit_at(state, "knight")["shield_position"] = Vector2i(8, 8)
	if blocked:
		state.obstacles = [{"id": "wall", "object_id": "crate", "statuses": {},
			"position": Vector2i(1, 3), "hp": 10, "max_hp": 10}]
	var plan: Dictionary = rules.preview(state, "knight", "knight_push", "enemy")
	if not plan.get("valid", false):
		_check(false, label + " is a legal stock Push")
		return
	var after: Dictionary = rules.apply_plan(state, plan)
	var enemy := _unit_at(after, "enemy")
	_check(enemy.position == (Vector2i(2, 3) if blocked else Vector2i(1, 3)) \
		and enemy.hp == (18 if blocked else 20),
		label + " resolves collision damage or one clear displacement")
	_check(plan.events.any(func(event): return event.get("type") == ("damage" if blocked else "push")),
		label + " retains the corresponding resolved event")

	# The post-round rows can have changed again after this action. Neither the
	# aim nor the shield at Push time should be inferred from those final rows.
	var later := after.duplicate(true)
	_unit_at(later, "enemy").position = Vector2i(7, 7)
	if away:
		_unit_at(later, "knight").erase("shield_position")
	else:
		_unit_at(later, "knight")["shield_position"] = Vector2i(8, 8)
	var cues := Cues.build(state, later, plan.events, true)
	var owners := cues.filter(func(cue): return cue.get("unit_id") == "knight" \
		and cue.get("action_beat", false))
	_check(owners.size() == 1, label + " produces one ordinary performer")
	if owners.size() == 1:
		var cue: Dictionary = owners[0]
		var performance: Dictionary = cue.get("performance", {})
		_check(performance.get("branch") == "ordinary" \
			and performance.get("form_id") == "knight_push" \
			and performance.get("shield_away") == away \
			and performance.get("aim", {}).get("id") == "enemy" \
			and performance.get("aim", {}).get("cell") == Vector2i(2, 3),
			label + " retains action-time aim and shield despite changed final rows")
		_check(cue.get("target_id") == "enemy" and cue.get("target_cell") == Vector2i(2, 3),
			label + " performer faces the recipient's original cell")
		_check(cue.get("recipients", []).any(func(recipient):
			return recipient.get("id") == "enemy" \
				and recipient.get("kind") == ("hit" if blocked else "shift")),
			label + " reports only the resolved recipient feedback")
		_check(not cue.get("recipients", []).any(func(recipient):
			return recipient.get("kind") == ("shift" if blocked else "hit")),
			label + " does not invent collision or displacement feedback")
		var sound := SoundEffects.new()
		_check(sound._family(cue.get("audio_ability", ""), cue.get("audio_handler", ""),
			cue.get("audio_recipe", "")) == "shunt", label + " retains the shunt sound family")
		sound.free()
		_check_timeline(cue, away, blocked, label)

	if not blocked and not away:
		await _commit_ui(state)


func _check_timeline(cue: Dictionary, away: bool, blocked: bool, label: String) -> void:
	var art := CastSprites.new()
	art.load_manifest()
	var key := "push_unshielded" if away else "push"
	var clip = art.clip_for("knight", key)
	_check(clip != null, label + " packages " + key)
	if clip == null:
		return
	var timeline := Playback.new()
	timeline.enqueue([cue], art)
	var entries: Array = timeline.get("_entries")
	_check(entries.size() == 1, label + " mounts one Push clip")
	if entries.size() != 1:
		return
	var entry = entries[0]
	_check(entry.clip == clip and not entry.cue.get("silent_action", false) \
		and 12 in clip.source_frames and is_equal_approx(clip.time_at_source_frame(12), 458.0) \
		and is_equal_approx(entry.impact_ms, 458.0),
		label + " plays the equipment-correct take with F12 contact")
	var motions: Array = timeline.get("_motions")
	if blocked:
		_check(motions.is_empty(), label + " collision has no slide")
		return
	_check(motions.size() == 1, label + " queues one actual shunt")
	if motions.size() != 1:
		return
	var motion: Dictionary = motions[0]
	_check(motion.from == Vector2i(2, 3) and motion.to == Vector2i(1, 3) \
		and is_equal_approx(-motion.elapsed_ms, entry.impact_ms - entry.elapsed_ms) \
		and is_equal_approx(motion.duration_ms, 180.0) and not motion.step,
		label + " shunts from origin to landing over 180 ms beginning at contact")
	timeline.advance(entry.impact_ms - entry.elapsed_ms - 1.0)
	_check(timeline.actor_cell("enemy", Vector2i(1, 3)) == Vector2i(2, 3) \
		and is_zero_approx(timeline.movement_fraction("enemy")),
		label + " keeps the recipient at origin before contact")
	timeline.advance(91.0)
	_check(is_equal_approx(timeline.movement_fraction("enemy"), 0.5),
		label + " moves halfway 90 ms after contact")
	timeline.advance(90.0)
	_check(timeline.actor_cell("enemy", Vector2i(2, 3)) == Vector2i(1, 3),
		label + " completes the slide 180 ms after contact")


func _commit_ui(state: Dictionary) -> void:
	var scene = load("res://main.tscn").instantiate()
	scene.configure_launch(PackedStringArray(["--mission=goblin_mob"]))
	root.add_child(scene)
	await process_frame
	await process_frame
	scene.call("_show_battle", state.duplicate(true))
	await process_frame
	var driver = load("res://tests/support/storybook_driver.gd").new(self, scene)
	var staged: bool = await driver.command("knight", "knight_push", "enemy")
	var button := scene.find_child("Commit", true, false) as BaseButton
	_check(staged and button != null and not button.disabled, "Stock Push stages through UI Commit")
	if staged and button != null and not button.disabled:
		button.pressed.emit()
		var board: Node = scene.find_child("BridgeBoard", true, false)
		var mounted: Array = board.action_playback_snapshot().filter(func(cue):
			return cue.get("unit_id") == "knight" and cue.get("clip") == "push")
		_check(_unit_at(scene.battle_snapshot(), "enemy").position == Vector2i(1, 3) \
			and mounted.size() == 1,
			"UI Commit resolves the displacement and mounts the Knight Push")
	scene.queue_free()
	await process_frame


func _blocked_crate_ui(profile: Dictionary, opening_hp: int) -> void:
	var state := _battle(profile, "knight", Progression.default_loadout(defs, profile, "knight"))
	if state.is_empty():
		_check(false, "blocked crate with %d HP creates a battle fixture" % opening_hp)
		return
	_unit_at(state, "enemy").position = Vector2i(7, 7)
	state.obstacles = [
		{"id": "crate", "object_id": "crate", "position": Vector2i(2, 3),
			"hp": opening_hp, "max_hp": opening_hp, "statuses": {}},
		{"id": "wall", "object_id": "crate", "position": Vector2i(1, 3),
			"hp": 10, "max_hp": 10, "statuses": {}},
	]
	var label := "blocked crate with %d HP" % opening_hp
	var scene = load("res://main.tscn").instantiate()
	scene.configure_launch(PackedStringArray(["--mission=goblin_mob"]))
	root.add_child(scene)
	await process_frame
	await process_frame
	scene.call("_show_battle", state.duplicate(true))
	await process_frame
	var driver = load("res://tests/support/storybook_driver.gd").new(self, scene)
	var staged: bool = await driver.command("knight", "knight_push", "crate")
	var commit := scene.find_child("Commit", true, false) as BaseButton
	_check(staged and commit != null and not commit.disabled, label + " stages a legal stock Push")
	if staged and commit != null and not commit.disabled:
		var board: Node = scene.find_child("BridgeBoard", true, false)
		board.set_process(false)
		commit.pressed.emit()
		board.set_process(false)
		var result: Dictionary = scene.battle_snapshot()
		var crates: Array = result.obstacles.filter(func(item): return item.id == "crate")
		var expected_hp := maxi(0, opening_hp - 2)
		_check((crates.is_empty() and expected_hp == 0) \
			or (crates.size() == 1 and crates[0].hp == expected_hp \
				and crates[0].position == Vector2i(2, 3)),
			label + " commits collision damage without displacement")
		var playback = board.get("_playback")
		var entries: Array = playback.get("_entries").filter(func(entry):
			return entry.cue.get("unit_id") == "knight" and entry.cue.get("clip") == "push")
		var motions: Array = playback.get("_motions").filter(func(motion):
			return motion.get("unit_id") == "crate")
		_check(entries.size() == 1 and motions.is_empty(), label + " mounts Push without a crate slide")
		if entries.size() == 1:
			var entry = entries[0]
			_check(is_equal_approx(entry.impact_ms, 458.0), label + " contacts at F12")
			board.call("_process", (entry.impact_ms - entry.elapsed_ms - 1.0) / 1000.0)
			board.set_process(false)
			_check(_visible_crate_hp(board) == opening_hp,
				label + " retains its opening presentation HP until contact")
			board.call("_process", 0.002)
			board.set_process(false)
			_check(_visible_crate_hp(board) == (-1 if expected_hp == 0 else expected_hp),
				label + " updates or disappears at contact")
	scene.queue_free()
	await process_frame


func _visible_crate_hp(board: Node) -> int:
	# These are the same projected obstacle rows and visibility predicate used
	# by the tactical drawing path; this is not a graphical draw assertion.
	for obstacle: Dictionary in board.call("_presentation_obstacles"):
		if obstacle.id == "crate" and board.call("_obstacle_position", obstacle) != null:
			return int(obstacle.hp)
	return -1
