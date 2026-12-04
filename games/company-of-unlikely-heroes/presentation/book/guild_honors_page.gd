extends "res://presentation/book/guild_book_page.gd"
## Read-only register for titles and vignettes. The scene owns all profile operations.

signal back_requested
signal title_requested(id: Variant)
signal title_reload_requested
signal vignette_requested(id: String)

const Prep = preload("res://presentation/book/guild_prep_widgets.gd")
const SPLIT_WIDTH := 820.0
const EMPTY_COPY := "No honors recorded yet. Titles appear as your company defeats enemies and returns to the guild."
const AWARD_UNCONFIRMED := "Requirement met · award not confirmed"

var _model: Dictionary
var _compact := false
var _split := false
var _detail_open := false
var _cursor_id := ""
var _family_id := ""
var _rank_id := ""
var _rows: Dictionary
var _slips: Dictionary
var _register_actions: Dictionary
var _list_position := 0
var _list_input_revision := 0
var _back: Button
var _detail_back: Button
var _subtitle: Label
var _current: HBoxContainer
var _register: VBoxContainer
var _detail: VBoxContainer
var _register_scroll: ScrollContainer


func populate(page: VBoxContainer, model: Dictionary, focus_vignette_id := "") -> void:
	var area := get_viewport_rect().size
	_compact = area.x < 1100 or area.y < 700
	_model = model
	_build_header(page)
	_build_update_status(page)
	_current = row(page, 12)
	var leaves := spread(page, 0.43, 28)
	_register = leaves[0]
	_register.add_theme_constant_override("separation", 5)
	_detail = leaves[1]
	_build_current_title()
	_build_register()
	_build_detail()
	resized.connect(_reflow)
	_reflow()
	_focus_register(focus_vignette_id)
	_position_register_after_layout()


func update_profile(model: Dictionary, action_name: String) -> void:
	var rows_changed: bool = _model.rows != model.rows or _model.vignettes != model.vignettes
	_model = model
	_subtitle.text = _intro()
	_build_current_title()
	if rows_changed:
		var position := _list_position if _split and _detail_open else _register_scroll.scroll_vertical
		_build_register()
		_list_position = position
	_build_detail()
	_reflow()
	_focus_after_update(action_name)
	if rows_changed and _register.visible:
		_position_register_after_layout(_list_position)


func _focus_after_update(action_name: String) -> void:
	for name_text: String in [action_name, "ReloadTitle", "HonorRank_" + _rank_id]:
		var action := find_child(name_text, true, false) as Button
		if action != null and action.is_visible_in_tree() and not action.disabled:
			action.grab_focus()
			return
	if _split and _detail_open:
		_detail_back.grab_focus()
	else:
		_focus_register()


func _build_header(page: Control) -> void:
	var navigation := row(page, 12)
	_back = Prep.back(self, navigation)
	_back.pressed.connect(func() -> void: back_requested.emit())
	_detail_back = Prep.back(self, navigation)
	_detail_back.name = "BackToRegister"
	_detail_back.text = "Back to register"
	_detail_back.accessibility_name = "Back to register"
	_detail_back.pressed.connect(_leave_detail)
	space(navigation, 0, true)
	var utility := Control.new()
	utility.name = "HelpUtilitySlot"
	utility.custom_minimum_size = Vector2(166, 36)
	utility.mouse_filter = Control.MOUSE_FILTER_IGNORE
	navigation.add_child(utility)
	var heading := stack(page, 1)
	text(heading, "Guild honors", 39 if _compact else 49, INK, "display")
	_subtitle = text(heading, _intro(), 17 if _compact else 20, SUBTLE, "italic")
	rule(page, Prep.RULE)


func _intro() -> String:
	if _model.vignettes.is_empty():
		return "Choose a title to display beneath your guild name."
	if _model.rows.is_empty():
		return "Watch the vignettes your company has earned."
	return "Choose a title to display or watch an earned vignette."


func _build_update_status(page: Control) -> void:
	if str(_model.update_warning).is_empty():
		return
	var status := row(page, 10)
	var warning := text(status, _model.update_warning, 15 if _compact else 17, RUST)
	warning.name = "HonorsWarning"
	warning.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	warning.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var disclosure := Prep.small_button(self, status, "HonorProfileDetails", "Profile details")
	disclosure.toggle_mode = true
	var region := detail_scroll(page, "HonorDiagnosticScroll", 80 if _compact else 110,
		"Scroll guild profile diagnostic")
	region.size_flags_vertical = Control.SIZE_FILL
	region.hide()
	var diagnostic := stack(region, 4)
	diagnostic.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text(diagnostic, _model.diagnostic, 16, INK).name = "HonorsDiagnostic"
	text(diagnostic, "Profile file: " + str(_model.profile_path), 15, SUBTLE)
	text(diagnostic, "After correcting the problem, reopen the game or return from a commission to update honors.",
		15, SUBTLE)
	disclosure.pressed.connect(func() -> void:
		region.visible = not region.visible
		disclosure.set_pressed_no_signal(region.visible))


