extends SceneTree

## Run graphically from the repository root:
## godot --path games/company-of-unlikely-heroes --script res://tests/presentation/storybook_mixologist_reaction_scene_test.gd
## Add `-- --case=aim`, `-- --case=mechanical` or `-- --case=cosmetic` to focus the run.
const Catalog := preload("res://content/catalog.gd")
const Rules := preload("res://rules/rules.gd")
const Driver := preload("res://tests/support/storybook_driver.gd")
const SIZE := Vector2i(1280, 720)
const ACTOR := "alchemist"
const POTION := "alchemist_potion"
const RECIPIENT := "knight"
const OTHER := "healer"
const MIN_MARK_PIXELS := 24
const COSMETICS := [
	{"id": "upward_rain", "label": "Upward Rain", "row": 0, "ms": [65, 65, 62, 55, 48]},
	{"id": "cork_moon", "label": "Cork Moon", "row": 1, "ms": [49, 49, 49, 49, 49, 49, 49, 49, 49]},
	{"id": "fine_bubbles", "label": "FINE Bubbles", "row": 2, "ms": [295, 82, 82, 82, 60]},
	{"id": "spectral_napkin", "label": "Spectral Napkin", "row": 3, "ms": [90, 60, 86, 120, 78, 53]},
]

var rules := Rules.new()
var scene: Node
var viewport: SubViewport
var board: Control
var driver: Driver
var failures: Array[String] = []


func _initialize() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("Mixologist reaction tests require a graphical renderer.")
		quit(1)
		return
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var test_case := str(args[0]).trim_prefix("--case=") if not args.is_empty() else "all"
	if not _check(test_case in ["all", "aim", "mechanical", "cosmetic"], "Unknown case: " + test_case):
		_finish()
		return
	# A fixed SubViewport exercises this layout independently of the window manager.
	viewport = SubViewport.new()
	viewport.size = SIZE
	viewport.gui_embed_subwindows = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	# A detached SubViewport gets no pointer-entry notification from a container.
	# Synthetic motion updates hover, but native tooltips also need pointer entry.
	viewport.notification(Viewport.NOTIFICATION_VP_MOUSE_ENTER)
	scene = load("res://main.tscn").instantiate()
	scene.configure_launch(PackedStringArray(["--mission=goblin_mob"]))
	viewport.add_child(scene)
	driver = Driver.new(self, scene)
	await process_frame
	await process_frame
	if _check(viewport.get_visible_rect().size == Vector2(SIZE), "Layout is actually 1280x720"):
		if test_case in ["all", "aim"]:
			await _test_aim()
		if test_case in ["all", "mechanical"]:
			await _test_mechanical()
		if test_case in ["all", "cosmetic"]:
			for example: Dictionary in COSMETICS:
				await _test_cosmetic(example)
	_finish()


