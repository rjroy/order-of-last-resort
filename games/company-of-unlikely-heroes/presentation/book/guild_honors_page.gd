extends "res://presentation/book/guild_book_page.gd"
## Read-only register for titles and vignettes. The scene owns all profile operations.

signal back_requested
signal title_requested(id: Variant)
signal title_reload_requested
signal vignette_requested(id: String)

const Prep = preload("res://presentation/book/guild_prep_widgets.gd")
const HonorIcon = preload("res://presentation/honor_icon.gd")
const SPLIT_WIDTH := 820.0
const SECTION_TITLES := {"slayer": "Slayer titles", "other": "Other titles", "vignette": "Vignettes"}
const EMPTY_COPY := "No honors are listed in this register."
const AWARD_UNCONFIRMED := "Requirement met · award not confirmed"

var _model: Dictionary
var _compact := false
var _split := false
var _detail_open := false
var _cursor_id := ""
var _entry_id := ""
var _rank_id := ""
var _rows: Dictionary
var _register_slips: Dictionary
var _register_controls: Dictionary
var _list_position := 0
var _list_scroll_revision := 0
var _back: Button
var _detail_back: Button
var _subtitle: Label
var _current: HBoxContainer
var _register: VBoxContainer
var _detail: VBoxContainer
var _register_scroll: ScrollContainer


func populate(page: VBoxContainer, model: Dictionary, return_state: Dictionary = {}) -> void:
	var area := get_viewport_rect().size
	_compact = area.x < 1100 or area.y < 700
	_model = model
	_cursor_id = return_state.get("row_id", "")
	_build_header(page)
	_build_update_status(page)
	_current = row(page, 12)
	var leaves := spread(page, 0.43, 28)
	_register = leaves[0]
	_register.add_theme_constant_override("separation", 5)
	_detail = leaves[1]
	_build_current_title()
	var lead_award_id: String = model.get("lead_award_id", "") if return_state.is_empty() else ""
	_build_register(lead_award_id)
	_build_detail()
	resized.connect(_reflow)
	_reflow()
	_focus_register()
	var restored_row: bool = _rows.has(_cursor_id) and _cursor_id == return_state.get("row_id", "")
	var restored_position := int(return_state.get("scroll_position", -1)) if restored_row else -1
	_position_register_after_layout(restored_position, restored_position >= 0)


func register_view_state() -> Dictionary:
	return {"row_id": _cursor_id, "scroll_position": _register_position()}


func _register_position() -> int:
	return _list_position if _split and _detail_open else _register_scroll.scroll_vertical


func update_profile(model: Dictionary, action_name: String) -> void:
	var rows_changed: bool = _model.rows != model.rows or _model.vignettes != model.vignettes
	_model = model
	_subtitle.text = _intro()
	_build_current_title()
	if rows_changed:
		var position := _register_position()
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
	_back.text = "Guild Hall"
	_back.accessibility_name = "Back to Guild Hall"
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
	return "Browse the register, choose a title to display, or watch an earned vignette."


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


func _build_register(lead_award_id := "") -> void:
	_clear(_register)
	_rows.clear()
	_register_slips.clear()
	_register_controls.clear()
	for entry: Dictionary in _model.rows:
		_rows[entry.id] = entry
	for entry: Dictionary in _model.vignettes:
		_rows[entry.id] = entry.merged({"category": "vignette"})
	_cursor_id = _cursor_id if _rows.has(_cursor_id) else _initial_entry()
	_choose_entry(_entry_id if _rows.has(_entry_id) else _cursor_id)
	_seed_lead(lead_award_id)

	_register_scroll = scroll(_register, "HonorRegisterScroll")
	_register_scroll.accessibility_name = "Guild honors register"
	_register_scroll.follow_focus = false
	_register_scroll.get_v_scroll_bar().focus_mode = Control.FOCUS_NONE
	_register_scroll.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			_list_scroll_revision += 1)
	var entries := stack(_register_scroll, 7)
	entries.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if _rows.is_empty():
		text(entries, EMPTY_COPY, 20 if _compact else 23, SUBTLE, "display").name = "HonorsEmpty"
		return
	var category := ""
	for entry: Dictionary in _rows.values():
		if category != entry.category:
			if not category.is_empty():
				space(entries, 6)
			category = entry.category
			var heading: String = SECTION_TITLES[category]
			text(entries, heading, 25 if _compact else 30, INK, "display").name = heading.replace(" ", "")
			rule(entries, Prep.RULE)
		_build_entry(entries, entry)
	_mark_cursor()


