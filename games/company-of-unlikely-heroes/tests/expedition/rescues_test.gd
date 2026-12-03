extends SceneTree

# Run with: godot --headless --path games/company-of-unlikely-heroes --script res://tests/expedition/rescues_test.gd
# Each round has optional "orders": [{unit, order}] and
# "action": {unit, ability, target}. Empty rounds use standing orders.
# Clear the east-bank guard, then pull across the still-blocked bridge.
const PULL_RESCUE: Array = [
	{"action": {"unit": "wizard", "ability": "wizard_blast", "target": "harpooner"}},
	{"action": {"unit": "wizard", "ability": "wizard_blast", "target": "harpooner"}},
	{"action": {"unit": "wizard", "ability": "wizard_pull", "target": "civilian"}},
	{},
	{"action": {"unit": "wizard", "ability": "move", "target": "6,2"}},
	{"action": {"unit": "wizard", "ability": "move", "target": "6,1"}},
	{}
]
# Clear the same guard, then break the crate and lead the Ferryman across.
const NO_PULL_RESCUE: Array = [
	{"action": {"unit": "wizard", "ability": "wizard_blast", "target": "harpooner"}},
	{"action": {"unit": "wizard", "ability": "wizard_blast", "target": "harpooner"}},
	{"action": {"unit": "wizard", "ability": "wizard_blast", "target": "crate"}},
	{"action": {"unit": "wizard", "ability": "wizard_blast", "target": "crate"}},
	{"action": {"unit": "wizard", "ability": "move", "target": "5,2"}},
	{"action": {"unit": "wizard", "ability": "move", "target": "5,1"}},
	{"action": {"unit": "wizard", "ability": "move", "target": "6,1"}},
	{}, {}
]
# Pulling under fire leaves the Ferryman exposed after the Wizard falls.
const LOSS: Array = [
	{"action": {"unit": "wizard", "ability": "wizard_pull", "target": "civilian"}},
	{}, {}, {}, {}, {}
]

var failures: Array[String] = []
var rules: RefCounted


func _initialize() -> void:
	if not ResourceLoader.exists("res://rules/rules.gd"):
		_fail("Awaiting rules.gd and its actual new_game map; rescue routes cannot yet be pinned")
	else:
		var script = load("res://rules/rules.gd")
		if script == null or not script.can_instantiate():
			_fail("rules.gd cannot be instantiated")
		else:
			rules = script.new()
			_run()
	if failures.is_empty():
		print("PASS: reproducible hybrid rescues and loss")
	else:
		for failure in failures:
			push_error("FAIL: " + failure)
	quit(0 if failures.is_empty() else 1)


func _fail(message: String) -> void:
	failures.append(message)


func _run() -> void:
	for method in ["new_game", "options", "targets", "set_order", "choose_manual", "preview", "preview_round", "commit_round"]:
		if not rules.has_method(method):
			_fail("Missing gameplay API method: " + method)
	for method in rules.get_method_list():
		if method.name == "new_game" and method.args.size() != 2:
			_fail("new_game must accept definitions and mission_id, without a mode")
	if not failures.is_empty():
		return
	# Pin the tempo as well as the wizard's position for the timed route fixtures.
	var defs: Dictionary = preload("res://content/catalog.gd").read_default()
	defs.encounters.company_crossing.party_slots[2] = [4, 2]
	defs.encounters.company_crossing.reinforcements.interval = 4
	defs.encounters.company_crossing.reinforcements.erase("start_round")
	var party := ["knight", "healer", "wizard"]
	var initial = rules.call("open_mission", defs, "company_rescue", party)
	if not initial is Dictionary:
		_fail("new_game must return a state Dictionary")
		return
	if initial.get("outcome", "") != "ongoing":
		_fail("A new hybrid game must start ongoing")
		return
	_check_wizard_orders(initial)
	_play("pull rescue", initial, PULL_RESCUE, "victory", true)
	_play("no-pull rescue", initial, NO_PULL_RESCUE, "victory", false)
	_play("loss", initial, LOSS, "defeat", false)
	_check_new_rescue_contract()
	_check_ferryman_healing()
	_check_bridge_cover()
	var restart = rules.call("open_mission", defs, "company_rescue", party)
	if _mutable_facts(restart) != _mutable_facts(initial):
		_fail("Restart must reproduce the clean initial state, including orders and overrides")