func _test_aim() -> void:
	var opening := await _open_fixture("handle_with_care", "aim_fixture")
	if opening.is_empty():
		return
	var dose: Dictionary = rules.dose_forecast(opening, ACTOR, POTION)
	_check(str(dose.description).length() > 90, "Fixture uses an extended reaction with an expiry clause")
	if not await driver.select_actor(OTHER):
		_check(false, driver.error)
		return
	var disclosure := scene.find_child("LockedDose", true, false) as Label
	if not _check(disclosure != null and not disclosure.is_visible_in_tree(),
			"A hero without a dose hides the dose disclosure"):
		return
	var geometry := board.get_global_rect()
	if not await _aim(opening):
		return
	_check(disclosure.is_visible_in_tree() and str(dose.description) in disclosure.text
		and board.get_global_rect().is_equal_approx(geometry),
		"Aiming Potion shows the exact locked dose without moving or resizing the board")
	var cancel := scene.find_child("CancelTargeting", true, false) as Button
	if not _check(cancel != null and cancel.is_visible_in_tree() and not cancel.disabled,
			"Potion offers a visible Cancel targeting action"):
		return
	await driver._click(cancel.get_global_rect().get_center())
	_check(scene.get("_aimed_ability_id") == "" and board.get_global_rect().is_equal_approx(geometry),
		"Canceling Potion aim does not move the board")
	if not await _aim(opening):
		return
	_check(disclosure.is_visible_in_tree() and str(dose.description) in disclosure.text,
		"Re-aiming Potion reveals the same rules-provided dose")
	# Also fill the board inspection line, as when a player points at a legal recipient.
	var recipient := _cell_center(_unit(opening, RECIPIENT).position)
	_move_pointer(recipient)
	await process_frame
	await process_frame
	# The title and effect may live in different UI elements. Require the complete
	# effect, including expiry, to be readable without having to pick a target.
	var effect := str(dose.description).trim_prefix(str(dose.label)).strip_edges().substr(1).strip_edges()
	_check(not effect.is_empty() and await _readable_aim_effect(effect),
		"Before a recipient is picked, the complete reaction effect and expiry are readable "
		+ "at 1280x720 (inline or through a working tooltip)")
	_check(scene.battle_snapshot() == opening
		and (scene.get("_planned_state") as Dictionary).get("overrides", {}).is_empty(),
		"Reading the locked reaction neither picks a recipient nor commits the round")


func _test_mechanical() -> void:
	# Two Hit motifs with opposite consequences and different triggers.
	for example in [
		["emergency_crust", "Emergency Crust", "Next hit: −1 damage",
			"Absorbs 1 damage from the next hit."],
		["handle_with_care", "Handle With Care", "Next adjacent hit: +1 damage",
			"The next hit from an adjacent source deals 1 extra damage."],
	]:
		var opening := await _open_fixture(example[0], "mechanical_fixture")
		if opening.is_empty():
			continue
		var reaction := await _stage_fixture(opening, example[0], example[2], true)
		if reaction.is_empty() or not _check(reaction.applied, example[1] + ": applied in Forecast"):
			continue
		var pending_round := int(opening.round) + 1
		await _check_pending(example[0], example[1], false)
		if not _commit_round() or not _advance_to_landing():
			continue
		_tick_board(3.0)
		var inspection := await _check_pending(example[0], example[1], true)
		_check(example[3] in inspection and (
			"through round %d" % pending_round in inspection
			or "end of round %d" % pending_round in inspection
			or "end of the next round" in inspection),
			example[1] + ": inspection gives the specific trigger, consequence and expiry")
		_check((await _draw_snapshot()).get("reactions", []).is_empty(),
			example[1] + ": the momentary landing cue has cleared while the effect remains pending")
		if _commit_round():
			_tick_board(3.0)
			await _check_pending(example[0], example[1], false)

	var resisted := await _open_fixture("jelly_knees", "resisted_fixture", {
		"id": "stiff_upper_lip", "rounds_left": 0})
	if not resisted.is_empty():
		var result := await _stage_fixture(resisted, "jelly_knees", "resisted", false)
		if not result.is_empty() and _check(not result.applied, "Jelly Knees actually meets resistance") \
				and _commit_round() and _advance_to_landing():
			var landed := await _draw_snapshot()
			_check(landed.get("reactions", []).is_empty(), "Resisted Jelly Knees does not flash at landing")
			_check_heal_feedback(landed, "Resisted Jelly Knees")
			_tick_board(3.0)
			await _check_pending("jelly_knees", "Jelly Knees", false)

	# Leave room after the Potion's two HP so Second Helping has its own
	# visible round-end heal, separate from delivery.
	var helping := await _open_fixture("second_helping", "round_end_fixture", {}, 3)
	if not helping.is_empty():
		var result := await _stage_fixture(helping, "second_helping", "Round end: +1 HP", true)
		var plan: Dictionary = scene.get("_plan")
		var later_heal: bool = plan.events.any(func(event: Dictionary) -> bool:
			return event.type == "heal" and event.get("effect_timing") == "round_end" \
				and event.get("target_id") == RECIPIENT and event.get("amount", 0) > 0)
		if not result.is_empty() and _check(later_heal, "Uncapped fixture has a separate round-end heal") \
				and _commit_round() and _advance_to_landing():
			var inspection := await _check_pending("second_helping", "Second Helping", true)
			_check("if still standing" in inspection,
				"Uncapped Second Helping inspection still explains the standing condition")
			_tick_board(3.0)
			await _check_pending("second_helping", "Second Helping", false)
	await _test_capped_second_helping()
	await _test_jelly_knees_action_copy()

	# A previously applied reaction has a round left, so a real Heal must
	# remove it by consumption, not by an expiry at the next boundary.
	var aftertaste := await _open_fixture("medicinal_aftertaste", "consumed_fixture", {
		"id": "medicinal_aftertaste", "rounds_left": 1})
	if not aftertaste.is_empty():
		board.set_actual_draw_capture_enabled(true)
		await _check_pending("medicinal_aftertaste", "Medicinal Aftertaste", true)
		if _check(await driver.command(OTHER, "healer_heal", RECIPIENT), driver.error) and _commit_round():
			_tick_board(3.0)
			await _check_pending("medicinal_aftertaste", "Medicinal Aftertaste", false)


