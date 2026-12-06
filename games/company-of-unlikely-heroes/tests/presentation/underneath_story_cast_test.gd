extends SceneTree
## Binding contracts do not depend on baked atlases.
## godot --headless --path games/company-of-unlikely-heroes --script res://tests/presentation/underneath_story_cast_test.gd

const Catalog = preload("res://content/catalog.gd")
const Rules = preload("res://rules/rules.gd")
const Cues = preload("res://presentation/cast/cast_cues.gd")
const Board = preload("res://rules/board.gd")
const Objectives = preload("res://rules/frontier_objectives.gd")
const FrontierCombat = preload("res://rules/frontier_combat.gd")

const CASES := {
	"source_of_the_powder": {
		"seller": ["underneath_seller", Vector2i(0, 2)],
	},
	"preventing_a_tragedy": {
		"bomber": ["underneath_bomber", Vector2i(0, 0)],
		"noble": ["underneath_noble", Vector2i(6, 1)],
		"guard": ["noble_spear_guard", Vector2i(6, 0)],
	},
	"bringing_this_to_an_beginning": {
		"pursuit_front": ["noble_spear_guard", Vector2i(2, 2)],
		"pursuit_middle": ["noble_spear_guard", Vector2i(1, 2)],
		"pursuit_rear": ["noble_spear_guard", Vector2i(0, 2)],
	},
	"learning_the_truth": {
		"bailiff": ["underneath_bailiff", Vector2i(0, 0)],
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
			if selected == expected[0] and selected in ["noble_spear_guard", "noble_bow_guard", "underneath_noble", "underneath_bomber", "underneath_seller", "underneath_bailiff"]:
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
			var guard: Dictionary = Catalog.profile(defs, "tragedy_guard")
			_check(guard.get("class") == "enemy" and guard.get("label") == "Guard" \
				and guard.get("max_hp") == 4 and guard.get("abilities") == ["move", "tragedy_guard_strike"] \
				and guard.get("behavior") == "tragedy_guard_pursuit",
				"Tragedy Guard retains identity, abilities and pursuit behavior")
			_check(defs.behaviors.tragedy_guard_pursuit == {"handler": "objective_pursue",
				"params": {"ability": "tragedy_guard_strike", "move_ability": "move", "target": "subject"}},
				"Tragedy Guard continues pursuing the Bomber")
			var noble: Dictionary = defs.characters.tragedy_noble
			_check(noble.get("class") == "civilian" and noble.get("max_hp") == 4 \
				and not noble.has("abilities") and not noble.has("behavior"),
				"Tragedy Noble remains the unarmed civilian, not an enemy captain")
			_check(state.objective.get("handler") == "intervention", "Tragedy retains intervention")
			var bomber: Dictionary = Catalog.profile(defs, "tragedy_bomber")
			_check(bomber.get("team") == "civilian" and bomber.get("label") == "The Bomber" \
				and bomber.get("max_hp") == 3 and bomber.get("abilities") == ["move", "tragedy_bomber_strike"] \
				and bomber.get("behavior") == "tragedy_bomber_pursuit",
				"Bomber retains civilian identity, abilities and pursuit behavior")
			var pursuit: Dictionary = defs.behaviors.tragedy_bomber_pursuit
			_check(pursuit.get("handler") == "objective_pursue" \
				and pursuit.get("params") == {"ability": "tragedy_bomber_strike", "move_ability": "move", "target": "protected", "avoid_hero_adjacency": true},
				"Bomber pursues the protected Noble while avoiding hero adjacency")
		if mission == "source_of_the_powder":
			var seller: Dictionary = Catalog.profile(defs, "powder_seller")
			_check(seller.get("team") == "civilian" and seller.get("label") == "Seller" \
				and seller.get("max_hp") == 4 and seller.get("abilities") == ["move"] \
				and seller.get("behavior") == "powder_seller_flee",
				"Seller retains civilian identity, movement-only ability and flee behavior")
			_check(defs.behaviors.powder_seller_flee == {"handler": "seller_flee", "params": {"move_ability": "move"}},
				"Seller flees using the existing movement ability")
			_check(state.objective.get("handler") == "seller_chase", "Source retains the Seller chase")
		if mission == "learning_the_truth":
			var bailiff: Dictionary = Catalog.profile(defs, "truth_bailiff")
			_check(bailiff.get("class") == "enemy" and bailiff.get("label") == "Bailiff" \
				and bailiff.get("max_hp") == 8 and bailiff.get("abilities") == ["move", "grunt_strike"] \
				and bailiff.get("behavior") == "truth_report_runner",
				"Bailiff retains identity, health, abilities and report-runner behavior")
			_check(defs.behaviors.truth_report_runner == {"handler": "report_runner",
				"params": {"move_ability": "move", "ability": "grunt_strike"}},
				"Bailiff retains the report-runner movement and attack")
			_check(state.objective.get("report_position") == Vector2i(6, 0) \
				and state.objective.get("report_carrier") == "",
				"Report starts loose at G1, not attached to the Bailiff")
			var guard := {"id": "report_guard_fixture", "character_id": state.objective.get("guard_character", "")}
			_check(Cues.cast_key_for(state, guard) == "noble_spear_guard",
				"Truth reinforcements retain their household spear cast")
		if mission == "noble_villainy":
			_check(state.objective.get("handler") == "stair_control",
				"Finale retains stair control")
	var rescue: Dictionary = Rules.open_mission(defs, "company_rescue", ["knight", "healer", "wizard"])
	_check(not rescue.is_empty(), "The stock Ferryman rescue opens")
	if not rescue.is_empty():
		var ferryman: Dictionary = Board.entity(rescue, "civilian")
		_check(not ferryman.is_empty() and Cues.cast_key_for(rescue, ferryman) == "ferryman",
			"The unrelated stock Ferryman retains his cast")
	var captain_battle: Dictionary = Rules.open_mission(defs, "cowardly_captain", ["knight", "healer", "wizard"])
	_check(not captain_battle.is_empty(), "The unrelated stock Captain battle opens")
	if not captain_battle.is_empty():
		var captain: Dictionary = Board.entity(captain_battle, "captain_3")
		_check(not captain.is_empty() and Cues.cast_key_for(captain_battle, captain) == "captain",
			"The unrelated stock Captain retains his cast")
	_test_reward_road_cast(defs)
	for failure: String in failures:
		printerr("FAIL: ", failure)
	if failures.is_empty():
		print("PASS: Underneath story cast bindings")
	quit(0 if failures.is_empty() else 1)


func _test_reward_road_cast(defs: Dictionary) -> void:
	var cases := {
		"one_sack_left": [["sack_lookout", "archer", "noble_bow_guard", "archer_shot", "draw_and_release"]],
		"a_toll_for_your_own_good": [
			["toll_captain", "captain", "underneath_bailiff", "captain_strike", "close_strike"],
			["toll_grunt_forward", "grunt", "noble_spear_guard", "grunt_strike", "close_strike"],
			["toll_grunt_guard", "grunt", "noble_spear_guard", "grunt_strike", "close_strike"]],
		"the_long_way_round": [
			["detour_grunt", "grunt", "noble_spear_guard", "grunt_strike", "close_strike"],
			["detour_archer", "archer", "noble_bow_guard", "archer_shot", "draw_and_release"]],
		"who_sent_the_collectors": [["collector_archer", "archer", "noble_bow_guard", "archer_shot", "draw_and_release"]],
	}
	for mission in cases:
		var state: Dictionary = Rules.open_mission(defs, mission, ["knight", "healer", "wizard"])
		_check(not state.is_empty(), mission + " opens for road cast checks")
		if state.is_empty():
			continue
		for expected in cases[mission]:
			_check_road_actor(defs, state, expected)
		if mission == "a_toll_for_your_own_good":
			var grunt: Dictionary = Board.entity(state, "toll_grunt_guard")
			var captain: Dictionary = Board.entity(state, "toll_captain")
			var events: Array = []
			var boosted := FrontierCombat.attack_damage(state, grunt, 2, events)
			captain.hp = 0
			var without_captain := FrontierCombat.attack_damage(state, grunt, 2, [])
			var bonus_event := false
			for event in events:
				if event.get("type") == "adjacent_damage_bonus" \
						and event.get("unit_id") == "toll_captain" \
						and event.get("target_id") == "toll_grunt_guard":
					bonus_event = true
			_check(boosted == without_captain + 1 and without_captain == 2 and bonus_event,
				"Adjacent road Captain adds one damage to his road Grunt's attack")
		if mission == "the_long_way_round":
			state.round = 4
			var events: Array = []
			Objectives.prepare_next_round(state, events)
			_check_road_actor(defs, state,
				["detour_archer_wave_4", "archer", "noble_bow_guard", "archer_shot", "draw_and_release"])


func _check_road_actor(defs: Dictionary, state: Dictionary, expected: Array) -> void:
	var unit: Dictionary = Board.entity(state, expected[0])
	_check(not unit.is_empty(), str(expected[0]) + " is present")
	if unit.is_empty():
		return
	_same_mechanics(defs, unit.character_id, expected[1])
	_check(Cues.cast_key_for(state, unit) == expected[2],
		str(expected[0]) + " selects its Underneath cast")
	var actions: Dictionary = Cues.presentation_for(state, unit).get("actions", {})
	var strike: Dictionary = actions.get(expected[3], {})
	_check(strike.get("handler") == "attack" and strike.get("clip") == expected[4],
		str(expected[0]) + " uses a compatible attack clip")


func _presentation(state: Dictionary, unit: Dictionary, key: String) -> void:
	var presentation: Dictionary = Cues.presentation_for(state, unit)
	var actions: Dictionary = presentation.get("actions", {})
	if key in ["underneath_bomber", "underneath_seller"]:
		_check(actions.get("move", {}).get("handler") == "move" \
			and actions.get("move", {}).get("clip") == "move",
			unit.id + " maps movement to move")
		_check(presentation.get("hit") == "hit" and presentation.get("defeat") == "defeat" \
			and not presentation.has("events"), unit.id + " maps hit and defeat without added events")
		if key == "underneath_bomber":
			var strike: Dictionary = actions.get("tragedy_bomber_strike", {})
			_check(actions.size() == 2 and strike.get("handler") == "attack" \
				and strike.get("clip") == "close_strike" and strike.get("impact_frame") == 9,
				"Bomber maps the existing strike to close_strike at visual contact F9")
		else:
			_check(actions.size() == 1, "Seller has movement presentation only, with no attack")
		return
	_check(actions.get("move", {}).get("handler") == "move" \
		and actions.get("move", {}).get("clip") == "advance",
		unit.id + " maps movement to advance")
	_check(presentation.get("hit") == "hit" and presentation.get("defeat") == "defeat",
		unit.id + " maps hit and defeat")
	if key == "noble_spear_guard":
		var ability := "tragedy_guard_strike" if unit.id == "guard" else "grunt_strike"
		var strike: Dictionary = actions.get(ability, {})
		_check(strike.get("handler") == "attack" and strike.get("clip") == "close_strike" \
			and strike.get("impact_frame") == 10, unit.id + " maps the spear strike to contact F10")
	elif key == "underneath_bailiff":
		var strike: Dictionary = actions.get("grunt_strike", {})
		_check(actions.size() == 2 and strike.get("handler") == "attack" \
			and strike.get("clip") == "close_strike",
			"Bailiff maps the existing strike to close_strike")
	elif key == "noble_bow_guard":
		var shot: Dictionary = actions.get("archer_shot", {})
		_check(shot.get("handler") == "attack" and shot.get("clip") == "draw_and_release",
			unit.id + " maps the shot to draw and release")
	else:
		_check(actions.size() == 1, "Unarmed Noble has only the movement presentation")


func _same_mechanics(defs: Dictionary, actual_id: String, stock_id: String) -> void:
	var actual: Dictionary = Catalog.profile(defs, actual_id).duplicate(true)
	var stock: Dictionary = Catalog.profile(defs, stock_id)
	# Only the road-local Captain's equivalent Grunt reference differs.
	if actual_id == "underneath_road_captain" and stock_id == "captain":
		for trait_spec in actual.get("traits", []):
			if trait_spec.get("kind") == "adjacent_damage_bonus" \
					and trait_spec.get("benefits") == "underneath_road_grunt":
				trait_spec.benefits = "grunt"
	# Presentation metadata can differ; all resolved gameplay profile fields must match.
	for field in ["art_key", "art_variant", "cast_key", "cast_art_key", "cast_variant", "cast_team", "cast_presentation"]:
		actual.erase(field)
		stock.erase(field)
	_check(actual == stock, "%s retains the %s gameplay profile" % [actual_id, stock_id])


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
