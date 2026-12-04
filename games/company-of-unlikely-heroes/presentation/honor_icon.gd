extends RefCounted
## A bookplate impression. The adjacent text names the award and its rank.

const INK := Color("#31291f")
const RULE := Color("#a28562")
const MAP_PATH := "res://content/guild/honor-icons.json"
const MOTIF_ROOT := "res://assets/achievements/"
const IMAGE_EXTENSIONS := ["png", "svg", "webp"]
const PATH_CHARACTERS := "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-"
const BESIDE_RANK_WIDTH := 14

static var _map_read := false
static var _motif_paths: Dictionary
static var _motif_textures: Dictionary


static func dimensions(side: int, rank_label: String, rank_beside := false) -> Vector2:
	var extra := BESIDE_RANK_WIDTH if rank_beside and not rank_label.is_empty() else 0
	return Vector2(side + extra, side)


## By default use the packaged presentation map. A supplied dictionary of textures
## replaces it for this stamp, including when the dictionary is empty.
static func mount(parent: Control, icon_id: String, rank_label := "", side := 28,
		motifs: Variant = null, rank_beside := false) -> Control:
	var icon := Stamp.new()
	icon.name = "HonorIcon"
	if motifs == null:
		icon.motif = _stock_motif(icon_id)
	elif motifs is Dictionary:
		var injected: Variant = motifs.get(icon_id)
		if injected is Texture2D:
			icon.motif = injected
	icon.rank_label = rank_label
	icon.rank_beside = rank_beside and not rank_label.is_empty()
	icon.custom_minimum_size = dimensions(side, rank_label, rank_beside)
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(icon)
	return icon


static func _stock_motif(icon_id: String) -> Texture2D:
	if not _map_read:
		_map_read = true
		_read_map()
	var path: String = _motif_paths.get(icon_id, "")
	if path.is_empty():
		return null
	if not _motif_textures.has(path):
		var motif: Texture2D
		if ResourceLoader.exists(path, "Texture2D"):
			motif = ResourceLoader.load(path, "Texture2D") as Texture2D
		_motif_textures[path] = motif
	return _motif_textures[path]


## A flat JSON object: stable motif ID to imported image path. Bad entries do
## not prevent other entries from working, and an absent map is normal.
static func _read_map() -> void:
	if not FileAccess.file_exists(MAP_PATH):
		return
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(MAP_PATH)) != OK or not json.data is Dictionary:
		return
	var mapping: Dictionary = json.data
	for icon_id: String in mapping:
		var path: Variant = mapping[icon_id]
		if icon_id.is_valid_identifier() and path is String and _is_motif_path(path):
			_motif_paths[icon_id] = path


static func _is_motif_path(path: String) -> bool:
	if not path.begins_with(MOTIF_ROOT) or path.get_extension() not in IMAGE_EXTENSIONS:
		return false
	# Only clean paths to imported images. No traversal, remaps or native resources.
	for part in path.trim_prefix(MOTIF_ROOT).get_basename().split("/"):
		if part.is_empty():
			return false
		for character in part:
			if character not in PATH_CHARACTERS:
				return false
	return true


class Stamp extends Control:
	var motif: Texture2D
	var rank_label: String
	var rank_beside: bool

	func _notification(what: int) -> void:
		if what == NOTIFICATION_ACCESSIBILITY_UPDATE:
			AccessibilityServer.update_set_flag(get_accessibility_element(), AccessibilityServer.FLAG_HIDDEN, true)

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ONE, size - Vector2(2, 2)), RULE, false, 1.0)
		var rank_points := maxi(12, roundi(size.y * 0.35))
		if rank_beside:
			var mark_side := size.y - 6.0
			var beside_area := Rect2(Vector2(3, 3), Vector2(mark_side, mark_side))
			_draw_impression(beside_area, 0, roundi(size.y * 0.48))
			var rank_left := beside_area.end.x
			_print(rank_label, size.y * 0.5, rank_points, rank_left, size.x - rank_left - 3.0)
			return
		var ranked := not rank_label.is_empty()
		var mark_area := Rect2(Vector2(4, 3), Vector2(size.x - 8, size.y * (0.5 if ranked else 1.0) - 6))
		_draw_impression(mark_area, 1 if ranked else 0, roundi(size.y * (0.3 if ranked else 0.48)))
		if ranked:
			_print(rank_label, size.y * 0.69, rank_points)

	func _draw_impression(mark_area: Rect2, fallback_offset: int, fallback_points: int) -> void:
		var natural_size := motif.get_size() if motif != null else Vector2.ZERO
		if natural_size.x > 0 and natural_size.y > 0:
			var impression := natural_size * minf(mark_area.size.x / natural_size.x, mark_area.size.y / natural_size.y)
			draw_texture_rect(motif, Rect2(mark_area.get_center() - impression * 0.5, impression), false)
		else:
			var center_y := mark_area.get_center().y + fallback_offset
			if rank_beside:
				_print("◆", center_y, fallback_points, mark_area.position.x, mark_area.size.x)
			else:
				_print("◆", center_y, fallback_points)

	func _print(words: String, center_y: float, points: int, left := 0.0, width := -1.0) -> void:
		var font := get_theme_default_font()
		var baseline := center_y + (font.get_ascent(points) - font.get_descent(points)) * 0.5
		var print_width := size.x if width < 0 else width
		draw_string(font, Vector2(left, roundf(baseline)), words, HORIZONTAL_ALIGNMENT_CENTER, print_width, points, INK)