func _test_capped_second_helping() -> void:
	# The base dose fills the only missing HP; the separately scheduled
	# Second Helping still resolves but has nothing left to restore.
	var opening := await _open_fixture("second_helping", "capped_helping_fixture", {}, 1)
	if opening.is_empty() or (await _stage_fixture(opening, "second_helping", "", true)).is_empty():
		return
	var line := (await _forecast_line("Second Helping")).to_lower()
	_check(not line.is_empty() and "+1 hp" not in line and (
		"full" in line or "0 hp" in line or "no hp" in line or "no healing" in line),
		"Capped Second Helping Forecast says why it restores nothing rather than promising +1 HP")
	var plan: Dictionary = scene.get("_plan")
	var heals: Array = plan.events.filter(func(event: Dictionary) -> bool:
		return event.type == "heal" and event.get("target_id") == RECIPIENT)
	if not _check(heals.size() == 2 and heals[0].get("amount", 0) > 0
			and heals[0].get("effect_timing") != "round_end"
			and heals[1].get("effect_timing") == "round_end" and heals[1].get("amount") == 0,
			"Fixture resolves base Potion healing first and capped Second Helping at round end"):
		return
	if not _commit_round() or not _advance_to_landing():
		return
	_check_heal_feedback(await _draw_snapshot(), "Capped Second Helping")
	_tick_board(3.0)
	await _check_pending("second_helping", "Second Helping", false)


func _test_jelly_knees_action_copy() -> void:
	var opening := await _open_fixture("jelly_knees", "jelly_action_fixture")
	if opening.is_empty():
		return
	var reaction := await _stage_fixture(opening, "jelly_knees", "", true)
	if not _check(reaction.get("applied", false), "Jelly Knees actually applies in the action fixture"):
		return
	var events: Array = (scene.get("_plan") as Dictionary).events
	var recovery := events.find_custom(func(event: Dictionary) -> bool:
		return event.type == "recover" and event.get("reaction_id") == "jelly_knees" \
			and event.get("unit_id") == RECIPIENT)
	var application := events.find(reaction)
	_check(application >= 0 and recovery > application,
		"Jelly Knees spends the recipient's action later in this same committed round")
	var line := (await _forecast_line("Jelly Knees")).to_lower()
	var getting_up := ["get up", "gets up", "getting up"].any(func(phrase): return phrase in line)
	var action_phrases := ["next action", "before acting", "before they can act", "instead of acting"]
	var action_timing := action_phrases.any(func(phrase): return phrase in line)
	_check(getting_up and action_timing,
		"Jelly Knees Forecast explains that getting up spends the recipient's next action")


