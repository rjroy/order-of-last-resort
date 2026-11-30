extends SceneTree
## godot --headless --path games/company-of-unlikely-heroes --script res://tests/presentation/borrowed_armor_indicator_test.gd
## Committed event lifecycle only. The filled breastplate's pixels are reviewed separately.

const Catalog = preload("res://content/catalog.gd")
const Rules = preload("res://rules/rules.gd")
const Board = preload("res://rules/board.gd")
const Cues = preload("res://presentation/cast/cast_cues.gd")
const BridgeArt = preload("res://presentation/battle/bridge_art.gd")

var rules := Rules.new()
var board := BridgeArt.new()
var failures: Array[String] = []
var completed := 0
var inspection_completed := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.add_child(board)
	board.set_process(false)
	for mission in ["borrowed_armor", "veteran_borrowed_armor"]:
		_exercise(mission)
	_check(completed == 2, "Both stock mission cases completed")
	board.free()
	await _inspection_scene()
	_check(inspection_completed, "Stationary-hover and moving-recipient inspection fixture completed")
	for failure in failures:
		push_error("FAIL: " + failure)
	if failures.is_empty():
		print("PASS: borrowed armor committed indicator lifecycle")
	quit(0 if failures.is_empty() else 1)


func _check(value: bool, message: String) -> bool:
	if not value:
		failures.append(message)
	return value


func _active() -> Dictionary:
	# Dynamic lookup deliberately permits a useful RED before the board seam exists.
	var value: Variant = board.get("_active_borrowed_armor")
	return value if value is Dictionary else {}


func _render(state: Dictionary) -> void:
	var cells := {}
	var rows := []
	for unit: Dictionary in state.units:
		cells[unit.position] = "stone"
		rows.append({"id": unit.id, "cell": unit.position, "hp": unit.hp,
			"max_hp": unit.max_hp, "art_key": "enemy",
			"cast_key": Cues.cast_key_for(state, unit)})
	board.set_render_state(cells, rows)
	board.set_process(false)


func _tick() -> void:
	board._process(0.01)
	board.set_process(false)


func _wait_for(expected: Dictionary, label: String) -> bool:
	for unused in 500:
		if _active() == expected:
			return true
		if not board.action_playback_pending():
			break
		_tick()
	return _check(false, label + ": expected %s, got %s" % [expected, _active()])


func _drain(label: String) -> void:
	for unused in 1000:
		if not board.action_playback_pending():
			break
		_tick()
	_check(not board.action_playback_pending(), label + ": playback finishes within bound")
	_check(_active().is_empty(), label + ": settled playback clears indicator")


func _grant(state: Dictionary, expected_target: String, label: String) -> Array:
	var plan: Dictionary = rules.preview_round(state)
	if not _check(plan.get("valid", false), label + ": round preview is valid"):
		return []
	_check(_active().is_empty(), label + ": preview alone does not activate armor")
	var grants: Array = plan.get("events", []).filter(func(event):
		return event.get("type") == "borrowed_armor" and not event.has("amount"))
	if not _check(grants.size() == 1 and grants[0].get("unit_id") == "armor_lender"
			and grants[0].get("target_id") == expected_target, label + ": real grant names lender and recipient"):
		return []
	var ordinary: Array = Cues.build(state, plan.result, grants, true)
	_check(ordinary.size() == 1 and ordinary[0].get("clip") == "lend_armor"
		and not ordinary[0].has("performance"), label + ": opt-out retains only the ordinary lending cue")
	return Cues.build(state, plan.result, grants, true, {}, true)


func _start_grant(state: Dictionary, recipient: String, label: String) -> bool:
	var cues := _grant(state, recipient, label)
	if cues.is_empty():
		_check(false, label + ": grant produces committed cues")
		return false
	board.prepare_committed_presentation(cues)
	board.play_committed_actions(cues)
	board.set_process(false)
	var expected := {}
	expected[recipient] = "armor_lender"
	return _wait_for(expected, label + ": grant becomes active")


func _attack(state: Dictionary, target: String, label: String) -> Dictionary:
	var staged: Dictionary = state.duplicate(true)
	Board.entity(staged, "healer").position = Vector2i(2, 2)
	Board.entity(staged, target).position = Vector2i(3, 2)
	var plan: Dictionary = rules.preview(staged, "healer", "healer_bonk", target)
	if not _check(plan.get("valid", false), label + ": controlled bonk is legal"):
		return {}
	var result: Dictionary = rules.apply_plan(staged, plan)
	return {"before": staged, "after": result, "events": plan.events,
		"cues": Cues.build(staged, result, plan.events, true, {}, true)}


