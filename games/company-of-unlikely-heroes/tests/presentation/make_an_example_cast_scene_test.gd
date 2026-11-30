extends SceneTree
## Run: godot --headless --path games/company-of-unlikely-heroes --script res://tests/presentation/make_an_example_cast_scene_test.gd
## Installed cast and committed cue contracts; visual registration still needs review.

const Board = preload("res://rules/board.gd")
const Road = preload("res://rules/road_wrinkles.gd")
const Cues = preload("res://presentation/cast/cast_cues.gd")
const Sprites = preload("res://presentation/cast/cast_sprites.gd")
const Playback = preload("res://presentation/cast/cast_playback.gd")

const CLIPS := {
	"example_caller": ["ready", "advance", "fallback_strike", "back_away", "hit", "defeat"],
	"example_flanker_north": ["ready", "advance", "grunt_strike", "hit", "defeat"],
	"example_flanker_south": ["ready", "move", "strike", "hit", "defeat"],
}
const MOVES := {"example_caller": "advance", "example_flanker_north": "advance",
	"example_flanker_south": "move"}
const STRIKES := {"example_caller": ["captain_strike", "fallback_strike"],
	"example_flanker_north": ["grunt_strike", "grunt_strike"],
	"example_flanker_south": ["grunt_strike", "strike"]}
# Approved contact frames in the native action takes, not combat tuning.
const STRIKE_CONTACT := {"example_caller": 11, "example_flanker_north": 10,
	"example_flanker_south": 9}

var failures: Array[String] = []
var scene: Node
var board: Control
var art = Sprites.new()


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 820)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	scene = load("res://main.tscn").instantiate()
	scene.configure_launch(PackedStringArray(["--mission=make_an_example"]))
	viewport.add_child(scene)
	await process_frame
	await process_frame
	board = scene.find_child("BridgeBoard", true, false) as Control
	_check(scene.current_screen() == "battle" and board != null, "Stock mission opens its live board")
	if board != null and scene.current_screen() == "battle":
		var state: Dictionary = scene.get("_state")
		art.load_manifest()
		_installed(state)
		_hunt(state)
		for id: String in CLIPS:
			_move(state, id)
			_strike(state, id)
		_retreat(state)
	for failure in failures:
		printerr("FAIL: ", failure)
	if failures.is_empty():
		print("PASS: Make an Example cast scene contracts")
	quit(0 if failures.is_empty() else 1)


func _installed(state: Dictionary) -> void:
	for id: String in CLIPS:
		var unit: Dictionary = Board.entity(state, id)
		_check(not unit.is_empty(), id + " exists in the stock opening")
		if unit.is_empty():
			continue
		_check(Cues.cast_key_for(state, unit) == id, id + " binds its own unique cast")
		var character: Dictionary = state.catalog.defs.characters.get(id, {})
		var presentation: Dictionary = character.get("cast_presentation", {})
		var actions: Dictionary = presentation.get("actions", {})
		var strike: Dictionary = actions.get(STRIKES[id][0], {})
		_check(strike.get("impact_frame") == STRIKE_CONTACT[id],
			id + " strike uses its approved native contact frame")
		for name: String in CLIPS[id]:
			var clip = art.clip_for(id, name)
			_check(clip != null, id + " has baked " + name)
			if clip == null:
				continue
			var texture = Sprites.load_texture(clip.path)
			_check(texture != null and not clip.frames.is_empty() and clip.total_ms > 0.0,
				id + "." + name + " has a loadable atlas and timed frames")
			if texture != null:
				for frame: Rect2 in clip.frames:
					_check(Rect2(Vector2.ZERO, texture.get_size()).encloses(frame),
						id + "." + name + " frame lies inside its atlas")
			# Parsing a clip requires an explicit numeric anchor in the manifest.
			_check(is_finite(clip.anchor.x) and is_finite(clip.anchor.y),
				id + "." + name + " has a finite anchor")
	var knight: Dictionary = Board.entity(state, "knight")
	_check(not knight.is_empty() and Cues.cast_key_for(state, knight) == "knight",
		"Unrelated Knight retains his cast binding")


func _hunt(state: Dictionary) -> void:
	_check(board.has_method("side_road_art_snapshot"), "Board exposes side-road art")
	if not board.has_method("side_road_art_snapshot"):
		return
	var target: Dictionary = Road.hunt_mark(state)
	_check(not target.is_empty(), "Caller marks a living hero")
	if target.is_empty():
		return
	_mark(target)
	target.position = Vector2i(0, 0)
	scene.call("_refresh")
	_mark(target)


func _mark(target: Dictionary) -> void:
	var view: Dictionary = board.call("side_road_art_snapshot")
	var marks: Array = view.get("effects", []).filter(func(row): return row.get("kind") == "hunt_mark")
	_check(marks.size() == 1, "Exactly one hunt mark is installed")
	if marks.size() == 1:
		var row: Dictionary = marks[0]
		_check(row.get("unit_id") == target.id and row.get("cell") == target.position \
			and row.get("texture") is Texture2D \
			and str(row.get("texture_path", "")).get_file().get_basename() == "enemy_order_mark",
			"Textured enemy order mark follows the designated hero")