func _test_cosmetic(example: Dictionary) -> void:
	var id: String = example.id
	var opening := await _open_fixture(id, "cosmetic_fixture")
	if opening.is_empty():
		return
	var reaction := await _stage_fixture(opening, id, "%s · no gameplay effect" % example.label, false)
	if reaction.is_empty() or not _commit_round():
		return
	var before_impact := await _draw_snapshot()
	_check(before_impact.get("reactions", []).is_empty(), id + ": no gag during windup")
	_check(before_impact.get("recipients", []).is_empty(), id + ": no recipient flash during windup")
	if not _advance_to_landing():
		return
	var landed := await _draw_snapshot()
	_check_heal_feedback(landed, id)
	_check_cosmetic_cel(landed, example, 0)
	var previous_ms := 0.0
	var start_ms := 0.0
	for frame in example.ms.size():
		# Sample each approved cel away from its boundary. The impact step is at
		# most 5 ms late, less than the margin of even the shortest approved cel.
		var sample_ms := start_ms + float(example.ms[frame]) * 0.5
		_tick_board((sample_ms - previous_ms) / 1000.0)
		_check_cosmetic_cel(await _draw_snapshot(), example, frame)
		previous_ms = sample_ms
		start_ms += float(example.ms[frame])
	_tick_board((start_ms - previous_ms + 15.0) / 1000.0)
	_check((await _draw_snapshot()).get("reactions", []).is_empty(),
		id + ": gag clears when its active cels finish, without leaving a seal")
	_tick_board(2.0)
	_check((await _draw_snapshot()).get("reactions", []).is_empty(),
		id + ": gag does not loop or restart without another delivery")
	await _check_pending(id, example.label, false)
	if id == "fine_bubbles":
		await _test_transition(example)


func _test_transition(example: Dictionary) -> void:
	var opening := await _open_fixture(example.id, "cosmetic_fixture")
	if opening.is_empty():
		return
	if not await driver.command(ACTOR, POTION, RECIPIENT):
		_check(false, driver.error)
		return
	board.set_actual_draw_capture_enabled(true)
	if not _commit_round() or not _advance_to_landing():
		return
	_check_cosmetic_cel(await _draw_snapshot(), example, 0)
	if not (await _open_fixture("handle_with_care", "next_battle_fixture")).is_empty():
		board.set_actual_draw_capture_enabled(true)
		_check((await _draw_snapshot()).get("reactions", []).is_empty(),
			"A newly mounted battle does not inherit the old recipient's active gag")


func _check_cosmetic_cel(drawn: Dictionary, example: Dictionary, frame: int) -> void:
	var reactions: Array = drawn.get("reactions", [])
	_check(reactions.size() == 1 and reactions[0].get("target_id") == RECIPIENT
		and reactions[0].get("reaction_id") == example.id and reactions[0].get("row", -1) == example.row
		and reactions[0].get("frame", -1) == frame,
		"%s: one recipient gag paints approved atlas row %d, cel %d" % [example.id, example.row, frame])


func _check_heal_feedback(drawn: Dictionary, label: String) -> void:
	var recipients: Array = drawn.get("recipients", [])
	_check(recipients.size() == 1 and recipients[0].get("kind") == "heal"
		and recipients[0].get("target_id") == RECIPIENT,
		label + ": ordinary dose heal still paints exactly one flash on its recipient")


func _check_pending(id: String, label: String, expected: bool) -> String:
	var recipient := _unit(scene.battle_snapshot(), RECIPIENT)
	_move_pointer(_cell_center(_unit(scene.battle_snapshot(), OTHER).position))
	await process_frame
	_move_pointer(_cell_center(recipient.position))
	var drawn := await _draw_snapshot()
	var pending: Array = drawn.get("pending_reactions", [])
	_check(pending.size() == int(expected) and (not expected or (
		pending[0].get("target_id") == RECIPIENT and pending[0].get("reaction_id") == id)),
		"%s: live recipient-side mark is %s" % [label, "pending" if expected else "absent"])
	var inspection: String = board.tooltip_text
	_check("HP" in inspection and (label in inspection) == expected,
		"%s: live tile inspection %s the reaction" % [label, "names" if expected else "omits"])
	return inspection


