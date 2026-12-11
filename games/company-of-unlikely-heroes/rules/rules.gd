extends RefCounted

const Alchemy = preload("res://rules/alchemy.gd")
const Catalog = preload("res://content/catalog.gd")
const Actions = preload("res://rules/actions.gd")
const Behaviors = preload("res://rules/behaviors.gd")
const Board = preload("res://rules/board.gd")
const Combat = preload("res://rules/combat.gd")
const FittingState = preload("res://rules/fitting_state.gd")
const Fittings = preload("res://rules/fittings.gd")
const FrontierCombat = preload("res://rules/frontier_combat.gd")
const FrontierObjectives = preload("res://rules/frontier_objectives.gd")
const Movement = preload("res://rules/movement.gd")
const RoadWrinkles = preload("res://rules/road_wrinkles.gd")
const Shield = preload("res://rules/shield.gd")
const Statuses = preload("res://rules/statuses.gd")
const Summons = preload("res://rules/summons.gd")
const Upgrades = preload("res://rules/upgrades.gd")

enum ActionResult { PERFORMED, INVALID, STALE_FORM }


func new_game(definitions_input: Variant, mission_id: String) -> Dictionary:
	var authored: Variant = definitions_input if definitions_input != null else Catalog.read_default()
	if not authored is Dictionary:
		push_error("Company: definitions must be a Dictionary.")
		return {}
	if definitions_input == null and authored.is_empty():
		return {}
	return open_mission(authored, mission_id)


## With no party IDs, open an authored encounter without party slots.
static func open_mission(definitions_input: Dictionary, mission_id: String, party_ids: Array = [],
		fallback_dose_seed := 1) -> Dictionary:
	var state := Catalog.build(definitions_input, mission_id, party_ids, fallback_dose_seed)
	if not state.is_empty():
		state["enemy_kills"] = {}
		if not party_ids.is_empty():
			state["party"] = party_ids.duplicate()
		RoadWrinkles.open(state)
	return state


func definitions(state: Dictionary) -> Dictionary:
	return state.catalog.defs


func entity_profile(state: Dictionary, id: String) -> Dictionary:
	return Board.profile(state, Board.entity(state, id))


func display_name(state: Dictionary, id: String) -> String:
	var entity := Board.entity(state, id)
	return Board.display_name(state, entity) if not entity.is_empty() else id


static func coordinate(position: Vector2i) -> String:
	return Board.coordinate(position)


func ability_definition(state: Dictionary, id: String, unit_id := "") -> Dictionary:
	return Upgrades.ability(state, Board.entity(state, unit_id) if not unit_id.is_empty() else {}, id)


## `state` is the board immediately before the selected hero acts.
func command_ability(state: Dictionary, unit_id: String, id: String) -> Dictionary:
	return Actions.command_ability(state, Board.entity(state, unit_id), id)


func fitting_source(state: Dictionary, unit_id: String) -> String:
	return FittingState.source(Board.entity(state, unit_id))


func shield_position(state: Dictionary, unit_id: String) -> Variant:
	return Shield.position(Board.entity(state, unit_id))


func nominated_target(state: Dictionary, unit_id: String) -> String:
	return Summons.nominated_target(state, Board.entity(state, unit_id)).get("id", "")


## The live grudge, not a prediction of the actor's next action.
func pursuit_target(state: Dictionary, unit_id: String) -> Dictionary:
	var actor := Board.entity(state, unit_id)
	return Behaviors.last_damager(state, actor) if Board.alive(actor) else {}


func mission_definition(state: Dictionary) -> Dictionary:
	return definitions(state).missions[state.mission_id]


## Live objective progress; elimination also exposes counts for existing UI.
func objective_progress(state: Dictionary, include_dragon_wave := true) -> Dictionary:
	if state.objective.handler != "defeat_all":
		return FrontierObjectives.progress(state, include_dragon_wave)
	var team: String = state.objective.team
	var alive := 0
	var total := 0
	for unit in state.units:
		if Board.team(state, unit) == team:
			total += 1
			if Board.alive(unit):
				alive += 1
	return {"alive": alive, "total": total}