func _build_current_title() -> void:
	_clear(_current)
	var identity := stack(_current, 1)
	identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	identity.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var label: String = _model.equipped_label
	if _model.title_unconfirmed:
		label = "Title not confirmed"
	elif label.is_empty():
		label = "Unavailable in this register" if _model.has_stored_title else "No title displayed"
	_named_line(identity, "Current title: " + label, 18 if _compact else 21,
		FOREST if not str(_model.equipped_label).is_empty() else SUBTLE).name = "CurrentGuildTitle"
	var feedback: String = _model.feedback
	if not feedback.is_empty():
		var note := text(identity, feedback, 15 if _compact else 17, RUST)
		note.name = "TitleFeedback"
	if _model.title_unconfirmed:
		var check := Prep.small_button(self, _current, "ReloadTitle", "Reload title")
		check.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		check.pressed.connect(func() -> void: title_reload_requested.emit())
	elif _model.has_stored_title:
		var remove := Prep.small_button(self, _current, "RemoveTitle", "Remove title")
		remove.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		remove.pressed.connect(func() -> void: title_requested.emit(null))


func _build_register() -> void:
	_clear(_register)
	_rows.clear()
	_slips.clear()
	_register_actions.clear()
	for entry: Dictionary in _model.rows:
		_rows[entry.id] = entry
	_family_id = _family_id if _rows.has(_family_id) else _initial_family()
	_cursor_id = _cursor_id if _rows.has(_cursor_id) else _family_id
	_choose_family(_family_id)

	_register_scroll = scroll(_register, "HonorRegisterScroll")
	_register_scroll.accessibility_name = "Guild honors register"
	_register_scroll.get_v_scroll_bar().focus_mode = Control.FOCUS_NONE
	_register_scroll.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			_list_input_revision += 1)
	var entries := stack(_register_scroll, 7)
	entries.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if _rows.is_empty() and _model.vignettes.is_empty():
		text(entries, EMPTY_COPY, 20 if _compact else 23, SUBTLE, "display").name = "HonorsEmpty"
		return
	var category := ""
	for entry: Dictionary in _model.rows:
		if category != entry.category:
			if not category.is_empty():
				space(entries, 6)
			category = entry.category
			text(entries, "Slayer titles" if category == "slayer" else "Other titles",
				25 if _compact else 30, INK, "display")
			rule(entries, Prep.RULE)
		_build_entry(entries, entry)
	_build_vignettes(entries)
	_mark_cursor()


func _build_vignettes(entries: VBoxContainer) -> void:
	if _model.vignettes.is_empty():
		return
	if not _rows.is_empty():
		space(entries, 6)
	text(entries, "Vignettes", 25 if _compact else 30, INK, "display").name = "Vignettes"
	rule(entries, Prep.RULE)
	for entry: Dictionary in _model.vignettes:
		var id: String = entry.id
		var slip := Prep.selection_slip(self, entries, "Vignette_" + id, false)
		slip.action.toggle_mode = false
		var copy := stack(slip.paper, 2)
		text(copy, entry.label, 20 if _compact else 24, INK, "display")
		text(copy, "Open vignette", 15 if _compact else 17, FOREST)
		slip.action.accessibility_name = entry.label
		slip.action.accessibility_description = "Open vignette"
		slip.action.pressed.connect(func() -> void: vignette_requested.emit(id))
		_register_action(id, slip.action)


func _build_entry(parent: Control, entry: Dictionary) -> void:
	var id: String = entry.id
	var slip := Prep.selection_slip(self, parent, "Honor_" + id, false)
	_slips[id] = slip
	var copy := stack(slip.paper, 2)
	var title_size := 20 if _compact else 24
	text(copy, entry.label, title_size, INK, "display")
	var status := _entry_status(entry)
	text(copy, status, 15 if _compact else 17,
		FOREST if not str(entry.strongest_earned_id).is_empty() else SUBTLE)
	slip.action.focus_entered.connect(_focus_entry.bind(id))
	slip.action.pressed.connect(_open_entry.bind(id))
	_register_action(id, slip.action)
	slip.action.accessibility_name = entry.label
	slip.action.accessibility_description = status
	slip.action.tooltip_text = entry.label + "\n" + status


func _focus_entry(id: String) -> void:
	_cursor_id = id
	_mark_cursor()
	if not _split and _family_id != id:
		_choose_family(id)
		_build_detail()