func _stage_fixture(opening: Dictionary, id: String, copy: String, expects_ink: bool) -> Dictionary:
	_isolate_reaction_ink()
	var area := _tile_area(_unit(opening, RECIPIENT).position)
	var clean := await _frame()
	var reaction := await _stage_dose(opening, id)
	if reaction.is_empty():
		return {}
	var forecast := await _frame()
	_check((_changed_pixels(forecast, clean, area) >= MIN_MARK_PIXELS) == expects_ink,
		id + ": Forecast %s reaction ink at the intended recipient" % ("paints" if expects_ink else "omits"))
	(board.get("_figures") as CanvasItem).show()
	board.set_actual_draw_capture_enabled(true)
	if not copy.is_empty():
		var text := await _read_forecast()
		_check(not text.is_empty() and copy.to_lower() in text.to_lower(),
			id + ": visible Forecast gives the expected result: " + copy)
	return reaction


func _forecast_line(label: String) -> String:
	var text := await _read_forecast()
	for line: String in text.split("\n"):
		if label in line:
			return line
	return ""


func _read_forecast() -> String:
	var page: Node = scene.get("_storybook_page")
	var button := page.find_child("ForecastDetails", true, false) as Button
	var text: Label = page.get("_forecast_text")
	button.pressed.emit()
	await process_frame
	var visible_text := text.text if text.is_visible_in_tree() else ""
	button.pressed.emit()
	return visible_text


func _advance_to_landing() -> bool:
	var playback: RefCounted = board.get("_playback")
	for _frame_index in 2000:
		if not board.action_playback_pending():
			break
		_tick_board(0.005)
		for beat: Dictionary in playback.presentation_beats():
			if beat.get("kind") == "impact" and beat.get("actor_id") == ACTOR \
					and beat.get("form_id") == POTION:
				return true
	return _check(false, "Committed Potion never reached its delivery beat")


func _tick_board(delta: float) -> void:
	board.call("_process", delta)
	board.set_process(false)


func _isolate_reaction_ink() -> void:
	# The board keeps processing its ready and action animations. Hide only their
	# shared drawing layer: unrelated sprite frames otherwise dominate tile diffs.
	# Forecast marks remain on the live storybook ink layer.
	(board.get("_figures") as CanvasItem).hide()


func _aim(opening: Dictionary) -> bool:
	if not await driver.select_actor(ACTOR) or not await driver.action(POTION):
		return _check(false, driver.error)
	var marks: Array = (board.get("_overlay") as Dictionary).get("targets", [])
	return _check(scene.get("_aimed_ability_id") == POTION
		and _unit(opening, RECIPIENT).position in marks and _unit(opening, OTHER).position in marks
		and (scene.get("_planned_state") as Dictionary).get("overrides", {}).is_empty()
		and scene.battle_snapshot() == opening,
		"Aimed Potion marks at least two recipients while no command is staged")


