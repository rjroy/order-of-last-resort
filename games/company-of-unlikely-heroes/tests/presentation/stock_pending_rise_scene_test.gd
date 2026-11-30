extends SceneTree
## Run: godot --headless --path games/company-of-unlikely-heroes --script res://tests/presentation/stock_pending_rise_scene_test.gd
## Checks applied cue and inspection contracts, not rendered visibility.

const Board = preload("res://rules/board.gd")
const FrontierCombat = preload("res://rules/frontier_combat.gd")
const SELECTED := "bell_soldier_one"
const OTHER := "bell_soldier_two"

var failures: Array[String] = []
var viewport: SubViewport
var scene: Node
var board: Control
var completed := {}
var opening: Dictionary = {}


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	viewport = SubViewport.new()
	viewport.size = Vector2i(1280, 820)
	root.add_child(viewport)
	await _launch("empty_helmets")
	if board != null:
		opening = scene.battle_snapshot()
		_test_pending()
		_test_transitions()
	await _launch("goblin_mob")
	if board != null:
		_check(_cue().is_empty(), "unrelated stock mission has no pending rise")
	for key in ["pending", "raised", "blocked", "lost"]:
		_check(completed.get(key, false), key + " fixture completed")
	for failure in failures:
		printerr("FAIL: ", failure)
	if failures.is_empty():
		print("PASS: stock pending rise scene contracts")
	quit(0 if failures.is_empty() else 1)


func _launch(mission: String) -> void:
	board = null
	if is_instance_valid(scene):
		scene.queue_free()
		await process_frame
	scene = load("res://main.tscn").instantiate()
	scene.configure_launch(PackedStringArray(["--mission=" + mission]))
	viewport.add_child(scene)
	await process_frame
	await process_frame
	board = scene.find_child("BridgeBoard", true, false) as Control
	_check(scene.current_screen() == "battle" and board != null, mission + " opens the live board")


func _cue() -> Dictionary:
	var exists := board.get_property_list().any(func(p): return p.name == "_pending_corpse_rise")
	_check(exists, "BridgeBoard exposes _pending_corpse_rise")
	if not exists:
		return {}
	var value: Variant = board.get("_pending_corpse_rise")
	_check(value is Dictionary, "_pending_corpse_rise is a Dictionary")
	return value if value is Dictionary else {}


func _install(state: Dictionary) -> void:
	scene.set("_state", state)
	scene.set("_planned_state", state)
	scene.call("_refresh")


func _fixture() -> Dictionary:
	var state: Dictionary = scene.battle_snapshot()
	var selected := Board.entity(state, SELECTED)
	var other := Board.entity(state, OTHER)
	_check(not selected.is_empty() and not other.is_empty()
		and not state.objective.get("corpse_bell", {}).is_empty(), "stock bell and soldiers exist")
	if selected.is_empty() or other.is_empty() or state.objective.get("corpse_bell", {}).is_empty():
		return {}
	selected.hp = 0
	other.hp = 0
	var events: Array = []
	FrontierCombat.mark_corpse_bell(state, selected, events)
	var bell: Dictionary = state.objective.corpse_bell
	_check(bell.get("corpse_id") == SELECTED and bell.get("position") == selected.position
		and bell.get("due_round") is int and events.size() == 1, "real rule marks selected corpse")
	if bell.get("corpse_id") != SELECTED or not bell.get("due_round") is int:
		return {}
	return state


func _expect_active(state: Dictionary, context: String) -> void:
	var bell: Dictionary = state.objective.corpse_bell
	var cue := _cue()
	_check(cue.get("cell") is Vector2i and cue.get("cell") == bell.position,
		context + ": cue identifies only the selected cell")
	_check(cue.get("corpse_id") is String and cue.get("corpse_id") == SELECTED,
		context + ": cue identifies selected corpse")
	_check(cue.get("round") is int and cue.get("round") == bell.due_round,
		context + ": cue identifies due round")
	var detail: Variant = cue.get("detail")
	_check(detail is String and not str(detail).strip_edges().is_empty(), context + ": detail exists")
	if not detail is String or detail.is_empty():
		return
	var lower: String = detail.to_lower()
	_check("corpse" in lower and "end" in lower and str(bell.due_round) in lower and "clear" in lower,
		context + ": detail identifies corpse and explains end of due round if clear")
	board.cell_hovered.emit(bell.position)
	var inspection: String = scene.get("_storybook_inspection")
	_check(detail in inspection and detail in board.tooltip_text,
		context + ": hover includes detail in inspection and tooltip")


