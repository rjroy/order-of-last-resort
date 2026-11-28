extends "res://tests/guild/guild_full_catalog_test.gd"
## Run: godot --headless --path games/company-of-unlikely-heroes --script res://tests/presentation/guild_smith_sweep_cast_test.gd

const CastCues = preload("res://presentation/cast/cast_cues.gd")
const BridgeArt = preload("res://presentation/battle/bridge_art.gd")


func _initialize() -> void:
	call_deferred("_run_sweep")


func _run_sweep() -> void:
	defs = Catalog.read_default()
	defs.characters.harpooner.behavior = "hold"
	defs.characters.archer.behavior = "hold"
	defs.characters.ferryman.behavior = "hold"
	var profile := _profile()
	for id in ["recruit_blacksmith", "blacksmith_sweep"]:
		profile = Progression.purchased_profile(defs, profile, id)
		if profile.has("error"):
			_check(false, "Fixture purchases " + id + ": " + str(profile))
			_finish_sweep()
			return
	await _exercise_sweep(profile)
	await _exercise_sweep(profile, true)
	_finish_sweep()


func _exercise_sweep(profile: Dictionary, guarded := false) -> void:
	var loadout := _action_loadout(profile, "blacksmith", "blacksmith_sweep")
	var state := _battle(profile, "blacksmith", loadout)
	if state.is_empty():
		_check(false, "Sweep deploys with its purchased guild kit")
		return
	_unit_at(state, "enemy").position = Vector2i(2, 3)
	_unit_at(state, "patient").position = Vector2i(4, 3)
	_unit_at(state, "patient").hp = _unit_at(state, "patient").max_hp
	state.units.append(_unit("secondary", "harpooner", Vector2i(3, 4), 20))
	if guarded:
		_unit_at(state, "enemy").character_id = "archer"
		state.units.append(_unit("shieldbearer", "shieldbearer", Vector2i(2, 4), 20))
	state.obstacles = []
	var scene = load("res://main.tscn").instantiate()
	scene.configure_launch(PackedStringArray(["--mission=goblin_mob"]))
	root.add_child(scene)
	await process_frame
	await process_frame
	scene.call("_show_battle", state.duplicate(true))
	await process_frame
	var board: Node = scene.find_child("BridgeBoard", true, false)
	var driver = load("res://tests/support/storybook_driver.gd").new(self, scene)
	if not await driver.command("blacksmith", "blacksmith_sweep", "enemy"):
		_check(false, "Sweep stages through battle controls: " + driver.error)
		scene.queue_free()
		await process_frame
		return
	var forecast: Dictionary = scene.get("_plan").duplicate(true)
	var damage: Array = forecast.get("events", []).filter(func(event):
		return event.get("type") == "damage" and event.get("source_id") == "blacksmith" \
			and event.get("ability_id") == "blacksmith_sweep")
	var hits: Array = damage.filter(func(event): return int(event.get("amount", 0)) > 0)
	if guarded:
		_check(damage.size() == 2 and damage[0].get("target_id") == "enemy" \
			and int(damage[0].get("amount", -1)) == 0 and int(damage[0].get("hp_lost", -1)) == 0 \
			and hits.size() == 1 and hits[0].get("target_id") == "secondary",
			"Shieldbearer blocks primary Sweep damage while the secondary takes a real hit")
	else:
		_check(hits.size() == 2 and hits[0].get("target_id") == "enemy" \
			and hits[1].get("target_id") == "secondary",
			"Sweep forecasts the chosen primary and the other adjacent opponent")
	var commit := scene.find_child("Commit", true, false) as BaseButton
	if commit == null or commit.disabled or not forecast.get("valid", false):
		_check(false, "Sweep has a valid commit")
		scene.queue_free()
		await process_frame
		return
	commit.pressed.emit()
	await process_frame
	var after: Dictionary = scene.battle_snapshot()
	_check(after == forecast.get("result") \
		and (_unit_at(after, "enemy").hp == _unit_at(state, "enemy").hp if guarded \
			else _unit_at(after, "enemy").hp < _unit_at(state, "enemy").hp) \
		and _unit_at(after, "secondary").hp < _unit_at(state, "secondary").hp \
		and _unit_at(after, "patient").hp == _unit_at(state, "patient").hp,
		"Committed Sweep preserves the forecast HP changes and leaves the ally unharmed")
	var actions: Array = board.action_playback_snapshot().filter(func(cue):
		return cue.get("unit_id") == "blacksmith" and cue.get("clip") == "sweep")
	_check(actions.size() == 1, "Committed Sweep queues one Smith sweep performer")
	if actions.size() == 1 and hits.size() == (1 if guarded else 2):
		var cue: Dictionary = actions[0]
		var primary: Vector2i = _unit_at(state, "enemy").position
		var secondary: Vector2i = _unit_at(state, "secondary").position
		var use: Dictionary = cue.get("performance", {})
		_check(cue.get("cast_key") == "blacksmith" and cue.get("target_id") == "enemy" \
			and cue.get("target_cell") == primary \
			and use.get("form_id") == "blacksmith_sweep" \
			and use.get("source_ability_id") == "blacksmith_sweep",
			"Smith's Sweep keeps its identity and aims at the selected primary")
		var expected_recipients := [{"id": "secondary", "cell": secondary, "kind": "hit"}]
		if not guarded:
			expected_recipients.push_front({"id": "enemy", "cell": primary, "kind": "hit"})
		_check(cue.get("recipients", []) == expected_recipients,
			"Sweep marks only its actual positive-damage recipients")
		var effects: Array = use.get("effects", [])
		_check(effects.size() == hits.size() and effects.all(func(effect):
			return effect.get("kind") == "damage" and hits.any(func(hit):
				return hit.get("target_id") == effect.get("target_id") \
					and hit.get("amount") == effect.get("amount"))),
			"Sweep presents the real damage effects without invented HP, status or movement")
		_check(cue.get("motions", []).is_empty() and not cue.has("hero_knockdown") \
			and not cue.get("pull_recoil_down", false),
			"Sweep invents no displacement or performer knockdown")
		if not guarded:
			_check_sweep_playback(cue, primary)
	scene.queue_free()
	await process_frame