func _stage_dose(opening: Dictionary, id: String) -> Dictionary:
	if not await _aim(opening):
		return {}
	if not await driver.target(RECIPIENT):
		_check(false, driver.error)
		return {}
	# Escape returns to neutral but keeps the staged dose.
	await _press_escape()
	var planned: Dictionary = scene.get("_planned_state")
	var plan: Dictionary = scene.get("_plan")
	var target_cell: Vector2i = _unit(opening, RECIPIENT).position
	var reactions := (plan.get("events", []) as Array).filter(func(event: Dictionary) -> bool:
		return event.get("type") == "alchemy_reaction")
	_move_pointer(Vector2(6, 6))
	var commit := scene.find_child("Commit", true, false) as BaseButton
	if commit != null:
		commit.grab_focus()
	var overlay: Dictionary = board.get("_overlay")
	# The draft's chosen-target ring persists even at neutral. Exclude only
	# that unrelated ink so it cannot satisfy the forecast reaction pixel check.
	if overlay.has("chosen_target"):
		var isolated := overlay.duplicate(true)
		isolated.erase("chosen_target")
		board.set_render_state(board.get("_cells"), board.get("_units"), isolated)
	var draft: Dictionary = planned.get("overrides", {}).get(ACTOR, {})
	if not _check(scene.battle_snapshot() == opening and plan.get("valid", false)
		and draft.get("ability_id") == POTION and draft.get("target_id") == RECIPIENT
		and scene.get("_actor_id") == "" and overlay.get("targets", []).is_empty()
		and reactions.size() == 1 and reactions[0].get("reaction_id") == id
		and reactions[0].get("target_id") == RECIPIENT
		and reactions[0].get("position") == target_cell,
		"Potion forecasts the locked %s on the intended recipient, without selection rings" % id):
		return {}
	return reactions[0]


func _commit_round() -> bool:
	var commit := scene.find_child("Commit", true, false) as BaseButton
	if not _check(commit != null and commit.is_visible_in_tree() and not commit.disabled,
			"Commit is available on the live board"):
		return false
	var forecast: Dictionary = (scene.get("_plan") as Dictionary).get("result")
	commit.pressed.emit()
	board.set_process(false)
	return _check(scene.battle_snapshot() == forecast and forecast.get("outcome") == "ongoing",
		"Commit resolves the forecast and leaves a live board for the next round")


func _open_fixture(reaction_id: String, mission_id: String, active: Dictionary = {}, missing_hp := 2) -> Dictionary:
	var defs := Catalog.read_default().duplicate(true)
	defs.characters.practice_raider = defs.characters.grunt.duplicate(true)
	defs.characters.practice_raider.behavior = "hold"
	for id in [ACTOR, RECIPIENT, OTHER]:
		var habits: Dictionary = Catalog.profile(defs, id).habits.duplicate()
		habits["order_hold"] = "hold"
		defs.characters[id]["habits"] = habits
		defs.characters[id]["default_order"] = "order_hold"
	defs.encounters.reaction_fixture = {"board": "road", "seed": 2, "placements": [
		{"id": ACTOR, "character": ACTOR, "at": [2, 2]},
		{"id": RECIPIENT, "character": RECIPIENT, "at": [3, 2]},
		{"id": OTHER, "character": OTHER, "at": [1, 2]},
		{"id": "practice_raider", "character": "practice_raider", "at": [6, 3]},
	]}
	defs.missions[mission_id] = defs.missions.shield_wall.duplicate(true)
	defs.missions[mission_id].encounter = "reaction_fixture"
	defs.missions[mission_id].erase("default_party")
	var opening := Rules.open_mission(defs, mission_id)
	if not _check(not opening.is_empty(), "Test-owned reaction battle opens"):
		return {}
	var patient := _unit(opening, RECIPIENT)
	patient.hp = patient.max_hp - missing_hp
	if not active.is_empty():
		patient.alchemy_statuses = {str(active.id): {"source_id": ACTOR,
			"expires_after_round": int(opening.round) + int(active.rounds_left)}}
	# Control the dose without coupling the test to a particular RNG sequence.
	var matched := false
	for seed_value in range(1, 1000):
		opening.dose_seed = seed_value
		if rules.dose_forecast(opening, ACTOR, POTION).get("reaction_id") == reaction_id:
			matched = true
			break
	if not _check(matched, "Fixture has a locked " + reaction_id + " dose"):
		return {}
	scene.set("_opening_state", opening.duplicate(true))
	scene.call("_show_battle", opening)
	_move_pointer(Vector2(6, 6))
	await process_frame
	await process_frame
	board = scene.find_child("BridgeBoard", true, false) as Control
	return opening if _check(board != null and scene.battle_snapshot() == opening,
		"Storybook mounts the fixture's live battle board") else {}