func _open_entry(id: String) -> void:
	_focus_entry(id)
	if not _split:
		return
	_choose_family(id)
	_build_detail()
	_list_position = _register_scroll.scroll_vertical
	_detail_open = true
	_reflow()
	_detail_back.grab_focus()


func _register_action(id: String, action: Button) -> void:
	_register_actions[id] = action
	action.gui_input.connect(_register_input.bind(action, id))


func _register_input(event: InputEvent, action: Button, id: String) -> void:
	var ids := _register_actions.keys()
	var index := ids.find(id)
	var next := index
	if event.is_action_pressed("ui_up", true):
		next = maxi(0, index - 1)
	elif event.is_action_pressed("ui_down", true):
		next = mini(ids.size() - 1, index + 1)
	elif event.is_action_pressed("ui_home"):
		next = 0
	elif event.is_action_pressed("ui_end"):
		next = ids.size() - 1
	else:
		return
	action.accept_event()
	_list_input_revision += 1
	if next != index:
		_register_actions[ids[next]].grab_focus()


func _mark_cursor() -> void:
	for id: String in _slips:
		var slip: Prep.ActionSlip = _slips[id]
		var current := id == _cursor_id
		(slip.paper as Prep.Sheet).active = current
		slip.paper.queue_redraw()
		slip.action.set_pressed_no_signal(current)
		slip.action.focus_mode = Control.FOCUS_ALL if current else Control.FOCUS_CLICK


func _initial_family() -> String:
	var first_earned := ""
	for id: String in _rows:
		var entry: Dictionary = _rows[id]
		if not str(entry.equipped_title_id).is_empty():
			return id
		if first_earned.is_empty() and not str(entry.strongest_earned_id).is_empty():
			first_earned = id
	if not first_earned.is_empty():
		return first_earned
	return "" if _rows.is_empty() else str(_rows.keys()[0])


func _choose_family(id: String) -> void:
	var entry: Dictionary = _rows.get(id, {})
	if _family_id != id or _find_rank(entry, _rank_id).is_empty():
		_rank_id = str(entry.get("default_title_id", ""))
	_family_id = id


func _build_detail() -> void:
	_clear(_detail)
	var entry: Dictionary = _rows.get(_family_id, {})
	if entry.is_empty():
		return
	var sheet := Prep.mount(_detail, false, false, false, Color("#f7e4be"), 16 if _compact else 22, 12)
	sheet.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var content := stack(sheet, 8)
	var scroll := detail_scroll(content, "HonorDetailScroll", 0, "Scroll title requirements and ranks")
	var body := stack(scroll, 8)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text(body, entry.label, 30 if _compact else 38, INK, "display").name = "HonorDetailName"
	text(body, entry.requirement, 17 if _compact else 20, INK).name = "HonorRequirement"
	rule(body, Prep.RULE)
	var preview := _find_rank(entry, _rank_id)
	if entry.category == "slayer":
		for rank: Dictionary in entry.ranks:
			_build_rank(body, entry, rank)
		if str(entry.next_rank_id).is_empty():
			text(body, "All ranks earned", 16 if _compact else 18, FOREST, "italic")
	else:
		var status := _rank_status(entry, preview)
		text(body, status, 18 if _compact else 21, FOREST if preview.earned else SUBTLE)
	_build_preview(content, preview)


func _build_rank(parent: Control, entry: Dictionary, rank: Dictionary) -> void:
	var slip := Prep.selection_slip(self, parent, "HonorRank_" + str(rank.id),
		rank.earned and rank.id == _rank_id)
	var line := row(slip.paper, 10)
	var numeral := text(line, rank.rank_label, 21 if _compact else 24, INK, "display")
	numeral.custom_minimum_size.x = 32
	var status := _rank_status(entry, rank)
	var caption := text(line, status, 15 if _compact else 17, FOREST if rank.earned else SUBTLE)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slip.action.accessibility_name = rank.label
	slip.action.accessibility_description = status
	slip.action.tooltip_text = str(rank.label) + "\n" + status
	set_disabled(slip.action, not rank.earned)
	slip.action.pressed.connect(_select_rank.bind(str(rank.id)))


func _select_rank(id: String) -> void:
	if _rank_id != id:
		_rank_id = id
		_build_detail()
	var rank := find_child("HonorRank_" + id, true, false) as Button
	if rank != null:
		rank.set_pressed_no_signal(true)
		rank.grab_focus()


