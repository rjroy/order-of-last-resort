extends "res://tests/guild/guild_full_catalog_test.gd"
## Run: godot --headless --path games/company-of-unlikely-heroes --script res://tests/presentation/guild_shared_sample_cast_test.gd

const BridgeArt = preload("res://presentation/battle/bridge_art.gd")
const Reactions = preload("res://rules/alchemy_reactions.gd")


func _initialize() -> void:
	call_deferred("_run_shared_sample")


func _run_shared_sample() -> void:
	defs = Catalog.read_default()
	defs.characters.harpooner.behavior = "hold"
	defs.characters.ferryman.behavior = "hold"
	var profile := _profile()
	for id in ["recruit_alchemist", "alchemist_shared_sample"]:
		profile = Progression.purchased_profile(defs, profile, id)
		if profile.has("error"):
			_check(false, "Fixture purchases " + id + ": " + str(profile))
			_finish_shared_sample()
			return
	await _exercise_shared_sample(profile)
	await _exercise_shared_sample(profile, true)
	_finish_shared_sample()


func _exercise_shared_sample(profile: Dictionary, cosmetic := false) -> void:
	var loadout := _action_loadout(profile, "alchemist", "alchemist_shared_sample")
	var state := _battle(profile, "alchemist", loadout)
	if state.is_empty():
		_check(false, "Shared Sample deploys with its purchased guild kit")
		return
	_unit_at(state, "enemy").position = Vector2i(5, 3)
	_unit_at(state, "patient").position = Vector2i(5, 4)
	state.units.append(_unit("secondary", "harpooner", Vector2i(6, 3), 20))
	state.obstacles = []
	var reaction_id := "upward_rain" if cosmetic else "emergency_crust"
	var found := false
	for seed_value in range(1, 1000):
		if Reactions.draw(seed_value, true).id == reaction_id:
			_unit_at(state, "alchemist").dose_rng_state = seed_value
			found = true
			break
	_check(found, "Shared Sample locks " + reaction_id)
	if not found:
		return
	var scene = load("res://main.tscn").instantiate()
	scene.configure_launch(PackedStringArray(["--mission=goblin_mob"]))
	root.add_child(scene)
	await process_frame
	await process_frame
	scene.call("_show_battle", state.duplicate(true))
	await process_frame
	var board: Node = scene.find_child("BridgeBoard", true, false)
	var driver = load("res://tests/support/storybook_driver.gd").new(self, scene)
	if not await driver.command("alchemist", "alchemist_shared_sample", "enemy"):
		_check(false, "Shared Sample stages through battle controls: " + driver.error)
		scene.queue_free()
		await process_frame
		return
	var forecast: Dictionary = scene.get("_plan").duplicate(true)
	var reactions: Array = forecast.get("events", []).filter(func(event):
		return event.get("type") == "alchemy_reaction" and event.get("unit_id") == "alchemist" \
			and event.get("ability_id") == "alchemist_shared_sample")
	_check(reactions.size() == 3 and reactions[0].get("target_id") == "enemy" \
		and reactions.back().get("target_id") != "enemy",
		"Forecast names the selected primary first and distinct adjacent recipients afterward")
	_check(reactions.all(func(reaction): return reaction.get("reaction_id") == reaction_id),
		"All shared recipients receive the same locked reaction")
	if cosmetic:
		_check(reactions.size() == 3 and reactions.all(func(reaction):
			return reaction.get("category") == "cosmetic" and not reaction.get("applied", true)),
			"Shared cosmetic reactions have no applied status, including the primary")
	var commit := scene.find_child("Commit", true, false) as BaseButton
	if commit == null or commit.disabled or not forecast.get("valid", false):
		_check(false, "Shared Sample has a valid commit")
		scene.queue_free()
		await process_frame
		return
	commit.pressed.emit()
	await process_frame
	_check(scene.battle_snapshot() == forecast.get("result"), "Shared Sample commits the forecast result")
	var actions: Array = board.action_playback_snapshot().filter(func(cue):
		return cue.get("unit_id") == "alchemist" and cue.get("clip") == "acid")
	_check(actions.size() == 1, "Committed Shared Sample queues one Mixologist Acid throw")
	if actions.size() == 1 and reactions.size() == 3:
		var cue: Dictionary = actions[0]
		_check(cue.get("cast_key") == "alchemist" and cue.get("target_id") == "enemy" \
			and cue.get("target_cell") == _unit_at(state, "enemy").position,
			"One throw aims at the selected primary, not a later secondary")
		var actual_damage: Array = forecast.get("events", []).filter(func(event):
			return event.get("type") == "damage" and event.get("source_id") == "alchemist" \
				and event.get("ability_id") == "alchemist_shared_sample")
		if actual_damage.is_empty():
			_check(not cue.get("recipients", []).any(func(recipient): return recipient.get("kind") == "hit"),
				"A reaction-only Shared Sample invents no damage feedback")
		_check_delivery(cue, reactions)
	scene.queue_free()
	await process_frame


func _check_delivery(cue: Dictionary, reactions: Array) -> void:
	# Replay the committed cue alone so other actors cannot obscure its impact.
	var board := BridgeArt.new()
	root.add_child(board)
	board.set_render_state({Vector2i(3, 3): "stone"}, [
		{"id": "alchemist", "art_key": "healer", "cast_key": "alchemist", "cell": Vector2i(3, 3)}])
	board.play_committed_actions([cue])
	board.set_process(false)
	var entries: Array = board.get("_playback").active()
	_check(entries.size() == 1, "Shared Sample plays one packaged performer")
	if entries.size() != 1:
		board.queue_free()
		return
	var entry = entries[0]
	_check(entry.clip == board.get("_cast").clip_for("alchemist", "acid") \
		and entry.gift == board.get("_cast").clip_for("alchemist", "acid_flask") and entry.gift != null \
		and is_equal_approx(entry.clip.release_ms, 708.0) and is_equal_approx(entry.impact_ms, 1008.0),
		"Mixologist's own flask releases at F18 and lands at 1008 ms")
	board._process(1.007)
	board.set_process(false)
	_check(board.committed_reaction_marks().is_empty(), "No Shared Sample reaction appears before landing")
	board._process(0.002)
	board.set_process(false)
	var marks: Array = board.committed_reaction_marks()
	_check(marks.size() == reactions.size(), "Every real shared reaction appears at landing")
	for reaction: Dictionary in reactions:
		_check(marks.any(func(mark): return mark.get("target_id") == reaction.get("target_id") \
			and mark.get("position") == reaction.get("position") \
			and mark.get("reaction_id") == reaction.get("reaction_id") \
			and mark.get("category") == reaction.get("category")),
			"Landing feedback matches actual reaction for " + str(reaction.get("target_id")))
	if not marks.is_empty():
		_check(marks.all(func(mark): return is_equal_approx(mark.at, marks[0].at)),
			"Shared reactions appear together rather than as staggered hits")
	if reactions[0].get("reaction_id") == "upward_rain":
		board._process(0.32)
		board.set_process(false)
		_check(board.committed_reaction_marks().is_empty(),
			"All three Upward Rain deliveries finish without a lingering seal")
	board.queue_free()


func _finish_shared_sample() -> void:
	if failures.is_empty():
		print("PASS: purchased Shared Sample cast performance")
	else:
		for failure in failures:
			push_error("FAIL: " + failure)
	quit(0 if failures.is_empty() else 1)
