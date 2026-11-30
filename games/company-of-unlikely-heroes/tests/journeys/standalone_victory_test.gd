extends "res://tests/support/scene_fixture.gd"

# Run: godot --headless --path games/company-of-unlikely-heroes --script res://tests/journeys/standalone_victory_test.gd
# Select one route with -- --mission=bridge_is_out.
# Replay each recipe independently, with a fresh company.
const ROUTES_PATH := "res://tests/fixtures/standalone_victory_routes.json"
const REQUIRED_MISSIONS := [
	"shield_wall", "explosive_situation", "unfortunate_healer", "duelists", "last_one_standing",
	"wrong_side_of_the_door", "cowardly_captain", "bridge_is_out", "last_wagon",
	"great_sheep_escape", "odd_couple", "dont_wake_the_giant", "hold_the_line",
	"unfortunate_ritual", "mirror_company"
]


func _run() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(ROUTES_PATH))
	if not parsed is Dictionary:
		_check(false, "Route file must contain a mission-keyed object")
		_finish()
		return
	var routes: Dictionary = parsed
	_check(routes.size() == REQUIRED_MISSIONS.size(), "Route file contains exactly the required missions")
	var selected := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--mission="):
			selected = arg.trim_prefix("--mission=")
	if not selected.is_empty() and selected not in REQUIRED_MISSIONS:
		_check(false, "Unknown standalone mission selector: " + selected)
		_finish()
		return
	var container := SubViewportContainer.new()
	container.size = VIEWPORT_SIZE
	viewport.size = VIEWPORT_SIZE
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	container.add_child(viewport)
	root.add_child(container)
	for id in REQUIRED_MISSIONS:
		if not selected.is_empty() and id != selected:
			continue
		if not routes.has(id):
			_check(false, "Route file contains " + id)
			continue
		var route: Dictionary = routes[id]
		var party: Array = route.get("party", [])
		if party.size() != 3:
			_check(false, id + ": standalone route needs a party")
			continue
		if id == "bridge_is_out":
			await _bridge_uninterrupted_run(party)
			await _bridge_knight_bypass(party)
			await _bridge_fall_forecast(party)
			await _bridge_summon_fall_forecast()
		await _launch(PackedStringArray(["--mission=" + id, "--party=" + ",".join(party)]))
		if scene.current_screen() != "battle":
			_check(false, id + ": standalone launch opens battle")
			continue
		var opening: Dictionary = scene.battle_snapshot()
		_check(opening.get("mission_id") == id and opening.get("party") == party,
			id + ": selected mission and party deploy")
		if await _play_route(id, route):
			_check(scene.get("_state").get("outcome") == "victory", id + ": route wins")
	_finish()


func _bridge_uninterrupted_run(party: Array) -> void:
	await _launch(PackedStringArray(["--mission=bridge_is_out", "--party=" + ",".join(party)]))
	if not await driver.order("wizard", "order_cautious"):
		_check(false, "Caster can hold for the unassisted Healer crossing: " + driver.error)
		return
	for target in ["1,2", "2,2", "3,2"]:
		if not await driver.command("healer", "move", target):
			var state: Dictionary = scene.battle_snapshot()
			var blocked_by_raider := false
			for unit: Dictionary in state.get("units", []):
				if unit.id == "bridge_raider" and unit.get("hp", 0) > 0 and unit.position == Vector2i(3, 2):
					blocked_by_raider = true
			_check(target == "3,2" and blocked_by_raider,
				"Direct run is blocked by the living original saboteur")
			return
		var before: Dictionary = scene.get("_state").duplicate(true)
		var plan: Dictionary = scene.get("_plan")
		if not plan.get("valid", false):
			_check(false, "Bridge direct run forecasts move to " + target)
			return
		_check(_same_state(scene.get("_state"), before), "Direct run forecast is pure")
		var predicted: Dictionary = plan.result.duplicate(true)
		await _press("Commit")
		_check(_same_state(scene.get("_state"), predicted), "Direct run commit matches forecast")
	var healer: Dictionary = {}
	for unit: Dictionary in scene.battle_snapshot().get("units", []):
		if unit.id == "healer":
			healer = unit
	_check(not healer.is_empty() and healer.get("hp", 0) <= 0,
		"Running straight across without interrupting the saboteur drops the Healer")