func _build_preview(parent: Control, preview: Dictionary) -> void:
	rule(parent, Prep.RULE)
	var actions := row(parent, 10)
	var proof := stack(actions, 1)
	proof.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var earned: bool = preview.get("earned", false)
	if earned:
		text(proof, "Title preview", 14 if _compact else 16, SUBTLE)
		_named_line(proof, _model.guild_name, 20 if _compact else 24, INK).name = "HonorPreviewGuildName"
		_named_line(proof, preview.label, 18 if _compact else 21, FOREST, "italic").name = "HonorPreviewTitle"
	else:
		var instruction := "This title can be displayed once the award is confirmed." \
			if preview.get("requirement_met", false) else "Earn this title to preview it beneath your guild name."
		var message := text(proof, instruction,
			16 if _compact else 18, SUBTLE, "italic")
		message.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var equip := Prep.primary(self, actions, "EquipTitle", "Equip title", 20 if _compact else 24)
	equip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	set_disabled(equip, not earned or preview.get("equipped", false) or _model.title_unconfirmed)
	equip.accessibility_description = str(preview.get("label", ""))
	equip.pressed.connect(func() -> void: title_requested.emit(preview.id))


func _reflow() -> void:
	var was_split := _split
	_split = get_viewport_rect().size.x < SPLIT_WIDTH
	var focused := get_viewport().gui_get_focus_owner()
	if was_split and not _split:
		if not _detail_open and _family_id != _cursor_id:
			_choose_family(_cursor_id)
			_build_detail()
		_detail_open = false
	if _split and not was_split and focused != null and _detail.is_ancestor_of(focused):
		_detail_open = true
		_list_position = _register_scroll.scroll_vertical
	var single_detail := _split and _detail_open and not _rows.is_empty()
	_register.visible = not single_detail
	_detail.visible = not _rows.is_empty() and (not _split or single_detail)
	_back.visible = not single_detail
	_detail_back.visible = single_detail
	use_preparation_paper(0.43 if _detail.visible and _register.visible else -1.0)
	if focused == _detail_back and not single_detail:
		_focus_register()


func _leave_detail() -> void:
	_detail_open = false
	_reflow()
	_focus_register()
	_position_register_after_layout(_list_position)


func _focus_register(preferred_id := "") -> void:
	if _register_actions.has(preferred_id):
		_register_actions[preferred_id].grab_focus()
	elif _register_actions.has(_cursor_id):
		_register_actions[_cursor_id].grab_focus()
	elif not _register_actions.is_empty():
		_register_actions.values()[0].grab_focus()
	else:
		_back.grab_focus()


func _position_register_after_layout(preferred := -1) -> void:
	var scroll := _register_scroll
	var revision := _list_input_revision
	var tree := get_tree()
	# Initial focus happens before the register has scroll bounds.
	await tree.process_frame
	await tree.process_frame
	if not is_inside_tree() or not _register.visible or scroll != _register_scroll or revision != _list_input_revision:
		return
	var bar := scroll.get_v_scroll_bar()
	var position := scroll.scroll_vertical if preferred < 0 else preferred
	var focused := get_viewport().gui_get_focus_owner()
	if is_instance_valid(focused) and scroll.is_ancestor_of(focused):
		# Keep the requested position when the row already fits there.
		var top := floori(focused.get_global_rect().position.y - scroll.get_global_rect().position.y
			+ scroll.scroll_vertical)
		var bottom := ceili(top + focused.size.y - bar.page)
		position = clampi(position, mini(top, bottom), top)
	scroll.scroll_vertical = clampi(position, 0, maxi(0, floori(bar.max_value - bar.page)))


func _named_line(parent: Control, words: String, points: int, color: Color, face := "display") -> Label:
	var label := text(parent, words, points, color, face)
	label.max_lines_visible = 1
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.tooltip_text = words
	label.accessibility_name = words
	return label


static func _entry_status(entry: Dictionary) -> String:
	var strongest := _find_rank(entry, entry.strongest_earned_id)
	if not strongest.is_empty():
		var earned := "Rank %s earned" % strongest.rank_label if entry.category == "slayer" else "Earned"
		var equipped := _find_rank(entry, entry.equipped_title_id)
		if equipped.is_empty():
			return earned
		return earned + (" · Equipped" if equipped.id == strongest.id else " · Equipped: " + str(equipped.rank_label))
	var next := _find_rank(entry, entry.next_rank_id)
	var status := _rank_status(entry, next)
	return "Rank %s · %s" % [next.rank_label, status] if entry.category == "slayer" else status


static func _rank_status(entry: Dictionary, rank: Dictionary) -> String:
	if rank.earned:
		return "%s · %d recorded kills" % ["Equipped" if rank.equipped else "Earned", rank.threshold]
	if rank.requirement_met:
		return AWARD_UNCONFIRMED
	return "%d / %d recorded kills" % [entry.count, rank.threshold]


static func _find_rank(entry: Dictionary, id: String) -> Dictionary:
	for rank: Dictionary in entry.get("ranks", []):
		if rank.id == id:
			return rank
	return {}


static func _clear(parent: Node) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()
