extends "res://presentation/book/guild_bound_page.gd"
## Compose the authored postings. Offer selection and save state stay with the scene.

const PRINT_RULE := Color("#8c7654")
# Confirmed achievement toasts use z 20; Help lives on a separate CanvasLayer.
const SETTLEMENT_Z_INDEX := 30


class BoardContent extends VBoxContainer:
	var _inert := false
	var _prior_focus: Control.FocusBehaviorRecursive
	var _prior_mouse: Control.MouseBehaviorRecursive

	func set_inert(inert: bool) -> void:
		if inert == _inert:
			return
		_inert = inert
		if inert:
			_prior_focus = focus_behavior_recursive
			_prior_mouse = mouse_behavior_recursive
			focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
			mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
		else:
			focus_behavior_recursive = _prior_focus
			mouse_behavior_recursive = _prior_mouse
		queue_accessibility_update()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_ACCESSIBILITY_UPDATE:
			AccessibilityServer.update_set_flag(get_accessibility_element(), AccessibilityServer.FLAG_HIDDEN, _inert)


var _compact := false
var _board_content: BoardContent
var _illustrated_postings: Array[Dictionary] = []
var _fit_queued := false
var _settlement_dialog: Control
var _settlement_opener: Button
var _settlement_close: Button
var _settlement_scroll: ScrollContainer


func populate(page: VBoxContainer, model: Dictionary) -> void:
	remove_child(page)
	_board_content = BoardContent.new()
	add_child(_board_content)
	_board_content.add_child(page)
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var viewport_size := get_viewport_rect().size
	_compact = viewport_size.x < 1100 or viewport_size.y < 700
	bind_cover(26 if _compact else 32, 24 if _compact else 39, 30 if _compact else 43)
	page.add_theme_constant_override("separation", 8 if _compact else 16)
	_build_header(page, model)
	rule(page, PRINT_RULE)
	_build_board_status(page, model)
	if not str(model.get("warning", "")).is_empty():
		text(page, str(model.warning), 16 if _compact else 19, RUST, "display").name = "BoardWarning"

	var postings := row(page, 10 if _compact else 12)
	postings.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var actions: Array[Button] = []
	for index in model.postings.size():
		actions.append(_build_posting(postings, index, model.postings[index]))
	for index in range(1, actions.size()):
		var left := actions[index - 1]
		var right := actions[index]
		left.focus_neighbor_right = left.get_path_to(right)
		right.focus_neighbor_left = right.get_path_to(left)
	if not actions.is_empty():
		actions[0].grab_focus()
	_queue_illustration_fit()


func _build_header(page: Control, model: Dictionary) -> void:
	var guild_name: String = model.guild_name
	var guild_title := str(model.get("guild_title", ""))
	var points: int = model.balance
	var open_petitions: Callable = model.petitions
	var narrow := get_viewport_rect().size.x < 800
	var header := stack(page, 2)
	var masthead := row(header, 12)
	var heading := _inset_heading(masthead)
	var board_title := strong_text(heading, "Commission board", 35 if narrow else (41 if _compact else 50))
	board_title.autowrap_mode = TextServer.AUTOWRAP_OFF
	var identity_band := row(header, 12) if narrow else masthead
	var identity := stack(_inset_heading(identity_band) if narrow else heading, -3)
	var guild := text(identity, guild_name, 18 if narrow else (19 if _compact else 24), SUBTLE, "display")
	guild.name = "BoardGuildName"
	guild.autowrap_mode = TextServer.AUTOWRAP_OFF
	guild.max_lines_visible = 1
	guild.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	guild.tooltip_text = guild_name
	guild.accessibility_name = guild_name
	if not guild_title.is_empty():
		var title := text(identity, guild_title, 16 if _compact else 20, FOREST, "italic")
		title.name = "GuildTitle"
		title.autowrap_mode = TextServer.AUTOWRAP_OFF
		title.max_lines_visible = 1
		title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		title.tooltip_text = guild_title
		title.accessibility_name = guild_title
	var accounts := stack(identity_band, 3)
	var ledger := row(accounts, 10 if narrow else (14 if _compact else 24))
	ledger.name = "GuildLedger"
	if narrow and not open_petitions.is_valid():
		ledger.hide()
	if open_petitions.is_valid():
		var balance := text(ledger, "Guild points: %d" % points, 17 if narrow else (19 if _compact else 25),
			INK, "display")
		balance.autowrap_mode = TextServer.AUTOWRAP_OFF
		balance.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var petitions := button(ledger, "Petitions", "Guild Hall")
		petitions.custom_minimum_size = Vector2(136, 39) if narrow \
			else (Vector2(147, 39) if _compact else Vector2(202, 49))
		_style_button(petitions, 18 if narrow else (20 if _compact else 25), false)
		petitions.pressed.connect(open_petitions)
	var utility := Control.new()
	utility.name = "HelpUtilitySlot"
	utility.custom_minimum_size = Vector2(166, 42)
	utility.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	utility.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(masthead if narrow else ledger).add_child(utility)
	var receipt := str(model.get("receipt", ""))
	if not receipt.is_empty():
		_build_settlement(accounts, receipt, str(model.get("receipt_summary", receipt)))