func objective_markers(state: Dictionary, include_dragon_wave := true) -> Dictionary:
	return FrontierObjectives.markers(state, include_dragon_wave).merged(RoadWrinkles.markers(state))


func encounter_status(state: Dictionary) -> String:
	return RoadWrinkles.status_text(state)


func next_reinforcement_wave(state: Dictionary) -> Dictionary:
	return FrontierObjectives.next_reinforcement_wave(state)


func hunt_mark(state: Dictionary) -> String:
	return RoadWrinkles.hunt_mark(state).get("id", "")


func tile_definition(state: Dictionary, position: Vector2i) -> Dictionary:
	return Board.tile(state, position)


func location(state: Dictionary, id: String) -> Variant:
	var at: Variant = definitions(state).boards[state.board_id].locations.get(id)
	return Vector2i(int(at[0]), int(at[1])) if at is Array else at


func deadline(state: Dictionary) -> int:
	return int(definitions(state).encounters[state.encounter_id].get("deadline", 0))


func has_capability(state: Dictionary, unit_id: String, capability: String) -> bool:
	return Board.capable(state, Board.entity(state, unit_id), capability)


func status(state: Dictionary, unit_id: String, status_id: String) -> Dictionary:
	return Board.entity(state, unit_id).get("statuses", {}).get(status_id, {}).duplicate()


func has_status(state: Dictionary, unit_id: String, status_id: String) -> bool:
	return not status(state, unit_id, status_id).is_empty()


func alchemy_status(state: Dictionary, unit_id: String, reaction_id: String) -> Dictionary:
	return Statuses.alchemy_status(Board.entity(state, unit_id), reaction_id).duplicate()


func has_status_handler(state: Dictionary, unit_id: String, handler: String) -> bool:
	if handler == "skip_action":
		return Statuses.has_skip(state, Board.entity(state, unit_id))
	return not Statuses.ids_with_handler(state, Board.entity(state, unit_id), handler).is_empty()


func status_labels(state: Dictionary, unit_id: String, active_handler := "") -> PackedStringArray:
	var labels := Statuses.labels(state, Board.entity(state, unit_id), active_handler)
	if active_handler.is_empty():
		var smith := fitting_source(state, unit_id)
		if not smith.is_empty():
			labels.append("Fitted (by %s)" % display_name(state, smith))
	return labels


func knocked_down(state: Dictionary, unit_id: String) -> bool:
	return Statuses.knocked_down(state, Board.entity(state, unit_id))


func can_act(state: Dictionary, unit_id: String) -> bool:
	return state.outcome == "ongoing" and Actions.can_act(state, Board.entity(state, unit_id))


func summon_capped(state: Dictionary, unit_id: String, ability_id: String) -> bool:
	var actor := Board.entity(state, unit_id)
	var ability := Actions.owned_ability(state, actor, ability_id)
	return ability.get("handler") == "summon" and Actions.summon_capped(state, actor, ability)


func initiative(state: Dictionary) -> Array:
	return Board.turn_order(state).filter(Board.alive)


## Unoccupied corpse markers, one per cell; selection still lists every eligible corpse.
func corpse_markers(state: Dictionary) -> Dictionary:
	var corpses: Dictionary = {}
	for caster in state.units:
		if not Board.alive(caster) or not Board.capable(state, caster, "commandable"):
			continue
		for id in Board.profile(state, caster).abilities:
			var ability := ability_definition(state, id, caster.id)
			if ability.handler == "summon" and ability.targeting.kind == "entity":
				for corpse in Actions.raisable_corpses(state, caster, ability):
					if corpse.id != state.objective.get("subject") and Board.is_vacant(state, corpse.position):
						corpses[corpse.position] = corpse
	return corpses