func _readable_aim_effect(effect: String) -> bool:
	for label in scene.find_children("*", "Label", true, false):
		if effect in label.text and _label_fits(label):
			return true
	for node in scene.find_children("*", "Control", true, false):
		var control := node as Control
		if not control.is_visible_in_tree() or control.mouse_filter == Control.MOUSE_FILTER_IGNORE \
				or effect not in control.tooltip_text or not _within_viewport(control):
			continue
		_move_pointer(control.get_global_rect().get_center())
		await process_frame
		var hovered := viewport.gui_get_hovered_control()
		if hovered == null or (hovered != control and not control.is_ancestor_of(hovered)):
			continue
		await create_timer(float(ProjectSettings.get_setting("gui/timers/tooltip_delay_sec")) + 0.2).timeout
		for candidate in viewport.find_children("*", "Label", true, false):
			if effect in candidate.text and _label_fits(candidate):
				return true
	return false


func _label_fits(label: Label) -> bool:
	if not label.is_visible_in_tree() or not _within_viewport(label) \
			or label.get_visible_line_count() != label.get_line_count():
		return false
	var font: Font = label.get_theme_font("font")
	var font_size := label.get_theme_font_size("font_size")
	if label.label_settings != null:
		font = label.label_settings.font if label.label_settings.font != null else font
		font_size = label.label_settings.font_size
	var content_size := label.size - label.get_theme_stylebox("normal").get_minimum_size()
	if label.get_line_count() == 1 or label.autowrap_mode == TextServer.AUTOWRAP_OFF:
		for line in label.text.split("\n"):
			if font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > content_size.x + 1.0:
				return false
	return label.get_line_height() * label.get_line_count() <= content_size.y + 1.0


func _within_viewport(control: Control) -> bool:
	var rect := control.get_global_rect()
	if not rect.has_area() or not control.get_viewport().get_visible_rect().encloses(rect):
		return false
	var parent := control.get_parent() as Control
	while parent != null:
		if parent.clip_contents and not parent.get_global_rect().encloses(rect):
			return false
		parent = parent.get_parent() as Control
	return true


func _cell_center(cell: Vector2i) -> Vector2:
	return board.get_global_transform_with_canvas() * board.cell_center(cell)


func _tile_area(cell: Vector2i) -> Rect2i:
	var step := _cell_center(Vector2i.ONE) - _cell_center(Vector2i.ZERO)
	return Rect2i(Rect2(_cell_center(cell) - step * 0.49, step * 0.98))


func _frame() -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	return viewport.get_texture().get_image()


func _draw_snapshot() -> Dictionary:
	await process_frame
	await RenderingServer.frame_post_draw
	return board.actual_draw_snapshot()


func _changed_pixels(a: Image, b: Image, area: Rect2i) -> int:
	var changed := 0
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var delta := a.get_pixel(x, y) - b.get_pixel(x, y)
			if maxf(absf(delta.r), maxf(absf(delta.g), absf(delta.b))) > 12.0 / 255.0:
				changed += 1
	return changed


func _move_pointer(point: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	event.global_position = point
	viewport.push_input(event, true)


func _press_escape() -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_ESCAPE
		event.pressed = pressed
		viewport.push_input(event, true)
		await process_frame


func _unit(state: Dictionary, id: String) -> Dictionary:
	for unit: Dictionary in state.units:
		if unit.id == id:
			return unit
	return {}


func _check(condition: bool, message: String) -> bool:
	if not condition:
		failures.append(message)
	return condition


func _finish() -> void:
	if failures.is_empty():
		print("PASS: storybook Mixologist reaction scene")
	else:
		for failure in failures:
			push_error("FAIL: " + failure)
	quit(0 if failures.is_empty() else 1)
