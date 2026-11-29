extends SceneTree

# Run: godot --path games/company-of-unlikely-heroes --script res://tests/presentation/storybook_frontier_field_scene_test.gd
# A graphical display is required so rejected launches do not terminate the test tree.
const MISSIONS := [
	"shield_wall", "cowardly_captain", "explosive_situation", "unfortunate_healer",
	"duelists", "odd_couple", "mirror_company", "last_one_standing"
]
const Rules = preload("res://rules/rules.gd")
const CastSprites = preload("res://presentation/cast/cast_sprites.gd")
const FIELD_SURROUND := "res://assets/storybook-field/frontier-field-surround-rgba.png"
var rules = Rules.new()
var failures: Array[String] = []
var scene: Node
var board: Control
var field_surround: Texture2D
var viewport: SubViewport


func _initialize() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("This test requires a graphical display.")
		quit(1)
		return
	call_deferred("_run")


func _run() -> void:
	viewport = SubViewport.new()
	viewport.size = Vector2i(1280, 820)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	_check(FileAccess.file_exists(FIELD_SURROUND), "Approved field surround is packaged in the game")
	var packaged_surround := CastSprites.load_texture(FIELD_SURROUND)
	for id in MISSIONS:
		await _launch(PackedStringArray(["--mission=" + id]))
		_check(scene.current_screen() == "battle", id + ": storybook launch enters battle")
		if scene.current_screen() != "battle":
			continue
		var state: Dictionary = scene.battle_snapshot()
		_check(state.get("mission_id") == id, id + ": requested mission is loaded")
		board = scene.find_child("BridgeBoard", true, false) as Control
		var page: Control = scene.get("_storybook_page")
		var ink := scene.find_child("StorybookInk", true, false) as Control
		_check(page != null and page.is_visible_in_tree() and board != null and board.is_visible_in_tree()
			and ink != null, id + ": existing storybook page mounts the live board and ink")
		if page == null or board == null or ink == null:
			continue
		_check_objective(page, state, id)
		var cues: Dictionary = ink.get("_cues")
		_check(cues.get("gate_actual", {}).is_empty() and cues.get("gate", {}).is_empty(),
			id + ": no Gate state or forecast is drawn")
		for landmark in cues.get("landmarks", []):
			_check(landmark.get("kind", "") not in ["gate", "plate", "exit"],
				id + ": no Gate-specific landmark")
		_check(not bool(board.get("_pressure_gate_prop_installed")),
			id + ": no Gate prop installed on the field")
		var scenery: TextureRect = page.get("_scenery")
		var gate_scenery := CastSprites.load_texture(
			"res://assets/storybook-gate/gate-scenery-surround-wall-rgba.png")
		_check(scenery != null and scenery.texture != null and scenery.is_visible_in_tree(),
			id + ": normal launch displays the packaged field surround")
		if scenery != null and scenery.texture != null:
			_check(scenery.texture != gate_scenery, id + ": field does not display Gate scenery")
			_check(packaged_surround != null and scenery.texture == packaged_surround,
				id + ": displays the packaged field surround texture")
			if field_surround == null:
				field_surround = scenery.texture
			else:
				_check(scenery.texture == field_surround, id + ": uses the shared field surround")
		_check((page.get("_props") as Dictionary).is_empty(),
			id + ": no Gate scene props are loaded")
		if id == "shield_wall":
			if scenery != null and scenery.texture != null:
				await _check_rendered_surround(scenery)
				await _check_registered_field_with_orders(scenery, state)
			await _exercise_combat(state)

	await _launch(PackedStringArray(["--mission=not_a_mission"]))
	_check(scene.current_screen() == "error", "Unknown mission is rejected")
	await _launch(PackedStringArray(["--mission=goblin_mob"]))
	_check(scene.current_screen() == "battle" and scene.get("_storybook_page") != null,
		"Other stock boards also launch in the storybook")
	await _check_compact_goblin_headline()
	await _check_objective_reveal()
	_finish()