## Pass the pre-activation board to include temporary command options such as Quick Release.
func options(state: Dictionary, unit_id: String) -> Array:
	var result: Array = []
	var profile := entity_profile(state, unit_id)
	if "commandable" not in profile.get("capabilities", []):
		return result
	var abilities: Array = profile.abilities
	if state.outcome == "ongoing" and state.objective.get("handler") == "intervention" \
			and Board.deployed_hero(state, Board.entity(state, unit_id)):
		abilities = abilities + ["intervene"]
	if state.outcome == "ongoing" and Fittings.QUICK_RELEASE not in abilities \
			and not Actions.owned_ability(state, Board.entity(state, unit_id), Fittings.QUICK_RELEASE).is_empty():
		abilities = abilities + [Fittings.QUICK_RELEASE]
	for id in abilities:
		var ability := ability_definition(state, id, unit_id)
		result.append({"id": id, "label": ability.label, "kind": "action", "help": ability.help,
			"target_kind": ability.targeting.kind})
	for id in profile.habits:
		result.append({"id": id, "label": definitions(state).orders[id].label, "kind": "order"})
	return result


func set_order(state: Dictionary, unit_id: String, order_id: String) -> Dictionary:
	var result := state.duplicate(true)
	var profile := entity_profile(state, unit_id)
	if state.outcome == "ongoing" and "commandable" in profile.get("capabilities", []) and profile.habits.has(order_id):
		result.orders[unit_id] = order_id
	return result


## Like command_ability, query the Direct form on the actor's before-action board.
func targets(state: Dictionary, unit_id: String, ability_id: String) -> Array:
	return Actions.targets(state, Board.entity(state, unit_id), ability_id, true) if state.outcome == "ongoing" else []


## `state` is the board at the start of the caster's turn, as for target selection.
func dose_forecast(state: Dictionary, unit_id: String, ability_id: String) -> Dictionary:
	var actor := Board.entity(state, unit_id)
	if state.outcome != "ongoing" or not Actions.can_act(state, actor):
		return {}
	var form := Actions.action_form(state, actor, ability_id, true)
	if form.converted:
		return form.alternate.get("reaction_forecast", {})
	return Alchemy.reaction_forecast(state, actor, form.base.get("handler", ""))


## Simulate one action as authored by default, including automatic selection.
## Opt into Direct targeting explicitly; this does not stage an override or resolve earlier turns.
func preview(state: Dictionary, unit_id: String, ability_id: String, target_id := "", direct := false) -> Dictionary:
	var result := state.duplicate(true)
	var events: Array = []
	var valid: bool = state.get("outcome") == "ongoing" and _execute_action(result, Board.entity(result, unit_id),
		{"ability_id": ability_id, "target_id": target_id, "direct": direct}, events) == ActionResult.PERFORMED
	return _plan("action", state, result, events, valid)


func _plan(kind: String, state: Dictionary, result: Dictionary, events: Array, valid: bool) -> Dictionary:
	return {"kind": kind, "valid": valid, "events": events, "result": result, "source": state.duplicate(true)}


func apply_plan(state: Dictionary, plan: Dictionary) -> Dictionary:
	var result: Variant = plan.get("result")
	if plan.get("valid", false) and plan.get("source") == state and result is Dictionary \
			and result.get("catalog") == state.get("catalog") and result.get("mission_id") == state.get("mission_id"):
		return result.duplicate(true)
	return state.duplicate(true)


func choose_manual(state: Dictionary, unit_id: String, ability_id: String, target_id := "",
		target_cell: Variant = null) -> Dictionary:
	var result := state.duplicate(true)
	var actor := Board.entity(state, unit_id)
	if state.outcome != "ongoing" or not Board.alive(actor) or not Board.capable(state, actor, "commandable"):
		return result
	if not result.overrides.is_empty() and not result.overrides.has(unit_id):
		return result
	var command := {"ability_id": ability_id, "target_id": target_id}
	if target_cell != null:
		var before := state_before_action(state, unit_id)
		if not Actions.targets(before, Board.entity(before, unit_id), ability_id, true).any(
				func(choice): return choice.id == target_id and target_cell in choice.get("target_cells", [])):
			return result
		command["target_cell"] = target_cell
	if ability_id == Fittings.QUICK_RELEASE:
		# Another hero's command cannot supply the fitting, but an earlier
		# standing Try This can. The same turn board drives the picker.
		var before := state_before_action(state, unit_id)
		if Actions.selection(before, Board.entity(before, unit_id), ability_id, target_id).is_empty():
			return result
	else:
		var ability := Actions.owned_ability(state, actor, ability_id)
		if ability.is_empty():
			return result
		var aims_alternate: bool = ability.get("fitted_form") in Fittings.DIRECT_PRIMARY_FORMS \
			or (ability.has("variant_of") and ability.get("fitted_form") in Fittings.VARIANT_AIMED_FORMS)
		if ability.handler == "perform" and not aims_alternate and not ability.targeting.has("direct") \
				and not Actions.accepts_target_argument(ability, target_id):
			return result
		if aims_alternate:
			var before := state_before_action(state, unit_id)
			var form := Actions.action_form(before, Board.entity(before, unit_id), ability_id, true)
			# Bind the offered effect even before a fitting exists; Try This can change it.
			command["intended_form_id"] = form.alternate.id if form.converted else ability_id
	# Stored intent is checked on the board as this actor gets their turn.
	result.overrides[unit_id] = command
	return result