func _build_entry(parent: Control, entry: Dictionary) -> void:
	var id: String = entry.id
	var vignette: bool = entry.category == "vignette"
	var row_name := ("Vignette_" if vignette else "Honor_") + id
	var title_size := 20 if _compact else 24
	if entry.identity_only:
		var identity := _identity_slip(parent, row_name, entry.label, id, "", 28, title_size)
		_register_control(id, identity.label, identity.paper)
		return
	var slip := Prep.selection_slip(self, parent, row_name, false)
	var line := row(slip.paper, 10)
	var summary := _summary_rank(entry)
	HonorIcon.mount(line, id, summary.get("rank_label", ""))
	var copy := stack(line, 2)
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text(copy, entry.label, title_size, INK, "display")
	slip.action.accessibility_name = entry.label
	var status := _vignette_status(entry) if vignette else _entry_status(entry, summary)
	text(copy, status, 15 if _compact else 17, FOREST if _entry_earned(entry) else SUBTLE)
	slip.action.accessibility_description = status
	slip.action.tooltip_text = entry.label + "\n" + status
	slip.action.pressed.connect(_open_entry.bind(id))
	_register_control(id, slip.action, slip)


func _identity_slip(parent: Control, node_name: String, caption: String, icon_id: String,
		rank_label: String, icon_size: int, points: int) -> Dictionary:
	var paper := Prep.mount(parent, false, false, false, Prep.PAPER, 14, 8) as Prep.Sheet
	var line := row(paper, 10)
	HonorIcon.mount(line, icon_id, rank_label, icon_size)
	# The label is the focus target, so assistive technology gets text, not a button.
	var identity := text(line, caption, points, INK, "display")
	identity.name = node_name
	identity.accessibility_name = caption
	identity.focus_mode = Control.FOCUS_ALL
	identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	identity.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	identity.focus_entered.connect(func() -> void: paper.keyboard_focused = true)
	identity.focus_exited.connect(func() -> void: paper.keyboard_focused = false)
	return {"label": identity, "paper": paper}


func _focus_entry(id: String) -> void:
	_cursor_id = id
	_mark_cursor()
	if not _split and _entry_id != id:
		_choose_entry(id)
		_build_detail()


func _open_entry(id: String) -> void:
	_focus_entry(id)
	if not _split or not _can_inspect(id):
		return
	_choose_entry(id)
	_build_detail()
	_list_position = _register_scroll.scroll_vertical
	_detail_open = true
	_reflow()
	_detail_back.grab_focus()


func _register_control(id: String, control: Control, slip: Control) -> void:
	_register_controls[id] = control
	_register_slips[id] = slip
	control.focus_entered.connect(func() -> void:
		_focus_entry(id)
		_position_register_after_layout())
	control.gui_input.connect(_register_input.bind(control, id))


func _register_input(event: InputEvent, control: Control, id: String) -> void:
	var ids := _register_controls.keys()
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
	control.accept_event()
	if next != index:
		_register_controls[ids[next]].grab_focus()
	else:
		_position_register_after_layout()


func _mark_cursor() -> void:
	for id: String in _register_controls:
		var current := id == _cursor_id
		_register_controls[id].focus_mode = Control.FOCUS_ALL if current else Control.FOCUS_CLICK
		var slip := _register_slips[id] as Prep.ActionSlip
		if slip == null:
			continue
		(slip.paper as Prep.Sheet).active = current
		slip.paper.queue_redraw()
		slip.action.set_pressed_no_signal(current)


func _initial_entry() -> String:
	var first_earned := ""
	var first_inspectable := ""
	for id: String in _rows:
		var entry: Dictionary = _rows[id]
		if not str(entry.get("equipped_title_id", "")).is_empty():
			return id
		if first_earned.is_empty() and _entry_earned(entry):
			first_earned = id
		if first_inspectable.is_empty() and not entry.identity_only:
			first_inspectable = id
	if not first_earned.is_empty():
		return first_earned
	if not first_inspectable.is_empty():
		return first_inspectable
	return "" if _rows.is_empty() else str(_rows.keys()[0])


func _seed_lead(award_id: String) -> void:
	if award_id.is_empty():
		return
	for entry: Dictionary in _rows.values():
		if entry.identity_only:
			continue
		if entry.category == "vignette":
			if entry.id == award_id and entry.earned:
				_cursor_id = entry.id
				_choose_entry(_cursor_id)
				return
			continue
		var rank := _find_rank(entry, award_id)
		if rank.get("earned", false) and not rank.identity_only:
			_cursor_id = entry.id
			_choose_entry(_cursor_id)
			_rank_id = award_id
			return