func _check_sweep_playback(cue: Dictionary, primary: Vector2i) -> void:
	var board := BridgeArt.new()
	root.add_child(board)
	board.set_render_state({Vector2i(3, 3): "stone", primary: "stone"}, [
		{"id": "blacksmith", "art_key": "blacksmith", "cast_key": "blacksmith",
			"cell": Vector2i(3, 3), "facing": 1}])
	var art = board.get("_cast")
	var sweep = art.clip_for("blacksmith", "sweep")
	var hammer = art.clip_for("blacksmith", "hammer_time")
	_check(sweep != null and hammer != null and sweep != hammer \
		and CastCues.CLIPS.blacksmith.blacksmith_hammer_time == ["attack", "hammer_time"],
		"Distinct packaged Sweep leaves Hammer Time's existing binding intact")
	board.play_committed_actions([cue])
	board.set_process(false)
	var entries: Array = board.get("_playback").active()
	_check(entries.size() == 1, "Sweep plays one packaged Smith performer")
	if entries.size() == 1:
		var entry = entries[0]
		_check(entry.clip == sweep and entry.facing == -1.0 and entry.gift == null \
			and 17 in entry.clip.source_frames \
			and is_equal_approx(entry.clip.time_at_source_frame(17), 667.0) \
			and is_equal_approx(entry.impact_ms, 667.0),
			"Smith faces the actual left-hand primary and both hits share F17 / 667 ms contact")
		board._process(0.666)
		_check(entry.progress() < 0.0, "Sweep hit ink cannot start before contact")
		board._process(0.002)
		_check(entry.progress() >= 0.0 and entry.progress() < 1.0,
			"Both Sweep hit recipients reach the shared contact beat")
	board.queue_free()


func _finish_sweep() -> void:
	if failures.is_empty():
		print("PASS: purchased Smith Sweep cast performance")
	else:
		for failure in failures:
			push_error("FAIL: " + failure)
	quit(0 if failures.is_empty() else 1)
