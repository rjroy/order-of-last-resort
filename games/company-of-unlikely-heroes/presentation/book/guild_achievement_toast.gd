extends PanelContainer
## A timed, read-only slip. Its page supplies a safe anchor and the award batch.

signal expired

const Book := preload("res://presentation/book/guild_book_page.gd")
const HonorIcon := preload("res://presentation/honor_icon.gd")
const ICON_SIDE := 24
const ICON_GAP := 6
const SIDE_INSET := 5
const TOP_INSET := 2
const RETURN_NOTE := "Awards are saved on return to the guild."

var _caption: Label
var _variants: PackedStringArray
var _timer: Timer


func _init() -> void:
	name = "GuildAchievementToast"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	accessibility_live = AccessibilityServer.LIVE_POLITE


func present(batch: Dictionary, status: String, compact_status: String, font: Font,
		points: int, seconds: float) -> void:
	var title := "%s: %s" % [status, batch.label]
	var full := "%s · %s" % [title, batch.deed]
	var extra := int(batch.extra_count)
	var variants := PackedStringArray([
		"%s · +%d more" % [full, extra] if extra > 0 else full,
		full,
		"%s · %s" % [title, batch.compact_deed],
		"%s: %s · %s" % [compact_status, batch.label, batch.compact_deed],
	])
	var spoken := "%s. %s." % [title, batch.deed]
	if extra > 0:
		spoken += " %d more." % extra
	_start(batch, variants, variants[-1], spoken, font, points, seconds)


## Insert only for the life of the slip, and only if the book has room outside its actions.
func present_milestone(divider: Control, batch: Dictionary, seconds: float) -> bool:
	var page := divider.get_parent() as VBoxContainer
	var leaf := page.get_parent() as MarginContainer
	var viewport := leaf.get_viewport_rect().size
	var icon_size := HonorIcon.dimensions(ICON_SIDE, batch.rank_label, true)
	var width := minf(leaf.size.x, viewport.x) - leaf.get_theme_constant("margin_left") \
		- leaf.get_theme_constant("margin_right") - icon_size.x - ICON_GAP - 2 * SIDE_INSET
	var height := minf(leaf.size.y, viewport.y) - leaf.get_theme_constant("margin_top") \
		- leaf.get_theme_constant("margin_bottom")
	var font := page.get_theme_default_font()
	var points := 16 if viewport.x < 1100 or viewport.y < 700 else 18
	var title := "Milestone reached: %s" % batch.label
	var extra := int(batch.extra_count)
	var full := "%s · %s" % [title, RETURN_NOTE]
	var variants := PackedStringArray([
		"%s · +%d more · %s" % [title, extra, RETURN_NOTE] if extra > 0 else full,
		full,
		"%s\n%s" % [title, RETURN_NOTE],
	])
	if _text_width(title, font, points) > width or _text_width(RETURN_NOTE, font, points) > width:
		return false
	var initial := _fitting_copy(variants, font, points, width)
	var lines := initial.count("\n") + 1
	var text_height := ceilf(font.get_height(points)) * lines \
		+ page.get_theme_constant("line_spacing", "Label") * (lines - 1)
	var needed := maxf(icon_size.y, text_height) + 2 * TOP_INSET + page.get_theme_constant("separation")
	if page.get_combined_minimum_size().y + needed > height:
		return false

	var spoken := "%s. " % title
	if extra > 0:
		spoken += "%d more milestones. " % extra
	page.add_child(self)
	page.move_child(self, divider.get_index() + 1)
	_start(batch, variants, initial, spoken + RETURN_NOTE, font, points, seconds)
	return true


func _start(batch: Dictionary, variants: PackedStringArray, initial: String, spoken: String,
		font: Font, points: int, seconds: float) -> void:
	_variants = variants
	accessibility_name = spoken
	add_theme_stylebox_override("panel", Book._box(Book.PALE, Book.RULE, 1, 3, SIDE_INSET, TOP_INSET))
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", ICON_GAP)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(line)
	HonorIcon.mount(line, batch.icon_id, batch.rank_label, ICON_SIDE, null, true)

	_caption = Caption.new()
	_caption.add_theme_font_override("font", font)
	_caption.add_theme_font_size_override("font_size", points)
	_caption.add_theme_color_override("font_color", Book.FOREST)
	_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_caption.text = initial
	_caption.resized.connect(_fit_caption)
	line.add_child(_caption)

	_timer = Timer.new()
	_timer.name = "AchievementToastTimer"
	_timer.one_shot = true
	_timer.ignore_time_scale = true
	_timer.timeout.connect(_expire)
	add_child(_timer)
	_timer.start(seconds)


func _fit_caption() -> void:
	if _caption.size.x <= 0.0:
		return
	var font := _caption.get_theme_font("font")
	var points := _caption.get_theme_font_size("font_size")
	_caption.text = _fitting_copy(_variants, font, points, _caption.size.x)


static func _fitting_copy(variants: PackedStringArray, font: Font, points: int, width: float) -> String:
	# Prefer dropping the extras, then shortening the deed and status.
	# The final variant is the fallback; the label wraps it if needed.
	for index in range(variants.size() - 1):
		if _text_width(variants[index], font, points) <= width:
			return variants[index]
	return variants[-1]


static func _text_width(words: String, font: Font, points: int) -> float:
	return font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x


func _expire() -> void:
	hide()
	expired.emit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_ACCESSIBILITY_UPDATE:
		AccessibilityServer.update_set_role(get_accessibility_element(), AccessibilityServer.ROLE_STATIC_TEXT)


class Caption extends Label:
	func _notification(what: int) -> void:
		if what == NOTIFICATION_ACCESSIBILITY_UPDATE:
			# The enclosing polite live region carries the complete, stable copy.
			AccessibilityServer.update_set_flag(get_accessibility_element(), AccessibilityServer.FLAG_HIDDEN, true)