func _check_compact_goblin_headline() -> void:
	viewport.size = Vector2i(960, 615)
	await process_frame
	await process_frame
	var page: Control = scene.get("_storybook_page")
	var objective: Label = page.get("_objective")
	var state: Dictionary = scene.battle_snapshot()
	var details := str(rules.mission_definition(state).objective.text)
	var end := details.find(". ")
	var headline := details.substr(0, end + 1) if end >= 0 else details
	var font := objective.get_theme_font("font")
	var font_size := objective.get_theme_font_size("font_size")
	_check(objective.is_visible_in_tree() and objective.text.begins_with(headline)
		and font.get_string_size(headline + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= objective.size.x,
		"Goblin Mob compact header keeps its previously fitting authored headline readable")


func _check_objective_reveal() -> void:
	await _launch(PackedStringArray(["--mission=shield_wall"]))
	var short_page: Control = scene.get("_storybook_page")
	var short_objective: Label = short_page.get("_objective")
	var short_state: Dictionary = scene.battle_snapshot()
	var short_details := str(rules.mission_definition(short_state).objective.text)
	var sentence_end := short_details.find(". ")
	var short_headline := short_details.substr(0, sentence_end + 1) if sentence_end >= 0 else short_details
	for size in [Vector2i(1280, 820), Vector2i(960, 615)]:
		viewport.size = size
		await process_frame
		await process_frame
		var font := short_objective.get_theme_font("font")
		var font_size := short_objective.get_theme_font_size("font_size")
		# The live status follows the headline and can itself overflow at compact size.
		_check(short_objective.is_visible_in_tree() and short_objective.text.begins_with(short_headline)
			and font.get_string_size(short_headline, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
				<= short_objective.size.x,
			"Short stock objective headline remains readable at %s" % size)
	await _launch(PackedStringArray(["--mission=scree_run"]))
	var page: Control = scene.get("_storybook_page")
	var state: Dictionary = scene.battle_snapshot()
	var details := str(rules.mission_definition(state).objective.text).format(
		{"deadline": rules.deadline(state)})
	var objective: Label = page.get("_objective")
	board = scene.find_child("BridgeBoard", true, false) as Control
	var knight := {}
	for unit in state.units:
		if unit.id == "knight":
			knight = unit
	var targets: Array = rules.targets(state, "knight", "move")
	_check(board != null and not knight.is_empty() and not targets.is_empty(),
		"Scree Run has a board and a legal Knight move for the draft fixture")
	if board == null or knight.is_empty() or targets.is_empty():
		return
	await _click_cell(knight.position)
	await _click_cell(targets[0].position)
	_check(not (scene.get("_planned_state") as Dictionary).get("overrides", {}).is_empty(),
		"Scree Run has a staged draft before objective interaction")
	_check(details.length() > objective.text.length() and details.contains("rockfall"),
		"Scree Run has authored mission details omitted from its header")
	for size in [Vector2i(1280, 820), Vector2i(960, 615)]:
		viewport.size = size
		await process_frame
		await process_frame
		var label := "Scree objective at %s" % size
		_check(objective.is_visible_in_tree()
			and objective.autowrap_mode == TextServer.AUTOWRAP_OFF
			and objective.text_overrun_behavior == TextServer.OVERRUN_TRIM_ELLIPSIS
			and objective.get_line_count() == 1,
			label + ": header remains a single ellipsized line")
		var trigger := _objective_trigger(page)
		_check(trigger != null, label + ": omitted details have a visible focusable objective control")
		if trigger == null:
			continue
		var before: Dictionary = scene.battle_snapshot().duplicate(true)
		var actor: String = scene.get("_actor_id")
		var aimed: String = scene.get("_aimed_ability_id")
		var planned: Dictionary = (scene.get("_planned_state") as Dictionary).duplicate(true)
		var forfeit := scene.find_child("Forfeit", true, false) as BaseButton
		var forecast := scene.find_child("ForecastDetails", true, false) as BaseButton
		var leaf := scene.find_child("ExtraDetails", true, false) as Control
		_check(forfeit != null and forfeit.is_visible_in_tree() and not forfeit.disabled
			and forecast != null and forecast.is_visible_in_tree() and not forecast.disabled and leaf != null,
			label + ": Forfeit and Forecast are available before opening the reader")
		var section: String = page.get("_expanded")
		var leaf_visible := leaf.is_visible_in_tree() if leaf != null else false
		trigger.grab_focus()
		_check(trigger.has_focus(), label + ": reveal can receive keyboard focus")
		await _objective_key(KEY_ENTER)
		var full := _visible_objective_text(scene, details)
		_check(full != null, label + ": Enter reveals the exact complete authored objective")
		if full is Label:
			var text := full as Label
			_check(text.text_overrun_behavior == TextServer.OVERRUN_NO_TRIMMING
				and text.get_line_count() > 1 and text.get_visible_line_count() == text.get_line_count(),
				label + ": full objective wraps without clipped lines or ellipsis")
		elif full is RichTextLabel:
			var text := full as RichTextLabel
			_check(text.get_line_count() > 1 and text.get_visible_line_count() == text.get_line_count(),
				label + ": full objective wraps without clipped lines")
		# Accessibility callbacks can emit pressed directly, bypassing the input scrim.
		if full != null and forecast != null and leaf != null:
			forecast.pressed.emit()
			await process_frame
			_check(page.get("_expanded") == section and leaf.is_visible_in_tree() == leaf_visible
				and _visible_objective_text(scene, details) != null
				and scene.get("_planned_state") == planned,
				label + ": stale Forecast activation cannot change the leaf or dismiss the reader")
		if full != null and size == Vector2i(1280, 820):
			await _check_stale_volume(details, label)
		if full != null and forfeit != null:
			forfeit.pressed.emit()
			await process_frame
			_check(not page.is_forfeit_confirmation_open()
				and _visible_objective_text(scene, details) != null
				and scene.get("_planned_state") == planned and scene.battle_snapshot() == before,
				label + ": stale Forfeit activation cannot open confirmation or disturb the draft")
		await _objective_key(KEY_ESCAPE)
		_check(_visible_objective_text(scene, details) == null,
			label + ": Escape closes the full objective")
		_check(scene.battle_snapshot() == before and scene.get("_actor_id") == actor
			and scene.get("_aimed_ability_id") == aimed and scene.get("_planned_state") == planned,
			label + ": opening and closing does not alter battle or command selection")
		await _click(trigger.get_global_rect().get_center())
		_check(_visible_objective_text(scene, details) != null,
			label + ": mouse activation also reveals the full objective")
		await _objective_key(KEY_ESCAPE)
		_check(scene.battle_snapshot() == before and scene.get("_actor_id") == actor
			and scene.get("_aimed_ability_id") == aimed and scene.get("_planned_state") == planned,
			label + ": pointer activation does not affect battle or selection")
	await _check_long_objective_scroll(page, details)


func _check_stale_volume(details: String, label: String) -> void:
	var options := scene.find_child("Options", true, false) as MenuButton
	var dialog := scene.find_child("SoundEffectsDialog", true, false) as AcceptDialog
	_check(options != null and dialog != null, label + ": battle Options and volume dialog exist")
	if options == null or dialog == null:
		return
	var popup := options.get_popup()
	var volume_id := -1
	for index in popup.item_count:
		if popup.get_item_text(index) == "Volume…":
			volume_id = popup.get_item_id(index)
	_check(volume_id >= 0 and not dialog.visible, label + ": Volume menu item starts closed")
	if volume_id < 0:
		return
	var focus_before := viewport.gui_get_focus_owner()
	popup.id_pressed.emit(volume_id)
	await process_frame
	await process_frame
	_check(not dialog.visible and _visible_objective_text(scene, details) != null
		and viewport.gui_get_focus_owner() == focus_before,
		label + ": stale Options Volume activation cannot open a sibling dialog or steal reader focus")
	# Restore the fixture after a failing implementation so later assertions stay independent.
	if dialog.visible:
		dialog.hide()
		if is_instance_valid(focus_before):
			focus_before.grab_focus()


func _check_long_objective_scroll(page: Control, stock_details: String) -> void:
	# A deterministic long authored-style view exercises overflow independently of
	# current mission tuning or a particular reader panel's height.
	var long_details := (stock_details + "\n\n").repeat(12).strip_edges()
	page.render({"title": "Scree Run", "objective": "Defeat every opponent.",
		"objective_details": long_details})
	await process_frame
	var trigger := _objective_trigger(page)
	_check(trigger != null, "Long objective offers a reader")
	if trigger == null:
		return
	trigger.grab_focus()
	await _objective_key(KEY_ENTER)
	var text := _visible_objective_text(scene, long_details)
	_check(text != null, "Long reader contains the exact complete objective")
	if text == null:
		return
	var parent := text.get_parent()
	while parent != null and not parent is ScrollContainer:
		parent = parent.get_parent()
	var scroll := parent as ScrollContainer
	_check(scroll != null, "Long reader has a scrollable text region")
	if scroll == null:
		return
	await process_frame
	var bar := scroll.get_v_scroll_bar()
	var bottom := int(ceilf(bar.max_value - bar.page))
	_check(bottom > 0, "Long objective actually overflows the reader")
	scroll.grab_focus()
	_check(scroll.has_focus(), "Long objective scrolling region accepts keyboard focus")
	await _objective_key(KEY_END)
	for unused in range(80):
		if scroll.scroll_vertical >= bottom:
			break
		await _objective_key(KEY_DOWN)
	_check(bottom > 0 and scroll.scroll_vertical >= bottom,
		"Keyboard reaches the bottom of the long objective")
	await _objective_key(KEY_ESCAPE)
	_check(_visible_objective_text(scene, long_details) == null,
		"Escape closes the long objective after keyboard scrolling")


func _objective_trigger(node: Node) -> Control:
	if node is BaseButton:
		var button := node as BaseButton
		if button.is_visible_in_tree() and not button.disabled and button.focus_mode != Control.FOCUS_NONE \
				and "objective" in button.accessibility_name.to_lower():
			return button
	for child in node.get_children():
		var found := _objective_trigger(child)
		if found != null:
			return found
	return null


func _visible_objective_text(node: Node, details: String) -> Control:
	if node is Label:
		var label := node as Label
		if label.is_visible_in_tree() and label.text == details:
			return label
	elif node is RichTextLabel:
		var text := node as RichTextLabel
		if text.is_visible_in_tree() and text.text == details:
			return text
	for child in node.get_children():
		var found := _visible_objective_text(child, details)
		if found != null:
			return found
	return null


func _objective_key(key: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.pressed = pressed
		viewport.push_input(event, true)
		await process_frame


func _check_rendered_surround(scenery: TextureRect) -> void:
	var was_processing := board.is_processing()
	board.set_process(false)
	var with_surround := await _frame()
	scenery.hide()
	var without_surround := await _frame()
	scenery.show()
	board.set_process(was_processing)
	var changed := 0
	if with_surround.get_size() == without_surround.get_size():
		for y in range(0, with_surround.get_height(), 8):
			for x in range(0, with_surround.get_width(), 8):
				var delta := with_surround.get_pixel(x, y) - without_surround.get_pixel(x, y)
				if maxf(absf(delta.r), maxf(absf(delta.g), absf(delta.b))) > 8.0 / 255.0:
					changed += 1
	_check(changed > 50, "Packaged field surround contributes to the rendered page")
	await process_frame


func _check_registered_field_with_orders(scenery: TextureRect, state: Dictionary) -> void:
	if not await _button("StandingOrders"):
		return
	var leaf := scene.find_child("ExtraDetails", true, false) as Control
	_check(leaf != null and leaf.is_visible_in_tree() and not leaf.get_global_rect().intersects(board.get_global_rect()),
		"Standing orders keeps the painted Field and its gutters exposed")
	# A post-draw capture alone doesn't keep idle figures on the same animation frame.
	var was_processing := board.is_processing()
	board.set_process(false)
	var with_art := await _frame()
	scenery.hide()
	var without_art := await _frame()
	scenery.show()
	var figures := board.get_node("CastAndUnitMarkers") as CanvasItem
	figures.hide()
	var without_figures := await _frame()
	figures.show()
	board.set_process(was_processing)
	var tx := board.get_global_transform_with_canvas()
	var step: Vector2 = (tx * board.cell_center(Vector2i.ONE)) - (tx * board.cell_center(Vector2i.ZERO))
	var first: Vector2 = tx * board.cell_center(Vector2i.ZERO)
	var last: Vector2 = tx * board.cell_center(Vector2i(state.width - 1, state.height - 1))
	# Sample just inside the perimeter, across both empty and occupied cells.
	var field := Rect2i(Rect2(first - step * 0.45, last - first + step * 0.9))
	_check(_changed_samples(with_art, without_art, field) == 0,
		"Field surround leaves the refitted tactical aperture transparent, including occupied cells")
	# Outside the book frame and west of the aperture feather, the same toggle
	# must remove visible scenery. This also guards against reading a stale frame.
	var left_margin := Rect2i(24, ceili(first.y), floori(first.x - step.x * 0.6) - 24,
		floori(last.y - first.y))
	_check(left_margin.has_area() and _changed_samples(with_art, without_art, left_margin) > 50,
		"Refitted Field surround contributes opaque artwork outside the tactical aperture")
	for unit: Dictionary in state.units:
		var center: Vector2 = tx * board.cell_center(unit.position)
		var region := Rect2i(Rect2(center - step * 0.45, step * 0.9))
		_check(_changed_samples(with_art, without_figures, region) > 4,
			"Living %s is visibly rendered with Standing orders open" % unit.id)
	if leaf != null and leaf.is_visible_in_tree():
		await _check_visible_order_rows(leaf, state)
	await _button("StandingOrders")


func _check_visible_order_rows(leaf: Control, state: Dictionary) -> void:
	var page: Control = scene.get("_storybook_page")
	var scroll: ScrollContainer = page.get("_orders_scroll")
	var bar := scroll.get_v_scroll_bar()
	var instructions: Label = page.get("_order_instructions")
	var rows: Dictionary = page.get("_order_widgets")
	_check(rows.size() == 3 and not bar.is_visible_in_tree(),
		"All three stock Standing orders fit at 1280×820 without a scrollbar")
	_check(instructions.is_visible_in_tree()
		and leaf.get_global_rect().encloses(instructions.get_global_rect())
		and instructions.get_visible_line_count() == instructions.get_line_count(),
		"Standing orders instructions are shown in full")
	for unit: Dictionary in state.units:
		if not rows.has(unit.id):
			continue
		var widgets: Dictionary = rows[unit.id]
		var hp: Label = widgets.detail
		var order: OptionButton = widgets.picker
		_check(hp.text == "%d/%d HP" % [unit.hp, unit.max_hp],
			"Standing orders shows the actual HP for %s" % unit.id)
		_check(_fully_visible_in_orders(hp, scroll) and _fully_visible_in_orders(order, scroll),
			"Standing orders shows the full HP and order picker for %s, including the bottom edge" % unit.id)
	var last := scene.find_child("WizardOrder", true, false) as OptionButton
	if last == null:
		_check(false, "Standing orders has the Caster's picker")
		return
	await _click(last.get_global_rect().get_center())
	var popup := last.get_popup()
	_check(popup.visible and scene.battle_snapshot() == state,
		"The fully visible Caster picker opens by click without changing the order")
	popup.hide()

	# A short viewport exercises the same native overflow path used by longer custom order lists.
	var normal_size := viewport.size
	viewport.size = Vector2i(normal_size.x, 600)
	await _frame()
	_check(bar.is_visible_in_tree() and not _fully_visible_in_orders(last, scroll)
		and not leaf.get_global_rect().intersects(board.get_global_rect()),
		"A short viewport scrolls Standing orders rather than covering the board")
	var first := scene.find_child("KnightOrder", true, false) as OptionButton
	if first != null:
		first.grab_focus()
		await process_frame
	last.grab_focus()
	await _frame()
	_check(bar.value > 0.0 and _fully_visible_in_orders(last, scroll),
		"Focusing the bottom order scrolls it fully into view when space is constrained")
	viewport.size = normal_size
	await _frame()
	_check(not bar.is_visible_in_tree() and _fully_visible_in_orders(last, scroll),
		"Returning to play size restores the full list without scrolling")


func _fully_visible_in_orders(control: Control, scroll: ScrollContainer) -> bool:
	return control.is_visible_in_tree() and scroll.get_global_rect().encloses(control.get_global_rect())


func _frame() -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	return viewport.get_texture().get_image()


func _changed_samples(first: Image, second: Image, region: Rect2i) -> int:
	var changed := 0
	for y in range(region.position.y, region.end.y, 4):
		for x in range(region.position.x, region.end.x, 4):
			var delta := first.get_pixel(x, y) - second.get_pixel(x, y)
			if maxf(absf(delta.r), maxf(absf(delta.g), absf(delta.b))) > 8.0 / 255.0:
				changed += 1
	return changed


func _launch(args: PackedStringArray) -> void:
	if is_instance_valid(scene):
		scene.queue_free()
		await process_frame
	scene = load("res://main.tscn").instantiate()
	scene.configure_launch(args)
	viewport.add_child(scene)
	await process_frame
	await process_frame


func _exercise_combat(before: Dictionary) -> void:
	var knight := {}
	var healer := {}
	for unit in before.get("units", []):
		if unit.get("id") == "knight":
			knight = unit
		if unit.get("id") == "healer":
			healer = unit
	if knight.is_empty() or healer.is_empty():
		_check(false, "Shield Wall has Knight and Healer")
		return
	await _click_cell(healer.position)
	_check(scene.get("_actor_id") == "healer", "Board selects Healer")
	await _click_cell(knight.position)
	_check(scene.get("_actor_id") == "knight", "Board selects Knight")
	var targets: Array = rules.targets(before, "knight", "move")
	if targets.is_empty():
		_check(false, "Shield Wall Knight has a legal opening move")
		return
	var target: Dictionary = targets[0]
	await _click_cell(target.position)
	var planned: Dictionary = scene.get("_planned_state")
	var command: Dictionary = planned.get("overrides", {}).get("knight", {})
	_check(planned.get("overrides", {}).size() == 1 and command.get("ability_id") == "move"
		and command.get("target_id") == target.id, "Board input stages exactly one Knight move")
	_check(scene.battle_snapshot() == before, "Staging does not change the battle")
	var plan: Dictionary = scene.get("_plan")
	_check(plan.get("valid", false) and plan == rules.preview_round(planned),
		"Staged move has the real round forecast")
	if not await _button("ClearCommand"):
		return
	_check((scene.get("_planned_state") as Dictionary).get("overrides", {}).is_empty()
		and scene.battle_snapshot() == before, "Clear reverses the override without committing")
	await _click_cell(target.position)
	plan = scene.get("_plan").duplicate(true)
	_check(plan.get("valid", false) and scene.battle_snapshot() == before,
		"Restaged move remains a valid uncommitted forecast")
	if await _button("Commit"):
		_check(scene.battle_snapshot() == plan.get("result") and scene.battle_snapshot() != before,
			"Commit resolves the displayed forecast")
		if scene.battle_snapshot().get("outcome") == "ongoing":
			_check_objective(scene.get("_storybook_page"), scene.battle_snapshot(), "Shield Wall after commit")


func _check_objective(page: Control, state: Dictionary, label: String) -> void:
	var objective: Label = page.get("_objective")
	var mission: Dictionary = rules.mission_definition(state)
	var details: String = str(mission.objective.text).format({"deadline": rules.deadline(state)})
	var first_end := details.find(". ")
	var headline := details.substr(0, first_end + 1) if first_end >= 0 else details
	var progress: Dictionary = rules.objective_progress(state)
	var count := "%d / %d targets remaining" % [progress.alive, progress.total]
	_check(objective != null and objective.is_visible_in_tree()
		and objective.text.contains(headline) and objective.text.contains(count)
		and not objective.text.contains("Get a hero to the exit"),
		label + ": visible objective has the combat headline and current target count")
	_check(objective != null and objective.tooltip_text == details,
		label + ": objective tooltip retains full authored details")


func _click_cell(cell: Vector2i) -> void:
	await _click(board.get_global_transform_with_canvas() * board.cell_center(cell))


func _button(name: String) -> bool:
	var button := scene.find_child(name, true, false) as BaseButton
	if button == null or button.disabled or not button.is_visible_in_tree():
		_check(false, name + " is visible and enabled")
		return false
	await _click(button.get_global_rect().get_center())
	return true


func _click(point: Vector2) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = point
		event.global_position = point
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		viewport.push_input(event, true)
		await process_frame


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _finish() -> void:
	for failure in failures:
		printerr("FAIL: ", failure)
	if failures.is_empty():
		print("PASS: frontier field storybook launches and combat")
	quit(0 if failures.is_empty() else 1)