func _label_width(label: Label) -> float:
	return ceilf(label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT,
		-1, label.get_theme_font_size("font_size")).x)


func _build_settlement(parent: Control, receipt: String, summary: String) -> void:
	var pair := row(parent, 5)
	pair.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var summary_label := text(pair, summary, 16 if _compact else 19, SUBTLE, "display")
	summary_label.name = "SettlementSummary"
	summary_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	summary_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	summary_label.custom_minimum_size.x = minf(_label_width(summary_label), 216 if _compact else 300)
	summary_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	summary_label.tooltip_text = summary
	_settlement_opener = button(pair, "SettlementDetails", "…")
	_settlement_opener.accessibility_name = "Open settlement details"
	_settlement_opener.tooltip_text = "View the full commission settlement"
	_style_button(_settlement_opener, 18 if _compact else 20, false)
	_settlement_opener.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_settlement_opener.pressed.connect(_open_settlement.bind(receipt))


func _open_settlement(receipt: String) -> void:
	if is_instance_valid(_settlement_dialog):
		return
	var overlay := Control.new()
	overlay.name = "SettlementDialog"
	overlay.z_index = SETTLEMENT_Z_INDEX
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.focus_mode = Control.FOCUS_ALL
	_board_content.set_inert(true)
	add_child(overlay)
	_settlement_dialog = overlay
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.65)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := inset(center, PAPER, RULE, 18, 16)
	panel.custom_minimum_size = Vector2(minf(580.0, size.x - 80.0), minf(330.0, size.y - 80.0))
	var body := stack(panel, 10)
	strong_text(body, "Commission settlement", 24)
	var region := detail_scroll(body, "SettlementReceiptScroll", 120, "Scroll settlement details")
	_settlement_scroll = region
	var copy := text(region, receipt, 18, INK, "display")
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var close := button(body, "SettlementClose", "Close")
	_settlement_close = close
	_style_button(close, 18, false)
	close.size_flags_horizontal = Control.SIZE_SHRINK_END
	close.pressed.connect(_close_settlement)
	close.grab_focus()


func _close_settlement() -> void:
	if is_instance_valid(_settlement_dialog):
		_settlement_dialog.queue_free()
		_settlement_dialog = null
	_board_content.set_inert(false)
	if is_instance_valid(_settlement_opener):
		_settlement_opener.grab_focus()


func _input(event: InputEvent) -> void:
	if not is_instance_valid(_settlement_dialog) or is_help_covered():
		return
	if event.is_action_pressed("ui_cancel"):
		_close_settlement()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_focus_next") or event.is_action_pressed("ui_focus_prev"):
		var bar := _settlement_scroll.get_v_scroll_bar()
		if bar.focus_mode != Control.FOCUS_NONE and get_viewport().gui_get_focus_owner() != bar:
			bar.grab_focus()
		else:
			_settlement_close.grab_focus()
		get_viewport().set_input_as_handled()


func _inset_heading(parent: Control) -> VBoxContainer:
	var inset_title := MarginContainer.new()
	inset_title.add_theme_constant_override("margin_left", 8 if _compact else 14)
	inset_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(inset_title)
	return stack(inset_title, -3)


func _build_board_status(page: Control, model: Dictionary) -> void:
	var notices := stack(page, 4)
	if model.refresh_failed:
		text(notices, "The board wasn’t refreshed. These commissions are from the current saved guild.",
			17 if _compact else 20, RUST, "display")
	for status: Array in [
		["honors_warning", "HonorsWarning", RUST],
		["title_warning", "BoardTitleWarning", RUST],
	]:
		var words := str(model.get(status[0], ""))
		if not words.is_empty():
			text(notices, words, 16 if _compact else 19, status[2], "display").name = status[1]
	notices.visible = notices.get_child_count() > 0