func clear_manual(state: Dictionary) -> Dictionary:
	var result := state.duplicate(true)
	if result.outcome == "ongoing":
		_reset_override(result)
	return result


func _reset_override(state: Dictionary) -> void:
	state.overrides.clear()


## The board as a commandable actor's turn starts, after earlier turns.
func state_before_action(state: Dictionary, unit_id: String) -> Dictionary:
	var result := state.duplicate(true)
	if result.outcome == "ongoing" and has_capability(state, unit_id, "commandable"):
		_resolve_turns(result, [], unit_id)
	return result


func preview_round(state: Dictionary) -> Dictionary:
	var result := state.duplicate(true)
	var events: Array = []
	if state.get("outcome") != "ongoing":
		return _plan("round", state, result, events, false)
	_resolve_turns(result, events)
	var gate_before_reactions := Board.pressure_gate_open(result)
	Alchemy.finish_round(result, events)
	FrontierObjectives.report_gate_change(result, {}, gate_before_reactions, events)
	FrontierObjectives.finish_round(result, events)
	RoadWrinkles.finish_round(result, events)
	FrontierObjectives.finish_round_late(result, events)
	if _end_condition(result).is_empty():
		FrontierCombat.ring_corpse_bell(result, events)
	var ending := _end_condition(result)
	if ending.is_empty():
		Fittings.report_pending(result, events)
		result.round += 1
		Statuses.expire_rounds(result)
		_reset_override(result)
		FrontierObjectives.prepare_next_round(result, events)
		RoadWrinkles.prepare_round(result)
	else:
		if ending.get("collapse", false):
			_collapse(result)
		result.outcome = ending.outcome
		Fittings.clear_mission(result)
		events.append(_mission_end_event(result, ending))
	return _plan("round", state, result, events, true)


func commit_round(state: Dictionary, plan: Dictionary) -> Dictionary:
	if plan.get("kind") != "round":
		return state.duplicate(true)
	var result := apply_plan(state, plan)
	if state.get("outcome") == "ongoing" and result.get("outcome") in ["victory", "defeat"] and state.has("party"):
		# Distinguish a committed adventure round from a forecast of the same board.
		if not _matches_board_outcome(result):
			return state.duplicate(true)
		result["_terminal_commit"] = true
	return result


func forfeit(state: Dictionary) -> Dictionary:
	if state.get("outcome") != "ongoing":
		return state.duplicate(true)
	var result := clear_manual(state)
	Fittings.clear_mission(result)
	result.outcome = "defeat"
	result["_terminal_commit"] = true
	result["_voluntary_defeat"] = true
	return result


func is_committed_terminal(state: Dictionary) -> bool:
	return state.get("_terminal_commit", false) == true \
		and (is_forfeit(state) or _matches_board_outcome(state))


func is_forfeit(state: Dictionary) -> bool:
	return state.get("_voluntary_defeat", false) == true and state.get("outcome") == "defeat"


func mission_result_text(state: Dictionary) -> String:
	if is_forfeit(state):
		return "The company forfeited the mission."
	var ending := _end_condition(state)
	if ending.get("outcome") != state.get("outcome"):
		return ""
	return _mission_end_event(state, ending).text


func _matches_board_outcome(state: Dictionary) -> bool:
	return state.get("outcome") in ["victory", "defeat"] \
		and _end_condition(state).get("outcome") == state.outcome