func _choose_entry(id: String) -> void:
	var entry: Dictionary = _rows.get(id, {})
	var rank := _find_rank(entry, _rank_id)
	if _entry_id != id or rank.is_empty() or rank.get("identity_only", false):
		_rank_id = str(entry.get("default_title_id", ""))
	_entry_id = id


func _can_inspect(id: String) -> bool:
	return _rows.has(id) and not _rows[id].identity_only


func _build_detail() -> void:
	_clear(_detail)
	if not _can_inspect(_entry_id):
		return
	var entry: Dictionary = _rows[_entry_id]
	var sheet := Prep.mount(_detail, false, false, false, Color("#f7e4be"), 16 if _compact else 22, 12)
	sheet.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var content := stack(sheet, 8)
	var scroll := detail_scroll(content, "HonorDetailScroll", 0, "Scroll honor requirements and ranks")
	var body := stack(scroll, 8)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if entry.category == "slayer":
		_detail_heading(body, entry.label)
		_detail_requirement(body, entry.requirement)
		rule(body, Prep.RULE)
		for rank: Dictionary in entry.ranks:
			_build_rank(body, entry, rank)
		_build_preview(content, _find_rank(entry, _rank_id))
		return
	var heading := row(body, 12)
	HonorIcon.mount(heading, entry.id, "", 42)
	_detail_heading(heading, entry.label)
	_detail_requirement(body, entry.get("requirement", ""))
	rule(body, Prep.RULE)
	if entry.category == "vignette":
		_build_vignette_detail(content, body, entry)
		return
	var title := _find_rank(entry, _rank_id)
	text(body, _rank_status(entry, title), 18 if _compact else 21, FOREST if title.earned else SUBTLE)
	_build_preview(content, title)


func _detail_heading(parent: Control, label: String) -> void:
	var name_line := text(parent, label, 30 if _compact else 38, INK, "display")
	name_line.name = "HonorDetailName"
	name_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_line.size_flags_vertical = Control.SIZE_SHRINK_CENTER


func _detail_requirement(parent: Control, requirement: String) -> void:
	if not requirement.is_empty():
		text(parent, requirement, 17 if _compact else 20, INK).name = "HonorRequirement"


func _build_vignette_detail(content: Control, body: Control, entry: Dictionary) -> void:
	text(body, _vignette_status(entry), 18 if _compact else 21, FOREST if entry.earned else SUBTLE)
	if not entry.earned or str(entry.get("vignette_id", "")).is_empty():
		return
	rule(content, Prep.RULE)
	var action := Prep.primary(self, content, "OpenVignette_" + str(entry.id), "Open vignette", 20 if _compact else 24)
	action.size_flags_horizontal = Control.SIZE_SHRINK_END
	action.accessibility_description = entry.label
	action.pressed.connect(func() -> void: vignette_requested.emit(entry.id))


func _build_rank(parent: Control, entry: Dictionary, rank: Dictionary) -> void:
	var row_name := "HonorRank_" + str(rank.id)
	var title_size := 19 if _compact else 23
	if rank.identity_only:
		_identity_slip(parent, row_name, rank.label, entry.id, rank.rank_label, 36, title_size)
		return
	var slip := Prep.selection_slip(self, parent, row_name, rank.id == _rank_id)
	var line := row(slip.paper, 10)
	HonorIcon.mount(line, entry.id, rank.rank_label, 36)
	var copy := stack(line, 1)
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text(copy, rank.label, title_size, INK, "display")
	slip.action.accessibility_name = rank.label
	var status := _rank_status(entry, rank)
	text(copy, status, 15 if _compact else 17, FOREST if rank.earned else SUBTLE)
	slip.action.accessibility_description = status
	slip.action.tooltip_text = str(rank.label) + "\n" + status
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
	if not preview.get("earned", false):
		return
	rule(parent, Prep.RULE)
	var actions := row(parent, 10)
	var proof := stack(actions, 1)
	proof.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text(proof, "Title preview", 14 if _compact else 16, SUBTLE)
	_named_line(proof, _model.guild_name, 20 if _compact else 24, INK).name = "HonorPreviewGuildName"
	_named_line(proof, preview.label, 18 if _compact else 21, FOREST, "italic").name = "HonorPreviewTitle"
	var equip := Prep.primary(self, actions, "EquipTitle", "Equip title", 20 if _compact else 24)
	equip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	set_disabled(equip, preview.equipped or _model.title_unconfirmed)
	equip.accessibility_description = preview.label
	equip.pressed.connect(func() -> void: title_requested.emit(preview.id))


