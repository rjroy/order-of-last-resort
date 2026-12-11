extends Control
## Objective stamps and short inspection copy. Victory, timing and occupancy come from Rules.

const BridgeArt = preload("res://presentation/battle/bridge_art.gd")
const REPORT_ICON := "res://assets/battle-badges/report.svg"
const STAR_ICON := "res://assets/battle-badges/star.svg"
const MARKS := {
	"plate": ["P", "Plate", Color("#dbcb99")],
	"gate": ["G", "Gate", Color("#dbcb99")],
	"exit": ["E", "Exit", Color("#f0cb79")],
	"pen": ["P", "Pen", Color("#b8dfa7")],
	"collapse": ["!", "Collapse", Color("#f0b495")],
	"ford": ["F", "Ford", Color("#b4e0e8")],
	"shelf": ["S", "Loose shelf", Color("#f0cb79")],
	"rockfall": ["!", "Rockfall strip", Color("#f0b495")],
	"entry": ["E", "Enemy entry", Color("#f0cb79")],
	"hunt": ["M", "Marked hero", Color("#f0b495")],
	"treasure": ["T", "Treasure", Color("#f0cb79")],
	"ritual": ["R", "Ritual circle", Color("#d6c4ee")],
	"destination": ["D", "Destination", Color("#b8dfa7")],
	"zone": ["", "Village square", Color("#c0e6d7")],
}

const INK := Color("#223632")

var _board: BridgeArt
var _suppressed: Array = []


static func report_icon() -> Texture2D:
	return ResourceLoader.load(REPORT_ICON, "Texture2D") as Texture2D


static func point_of_interest_icon() -> Texture2D:
	return ResourceLoader.load(STAR_ICON, "Texture2D") as Texture2D


func attach_to(board: BridgeArt) -> void:
	_board = board
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.resized.connect(queue_redraw)
	board.foreground_layer_changed.connect(_set_foreground_layer)
	_set_foreground_layer(board.foreground_above_scenery())


func _set_foreground_layer(enabled: bool) -> void:
	# Cues are appended after the figures; at the same depth they cover both
	# deck and figures, while the storybook ink remains above them.
	z_index = BridgeArt.FOREGROUND_Z_INDEX if enabled else 0


func update_markers(markers: Dictionary, suppressed: Array = []) -> void:
	_suppressed = suppressed.duplicate()
	set_meta("markers", markers)
	queue_redraw()


## Select what is actually drawn, independently of the inspection marker map.
## Entry tabs retain their own timing and direction; these rows add one shared
## on-cell badge even when several signaled entries or an exit share a cell.
static func badge_rows(markers: Dictionary, suppressed: Array, entries: Array,
		story_entries: Array, native_gate: bool, native_exit: Variant = null) -> Array:
	var rows: Array = []
	var entry_cells := {}
	for cue: Dictionary in entries + story_entries:
		if cue.get("cell") is Vector2i:
			entry_cells[cue.cell] = true
	for cell: Vector2i in markers:
		var kind: String = markers[cell].get("kind", "")
		if kind in ["exit", "entry"]:
			entry_cells[cell] = true
	for cell: Vector2i in markers:
		var kind: String = markers[cell].get("kind", "")
		if kind not in ["exit", "entry"] and not native_gate and cell not in suppressed and kind != "zone":
			var icon: Variant = markers[cell].get("icon")
			if icon is Texture2D:
				rows.append({"cell": cell, "glyph": "", "kind": kind,
					"icon": icon, "color": markers[cell].get("color", MARKS.treasure[2])})
				continue
			var mark: Array = MARKS.get(kind, ["•", "Objective", Color("#e3b970")])
			if not str(mark[0]).is_empty():
				rows.append({"cell": cell, "glyph": mark[0], "color": mark[2]})
	for cell: Vector2i in entry_cells:
		# The escort's native lantern and arrow occupy the left of the exit.
		var occupied: bool = cell == native_exit or rows.any(func(row): return row.cell == cell)
		rows.append({"cell": cell, "glyph": "E", "color": MARKS.exit[2],
			"offset": Vector2(0.29, -0.28) if occupied else Vector2(-0.29, -0.28)})
	return rows


func _draw() -> void:
	if is_instance_valid(_board):
		draw_badges(self, _board, _board.tactical_badge_snapshot())


static func draw_badges(canvas: Control, board: BridgeArt, rows: Array) -> void:
	var step: Vector2 = board.cell_center(Vector2i.ONE) - board.cell_center(Vector2i.ZERO)
	if minf(step.x, step.y) <= 0:
		return
	var radius := clampf(step.y * 0.13, 5.0, 10.0)
	var font := canvas.get_theme_default_font()
	for row: Dictionary in rows:
		var center: Vector2 = board.cell_center(row.cell) + step * row.get("offset", Vector2(-0.29, -0.28))
		var ink: Color = row.color
		canvas.draw_circle(center, radius + 1.0, ink, true, -1.0, true)
		canvas.draw_circle(center, radius - 0.5, INK, true, -1.0, true)
		var icon: Variant = row.get("icon")
		if icon is Texture2D:
			var size := Vector2.ONE * roundf(radius * 1.6)
			canvas.draw_texture_rect(icon, Rect2(center - size / 2.0, size), false, ink)
			continue
		var glyph: String = row.glyph
		var font_size := int(radius * 1.55)
		var width := font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var baseline := center + Vector2(-width / 2.0,
			(font.get_ascent(font_size) - font.get_descent(font_size)) / 2.0)
		canvas.draw_string(font, baseline, glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, ink)


static func trait_notes(profile: Dictionary, definitions: Dictionary) -> PackedStringArray:
	var notes: PackedStringArray = []
	for rule in profile.get("traits", []):
		match str(rule.kind):
			"adjacent_guard":
				notes.append("Adjacent %s takes %d less damage." % [
					_character_label(definitions, rule.protects), int(rule.reduction)])
			"adjacent_damage_bonus":
				notes.append("Adjacent %s gets +%d attack damage." % [
					_character_label(definitions, rule.benefits), int(rule.damage)])
			"death_blast":
				var radius := "adjacent characters" if int(rule.range) == 1 else "characters within %d tiles" % int(rule.range)
				notes.append("On death: %d damage to %s, friend or foe." % [int(rule.damage), radius])
			"retaliate":
				var range_text := "still adjacent" if int(rule.range) == 1 else "still within %d tiles" % int(rule.range)
				notes.append("After surviving a hit, deals %d damage back if the attacker is %s." % [
					int(rule.damage), range_text])
			"ally_death_bonus":
				var bonuses: PackedStringArray = []
				if rule.has("damage"):
					bonuses.append("+%d attack damage" % int(rule.damage))
				if rule.has("reduction"):
					var reduction := "%d less damage taken" % int(rule.reduction)
					if rule.has("max_reduction"):
						reduction += " (max %d)" % int(rule.max_reduction)
					bonuses.append(reduction)
				if rule.has("movement"):
					bonuses.append("+%d movement step%s" % [int(rule.movement), "" if int(rule.movement) == 1 else "s"])
				notes.append("Each other bandit’s defeat grants %s." % ", ".join(bonuses))
	return notes


static func _character_label(definitions: Dictionary, id: String) -> String:
	return definitions.get("characters", {}).get(id, {}).get("label", id.capitalize())