func _check_new_rescue_contract() -> void:
	var defs: Dictionary = preload("res://content/catalog.gd").read_default()
	var opening: Dictionary = rules.call("open_mission", defs, "company_rescue", ["knight", "healer", "wizard"])
	var corners := [Vector2i(0, 0), Vector2i(0, opening.height - 1)]
	for corner: Vector2i in corners:
		var found := false
		for unit: Dictionary in opening.units:
			if unit.get("character_id") == "harpooner" and unit.get("hp", 0) > 0 and unit.position == corner:
				found = true
		if not found or not rules.call("tile_definition", opening, corner).get("passable", false):
			_fail("A living Harpooner must start on the legal hero-side corner %s" % corner)

	# Hold everyone in place so neither combat nor the rescue masks the deadline.
	for character in ["knight", "healer", "wizard", "ferryman", "harpooner"]:
		defs.characters[character].behavior = "hold"
	var quiet: Dictionary = rules.call("open_mission", defs, "company_rescue", ["knight", "healer", "wizard"])
	quiet.orders.clear()
	quiet.round = 10
	var after: Dictionary = _commit_checked(quiet, "deadline")
	if not after.is_empty() and after.outcome != "ongoing":
		_fail("A living company and Ferryman must not lose when the old round-10 deadline passes")

	# Check the authored cadence independently of the timed route fixtures.
	# Clear each wave before the next round so both entries stay available.
	var wave: Dictionary = rules.call("open_mission", defs, "company_rescue", ["knight", "healer", "wizard"])
	wave.orders.clear()
	var schedule: Dictionary = defs.encounters.company_crossing.reinforcements
	var interval := int(schedule.interval)
	var start := int(schedule.get("start_round", interval))
	var waves_seen := 0
	while wave.round < start + interval:
		for unit: Dictionary in wave.units:
			if unit.get("character_id") == "harpooner":
				unit.hp = 0
		wave = _commit_checked(wave, "reinforcements")
		if wave.is_empty() or wave.outcome != "ongoing":
			_fail("Reinforcement cadence fixture must remain ongoing")
			break
		var arrivals: Array[Vector2i] = []
		for unit: Dictionary in wave.units:
			if unit.get("character_id") == "harpooner" and unit.get("hp", 0) > 0:
				arrivals.append(unit.position)
		var scheduled: bool = wave.round >= start and (wave.round - start) % interval == 0
		if scheduled:
			waves_seen += 1
			if arrivals.size() != 2 or not arrivals.has(corners[0]) or not arrivals.has(corners[1]):
				_fail("Scheduled round %d must admit one Harpooner at each clear corner, got %s" % [wave.round, arrivals])
		elif not arrivals.is_empty():
			_fail("No Harpooners may arrive before or between scheduled waves, round %d: %s" % [wave.round, arrivals])
	if waves_seen != 2:
		_fail("Expected two authored reinforcement waves, got %d" % waves_seen)

	# Restore the real civilian behavior and arrange a clear crossing with the
	# living heroes behind him and an enemy on the far side.
	defs = preload("res://content/catalog.gd").read_default()
	for character in ["knight", "healer", "wizard", "harpooner"]:
		defs.characters[character].behavior = "hold"
	var cover: Dictionary = rules.call("open_mission", defs, "company_rescue", ["knight", "healer", "wizard"])
	cover.orders.clear()
	for unit: Dictionary in cover.units:
		if unit.get("character_id") == "harpooner" and unit.id != "harpooner":
			unit.hp = 0
	_unit(cover, "knight").position = Vector2i(1, 2)
	_unit(cover, "healer").position = Vector2i(0, 2)
	_unit(cover, "wizard").position = Vector2i(0, 1)
	_unit(cover, "civilian").position = Vector2i(2, 2)
	_unit(cover, "harpooner").position = Vector2i(5, 1)
	for obstacle: Dictionary in cover.obstacles:
		obstacle.hp = 0
	var held: Dictionary = _commit_checked(cover, "civilian cover")
	if not held.is_empty() and _unit(held, "civilian").position.x > 2:
		_fail("The Ferryman must not advance past every living hero toward hostile pressure")

	# A hero already leading at the far bank leaves the actual destination open.
	_unit(cover, "knight").position = Vector2i(6, 1)
	_unit(cover, "civilian").position = Vector2i(5, 2)
	var led: Dictionary = _commit_checked(cover, "hero-led arrival")
	if not led.is_empty() and (led.outcome != "victory" or not _civilian_at_exit(led)):
		_fail("The Ferryman must still reach the ferry when a living hero leads")