func _resolve_turns(state: Dictionary, events: Array, stop_before := "") -> void:
	RoadWrinkles.report_hunt_mark(state, events)
	FrontierCombat.lend_armor(state, events)
	for actor in Board.turn_order(state):
		Statuses.begin_turn(state, actor, events)
		if actor.id == stop_before:
			return
		Movement.sync_report(state, actor)
		if Board.alive(actor):
			_resolve_turn(state, actor, events)
			Statuses.expire(state, actor, "actor_turn_end", events)
		FrontierObjectives.after_turn(state, events)
		RoadWrinkles.report_hunt_loss(state, events)


func _resolve_turn(state: Dictionary, actor: Dictionary, events: Array) -> void:
	# Intervention affects only the target's still-pending turn in this round.
	var intervened: bool = state.objective.get("handler") == "intervention" \
		and state.objective.get("intervened_target") == actor.id \
		and state.objective.get("intervened_round", -1) == state.round
	if intervened or Statuses.has_skip(state, actor):
		if not FrontierObjectives.controls_movement(state, actor.id) or _has_objective_turn_action(state, actor):
			Statuses.consume_skips(state, actor, events)
		if actor.has("windup_cell"):
			var cell: Vector2i = actor.windup_cell
			Board.event(events, "windup_delayed", "%s's smash at %s is delayed until their next turn." % [
				Board.display_name(state, actor), Board.coordinate(cell)], {"unit_id": actor.id, "position": cell})
		return
	if _windup_turn(state, actor, events):
		return
	if FrontierObjectives.sabotage_turn(state, actor, events):
		return

	var name := Board.display_name(state, actor)
	var action := _intent(state, actor)
	if action.get("wait") == "seller_cornered" and state.objective.get("handler") == "seller_chase" \
			and actor.id == state.objective.subject:
		state.objective["cornered_round"] = state.round
		Board.event(events, "seller_cornered", "%s has no open step." % name, {"unit_id": actor.id})
	elif action.get("wait") == "shield_away":
		var fitting_note := "" if FittingState.source(actor).is_empty() else " Fitted stays."
		Board.event(events, "wait", "%s cannot guard until their shield is retrieved.%s" % [name, fitting_note],
			{"unit_id": actor.id})
	elif action.get("wait") == "shield_wall":
		var fitting_note := "" if FittingState.source(actor).is_empty() else " Fitted stays."
		Board.event(events, "wait", "%s holds: %s.%s" % [name, action.wall_reason, fitting_note],
			{"unit_id": actor.id})
	elif action.get("wait") == "already_fitted":
		Board.event(events, "wait", "%s holds: %s is already Fitted." % [name, display_name(state, action.target_id)],
			{"unit_id": actor.id, "target_id": action.target_id})
	elif not action.has("ability_id"):
		Board.authored_event(state, events, "wait", action.get("wait", "hold"), {"actor": name}, {"unit_id": actor.id})
	else:
		var result := _execute_action(state, actor, action, events)
		if result != ActionResult.PERFORMED:
			_report_invalid_action(state, actor, action, name, result, events)


func _windup_turn(state: Dictionary, actor: Dictionary, events: Array) -> bool:
	var specs := FrontierCombat.traits(state, actor, "big_windup")
	if specs.is_empty():
		return false
	if actor.has("windup_cell"):
		var cell: Vector2i = actor.windup_cell
		actor.erase("windup_cell")
		Board.event(events, "windup_strike", "%s smashes marked tile %s." % [
			Board.display_name(state, actor), Board.coordinate(cell)], {"unit_id": actor.id, "position": cell})
		for victim in Board.occupants(state, {"objects": true, "capabilities": ["damageable"]}):
			if Board.occupies_cell(victim, cell):
				Combat.attack(state, actor, victim, int(specs[0].damage),
					{"source_name": Board.display_name(state, actor) + "'s smash", "misdirect": false,
						"impact_position": cell}, events)
		return true
	var opponents := Board.occupants(state, {}).filter(func(unit: Dictionary) -> bool:
		return Board.opponents(state, actor, unit) and Board.distance(actor.position, unit.position) == 1)
	var target := Board.nearest(actor, opponents)
	if target.is_empty():
		return false
	actor["windup_cell"] = target.position
	Board.event(events, "windup_mark", "%s winds up to smash %s next round." % [
		Board.display_name(state, actor), Board.coordinate(target.position)],
		{"unit_id": actor.id, "position": target.position, "round": state.round + 1})
	return true