func _staged(state: Dictionary, id: String) -> Dictionary:
	var staged: Dictionary = state.duplicate(true)
	for unit: Dictionary in staged.units:
		if unit.id != id and unit.id != "knight":
			unit.position = Vector2i(6, 4)
	var actor: Dictionary = Board.entity(staged, id)
	var target: Dictionary = Board.entity(staged, "knight")
	if not actor.is_empty() and not target.is_empty():
		actor.position = Vector2i(4, 2)
		target.position = Vector2i(3, 2)
		target.statuses = {}
	staged.outcome = "ongoing"
	return staged


func _move(state: Dictionary, id: String) -> void:
	if Board.entity(state, id).is_empty():
		_check(false, id + " move fixture has an actor")
		return
	var staged := _staged(state, id)
	var rules: Variant = scene.get("_rules")
	var plan: Dictionary = rules.preview(staged, id, "move", "5,2", true)
	_check(plan.get("valid", false), id + " has a legal staged move")
	if not plan.get("valid", false):
		return
	var after: Dictionary = rules.apply_plan(staged, plan)
	_check(Board.entity(after, id).position == Vector2i(5, 2), id + " commits the move")
	var cues: Array = Cues.build(staged, after, plan.events, true)
	_cue(cues, id, MOVES[id], Vector2i(4, 2))


func _strike(state: Dictionary, id: String) -> void:
	if Board.entity(state, id).is_empty() or Board.entity(state, "knight").is_empty():
		_check(false, id + " strike fixture has actor and target")
		return
	var staged := _staged(state, id)
	var rules: Variant = scene.get("_rules")
	var ability: String = STRIKES[id][0]
	var plan: Dictionary = rules.preview(staged, id, ability, "knight", true)
	_check(plan.get("valid", false), id + " has a legal staged strike")
	if not plan.get("valid", false):
		return
	var after: Dictionary = rules.apply_plan(staged, plan)
	_check(Board.entity(after, "knight").hp < Board.entity(staged, "knight").hp,
		id + " commits damage to the target")
	var cues: Array = Cues.build(staged, after, plan.events, true)
	var cue := _cue(cues, id, STRIKES[id][1], Vector2i(4, 2))
	if cue.is_empty():
		return
	_check(cue.get("target_id") == "knight" and cue.get("target_cell") == Vector2i(3, 2),
		id + " strike aims at the real target")
	var binding: Dictionary = staged.catalog.defs.characters[id].cast_presentation.actions[ability]
	var frame: Variant = binding.get("impact_frame")
	var clip = art.clip_for(id, STRIKES[id][1])
	_check(frame != null and cue.get("impact_frame") == frame, id + " carries its authored impact")
	if frame == null or clip == null:
		return
	_check(int(frame) in clip.source_frames, id + " impact is a baked sample")
	var playback := Playback.new()
	playback.enqueue([cue], art)
	var entries: Array = playback.get("_entries")
	_check(entries.size() == 1, id + " strike queues packaged playback")
	if entries.size() == 1:
		_check(entries[0].clip == clip and is_equal_approx(entries[0].impact_ms,
			clip.time_at_source_frame(int(frame))), id + " playback uses its authored impact sample")


func _retreat(state: Dictionary) -> void:
	var id := "example_caller"
	if Board.entity(state, id).is_empty():
		_check(false, "Retreat fixture has the Caller")
		return
	var before := _staged(state, id)
	var after := before.duplicate(true)
	Board.entity(after, id).position = Vector2i(5, 2)
	var action := {"unit_id": id, "ability_id": "move", "source_cell": Vector2i(4, 2),
		"actor_cell": Vector2i(5, 2), "event_count": 1}
	var event := {"type": "move", "unit_id": id, "position": Vector2i(5, 2),
		"tactical_retreat": true, "resolved_action": action}
	_cue(Cues.build(before, after, [event], true), id, "back_away", Vector2i(4, 2))
	event.erase("tactical_retreat")
	var ordinary: Array = Cues.build(before, after, [event], true)
	_check(ordinary.filter(func(cue): return cue.get("unit_id") == id \
		and cue.get("clip") == "back_away").is_empty(), "Ordinary move does not use retreat")


func _cue(cues: Array, id: String, clip: String, source: Vector2i) -> Dictionary:
	var found: Array = cues.filter(func(cue): return cue.get("unit_id") == id \
		and cue.get("clip") == clip)
	_check(found.size() == 1, id + " selects exactly one " + clip + " cue")
	if found.size() != 1:
		return {}
	_check(found[0].get("cast_key") == id and found[0].get("source_cell") == source,
		id + " cue retains its cast and actual source")
	return found[0]


func _check(value: bool, message: String) -> void:
	if not value:
		failures.append(message)
