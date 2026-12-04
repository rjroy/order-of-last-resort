extends "res://presentation/book/guild_bound_page.gd"
## Compose the authored postings. Offer selection and save state stay with the scene.

const PRINT_RULE := Color("#8c7654")
const LONG_STAMP := Color("#97471f")

var _compact := false
var _illustrated_postings: Array[Dictionary] = []
var _fit_queued := false


func populate(page: VBoxContainer, model: Dictionary) -> void:
	var viewport_size := get_viewport_rect().size
	_compact = viewport_size.x < 1100 or viewport_size.y < 700
	bind_cover(26 if _compact else 32, 24 if _compact else 39, 30 if _compact else 43)
	page.add_theme_constant_override("separation", 8 if _compact else 16)
	_build_header(page, model.guild_name, str(model.get("guild_title", "")), model.balance, model.petitions)
	var honors_notice := str(model.get("honors_notice", ""))
	# Keep a short notice beside the hint on compact spreads, not a full line
	# of extra chrome. Single-leaf widths can still wrap it below the rule.
	var inline_notice := _compact and viewport_size.x >= 900 and not honors_notice.is_empty()
	var margin := row(page, 16)
	var hint := Control.new()
	hint.name = "HelpHintSlot"
	hint.custom_minimum_size = Vector2(388 if inline_notice else 0, 22 if _compact else 24)
	hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(hint)
	if inline_notice:
		var notice := text(margin, honors_notice, 16, FOREST, "display")
		notice.name = "HonorsNotice"
		notice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		notice.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	rule(page, PRINT_RULE)
	_build_board_status(page, model, inline_notice)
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
	_build_footer(page, model)
	if not actions.is_empty():
		actions[0].grab_focus()
	_queue_illustration_fit()


func _build_footer(page: Control, model: Dictionary) -> void:
	var foot := BoxContainer.new()
	foot.add_theme_constant_override("separation", 8)
	page.add_child(foot)
	var note := text(foot, "The mission count includes the final mission.", 16 if _compact else 21, INK, "italic")
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var utility := HFlowContainer.new()
	utility.alignment = FlowContainer.ALIGNMENT_END
	utility.add_theme_constant_override("h_separation", 8 if _compact else 10)
	foot.add_child(utility)
	var footer_button_points := 17 if _compact else 20
	var honors: Callable = model.get("honors", Callable())
	if honors.is_valid():
		var register := button(utility, "GuildHonors", "Guild honors")
		_style_button(register, footer_button_points, false)
		register.accessibility_description = "Read earned guild titles and choose one to display."
		register.pressed.connect(honors)
	var play_set: Callable = model.get("play_set", Callable())
	if play_set.is_valid():
		var play_set_button := button(utility, "PlaySet", "Play set")
		_style_button(play_set_button, footer_button_points, false)
		play_set_button.accessibility_description = "Choose completed stories to include in future boards."
		play_set_button.pressed.connect(play_set)
	var replay_practice: Callable = model.get("replay_practice", Callable())
	if replay_practice.is_valid():
		var replay := button(utility, "ReplayPractice", "Replay practice")
		_style_button(replay, footer_button_points, false)
		replay.tooltip_text = "Repeat the Founders’ Drill with the three starter heroes. No guild progress changes."
		replay.accessibility_description = replay.tooltip_text
		replay.pressed.connect(replay_practice)
	utility.visible = utility.get_child_count() > 0
	var reflow := func() -> void:
		var gap := utility.get_theme_constant("h_separation")
		var required_width := float(gap * maxi(0, utility.get_child_count() - 1))
		for action: Control in utility.get_children():
			required_width += action.get_combined_minimum_size().x
		var available := get_viewport_rect().size.x - 2.0 * get_theme_constant("margin_left")
		foot.vertical = utility.visible and required_width + 238.0 > available
		utility.custom_minimum_size.x = 0.0 if foot.vertical else required_width
	resized.connect(reflow)
	reflow.call()