func _report_invalid_action(state: Dictionary, actor: Dictionary, action: Dictionary, name: String,
		result: ActionResult, events: Array) -> void:
	var data := {"unit_id": actor.id, "ability_id": action.ability_id}
	if result == ActionResult.STALE_FORM:
		data["reason"] = "direct_form_changed"
		data["intended_form_id"] = action.intended_form_id
		Board.event(events, "wait", "%s cannot use the selected form anymore. Choose the Direct Order again." % name, data)
		return
	if action.get("direct", false):
		var target_id: String = action.get("target_id", "")
		if not target_id.is_empty():
			data["target_id"] = target_id
			Board.event(events, "wait", "%s cannot carry out the Direct Order: %s is no longer a legal target." % [
				name, display_name(state, target_id)], data)
			return
		var form := Actions.command_ability(state, actor, action.ability_id)
		if form.get("targeting", {}).get("kind") in ["cell", "entity"]:
			Board.event(events, "wait", "%s cannot carry out the Direct Order without a target." % name, data)
			return
	Board.authored_event(state, events, "wait", "invalid", {"actor": name}, data)


func _has_objective_turn_action(state: Dictionary, actor: Dictionary) -> bool:
	# Probe without the skips on a private board: deciding an intent can consume RNG.
	var probe := state.duplicate(true)
	var candidate := Board.entity(probe, actor.id)
	for id in Statuses.ids_with_handler(probe, candidate, "skip_action"):
		candidate.statuses.erase(id)
	Statuses.clear_alchemy(candidate, Statuses.JELLY_KNEES)
	var intent := _intent(probe, candidate)
	if intent.has("ability_id"):
		return true
	# A player's explicit Hold is an activation, unlike an autonomous placeholder.
	return Board.capable(state, actor, "commandable") \
		and (state.overrides.has(actor.id) or state.orders.has(actor.id))


func _execute_action(state: Dictionary, actor: Dictionary, action: Dictionary, events: Array) -> ActionResult:
	var gate_was_open := Board.pressure_gate_open(state)
	var first := events.size()
	var origin: Variant = actor.get("position")
	var form: Dictionary = action["form"] if action.has("form") else Actions.action_form(
		state, actor, action.ability_id, action.get("direct", false))
	var ability: Dictionary = form.alternate if form.converted else form.base
	var actual_form_id: String = ability.id if form.converted else action.ability_id
	if action.get("direct", false) and action.get("intended_form_id", actual_form_id) != actual_form_id:
		return ActionResult.STALE_FORM
	var bonus_stat := ""
	match ability.get("handler"):
		"move":
			bonus_stat = "movement"
		"attack":
			bonus_stat = "damage"
	var fallen_bonus := FrontierCombat.ally_death_bonus(state, actor, bonus_stat) if not bonus_stat.is_empty() else 0
	var recipe: String = actor.get("bottled_reaction", {}).get("recipe", "") \
		if form.base.get("handler") == "repeat_batch" else ""
	if not Actions.execute(state, actor, action, form, events):
		return ActionResult.INVALID
	if first < events.size():
		# Effects name their own sources (e.g. a protector who absorbs the hit).
		# Preserve the actual actor and effect scope without adding a log event.
		events[first]["resolved_action"] = {"unit_id": actor.id, "ability_id": action.ability_id,
			"source_cell": origin, "actor_cell": actor.position, "event_count": events.size() - first}
		if form.converted:
			events[first].resolved_action["ability_id"] = ability.id
			events[first].resolved_action["source_ability_id"] = action.ability_id
		if not recipe.is_empty():
			events[first].resolved_action["recipe_id"] = recipe
		if fallen_bonus > 0:
			events[first].resolved_action["ally_death_bonus"] = bonus_stat
	RoadWrinkles.report_rockfall_entry(state, events)
	match state.objective.handler:
		"pressure_gate":
			FrontierObjectives.report_gate_change(state, actor, gate_was_open, events)
		"treasure_noise", "warning_bell":
			# Fitted descriptors usually omit a handler. Clear Jump replaces a swap
			# with movement alone; fitted performances remain performances.
			var noise_handler: String = ability.get("handler", form.base.handler)
			if form.converted and ability.id == "clear_jump":
				noise_handler = "move"
			if actual_form_id != "knight_aura":
				FrontierObjectives.add_noise(state, actor, noise_handler, events)
	return ActionResult.PERFORMED