func _quiet_rescue(escort: bool) -> Dictionary:
	var defs: Dictionary = preload("res://content/catalog.gd").read_default()
	for character in ["knight", "healer", "wizard", "harpooner"]:
		defs.characters[character].behavior = "hold"
	if not escort:
		defs.characters.ferryman.behavior = "hold"
	var state: Dictionary = rules.call("open_mission", defs, "company_rescue", ["knight", "healer", "wizard"])
	state.orders.clear()
	for obstacle: Dictionary in state.obstacles:
		obstacle.hp = 0
	return state


func _check_ferryman_healing() -> void:
	var state := _quiet_rescue(false)
	_unit(state, "healer").position = Vector2i(0, 2)
	_unit(state, "knight").position = Vector2i(1, 2)
	_unit(state, "wizard").position = Vector2i(0, 1)
	_unit(state, "civilian").position = Vector2i(2, 2)
	for id in ["healer", "knight", "civilian"]:
		var patient := _unit(state, id)
		patient.hp = patient.max_hp - 1

	if not _has_target(state, "healer", "healer_heal", "civilian"):
		_fail("Direct Heal must offer the wounded Ferryman within range")
	else:
		var aimed: Dictionary = rules.call("choose_manual", state, "healer", "healer_heal", "civilian")
		var direct := _commit_checked(aimed, "direct Ferryman Heal")
		if not direct.is_empty() and (_unit(direct, "civilian").hp != _unit(direct, "civilian").max_hp \
				or _unit(direct, "healer").hp != _unit(state, "healer").hp \
				or _unit(direct, "knight").hp != _unit(state, "knight").hp):
			_fail("Direct Heal must heal the chosen Ferryman, not wounded Marta or a hero")

	state.orders.healer = "order_support"
	var self_result := _commit_checked(state, "Support self priority")
	if not self_result.is_empty() and (_unit(self_result, "healer").hp != _unit(self_result, "healer").max_hp \
			or _unit(self_result, "civilian").hp != _unit(state, "civilian").hp):
		_fail("Support must heal wounded Marta before the wounded Ferryman")

	_unit(state, "healer").hp = _unit(state, "healer").max_hp
	var civilian_result := _commit_checked(state, "Support civilian priority")
	if not civilian_result.is_empty() and (_unit(civilian_result, "civilian").hp != _unit(civilian_result, "civilian").max_hp \
			or _unit(civilian_result, "knight").hp != _unit(state, "knight").hp):
		_fail("Support must heal a wounded Ferryman before a nearer wounded hero")

	_unit(state, "civilian").hp = _unit(state, "civilian").max_hp
	var hero_result := _commit_checked(state, "Support hero fallback")
	if not hero_result.is_empty() and _unit(hero_result, "knight").hp != _unit(hero_result, "knight").max_hp:
		_fail("Support must fall back to the hero when Marta and the Ferryman are healthy")