func _build_header(page: Control, guild_name: String, guild_title: String, points: int,
		open_petitions: Callable) -> void:
	var narrow := get_viewport_rect().size.x < 800
	var header := stack(page, 2)
	var masthead := row(header, 14 if narrow else 24)
	var heading := _inset_heading(masthead)
	strong_text(heading, "Commission board", 35 if narrow else (41 if _compact else 50))
	var identity_row := row(header, 12) if narrow else masthead
	var identity := _inset_heading(identity_row) if narrow else heading
	var guild := text(identity, guild_name, 18 if narrow else (19 if _compact else 24), SUBTLE, "display")
	guild.max_lines_visible = 2
	guild.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	guild.tooltip_text = guild_name
	guild.accessibility_name = guild_name
	if not guild_title.is_empty():
		var title := text(identity, guild_title, 16 if _compact else 20, FOREST, "italic")
		title.name = "GuildTitle"
		title.max_lines_visible = 1
		title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		title.tooltip_text = guild_title
		title.accessibility_name = guild_title
	var ledger := row(identity_row, 10 if narrow else (14 if _compact else 24))
	ledger.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if narrow and not open_petitions.is_valid():
		ledger.hide()
	if open_petitions.is_valid():
		var balance := text(ledger, "Guild points: %d" % points, 17 if narrow else (19 if _compact else 25),
			INK, "display")
		balance.autowrap_mode = TextServer.AUTOWRAP_OFF
		balance.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var petitions := button(ledger, "Petitions", "Guild petitions")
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


func _inset_heading(parent: Control) -> VBoxContainer:
	var inset_title := MarginContainer.new()
	inset_title.add_theme_constant_override("margin_left", 8 if _compact else 14)
	inset_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(inset_title)
	return stack(inset_title, -3)


func _build_board_status(page: Control, model: Dictionary, inline_notice: bool) -> void:
	var notices := stack(page, 4)
	if model.refresh_failed:
		text(notices, "The board wasn’t refreshed. These commissions are from the current saved guild.",
			17 if _compact else 20, RUST, "display")
	if not str(model.receipt).is_empty():
		text(notices, model.receipt, 16 if _compact else 19, SUBTLE, "display")
	for status: Array in [
		["honors_notice", "HonorsNotice", FOREST],
		["honors_warning", "HonorsWarning", RUST],
		["title_warning", "BoardTitleWarning", RUST],
	]:
		if inline_notice and status[0] == "honors_notice":
			continue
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
	var destination := strong_text(detail, offer.title, 28 if _compact else 38)
	destination.add_theme_constant_override("line_spacing", -5)
	destination.custom_minimum_size.y = 51 if _compact else 73
	_mission_stamp(detail, offer.length)
	text(detail, offer.description, 17 if _compact else 20, INK, "display").name = "CommissionText_%d" % index
	if illustration != null:
		_illustrated_postings.append({"art": illustration, "region": region, "detail": detail})
		region.resized.connect(_queue_illustration_fit)
		detail.minimum_size_changed.connect(_queue_illustration_fit)

	rule(contents, PRINT_RULE)
	var choose := button(contents, "Commission_%d" % index, "Choose commission", "ClothButton")
	choose.custom_minimum_size.y = 45 if _compact else 53
	choose.accessibility_name = "Choose commission: " + offer.title
	choose.accessibility_description = "%d missions. " % offer.length \
		+ ("%s. " % story_label if not story_label.is_empty() else "") + offer.description
	var caption_size := 22 if _compact else 30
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
	# Keep the paintings aligned, but give the text first claim on their
	# shared height after allowing a recognizable print on compact boards.
	var height := 145.0 if _compact else 229.0
	var narrow := get_viewport_rect().size.x < 800
	var print_floor := (64.0 if narrow else 74.0) if _compact else 0.0
	var reading_floor := 132.0 if narrow else 146.0
	for posting in _illustrated_postings:
		# Resizing the painting trades height with the scroll region; it does
		# not change their combined budget.
		var budget: float = posting.art.size.y + posting.region.size.y
		if posting.region.size.x <= 0.0 or budget <= 0.0:
			return # The region's resize signal will retry after container layout.
		var text_height: float = posting.detail.get_combined_minimum_size().y
		height = minf(height, floorf(budget - text_height))
		print_floor = minf(print_floor, floorf(budget - reading_floor))
	height = maxf(height, maxf(print_floor, 0.0))
	for posting in _illustrated_postings:
		posting.art.custom_minimum_size.y = height


func _mission_stamp(detail: Control, length: int) -> void:
	var long_offer := length == 10
	var badge := PanelContainer.new()
	var fill := Color("#f5e4c1") if long_offer else Color("#f0d9af")
	var edge := LONG_STAMP if long_offer else Color("#a68958")
	badge.add_theme_stylebox_override("panel", _box(fill, edge, 2 if long_offer else 1, 4, 12,
		2 if _compact else 5))
	badge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	detail.add_child(badge)
	text(badge, "%d missions" % length, 19 if _compact else 23,
		LONG_STAMP if long_offer else INK, "display").autowrap_mode = TextServer.AUTOWRAP_OFF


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