func _intent(state: Dictionary, actor: Dictionary) -> Dictionary:
	var profile := Board.profile(state, actor)
	if "commandable" in profile.get("capabilities", []) and state.overrides.has(actor.id):
		return state.overrides[actor.id].merged({"direct": true}, true)
	var order: String = state.orders.get(actor.id, "")
	var behavior: String = profile.get("habits", {}).get(order, profile.get("behavior", ""))
	return Behaviors.decide(state, actor, behavior)


func _objective_met(state: Dictionary) -> bool:
	var objective: Dictionary = state.objective
	match objective.handler:
		"escort":
			var subject := Board.entity(state, objective.subject)
			return Board.alive(subject) and subject.position == objective.destination
		"leave_zone":
			var subject := Board.entity(state, objective.subject)
			return Board.alive(subject) and not Board.in_zone(state, objective.zone, subject.position)
		"defeat_all":
			return objective_progress(state).alive == 0
	return FrontierObjectives.met(state)


func _party_survives(state: Dictionary) -> bool:
	for actor in state.units:
		if Board.alive(actor) and Board.deployed_hero(state, actor):
			return true
	return false


## Resolve precedence from the final board without mutating it.
func _end_condition(state: Dictionary) -> Dictionary:
	var mission := mission_definition(state)
	for failure in mission.failures:
		if failure.handler == "party_wiped" and not _party_survives(state):
			return {"outcome": "defeat", "event": failure.event}
	var objective_failure := FrontierObjectives.failure(state)
	if not objective_failure.is_empty():
		if state.objective.handler == "wagon":
			for failure in mission.failures:
				if failure.handler == "subject_dead":
					return {"outcome": "defeat", "event": failure.event}
		return {"outcome": "defeat", "event": objective_failure}
	if _objective_met(state):
		return {"outcome": "victory", "event": mission.objective.victory_event}
	for failure in mission.failures:
		match failure.handler:
			"subject_dead":
				if not Board.alive(Board.entity(state, state.objective.subject)):
					return {"outcome": "defeat", "event": failure.event}
			"deadline":
				var due := deadline(state)
				if due > 0 and state.round >= due:
					return {"outcome": "defeat", "event": failure.event, "collapse": true}
	return {}


func _collapse(state: Dictionary) -> void:
	var tiles: Dictionary = definitions(state).tiles
	for tile in state.terrain:
		tile.type = tiles[tile.type].get("collapse_to", tile.type)
	state.default_tile = tiles[state.default_tile].get("collapse_to", state.default_tile)


func _mission_end_event(state: Dictionary, ending: Dictionary) -> Dictionary:
	var substitutions: Dictionary = {}
	var event := {"type": ending.outcome}
	if state.objective.handler in ["escort", "wagon"]:
		var subject := Board.entity(state, state.objective.subject)
		var name := Board.display_name(state, subject)
		var destination: Vector2i = state.objective.destination
		substitutions = {"subject": name.to_lower(), "subject_label": name,
			"destination": destination, "position": subject.get("position", destination),
			"hp": subject.get("hp", 0), "max_hp": subject.get("max_hp", 0)}
		event["target_id"] = state.objective.subject
		event["position"] = destination
	elif state.objective.handler == "leave_zone":
		var subject := Board.entity(state, state.objective.subject)
		var name := Board.display_name(state, subject)
		substitutions = {"subject": name.to_lower(), "subject_label": name, "zone": state.objective.zone,
			"position": subject.position, "hp": subject.hp, "max_hp": subject.max_hp}
		event.merge({"target_id": subject.id, "position": subject.position, "zone": state.objective.zone})
	event["text"] = Board.format_text(ending.event, substitutions)
	return event