func _exercise(mission: String) -> void:
	var state: Dictionary = Rules.open_mission(Catalog.read_default(), mission, ["knight", "healer", "wizard"])
	if not _check(not state.is_empty(), mission + ": stock mission opens"):
		return
	# The raw field is a stale previous-round fact, not an opening presentation grant.
	Board.entity(state, "armor_guard")["borrowed_armor"] = "armor_lender"
	_render(state)
	_check(_active().is_empty(), mission + ": stale raw armor is hidden while planning")
	if not _start_grant(state, "armor_guard", mission + " first"):
		board.clear_action_playback()
		return
	var hit := _attack(state, "armor_guard", mission + " spend")
	if hit.is_empty():
		board.clear_action_playback()
		return
	var spends: Array = hit.events.filter(func(event):
		return event.get("type") == "borrowed_armor" and event.has("amount"))
	_check(spends.size() == 1 and spends[0].get("unit_id") == "armor_lender"
		and spends[0].get("target_id") == "armor_guard", mission + ": real hit spends the armor")
	board.prepare_committed_presentation(hit.cues)
	board.play_committed_actions(hit.cues)
	board.set_process(false)
	_check(_active() == {"armor_guard": "armor_lender"}, mission + ": queued hit does not spend early")
	if _wait_for({}, mission + ": actual hit clears armor"):
		_check(board.action_playback_pending(), mission + ": spend clears before playback settles")
	_drain(mission + " spend")

	# Change nearest ally before the next round. The old stale value must not win.
	var next: Dictionary = state.duplicate(true)
	Board.entity(next, "armor_guard").position = Vector2i(0, 0)
	Board.entity(next, "armor_archer").position = Vector2i(5, 2)
	_render(next)
	_check(_active().is_empty(), mission + ": next planning phase is clear")
	if _start_grant(next, "armor_archer", mission + " second"):
		board.clear_action_playback()
		_check(_active().is_empty(), mission + ": explicit playback end clears unspent armor")
		# Also cover normal completion when there is no hit.
		if _start_grant(next, "armor_archer", mission + " unspent"):
			_drain(mission + " unspent")
	for victim in ["armor_lender", "armor_archer"]:
		if not _start_grant(next, "armor_archer", mission + " before defeat of " + victim):
			board.clear_action_playback()
			continue
		var lethal_state: Dictionary = next.duplicate(true)
		# This isolated lethal event represents a later unprotected hit, not a
		# second rules evaluation of the presentation's existing grant.
		Board.entity(lethal_state, "armor_archer").erase("borrowed_armor")
		Board.entity(lethal_state, victim).hp = 1
		var lethal := _attack(lethal_state, victim, mission + " defeat " + victim)
		if lethal.is_empty():
			board.clear_action_playback()
			continue
		_check(Board.entity(lethal.after, victim).hp == 0, mission + ": controlled victim actually falls")
		board.prepare_committed_presentation(lethal.cues)
		board.play_committed_actions(lethal.cues)
		board.set_process(false)
		if _wait_for({}, mission + ": defeat clears " + victim):
			_check(board.action_playback_pending(), mission + ": defeat clears before playback settles")
		_drain(mission + " defeat")
	completed += 1