func _bridge_knight_bypass(party: Array) -> void:
	await _launch(PackedStringArray(["--mission=bridge_is_out", "--party=" + ",".join(party)]))
	if not await driver.order("wizard", "order_cautious"):
		_check(false, "Caster can hold for the unassisted Knight crossing: " + driver.error)
		return
	# No attack or enemy-interruption command is used on this route.
	for target in ["1,1", "2,1", "3,1", "4,1", "4,2", "5,2", "6,2"]:
		if not await driver.command("knight", "move", target):
			var state: Dictionary = scene.battle_snapshot()
			var occupant := false
			for unit: Dictionary in state.get("units", []):
				if unit.get("hp", 0) > 0 and unit.position == Vector2i(3, 1) \
						and unit.id not in state.party:
					occupant = true
			_check(target == "3,1" and occupant and driver.error == "Target 3,1 is not legal for move",
				"North-lane run is rejected specifically because a living opponent occupies D2")
			return
		var before: Dictionary = scene.get("_state").duplicate(true)
		var plan: Dictionary = scene.get("_plan")
		_check(plan.get("valid", false) and _same_state(scene.get("_state"), before),
			"Unassisted Knight crossing has a pure, valid forecast")
		if not plan.get("valid", false):
			return
		var predicted: Dictionary = plan.result.duplicate(true)
		await _press("Commit")
		_check(_same_state(scene.get("_state"), predicted),
			"Unassisted Knight crossing commit matches forecast")
		if predicted.get("outcome") != "ongoing":
			_check(predicted.get("outcome") != "victory",
				"Unassisted north-lane Knight run must not win without slowing saboteurs")
			return
	_check(scene.battle_snapshot().get("outcome") != "victory",
		"Unassisted north-lane Knight run must not win without slowing saboteurs")


func _bridge_fall_forecast(party: Array) -> void:
	await _launch(PackedStringArray(["--mission=bridge_is_out", "--party=" + ",".join(party)]))
	if not await driver.order("wizard", "order_cautious"):
		_check(false, "Caster can hold for the Healer fall forecast: " + driver.error)
		return
	if not await driver.command("healer", "move", "1,2"):
		_check(false, "Bridge fall forecast stages Healer's first move: " + driver.error)
		return
	await _press("Commit")
	await _press("Commit") # Wait in round two.
	var before: Dictionary = scene.battle_snapshot()
	if not await driver.command("healer", "move", "2,2"):
		_check(false, "Bridge fall forecast stages B3 to C3: " + driver.error)
		return
	var plan: Dictionary = scene.get("_plan")
	var falls: Array = plan.get("events", []).filter(func(event: Dictionary) -> bool:
		return event.get("type") == "collapse_fall" and event.get("unit_id") == "healer")
	_check(plan.get("valid", false) and scene.battle_snapshot() == before and falls.size() == 1,
		"Staged B3 to C3 forecasts the Healer falling without committing")
	var board := _node("BridgeBoard") as Control
	if board == null:
		_check(false, "Bridge board exposes forecast impact overlay")
		return
	var impact: Array = board.get("_overlay").get("impact", [])
	_check(Vector2i(2, 2) in impact and Vector2i(1, 2) not in impact,
		"Forecast fall hazard marks C3, the actual fall, not the Healer's old B3")