func _check_bridge_cover() -> void:
	var state := _quiet_rescue(true)
	_unit(state, "knight").position = Vector2i(4, 0) # E1, ahead but off the road
	_unit(state, "healer").position = Vector2i(0, 2)
	_unit(state, "wizard").position = Vector2i(0, 1)
	_unit(state, "civilian").position = Vector2i(2, 2)
	var onto_bridge := _commit_checked(state, "off-row cover onto D3")
	if not onto_bridge.is_empty() and _unit(onto_bridge, "civilian").position != Vector2i(3, 2):
		_fail("An off-row hero at E1 must cover the Ferryman advancing from C3 onto D3")
	_unit(state, "civilian").position = Vector2i(3, 2)
	var same_column := _commit_checked(state, "off-row cover to E3")
	if not same_column.is_empty() and _unit(same_column, "civilian").position != Vector2i(4, 2):
		_fail("The Ferryman must be able to reach E3 in the leading hero's column")
	_unit(state, "civilian").position = Vector2i(4, 2)
	var beyond := _commit_checked(state, "cover cannot be passed")
	if not beyond.is_empty() and _unit(beyond, "civilian").position.x > 4:
		_fail("The Ferryman must not pass the leading living hero's column")

	_unit(state, "civilian").position = Vector2i(2, 2)
	_unit(state, "knight").hp = 0
	var dead_cover := _commit_checked(state, "dead hero is not cover")
	if not dead_cover.is_empty() and _unit(dead_cover, "civilian").position.x > 2:
		_fail("A dead hero ahead must not provide cover")

	_unit(state, "knight").hp = _unit(state, "knight").max_hp
	_unit(state, "wizard").position = Vector2i(3, 2)
	var occupied := _commit_checked(state, "occupied bridge")
	if not occupied.is_empty() and _unit(occupied, "civilian").position == Vector2i(3, 2):
		_fail("Cover must not permit the Ferryman to share an occupied bridge tile")
	_unit(state, "wizard").position = Vector2i(0, 1)
	state.obstacles[0].position = Vector2i(3, 2)
	state.obstacles[0].hp = state.obstacles[0].max_hp
	var blocked := _commit_checked(state, "blocked bridge")
	if not blocked.is_empty() and _unit(blocked, "civilian").position == Vector2i(3, 2):
		_fail("Cover must not permit the Ferryman to enter an obstacle-occupied bridge tile")


func _commit_checked(state: Dictionary, label: String) -> Dictionary:
	var before := state.duplicate(true)
	var plan: Dictionary = rules.call("preview_round", state)
	if state != before or not plan.get("valid", false):
		_fail("%s forecast must be valid and not mutate the board" % label)
		return {}
	var result: Dictionary = rules.call("commit_round", state, plan)
	if not _matches_preview(result, plan):
		_fail("%s commit must match its forecast" % label)
	return result


func _check_wizard_orders(state: Dictionary) -> void:
	var order_ids: Array = []
	for option in rules.call("options", state, "wizard"):
		if option.get("kind") == "order":
			order_ids.append(option.get("id"))
	order_ids.sort()
	if order_ids != ["order_blast", "order_cautious"]:
		_fail("Stock wizard must offer exactly Hold and Blast standing orders, got %s" % [order_ids])
	for order_id in ["order_cautious", "order_blast"]:
		if not _has_option(state, "wizard", order_id, "order") \
				or rules.call("set_order", state, "wizard", order_id).get("orders", {}).get("wizard") != order_id:
			_fail("Stock wizard must be able to select %s" % order_id)
	var rejected: Dictionary = rules.call("set_order", state, "wizard", "order_rescue")
	if rejected.get("orders") != state.get("orders"):
		_fail("Stock wizard must reject the retired ferry standing order")