func _build_posting(row_of_postings: Control, index: int, offer: Dictionary) -> Button:
	var sheet := material_panel(row_of_postings, Surface.POSTING,
		12 if _compact else 20, 23 if _compact else 29, 14 if _compact else 25)
	sheet.name = "CommissionCard_%d" % index
	sheet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var contents := stack(sheet, 8 if _compact else 11)
	var illustration: Control
	if offer.painting != null:
		illustration = plate(contents, offer.painting, Vector2.ZERO)

	var region := detail_scroll(contents, "CommissionDetails_%d" % index, 88 if _compact else 100,
		"Scroll details for " + offer.title)
	var detail := stack(region, 6 if _compact else 9)
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var story_title := str(offer.get("story_title", ""))
	var story_label := ""
	if not story_title.is_empty():
		story_label = "Story: %s · Chapter %d of %d" % [story_title, offer.chapter_number, offer.chapter_count]
		text(detail, story_label, 17 if _compact else 20, FOREST, "display").name = "StoryLabel_%d" % index
	_posting_headline(detail, offer.title, offer.length)
	text(detail, offer.description, 17 if _compact else 20, INK, "display").name = "CommissionText_%d" % index
	if illustration != null:
		_illustrated_postings.append({"art": illustration, "region": region})
		region.resized.connect(_queue_illustration_fit)

	rule(contents, PRINT_RULE)
	var choose := button(contents, "Commission_%d" % index, "Choose commission", "ClothButton")
	choose.custom_minimum_size.y = 38 if _compact else 42
	choose.accessibility_name = "Choose commission: " + offer.title
	choose.accessibility_description = "%d missions. " % offer.length \
		+ ("%s. " % story_label if not story_label.is_empty() else "") + offer.description
	var caption_size := 19 if _compact else 23
	_style_button(choose, caption_size, true)
	# The caption must not make the three postings wider than the board.
	choose.clip_text = true
	choose.resized.connect(_fit_commission_caption.bind(choose, caption_size))
	choose.pressed.connect(offer.choose)
	return choose


func _fit_commission_caption(action: Button, preferred: int) -> void:
	var room := action.size.x - action.get_theme_stylebox("normal").get_minimum_size().x - 2.0
	var width := _face.get_string_size(action.text, HORIZONTAL_ALIGNMENT_LEFT, -1, preferred).x
	if room > 0.0 and width > 0.0:
		var points := clampi(floori(preferred * room / width), 16, preferred)
		if points != action.get_theme_font_size("font_size"):
			action.add_theme_font_size_override("font_size", points)


func _queue_illustration_fit() -> void:
	if _illustrated_postings.is_empty() or _fit_queued:
		return
	_fit_queued = true
	_fit_illustrations.call_deferred()


func _fit_illustrations() -> void:
	_fit_queued = false
	if not is_inside_tree():
		return
	# Give every painting the same share of the available art/detail budget.
	# Prose scrolls independently, so a long posting cannot shrink every image.
	var narrow := get_viewport_rect().size.x < 800
	var height := 100.0 if narrow else (140.0 if _compact else 200.0)
	var reading_floor := 132.0 if narrow else 146.0
	for posting in _illustrated_postings:
		var budget: float = posting.art.size.y + posting.region.size.y
		if posting.region.size.x <= 0.0 or budget <= 0.0:
			return # The region's resize signal will retry after container layout.
		height = minf(height, maxf(0.0, floorf(budget - reading_floor)))
	for posting in _illustrated_postings:
		posting.art.custom_minimum_size.y = height


func _posting_headline(parent: Control, destination: String, length: int) -> void:
	var headline := RichTextLabel.new()
	headline.name = "PostingHeadline"
	headline.fit_content = true
	headline.scroll_active = false
	headline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	headline.add_theme_font_override("normal_font", _strong_face)
	var title_points := 26 if get_viewport_rect().size.x < 800 else (28 if _compact else 38)
	headline.add_theme_font_size_override("normal_font_size", title_points)
	headline.add_theme_color_override("default_color", INK)
	headline.add_theme_constant_override("line_separation", -3)
	parent.add_child(headline)
	# Push spans rather than interpreting authored titles as BBCode.
	headline.add_text(destination)
	headline.push_font(_face, 16 if _compact else 19)
	headline.push_color(SUBTLE)
	headline.add_text("  · %d missions" % length)
	headline.pop_all()


func _style_button(action: Button, points: int, primary: bool) -> void:
	action.add_theme_font_override("font", _face)
	action.add_theme_font_size_override("font_size", points)
	var fills := [Color("#1d3f32"), Color("#2a5242"), Color("#172f26")] if primary \
		else [Color("#f4e2bd"), Color("#faeccd"), Color("#e4cda2")]
	var edge := Color("#152b22") if primary else Color("#7e623d")
	for index in fills.size():
		var state: String = ["normal", "hover", "pressed"][index]
		var face := _box(fills[index], edge, 2 if primary else 1, 5, 10, 4)
		if not primary and index != 2:
			face.shadow_color = Color(0.25, 0.14, 0.06, 0.24)
			face.shadow_size = 3
			face.shadow_offset = Vector2(0, 2)
		action.add_theme_stylebox_override(state, face)
	var focus := _focus_ring(FOCUS_GOLD)
	focus.set_expand_margin_all(3)
	action.add_theme_stylebox_override("focus", focus)