func _reflow() -> void:
	var was_split := _split
	_split = get_viewport_rect().size.x < SPLIT_WIDTH
	var focused := get_viewport().gui_get_focus_owner()
	if was_split and not _split:
		if not _detail_open and _entry_id != _cursor_id:
			_choose_entry(_cursor_id)
			_build_detail()
		_detail_open = false
	if _split and not was_split and focused != null and _detail.is_ancestor_of(focused):
		_detail_open = true
		_list_position = _register_scroll.scroll_vertical
	var single_detail := _split and _detail_open and _can_inspect(_entry_id)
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


func _focus_register() -> void:
	if _register_controls.has(_cursor_id):
		_register_controls[_cursor_id].grab_focus()
	elif not _register_controls.is_empty():
		_register_controls.values()[0].grab_focus()
	else:
		_back.grab_focus()


func _position_register_after_layout(preferred := -1, restore_exact := false) -> void:
	var scroll := _register_scroll
	# A later focus or explicit return position supersedes an earlier request.
	_list_scroll_revision += 1
	var revision := _list_scroll_revision
	var tree := get_tree()
	# Initial focus happens before the register has scroll bounds.
	await tree.process_frame
	await tree.process_frame
	if not is_inside_tree() or not _register.visible or scroll != _register_scroll or revision != _list_scroll_revision:
		return
	var bar := scroll.get_v_scroll_bar()
	var position := scroll.scroll_vertical if preferred < 0 else preferred
	var focused := get_viewport().gui_get_focus_owner()
	var slip: Control = _register_slips.get(_cursor_id)
	# Closing a reward restores the reader's scroll even if they had scrolled off the selected row.
	if not restore_exact and slip != null and focused == _register_controls.get(_cursor_id):
		# Scroll the paper and focus outline into view, not just its focusable text.
		var bounds := slip.get_global_rect()
		var offset := scroll.scroll_vertical - scroll.get_global_rect().position.y
		var top := floori(bounds.position.y + offset)
		var bottom := ceili(bounds.end.y + offset - bar.page)
		position = clampi(position, mini(top, bottom), top)
	scroll.scroll_vertical = clampi(position, 0, maxi(0, floori(bar.max_value - bar.page)))


func _named_line(parent: Control, words: String, points: int, color: Color, face := "display") -> Label:
	var label := text(parent, words, points, color, face)
	label.max_lines_visible = 1
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.tooltip_text = words
	label.accessibility_name = words
	return label


static func _entry_earned(entry: Dictionary) -> bool:
	if entry.category == "vignette":
		return entry.earned
	return not str(entry.strongest_earned_id).is_empty()


static func _summary_rank(entry: Dictionary) -> Dictionary:
	if entry.category == "vignette":
		return {}
	return _find_rank(entry, entry.strongest_earned_id if _entry_earned(entry) else entry.next_rank_id)


static func _entry_status(entry: Dictionary, rank: Dictionary) -> String:
	if entry.category != "slayer":
		if rank.earned:
			return "Equipped" if rank.equipped else "Earned"
		return _rank_status(entry, rank)
	if not rank.earned:
		var status := AWARD_UNCONFIRMED if rank.requirement_met else _kill_progress(entry, rank)
		return "Rank %s · %s" % [rank.rank_label, status]
	var earned := "Rank %s earned" % rank.rank_label
	var equipped := _find_rank(entry, entry.equipped_title_id)
	if equipped.is_empty():
		return earned
	return earned + (" · Equipped" if rank.equipped else " · Equipped: " + str(equipped.rank_label))


static func _rank_status(entry: Dictionary, rank: Dictionary) -> String:
	if rank.earned:
		return "%s · %d recorded kills" % ["Equipped" if rank.equipped else "Earned", rank.threshold]
	if rank.requirement_met:
		return AWARD_UNCONFIRMED
	return "Not earned · " + _kill_progress(entry, rank)


static func _kill_progress(entry: Dictionary, rank: Dictionary) -> String:
	return "%d / %d recorded kills" % [entry.count, rank.threshold]


static func _vignette_status(entry: Dictionary) -> String:
	if entry.earned:
		return "Earned"
	if entry.requirement_met:
		return AWARD_UNCONFIRMED
	return "Not earned · %d / %d recorded wins" % [entry.count, entry.threshold]


static func _find_rank(entry: Dictionary, id: String) -> Dictionary:
	for rank: Dictionary in entry.get("ranks", []):
		if rank.id == id:
			return rank
	return {}


static func _clear(parent: Node) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()
