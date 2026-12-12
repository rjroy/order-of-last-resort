extends RefCounted

const DARK := Color("#2b1e17")
const CastSprites := preload("res://presentation/cast/cast_sprites.gd")
const AlchemyReactions := preload("res://rules/alchemy_reactions.gd")
const ASSETS := "res://assets/mixologist-reactions/"
const ATLAS := ASSETS + "cosmetic-landing.png"
const TIMING := ASSETS + "cosmetic-landing.json"
const FLASH_MS := 260.0
const MOTIFS := {
	"hit": ["emergency_crust", "pocket_paramedic", "duck", "thin_skinned", "handle_with_care"],
	"heal": ["second_helping", "good_company", "medicinal_aftertaste", "repeating_lunch",
		"no_refills", "stage_fright"],
	"move": ["cork_soles", "ball_bearings", "boot_toffee"],
	"knockdown": ["stiff_upper_lip", "jelly_knees"],
}
const CONSEQUENCES := {
	"emergency_crust": "Next hit: −1 damage",
	"cork_soles": "Blocks next forced move",
	"stiff_upper_lip": "Blocks next knockdown",
	"pocket_paramedic": "Survive next lethal hit at 1 HP",
	"good_company": "Round end: +1 HP beside friend",
	"duck": "Next distant hit: −1 damage",
	"medicinal_aftertaste": "Next heal: +1 HP restored",
	"thin_skinned": "Next hit: +1 damage",
	"repeating_lunch": "Round end: −1 HP",
	"ball_bearings": "Next forced move: 1 extra tile",
	"jelly_knees": "Falls now; spends their next action getting up",
	"no_refills": "Next heal: −1 HP restored",
	"stage_fright": "Round end: −1 HP beside foe",
	"handle_with_care": "Next adjacent hit: +1 damage",
	"boot_toffee": "Blocks next voluntary move",
}

static var _cosmetics: Dictionary = {}


static func forecast_copy(event: Dictionary, recipient: String, round_events: Array, index: int) -> String:
	if event.category == "cosmetic":
		return "%s: %s · no gameplay effect" % [recipient, event.label]
	if event.get("applied", false) and event.reaction_id == "second_helping":
		var amount := 0
		for next_index in range(index + 1, round_events.size()):
			var outcome: Dictionary = round_events[next_index]
			# The heal event has no reaction ID. Its authored cause distinguishes
			# Second Helping from other heals on this same recipient.
			if outcome.type == "heal" and outcome.get("effect_timing") == "round_end" \
					and outcome.get("target_id") == event.target_id \
					and str(outcome.text).begins_with(event.label + " restores "):
				amount = outcome.amount
				break
		var result := "+%d HP" % amount if amount > 0 else "0 HP restored"
		return "%s: %s · Round end: %s" % [recipient, event.label, result]
	if not event.get("applied", false) or not CONSEQUENCES.has(event.reaction_id):
		return event.text # Includes why an actual application failed.
	return "%s: %s · %s" % [recipient, event.label, CONSEQUENCES[event.reaction_id]]


static func motif_for(id: String) -> String:
	for motif: String in MOTIFS:
		if id in MOTIFS[motif]:
			return motif
	return ""


static func show_pending(id: String) -> bool:
	return id != "jelly_knees" and not motif_for(id).is_empty()


static func pending_detail(id: String, expires_after_round: int) -> String:
	var spec: Dictionary = AlchemyReactions.POOLS.beneficial.get(id, AlchemyReactions.POOLS.harmful.get(id, {}))
	return "%s: %s (through round %d)" % [spec.label, spec.description, expires_after_round]


static func paint_motif(canvas: CanvasItem, center: Vector2, diameter: float,
		motif: String, forecast := false, opacity := 1.0) -> bool:
	if not MOTIFS.has(motif):
		return false
	var texture := CastSprites.load_texture(ASSETS + motif + ".png")
	if texture == null:
		return false
	var radius := diameter * 0.5
	var edge := Color("#f5dfaa", opacity * 0.92)
	canvas.draw_circle(center, radius, Color(DARK, opacity * 0.88), true, -1.0, true)
	if forecast:
		for index in 8:
			var start := TAU * index / 8.0
			canvas.draw_arc(center, radius, start, start + TAU * 0.078, 5, edge, 1.4, true)
	else:
		canvas.draw_arc(center, radius, 0, TAU, 24, edge, 1.1, true)
	var size := Vector2.ONE * diameter * 0.79
	canvas.draw_texture_rect(texture, Rect2(center - size * 0.5, size), false,
		Color(1, 1, 1, opacity))
	return true


static func cosmetic(id: String) -> Dictionary:
	if _cosmetics.is_empty():
		var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TIMING))
		var cell := Vector2(manifest.cell_px[0], manifest.cell_px[1])
		var anchor := Vector2(manifest.head_anchor_px[0], manifest.head_anchor_px[1])
		for key: String in manifest.sequences:
			var sequence: Dictionary = manifest.sequences[key]
			var ends := PackedFloat32Array()
			var total := 0.0
			var durations: Array = sequence.frame_durations_ms
			# The final blank is a review hold, not part of the runtime gag.
			for index in durations.size() - int(sequence.last_frame_is_blank):
				total += float(durations[index])
				ends.append(total)
			_cosmetics[key.replace("-", "_")] = {"row": int(sequence.row), "ends": ends,
				"total_ms": total, "cell": cell, "anchor": anchor}
	return _cosmetics.get(id, {})


static func paint_cosmetic(canvas: CanvasItem, sequence: Dictionary, age_ms: float) -> int:
	var ends: PackedFloat32Array = sequence.ends
	var frame := ends.bsearch(age_ms, false)
	if frame >= ends.size():
		return -1
	var atlas := CastSprites.load_texture(ATLAS)
	if atlas == null:
		return -1
	var cell: Vector2 = sequence.cell
	var anchor: Vector2 = sequence.anchor
	var source := Rect2(Vector2(frame, sequence.row) * cell, cell)
	canvas.draw_texture_rect_region(atlas, Rect2(-anchor * 0.5, cell * 0.5), source)
	return frame
