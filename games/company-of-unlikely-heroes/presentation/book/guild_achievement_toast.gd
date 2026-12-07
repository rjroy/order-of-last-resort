extends PanelContainer
## A timed, read-only notification mounted above the book rather than on a leaf.

const Book := preload("res://presentation/book/guild_book_page.gd")
const HonorIcon := preload("res://presentation/honor_icon.gd")
const EDGE_INSET := 18.0
const ACTION_GAP := 12.0
const PANEL_WIDTH := 360.0
const RETURN_NOTE := "Awards are saved on return to the guild."

var _primary_actions: Array[Button]
var _fit_queued := false


func _init(primary_actions: Array[Button]) -> void:
	_primary_actions = primary_actions


func _ready() -> void:
	name = "GuildAchievementToast"
	z_index = 20
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	accessibility_live = AccessibilityServer.LIVE_POLITE
	set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	var parent := get_parent_control()
	parent.resized.connect(_queue_fit)
	minimum_size_changed.connect(_queue_fit)
	for action in _primary_actions:
		action.visibility_changed.connect(_queue_fit)
		# Container layout can move a whole card without changing its button's local rect.
		var control: Control = action
		while control != null and control != parent:
			if not control.item_rect_changed.is_connected(_queue_fit):
				control.item_rect_changed.connect(_queue_fit)
			control = control.get_parent_control()


func present_award(batch: Dictionary, catch_up: bool, seconds: float) -> void:
	var status := "Earned"
	if catch_up:
		status = "Earned from your guild record"
	elif batch.reward_kind == "vignette":
		status = "Vignette unlocked"
	_present(batch, "%s: %s" % [status, batch.label], batch.deed, seconds)


func present_milestone(batch: Dictionary, seconds: float) -> void:
	_present(batch, "Milestone reached: %s" % batch.label, RETURN_NOTE, seconds)


func _present(batch: Dictionary, title: String, detail: String, seconds: float) -> void:
	var extra := " · +%d more" % batch.extra_count if int(batch.extra_count) > 0 else ""
	accessibility_name = "%s. %s%s" % [title, detail,
		" %d more." % batch.extra_count if not extra.is_empty() else ""]
	var panel := Book._box(Book.PALE, Book.BRASS, 2, 6, 13, 10)
	panel.shadow_color = Color(0.12, 0.09, 0.06, 0.4)
	panel.shadow_size = 6
	panel.shadow_offset = Vector2(0, 2)
	add_theme_stylebox_override("panel", panel)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 9)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	HonorIcon.mount(row, batch.icon_id, batch.rank_label, 24, null, true)
	var copy := VBoxContainer.new()
	copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(copy)
	_add_copy(copy, title, 17, Book.FOREST)
	_add_copy(copy, detail + extra, 15, Book.INK)
	_queue_fit()

	var timer := Timer.new()
	timer.name = "AchievementToastTimer"
	timer.one_shot = true
	timer.ignore_time_scale = true
	timer.timeout.connect(_expire)
	add_child(timer)
	timer.start(seconds)


func _add_copy(parent: Control, words: String, points: int, tint: Color) -> void:
	var caption := Caption.new()
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption.add_theme_font_size_override("font_size", points)
	caption.add_theme_color_override("font_color", tint)
	caption.text = words
	parent.add_child(caption)


func _queue_fit() -> void:
	if not _fit_queued:
		_fit_queued = true
		_fit_to_parent.call_deferred()


func _fit_to_parent() -> void:
	_fit_queued = false
	var parent := get_parent_control()
	if parent == null:
		return
	var width := clampf(parent.size.x - 2.0 * EDGE_INSET, 0.0, PANEL_WIDTH)
	offset_right = -EDGE_INSET
	offset_left = -EDGE_INSET - width
	# Wrapped copy updates the minimum height after the container lays out its new width.
	var height := get_combined_minimum_size().y
	var area := Rect2(parent.size - Vector2(EDGE_INSET + width, EDGE_INSET + height), Vector2(width, height))
	for action_rect in _action_regions(parent):
		if area.intersects(action_rect):
			area.position.y = action_rect.position.y - height
	var bottom := maxf(height, area.end.y) - parent.size.y
	offset_bottom = bottom
	offset_top = bottom - height


func _action_regions(parent: Control) -> Array[Rect2]:
	var regions: Array[Rect2] = []
	var to_local := parent.get_global_transform().affine_inverse()
	for action in _primary_actions:
		if not is_instance_valid(action) or not action.is_visible_in_tree():
			continue
		var bounds := action.get_global_rect()
		var ancestor := action.get_parent_control()
		while ancestor != null and ancestor != parent and bounds.has_area():
			if ancestor.clip_contents:
				bounds = bounds.intersection(ancestor.get_global_rect())
			ancestor = ancestor.get_parent_control()
		if bounds.has_area():
			regions.append((to_local * bounds).grow_side(SIDE_TOP, ACTION_GAP))
	# Moving bottom to top means each lift clears all previously considered controls.
	regions.sort_custom(func(a: Rect2, b: Rect2) -> bool: return a.position.y > b.position.y)
	return regions


func _expire() -> void:
	hide()
	queue_free()


func _notification(what: int) -> void:
	if what == NOTIFICATION_ACCESSIBILITY_UPDATE:
		AccessibilityServer.update_set_role(get_accessibility_element(), AccessibilityServer.ROLE_STATIC_TEXT)


class Caption extends Label:
	func _notification(what: int) -> void:
		if what == NOTIFICATION_ACCESSIBILITY_UPDATE:
			# The enclosing polite live region carries the complete, stable copy.
			AccessibilityServer.update_set_flag(get_accessibility_element(), AccessibilityServer.FLAG_HIDDEN, true)