func _bridge_summon_fall_forecast() -> void:
	await _launch(PackedStringArray(["--mission=bridge_is_out", "--party=knight,necromancer,wizard"]))
	if not await driver.order("wizard", "order_cautious"):
		_check(false, "Caster can hold for the summon fall forecast: " + driver.error)
		return
	if not await driver.order("necromancer", "order_hold"):
		_check(false, "Crypter can hold until the summon fall forecast: " + driver.error)
		return
	if not await driver.command("necromancer", "move", "1,2"):
		_check(false, "Crypter can move to B3: " + driver.error)
		return
	await _press("Commit")
	await _press("Commit")
	var before: Dictionary = scene.battle_snapshot()
	if not await driver.command("necromancer", "summon_skeleton", "2,2"):
		_check(false, "Crypter can stage a skeleton on C3: " + driver.error)
		return
	var plan: Dictionary = scene.get("_plan")
	var falls: Array = plan.get("events", []).filter(func(event: Dictionary) -> bool:
		return event.get("type") == "collapse_fall" and event.get("unit_id") == "necromancer_skeleton" \
			and event.get("position") == Vector2i(2, 2))
	_check(plan.get("valid", false) and scene.battle_snapshot() == before and not falls.is_empty(),
		"Skeleton summoned onto C3 falls in the same forecast without committing")
	var board := _node("BridgeBoard") as Control
	if board == null:
		_check(false, "Bridge board exposes summon fall forecast overlay")
		return
	var impact: Array = board.get("_overlay").get("impact", [])
	_check(Vector2i(2, 2) in impact, "Forecast marks C3 when a newly summoned skeleton falls there")


func _play_route(id: String, route: Dictionary) -> bool:
	var rounds: Array = route.get("rounds", [])
	if rounds.is_empty():
		_check(false, id + ": winning rounds are not populated")
		return false
	for step_index in rounds.size():
		var step: Variant = rounds[step_index]
		if scene.current_screen() != "battle" or not step is Dictionary:
			_check(false, id + ": route has an extra or malformed round")
			return false
		var command: Dictionary = step.get("command", {})
		var context := "%s route_round=%d battle_round=%s actor=%s ability=%s target=%s" % [
			id, step_index + 1, scene.battle_snapshot().get("round", "?"),
			command.get("actor", ""), command.get("ability", ""), command.get("target", "")]
		for actor in step.get("orders", {}):
			if not await driver.order(str(actor), str(step.orders[actor])):
				_check(false, context + " " + driver.error)
				return false
		var before: Dictionary = scene.get("_state").duplicate(true)
		if not command.is_empty():
			if not await driver.command(str(command.get("actor", "")), str(command.get("ability", "")), str(command.get("target", ""))):
				_check(false, context + " " + driver.error)
				return false
		var plan: Dictionary = scene.get("_plan")
		if not plan.get("valid", false) or not _same_state(scene.get("_state"), before):
			_check(false, id + ": forecast must be valid and leave committed state unchanged")
			return false
		var forecast: Dictionary = plan.get("result", {}).duplicate(true)
		var commit := _node("Commit") as BaseButton
		if commit == null or commit.disabled or not commit.is_visible_in_tree():
			_check(false, id + ": forecast must enable Commit")
			return false
		await _press("Commit")
		if not _same_state(scene.get("_state"), forecast):
			_check(false, id + ": committed round must match forecast")
			return false
		if forecast.get("outcome") == "victory":
			_check(scene.get("_state").get("_terminal_commit", false),
				id + ": victory must be committed, not merely forecast")
			_check(step_index == rounds.size() - 1, id + ": route must end on its winning round")
			return true
		if forecast.get("outcome") != "ongoing":
			_check(false, id + ": route ended without victory")
			return false
	_check(false, id + ": route ended before victory")
	return false


func _same_state(left: Dictionary, right: Dictionary) -> bool:
	if not left.has("catalog") or not right.has("catalog"):
		return false
	var left_content: Dictionary = left.catalog.defs
	var right_content: Dictionary = right.catalog.defs
	var left_state := left.duplicate()
	var right_state := right.duplicate()
	left_state.erase("catalog")
	right_state.erase("catalog")
	# Commits add this marker only after the predicted terminal round.
	left_state.erase("_terminal_commit")
	right_state.erase("_terminal_commit")
	return left_content == right_content and left_state == right_state


func _finish() -> void:
	call_deferred("_finish_standalone_after_teardown")


func _finish_standalone_after_teardown() -> void:
	await _teardown_fixture()
	if failures.is_empty():
		print("PASS: standalone mission victories")
	else:
		for failure in failures:
			push_error("FAIL: " + failure)
	quit(0 if failures.is_empty() else 1)