func _play(name: String, initial: Dictionary, route: Array, outcome: String, require_pull: bool) -> void:
	if route.is_empty():
		_fail("%s route not yet pinned against the actual opening map" % name)
		return
	var state := initial.duplicate(true)
	var pulled_civilian := false
	var used_pull := false
	var start_snapshot := initial.duplicate(true)
	for step in route:
		if state.get("outcome", "") != "ongoing":
			_fail("%s route continues after the encounter ends" % name)
			return
		for order in step.get("orders", []):
			var unit_id: String = order.get("unit", "")
			var order_id: String = order.get("order", "")
			if not _has_option(state, unit_id, order_id, "order"):
				_fail("%s uses an unavailable standing order" % name)
				return
			var updated = rules.call("set_order", state, unit_id, order_id)
			if not updated is Dictionary or updated.get("orders", {}).get(unit_id, "") != order_id:
				_fail("%s could not set a standing order" % name)
				return
			state = updated
		var action: Dictionary = step.get("action", {})
		if not action.is_empty():
			var unit_id: String = action.get("unit", "")
			var ability: String = action.get("ability", "")
			var target: String = action.get("target", "")
			if not _has_option(state, unit_id, ability, "action"):
				_fail("%s uses an unavailable action" % name)
				return
			if not target.is_empty() and not _has_target(state, unit_id, ability, target):
				_fail("%s uses an unavailable target" % name)
				return
			if ability == "wizard_pull":
				used_pull = true
			var selected = rules.call("choose_manual", state, unit_id, ability, target)
			if not selected is Dictionary or selected == state:
				_fail("%s manual action was not installed" % name)
				return
			state = selected
		var before := state.duplicate(true)
		var expected_pull := false
		if action.get("ability", "") == "wizard_pull":
			var target_id: String = action.get("target", "")
			var wizard_before := _unit(before, action.get("unit", ""))
			var pull = rules.call("preview", before, action.get("unit", ""), "wizard_pull", target_id)
			expected_pull = pull is Dictionary and pull.get("valid", false) \
				and target_id == before.objective.subject \
				and _unit(pull.get("result", {}), target_id).get("position") == wizard_before.get("position")
		var plan = rules.call("preview_round", state)
		if state != before:
			_fail("%s round preview mutated state" % name)
			return
		if not plan is Dictionary or not plan.get("valid", false) or not plan.get("result") is Dictionary:
			_fail("%s round preview is invalid" % name)
			return
		var committed = rules.call("commit_round", state, plan)
		if not _matches_preview(committed, plan):
			_fail("%s commit differs from its preview" % name)
			return
		if expected_pull:
			# The civilian may move again after the pull, before the round ends.
			for event in plan.get("events", []):
				if event.get("type", "") == "pull" and event.get("target_id", "") == action.get("target", "") \
						and event.get("unit_id", "") == action.get("unit", "") \
						and event.get("position") == _unit(before, action.get("unit", "")).get("position"):
					pulled_civilian = true
		if committed.get("outcome", "") != "ongoing":
			var event_found := false
			for event in plan.get("events", []):
				if event.get("type", "") == committed.get("outcome", ""):
					event_found = true
			if not event_found:
				_fail("%s terminal outcome missing from preview events" % name)
		state = committed
	if initial != start_snapshot:
		_fail("%s mutated the shared initial state" % name)
	if state.get("outcome", "") != outcome:
		_fail("%s did not produce real %s" % [name, outcome])
	if state.get("round", -1) != route.size():
		_fail("%s did not end on its expected round" % name)
	if outcome == "victory" and not _civilian_at_exit(state):
		_fail("%s victory did not transport a civilian to the exit" % name)
	if name == "loss" and _unit(state, state.objective.subject).get("hp", 0) > 0:
		_fail("Loss route must show the Ferryman falling, not a deadline")
	if require_pull and not pulled_civilian:
		_fail("%s did not successfully pull a civilian to the wizard's former cell" % name)
	if name == "no-pull rescue" and used_pull:
		_fail("No-pull rescue must not use wizard pull")


func _has_option(state: Dictionary, unit_id: String, id: String, kind: String) -> bool:
	var options = rules.call("options", state, unit_id)
	if options is Array:
		for option in options:
			if option is Dictionary and option.get("id", "") == id and option.get("kind", "") == kind and not str(option.get("label", "")).is_empty():
				return true
	return false


func _has_target(state: Dictionary, unit_id: String, ability: String, id: String) -> bool:
	var targets = rules.call("targets", state, unit_id, ability)
	if targets is Array:
		for target in targets:
			if target is Dictionary and target.get("id", "") == id and not str(target.get("label", "")).is_empty():
				return true
	return false


func _unit(state: Dictionary, id: String) -> Dictionary:
	for unit in state.get("units", []):
		if unit.get("id", "") == id:
			return unit
	return {}


func _civilian_at_exit(state: Dictionary) -> bool:
	return _unit(state, state.objective.subject).get("position") == state.objective.destination


func _mutable_facts(state: Dictionary) -> Dictionary:
	var facts := {}
	for key in ["width", "height", "units", "terrain", "obstacles", "objective",
			"round", "mode", "orders", "overrides", "outcome"]:
		facts[key] = state.get(key)
	return facts


func _matches_preview(committed: Dictionary, plan: Dictionary) -> bool:
	var gameplay := committed.duplicate(true)
	gameplay.erase("_terminal_commit")
	return gameplay == plan.get("result")