func _test_pending() -> void:
	_check(_cue().is_empty(), "opening before any marked corpse has no cue")
	var state := _fixture()
	if state.is_empty():
		return
	_install(state)
	var selected := Board.entity(state, SELECTED)
	var other := Board.entity(state, OTHER)
	var before := state.duplicate(true)
	_expect_active(state, "pending")
	board.cell_hovered.emit(other.position)
	var detail := str(_cue().get("detail", ""))
	_check(detail.is_empty() or detail not in str(scene.get("_storybook_inspection")),
		"unselected corpse does not receive selected cue detail")
	var plan: Dictionary = scene.get("_plan")
	_check(plan.get("valid", false) and state == before, "forecast does not commit pending state")
	var targets: Array = scene.call("_board_targets")
	var no_bell := state.duplicate(true)
	no_bell.objective.erase("corpse_bell")
	_install(no_bell)
	_check(scene.call("_board_targets") == targets, "pending cue adds no targeting")
	_install(state)
	_expect_active(state, "restored pending")
	var hero := Board.entity(state, "knight")
	_check(not hero.is_empty(), "stock hero exists for occupied tile")
	if hero.is_empty():
		return
	hero.position = selected.position
	_install(state)
	_expect_active(state, "currently occupied pending tile")
	board.cell_hovered.emit(selected.position)
	_check(Board.display_name(state, hero) in str(scene.get("_storybook_inspection")),
		"occupied tile keeps occupant inspection")
	_check_occupied_notes(state, hero, true)
	var consumed := state.duplicate(true)
	Board.entity(consumed, SELECTED)["corpse_consumed"] = true
	_install(consumed)
	_check(_cue().is_empty(), "consumed selected corpse hides cue")
	var moved := state.duplicate(true)
	Board.entity(moved, SELECTED).position = other.position
	_install(moved)
	_check(_cue().is_empty(), "moved selected corpse hides cue")
	var lost := state.duplicate(true)
	lost.units = lost.units.filter(func(unit): return unit.id != SELECTED)
	_install(lost)
	_check(_cue().is_empty(), "missing selected corpse hides cue")
	var spent := state.duplicate(true)
	spent.objective.corpse_bell["spent"] = true
	_install(spent)
	_check(_cue().is_empty(), "spent bell hides cue")
	board.cell_hovered.emit(selected.position)
	_check_occupied_notes(spent, Board.entity(spent, "knight"), false)
	var terminal := state.duplicate(true)
	terminal.outcome = "victory"
	_install(terminal)
	_check(_cue().is_empty(), "terminal battle hides cue")
	completed["pending"] = true


func _check_occupied_notes(state: Dictionary, hero: Dictionary, pending: bool) -> void:
	var notes := scene.find_child("BattleNotes", true, false) as ScrollContainer
	var name := scene.find_child("InspectionHeroName", true, false) as Label
	var epithet := scene.find_child("InspectionHeroEpithet", true, false) as Label
	_check(notes != null and name != null and epithet != null, "occupied inspection has BattleNotes labels")
	if notes == null or name == null or epithet == null:
		return
	_check(notes.is_visible_in_tree() and name.is_visible_in_tree() and epithet.is_visible_in_tree(),
		"occupied inspection shows both BattleNotes heading lines")
	var rules: Object = scene.get("_rules")
	var ordinary_epithet := str(rules.entity_profile(state, hero.id).get("epithet", ""))
	_check(not ordinary_epithet.is_empty(), "occupied hero has an ordinary epithet")
	if pending:
		_check(name.text == "%s · %d/%d HP" % [Board.display_name(state, hero), hero.hp, hero.max_hp],
			"pending occupied heading shows hero and actual HP")
		_check(epithet.text == "Bell pending · end of R%d" % state.objective.corpse_bell.due_round,
			"pending occupied second line shows bell and due round")
		var detail := str(_cue().get("detail", ""))
		var page: Object = scene.get("_storybook_page")
		var reader: Label = page.get("_inspection") as Label
		_check(reader != null and not detail.is_empty(), "full inspection reader and pending detail exist")
		if reader != null and not detail.is_empty():
			_check(detail in reader.text and detail in notes.tooltip_text and detail in board.tooltip_text,
				"full pending condition remains in reader and tooltips")
	else:
		_check(name.text == Board.display_name(state, hero) and epithet.text == ordinary_epithet,
			"spent bell restores ordinary hero name and epithet")
		_check("bell pending" not in (name.text + epithet.text).to_lower(),
			"spent bell removes pending summary")


func _test_transitions() -> void:
	for kind in ["raised", "blocked", "lost"]:
		# Start each case from an independent stock snapshot.
		var fresh: Dictionary = opening.duplicate(true)
		var selected := Board.entity(fresh, SELECTED)
		if selected.is_empty():
			_check(false, kind + ": selected corpse exists")
			continue
		selected.hp = 0
		var marked: Array = []
		FrontierCombat.mark_corpse_bell(fresh, selected, marked)
		if marked.is_empty():
			_check(false, kind + ": fixture can mark corpse")
			continue
		fresh.round = fresh.objective.corpse_bell.due_round
		var hero := Board.entity(fresh, "knight")
		if hero.is_empty():
			_check(false, kind + ": hero exists")
			continue
		hero.position = selected.position if kind == "blocked" else Vector2i(0, 0)
		if kind == "lost":
			selected["corpse_consumed"] = true
		_install(fresh)
		if kind != "lost":
			_expect_active(fresh, kind + " before resolution")
		var result := fresh.duplicate(true)
		var events: Array = []
		FrontierCombat.ring_corpse_bell(result, events)
		var expected := "corpse_bell_raised" if kind == "raised" else "corpse_bell_blocked"
		_check(events.any(func(event): return event.get("type") == expected),
			kind + ": real bell transition reports expected event")
		_check(result.objective.corpse_bell.get("spent", false), kind + ": bell is spent")
		_install(result)
		_check(_cue().is_empty(), kind + ": resolved committed state hides cue")
		completed[kind] = true


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
