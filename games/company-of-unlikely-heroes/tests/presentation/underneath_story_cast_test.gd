extends SceneTree
## Binding contracts do not depend on baked atlases.
## godot --headless --path games/company-of-unlikely-heroes --script res://tests/presentation/underneath_story_cast_test.gd

const Catalog = preload("res://content/catalog.gd")
const Rules = preload("res://rules/rules.gd")
const Cues = preload("res://presentation/cast/cast_cues.gd")
const Board = preload("res://rules/board.gd")

const CASES := {
	"source_of_the_powder": {
		"seller": ["ferryman", Vector2i(0, 2)],
	},
	"preventing_a_tragedy": {
		"bomber": ["bomber", Vector2i(0, 0)],
		"noble": ["underneath_noble", Vector2i(6, 1)],
		"guard": ["grunt", Vector2i(6, 0)],
	},
	"bringing_this_to_an_beginning": {
		"pursuit_front": ["noble_spear_guard", Vector2i(2, 2)],
		"pursuit_middle": ["noble_spear_guard", Vector2i(1, 2)],
		"pursuit_rear": ["noble_spear_guard", Vector2i(0, 2)],
	},
	"learning_the_truth": {
		"bailiff": ["captain", Vector2i(0, 0)],
	},
	"noble_villainy": {
		"stair_archer": ["noble_bow_guard", Vector2i(5, 2)],
		"stair_rear_guard": ["noble_spear_guard", Vector2i(6, 1)],
		"stair_grunt": ["noble_spear_guard", Vector2i(6, 3)],
	},
}

var failures: Array[String] = []


func _initialize() -> void:
	var defs: Dictionary = Catalog.read_default()
	for mission: String in CASES:
		var state: Dictionary = Rules.open_mission(defs, mission, ["knight", "healer", "wizard"])
		_check(not state.is_empty(), mission + " opens")
		if state.is_empty():
			continue
		for id: String in CASES[mission]:
			var unit: Dictionary = Board.entity(state, id)
			_check(not unit.is_empty(), mission + " contains " + id)
			if unit.is_empty():
				continue
			var expected: Array = CASES[mission][id]
			_check(unit.position == expected[1], mission + " / " + id + " retains its starting position")
			var selected := Cues.cast_key_for(state, unit)
			_check(selected == expected[0],
				"%s / %s selects %s through runtime cast lookup" % [mission, id, expected[0]])
			if selected == expected[0] and selected in ["noble_spear_guard", "noble_bow_guard", "underneath_noble"]:
				_presentation(state, unit, selected)
			if mission == "noble_villainy":
				_same_mechanics(defs, unit.character_id, "archer" if id == "stair_archer" else "grunt")
		_check(Cues.cast_key_for(state, Board.entity(state, "knight")) == "knight",
			mission + " retains the Knight cast")
		if mission == "bringing_this_to_an_beginning":
			var guard: Dictionary = defs.characters.beginning_guard
			_check(guard.get("max_hp") == 11 and guard.get("abilities") == ["move", "grunt_strike"] \
				and guard.get("behavior") == "beginning_stair_guard",
				"Beginning guard retains its authored combat and stair behavior")
			_check(state.objective.get("handler") == "stair_pursuit",
				"Beginning retains stair pursuit")
		if mission == "preventing_a_tragedy":
			var noble: Dictionary = defs.characters.tragedy_noble
			_check(noble.get("class") == "civilian" and noble.get("max_hp") == 4 \
				and not noble.has("abilities") and not noble.has("behavior"),
				"Tragedy Noble remains the unarmed civilian, not an enemy captain")
			_check(state.objective.get("handler") == "intervention", "Tragedy retains intervention")
		if mission == "learning_the_truth":
			_check(defs.missions.learning_the_truth.objective.get("guard_character") == "grunt",
				"Truth reinforcements retain the shared grunt definition")
		if mission == "noble_villainy":
			_check(state.objective.get("handler") == "stair_control",
				"Finale retains stair control")
	for failure: String in failures:
		printerr("FAIL: ", failure)
	if failures.is_empty():
		print("PASS: Underneath story cast bindings")
	quit(0 if failures.is_empty() else 1)


func _presentation(state: Dictionary, unit: Dictionary, key: String) -> void:
	var presentation: Dictionary = Cues.presentation_for(state, unit)
	var actions: Dictionary = presentation.get("actions", {})
	_check(actions.get("move", {}).get("handler") == "move" \
		and actions.get("move", {}).get("clip") == "advance",
		unit.id + " maps movement to advance")
	_check(presentation.get("hit") == "hit" and presentation.get("defeat") == "defeat",
		unit.id + " maps hit and defeat")
	if key == "noble_spear_guard":
		var strike: Dictionary = actions.get("grunt_strike", {})
		_check(strike.get("handler") == "attack" and strike.get("clip") == "close_strike" \
			and strike.get("impact_frame") == 10, unit.id + " maps the spear strike to contact F10")
	elif key == "noble_bow_guard":
		var shot: Dictionary = actions.get("archer_shot", {})
		_check(shot.get("handler") == "attack" and shot.get("clip") == "draw_and_release",
			unit.id + " maps the shot to draw and release")
	else:
		_check(actions.size() == 1, "Unarmed Noble has only the movement presentation")


func _same_mechanics(defs: Dictionary, actual_id: String, stock_id: String) -> void:
	var actual: Dictionary = Catalog.profile(defs, actual_id)
	var stock: Dictionary = Catalog.profile(defs, stock_id)
	# Presentation metadata can differ; all resolved gameplay profile fields must match.
	for field in ["art_key", "art_variant", "cast_key", "cast_art_key", "cast_variant", "cast_team", "cast_presentation"]:
		actual.erase(field)
		stock.erase(field)
	_check(actual == stock, "Finale %s retains the %s gameplay profile" % [actual_id, stock_id])


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