func _inspection_scene() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 820)
	root.add_child(viewport)
	var scene: Node = load("res://main.tscn").instantiate()
	scene.configure_launch(PackedStringArray(["--mission=borrowed_armor"]))
	viewport.add_child(scene)
	await process_frame
	await process_frame
	var live := scene.find_child("BridgeBoard", true, false) as Control
	if not _check(scene.current_screen() == "battle" and live != null, "Inspection fixture opens the stock battle"):
		viewport.free()
		return
	live.set_process(false)
	live.release_focus()
	var opening: Dictionary = scene.battle_snapshot()
	var guard := Board.entity(opening, "armor_guard")
	var origin: Vector2i = guard.position
	var guard_name := str(scene.call("_name_for", "armor_guard"))
	var round_plan: Dictionary = scene.get("_plan")
	var grants: Array = round_plan.get("events", []).filter(func(event):
		return event.get("type") == "borrowed_armor" and not event.has("amount"))
	if not _check(round_plan.get("valid", false) and grants.size() == 1 \
			and grants[0].get("target_id") == "armor_guard", "Stock commit forecasts the real guard grant"):
		viewport.free()
		return
	# Model the state after a real pointer hover without moving the OS pointer:
	# both the board's cached hover and the scene's inspection must be populated.
	live.set("_hover", origin)
	live.cell_hovered.emit(origin)
	_check(scene.get("_storybook_inspected_cell") == origin, "Pointer initially inspects the guard's tile")
	_check("armor" not in str(scene.get("_storybook_inspection")).to_lower(),
		"Planning inspection has no active borrowed armor")
	scene.call("_commit")
	live.set_process(false)
	if not _check(_wait_live_armor(live, "armor_guard"), "Committed stock grant becomes active"):
		viewport.free()
		return
	var inspected := str(scene.get("_storybook_inspection"))
	_check(live.get("_hover") == origin and "armor" in inspected.to_lower() and guard_name in inspected,
		"Stationary pointer receives the named guard's armor inspection after commit")

	# Start a fresh stock opening for a controlled real movement. The resolved
	# board puts a different hero on the guard's old tile, while the queued
	# guard move still presents the guard there until its landing.
	live.clear_action_playback()
	var state: Dictionary = opening.duplicate(true)
	Board.entity(state, "knight").position = Vector2i(0, 0)
	scene.set("_state", state)
	scene.set("_planned_state", state)
	scene.call("_refresh")
	scene.call("_refresh_board")
	live.set_process(false)
	var grant_plan: Dictionary = rules.preview_round(state)
	grants = grant_plan.get("events", []).filter(func(event):
		return event.get("type") == "borrowed_armor" and not event.has("amount"))
	if not _check(grants.size() == 1 and grants[0].get("target_id") == "armor_guard",
			"Controlled stock opening still grants to the guard"):
		viewport.free()
		return
	var grant_cues: Array = Cues.build(state, grant_plan.result, grants, true, {}, true)
	live.prepare_committed_presentation(grant_cues)
	live.play_committed_actions(grant_cues)
	live.set_process(false)
	if not _check(_wait_live_armor(live, "armor_guard"), "Controlled grant becomes active"):
		viewport.free()
		return
	var move := {}
	for delta in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
		var cell: Vector2i = origin + delta
		var candidate: Dictionary = rules.preview(state, "armor_guard", "move", "%d,%d" % [cell.x, cell.y], true)
		if candidate.get("valid", false) and Board.entity(candidate.result, "armor_guard").position == cell:
			move = candidate
			break
	if not _check(not move.is_empty(), "Stock guard has a legal controlled move"):
		viewport.free()
		return
	var resolved: Dictionary = move.result.duplicate(true)
	Board.entity(resolved, "knight").position = origin
	var move_cues: Array = Cues.build(state, move.result, move.events, true)
	if not _check(not move_cues.is_empty(), "Real guard move produces committed playback"):
		viewport.free()
		return
	live.prepare_committed_presentation(move_cues)
	scene.set("_state", resolved)
	scene.set("_planned_state", resolved)
	scene.call("_refresh")
	scene.call("_refresh_board")
	live.play_committed_actions(move_cues)
	live.set_process(false)
	live.set("_hover", origin)
	live.cell_hovered.emit(origin)
	_check(live.borrowed_armor_at(origin) == "armor_guard", "Moving guard is still presented at the old tile before landing")
	inspected = str(scene.get("_storybook_inspection"))
	_check("armor" in inspected.to_lower() and guard_name in inspected,
		"Inspection names the presented armor recipient, not only the resolved occupant")
	for unused in 500:
		if live.borrowed_armor_at(origin) != "armor_guard" or not live.action_playback_pending():
			break
		live._process(0.01)
		live.set_process(false)
	var active: Dictionary = live.get("_active_borrowed_armor")
	_check(active.get("armor_guard") == "armor_lender" and live.borrowed_armor_at(origin) != "armor_guard"
		and live.action_playback_pending(), "Guard lands elsewhere while its armor remains active")
	_check("armor" not in str(scene.get("_storybook_inspection")).to_lower(),
		"Stationary inspection clears the old tile's armor on movement landing")
	inspection_completed = true
	viewport.free()


func _wait_live_armor(live: Control, recipient: String) -> bool:
	for unused in 500:
		var active: Variant = live.get("_active_borrowed_armor")
		if active is Dictionary and active.get(recipient) == "armor_lender":
			return true
		if not live.action_playback_pending():
			break
		live._process(0.01)
		live.set_process(false)
	return false
