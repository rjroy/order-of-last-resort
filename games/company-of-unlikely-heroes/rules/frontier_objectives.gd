extends RefCounted

const Board = preload("res://rules/board.gd")
const Actions = preload("res://rules/actions.gd")
const Catalog = preload("res://content/catalog.gd")
const FittingState = preload("res://rules/fitting_state.gd")
const Movement = preload("res://rules/movement.gd")
const RitualCapacity = preload("res://rules/ritual_capacity.gd")
const Statuses = preload("res://rules/statuses.gd")
const Summons = preload("res://rules/summons.gd")
const FLEE_STEPS := [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]


static func controls_movement(state: Dictionary, id: String) -> bool:
	match state.objective.handler:
		"herd_sheep":
			return id in state.objective.subjects
		"wagon", "dragon_escort", "protect_shelter":
			return id == state.objective.subject
	return false


static func after_turn(state: Dictionary, events: Array) -> void:
	var objective: Dictionary = state.objective
	if objective.handler == "report_race" and not objective.report_carrier.is_empty():
		Movement.sync_report(state, Board.entity(state, objective.report_carrier))


static func _call_report_guards(state: Dictionary, events: Array) -> void:
	var objective: Dictionary = state.objective
	if objective.guards_called or not events.any(func(event: Dictionary) -> bool:
			return event.get("type") == "damage" and event.get("target_id") == objective.subject \
				and int(event.get("hp_lost", 0)) > 0):
		return
	objective.guards_called = true
	Board.event(events, "guard_call", "The Bailiff's injury calls the guards.", {"unit_id": objective.subject})
	var profile := Catalog.profile(state.catalog.defs, objective.guard_character)
	for index in range(objective.guard_entries.size()):
		var cell: Vector2i = objective.guard_entries[index]
		if not Board.is_vacant(state, cell):
			Board.event(events, "reserve_blocked", "Guard entry at %s is blocked; that guard is skipped." % Board.coordinate(cell),
				{"position": cell})
			continue
		var id := "report_guard_%d" % (index + 1)
		while not Board.entity(state, id).is_empty():
			id += "_reserve"
		var hp := int(profile.max_hp)
		state.units.append({"id": id, "character_id": objective.guard_character, "position": cell,
			"statuses": {}, "hp": hp, "max_hp": hp})
		if profile.has("default_order"):
			state.orders[id] = profile.default_order
		Board.event(events, "reserve_arrival", "A guard enters at %s and acts next round." % Board.coordinate(cell),
			{"unit_id": id, "position": cell, "round": state.round + 1})


## Objective effects run once after the initiative pass and before outcomes.
static func finish_round(state: Dictionary, events: Array) -> void:
	match state.objective.handler:
		"report_race":
			after_turn(state, events)
			_call_report_guards(state, events)
		"herd_sheep":
			_flee_sheep(state, events)
		"collapsing_bridge":
			_collapse_due_spans(state, events)
		"ritual":
			_hold_circles(state, events)
		"wagon":
			_advance_wagon(state, events)
		"dragon_escort":
			_advance_dragon(state, events)
		"treasure_noise", "warning_bell":
			if not state.objective.get("hero_noise_this_round", false):
				var before: int = state.objective.noise
				state.objective.noise = maxi(0, before - 1)
				if before != state.objective.noise:
					Board.event(events, "objective_noise", "A quiet hero round lowers %s to %d / %d." % [
						"rumble" if state.objective.handler == "warning_bell" else "noise",
						state.objective.noise, state.objective.threshold],
						{"amount": -1, "noise": state.objective.noise, "threshold": state.objective.threshold})
			state.objective.erase("hero_noise_this_round")
			if state.objective.handler == "warning_bell" and _hero_at(state, state.objective.treasure) \
					and state.objective.noise > state.objective.threshold:
				Board.event(events, "wait", "The bell cannot sound yet: rumble remains above the limit.",
					{"position": state.objective.treasure})


## Stair control is checked after all other round-end effects.
static func finish_round_late(state: Dictionary, events: Array) -> void:
	var objective: Dictionary = state.objective
	if objective.handler == "stair_pursuit":
		_finish_stair_pursuit(state, events)
		return
	if objective.handler != "stair_control":
		return
	var held := _hero_at(state, objective.control)
	var clear := _stair_passage_clear(state)
	objective.held_turns = objective.held_turns + 1 if held and clear else 0
	Board.event(events, "stair_progress", "Control %s; passage %s. Consecutive clear ends: %d / %d." % [
		"held" if held else "empty", "clear" if clear else "contested",
		objective.held_turns, objective.required_turns],
		{"held_turns": objective.held_turns, "control_held": held, "passage_clear": clear})


static func _finish_stair_pursuit(state: Dictionary, events: Array) -> void:
	var objective: Dictionary = state.objective
	for id in objective.subjects:
		var guard := Board.entity(state, id)
		if Board.alive(guard) and guard.position == objective.exit:
			objective.escaped.append(id)
			state.units.erase(guard)
			Board.event(events, "guard_escape", "%s escapes at %s." % [
				Board.display_name(state, guard), Board.coordinate(objective.exit)],
				{"unit_id": id, "position": objective.exit})
	for cell: Vector2i in objective.stairs:
		if not Board.passable(state, cell):
			continue
		if not Board.is_vacant(state, cell):
			break
		var trailing := false
		for id in objective.subjects:
			var guard := Board.entity(state, id)
			if Board.alive(guard) and guard.position.x <= cell.x:
				trailing = true
				break
		if trailing:
			break
		Board.set_tile(state, cell, "collapsed")
		Board.event(events, "collapse", "The vacated stair at %s collapses." % Board.coordinate(cell),
			{"position": cell})
		break


static func _stair_passage_clear(state: Dictionary) -> bool:
	for enemy in Board.occupants(state, {"teams": ["enemies"]}):
		for cell in state.objective.passage:
			if Board.occupies_cell(enemy, cell):
				return false
	return true


## Only an ongoing battle prepares the upcoming round.
static func prepare_next_round(state: Dictionary, events: Array) -> void:
	_admit_encounter_reinforcements(state, events)
	if state.objective.handler == "survive":
		_admit_reserves(state, events)
	elif state.objective.handler == "sabotaged_bridge":
		_admit_saboteur(state, events)


## Each scheduled wave gets one attempt per entry. Blocked entries do not queue.
static func _admit_encounter_reinforcements(state: Dictionary, events: Array) -> void:
	var encounter: Dictionary = state.catalog.defs.encounters[state.encounter_id]
	var waves: Dictionary = encounter.get("reinforcements", {})
	if waves.is_empty() or _next_wave_round(waves, state.round - 1) != state.round \
			or state.get("reinforcement_round", 0) == state.round:
		return
	state["reinforcement_round"] = state.round
	var entries := _wave_entries(waves, state.round)
	for template_id in waves.placements:
		var placement := _wave_placement(encounter, template_id)
		var position := _entry_cell(placement, entries)
		if not Board.is_vacant(state, position):
			if waves.get("show_schedule", false):
				Board.event(events, "reserve_blocked", "Enemy entry at %s is blocked for round %d; that arrival is skipped." % [
					Board.coordinate(position), state.round], {"position": position, "round": state.round})
			continue
		var id := "%s_wave_%d" % [template_id, state.round]
		var suffix := 0
		while not Board.entity(state, id).is_empty() or state.objective.get("reserves", []).any(
				func(unit: Dictionary) -> bool: return unit.id == id):
			suffix += 1
			id = "%s_wave_%d_%d" % [template_id, state.round, suffix]
		var profile: Dictionary = state.catalog.defs.characters[placement.character]
		var effective: Dictionary = state.catalog.defs.classes[profile.class].merged(profile, true)
		var maximum := int(effective.max_hp)
		var unit := {"id": id, "character_id": placement.character, "position": position,
			"statuses": {}, "hp": maximum, "max_hp": maximum}
		state.units.append(unit)
		if effective.has("default_order"):
			state.orders[id] = effective.default_order
		Board.event(events, "reserve_arrival", "%s enters at %s for round %d." % [
			Board.display_name(state, unit), Board.coordinate(position), state.round],
			{"unit_id": id, "position": position, "round": state.round})


static func _wave_entries(waves: Dictionary, round_number: int) -> Dictionary:
	if not waves.has("entry_cycle"):
		return waves.get("entries", {})
	var start := int(waves.get("start_round", waves.interval))
	var index := int((round_number - start) / int(waves.interval))
	return waves.entry_cycle[index % waves.entry_cycle.size()]


static func _wave_placement(encounter: Dictionary, id: String) -> Dictionary:
	for candidate in encounter.placements:
		if candidate.id == id:
			return candidate
	return {}


static func _entry_cell(placement: Dictionary, entries: Dictionary) -> Vector2i:
	var raw: Array = entries.get(placement.id, placement.at)
	return Vector2i(int(raw[0]), int(raw[1]))


## Outcome queries are read-only so a commit can recheck the forecast result.
static func met(state: Dictionary) -> bool:
	var objective: Dictionary = state.objective
	match objective.handler:
		"stair_pursuit":
			var stopped := false
			for id in objective.subjects:
				if id in objective.escaped:
					continue
				if Board.alive(Board.entity(state, id)):
					return false
				stopped = true
			return stopped
		"stair_control":
			return objective.held_turns >= objective.required_turns
		"report_race":
			var carrier := Board.entity(state, objective.report_carrier)
			return Board.alive(carrier) and Board.deployed_hero(state, carrier) \
				and carrier.position == objective.exit
		"seller_chase":
			return objective.get("cornered_round", 0) == state.round \
				and Board.alive(Board.entity(state, objective.subject))
		"intervention":
			return objective.intervened or Board.entity(state, objective.protected).get("position") == objective.exit
		"pressure_gate", "collapsing_bridge", "sabotaged_bridge":
			return _hero_at(state, objective.exit)
		"survive":
			return state.round >= objective.turns
		"protect_shelter":
			return state.round >= objective.turns
		"herd_sheep":
			return _penned_count(state) == objective.subjects.size()
		"treasure_noise":
			return _hero_at(state, objective.treasure)
		"warning_bell":
			return _hero_at(state, objective.treasure) and objective.noise <= objective.threshold
		"ritual":
			return objective.held_turns >= objective.required_turns
		"wagon":
			var wagon := Board.entity(state, objective.subject)
			return Board.alive(wagon) and wagon.position == objective.destination
		"dragon_escort":
			var dragon := Board.entity(state, objective.subject)
			return Board.alive(dragon) and dragon.position == objective.destination
	return false


static func failure(state: Dictionary) -> String:
	var objective: Dictionary = state.objective
	match objective.handler:
		"stair_pursuit":
			if objective.escaped.size() == objective.subjects.size():
				return "Every guard escaped."
		"report_race":
			var bailiff := Board.entity(state, objective.subject)
			if objective.report_carrier == objective.subject and Board.alive(bailiff) and bailiff.position == objective.exit:
				return "The Bailiff escapes with the report."
		"seller_chase":
			var seller := Board.entity(state, objective.subject)
			if not Board.alive(seller):
				return "The Seller has fallen."
			if seller.position in objective.exits:
				return "The Seller escapes."
		"intervention":
			var people: Array = [objective.subject, objective.protected, objective.guard] + state.get("party", [])
			if not state.has("party"):
				for unit in state.units:
					if Board.deployed_hero(state, unit):
						people.append(unit.id)
			for id in people:
				var person := Board.entity(state, id)
				if not Board.alive(person):
					return "%s has fallen." % (Board.display_name(state, person) if not person.is_empty() else id)
		"herd_sheep":
			for id in objective.subjects:
				var sheep := Board.entity(state, id)
				if not Board.alive(sheep):
					var name: String = Board.display_name(state, sheep) if not sheep.is_empty() else id
					return "%s was lost; the flock cannot be brought home." % name
		"treasure_noise":
			if objective.noise > objective.threshold:
				return "The giant wakes: noise reached %d, above the limit of %d." % [
					objective.noise, objective.threshold]
		"ritual":
			# Future recurring arrivals may restore capacity, even if an entry is blocked now.
			var encounter: Dictionary = state.catalog.defs.encounters[state.encounter_id]
			var waves: Dictionary = encounter.get("reinforcements", {})
			if (waves.is_empty() or _next_wave_round(waves, state.round) == 0) \
					and not RitualCapacity.has_enough_occupants(state, objective.circles.size()):
				return "The ritual fails: there are not enough characters left to occupy every circle."
		"sabotaged_bridge":
			if not _crossing_possible(state):
				return "The crossing is severed, and no living hero can reach the far bank."
		"wagon":
			if not Board.alive(Board.entity(state, objective.subject)):
				return "The supply wagon was destroyed."
		"dragon_escort":
			if not Board.alive(Board.entity(state, objective.subject)):
				return "The dragon fell before reaching the roost."
		"protect_shelter":
			if not Board.alive(Board.entity(state, objective.subject)):
				return "The cave door was destroyed."
	return ""


static func report_gate_change(state: Dictionary, actor: Dictionary, was_open: bool, events: Array) -> void:
	var opened := Board.pressure_gate_open(state)
	if opened == was_open:
		return
	var gate: Vector2i = state.objective.gate
	Board.event(events, "pressure_gate", "The gate at %s %s." % [
		Board.coordinate(gate), "opens: the plate is occupied" if opened else "closes: the plate is empty"],
		{"unit_id": actor.get("id", ""), "position": gate, "open": opened})


static func add_noise(state: Dictionary, actor: Dictionary, handler: String, events: Array) -> void:
	if handler in ["hold", "move", "quick_release"]:
		return
	var hero := Board.deployed_hero(state, actor)
	if state.objective.handler == "warning_bell" and not hero:
		return
	if not hero and Board.team(state, actor) != "enemies":
		return
	var amount := (3 if handler == "perform" else 2) if hero else 1
	var objective: Dictionary = state.objective
	if hero:
		objective["hero_noise_this_round"] = true
	objective.noise += amount
	Board.event(events, "objective_noise", "%s makes %d %s (%d / %d)." % [
		Board.display_name(state, actor), amount, "rumble" if objective.handler == "warning_bell" else "noise",
		objective.noise, objective.threshold],
		{"unit_id": actor.id, "amount": amount, "noise": objective.noise, "threshold": objective.threshold})


static func progress(state: Dictionary, include_dragon_wave := true) -> Dictionary:
	var objective: Dictionary = state.objective
	match objective.handler:
		"stair_pursuit":
			var active := 0
			for id in objective.subjects:
				if id not in objective.escaped and Board.alive(Board.entity(state, id)):
					active += 1
			var stopped: int = objective.subjects.size() - objective.escaped.size() - active
			return {"text": "%d stopped · %d left · %s" % [stopped, active, Board.coordinate(objective.exit)]}
		"stair_control":
			return {"text": "%d/%d · Control %s · %s" % [
				objective.held_turns, objective.required_turns,
				"held" if _hero_at(state, objective.control) else "empty",
				"clear" if _stair_passage_clear(state) else "blocked"]}
		"report_race":
			var report := "Loose at %s" % Board.coordinate(objective.report_position)
			if not objective.report_carrier.is_empty():
				var carrier := Board.entity(state, objective.report_carrier)
				report = "%s has it" % Board.display_name(state, carrier)
			return {"text": "%s · Exit %s" % [report, Board.coordinate(objective.exit)]}
		"seller_chase":
			var seller := Board.entity(state, objective.subject)
			var exits: PackedStringArray = []
			for cell in objective.exits:
				exits.append(Board.coordinate(cell))
			return {"text": "Seller %s · Exits %s" % [Board.coordinate(seller.position), "/".join(exits)]}
		"intervention":
			var bomber := Board.entity(state, objective.subject)
			var noble := Board.entity(state, objective.protected)
			var guard := Board.entity(state, objective.guard)
			return {"text": "Exit %s: Bomber %d Noble %d Guard %d" % [
				Board.coordinate(objective.exit), bomber.get("hp", 0), noble.get("hp", 0), guard.get("hp", 0)]}
		"pressure_gate":
			return {"text": "%s · Get a hero to %s" % [_gate_label(state), Board.coordinate(objective.exit)]}
		"survive":
			var completed: int = state.round if state.outcome == "victory" else state.round - 1
			var text := "%d / %d rounds survived" % [completed, objective.turns]
			var reserves: Array = objective.get("reserves", [])
			if state.outcome == "ongoing" and state.round < objective.turns and not reserves.is_empty():
				var waiting := PackedStringArray()
				var upcoming := PackedStringArray()
				var next_round: int = objective.turns + 1
				for reserve in reserves:
					if reserve.reserve_round <= state.round:
						waiting.append(Board.coordinate(reserve.position))
					elif reserve.reserve_round < next_round:
						next_round = reserve.reserve_round
				if next_round <= objective.turns:
					for reserve in reserves:
						if reserve.reserve_round == next_round:
							upcoming.append(Board.coordinate(reserve.position))
				if not waiting.is_empty() and not upcoming.is_empty():
					text += " · Blocked: %s · Next R%d: %s" % [
						", ".join(waiting), next_round, ", ".join(upcoming)]
				elif not waiting.is_empty():
					text += " · Enemy reserves waiting for %s to clear" % ", ".join(waiting)
				elif not upcoming.is_empty():
					text += " · Enemy reserves: round %d at %s if clear" % [next_round, ", ".join(upcoming)]
			return {"text": text}
		"herd_sheep":
			return {"text": "%d / %d living sheep penned" % [_penned_count(state), objective.subjects.size()]}
		"collapsing_bridge":
			var due := _next_collapse(state)
			var status := "Next collapse: end of round %d" % due if due > 0 else "No collapses remaining"
			return {"text": "%s · Exit %s" % [status, Board.coordinate(objective.exit)]}
		"sabotaged_bridge":
			return {"text": "Saboteurs keep coming · Exit %s" % Board.coordinate(objective.exit)}
		"treasure_noise":
			return {"text": "Noise %d / %d · Treasure %s · Move/hold/Aura silent; most hero abilities +2, performance +3, enemy ability +1 · No hero noise: -1 at round end" % [
				objective.noise, objective.threshold, Board.coordinate(objective.treasure)]}
		"warning_bell":
			return {"text": "Rumble %d / %d · Bell %s · Aura silent; most hero abilities +2, performance +3 · Quiet hero round: -1%s" % [
				objective.noise, objective.threshold, Board.coordinate(objective.treasure),
				_dragon_wave_label(state) if include_dragon_wave else ""]}
		"ritual":
			return {"text": "%d / %d circles occupied · %d / %d consecutive rounds%s" % [
				_occupied_circles(state), objective.circles.size(), objective.held_turns, objective.required_turns,
				_dragon_wave_label(state) if include_dragon_wave and state.get("mission_id") == "one_last_flight" else ""]}
		"wagon":
			var wagon := Board.entity(state, objective.subject)
			if wagon.is_empty():
				return {}
			var line := "%d / %d HP · %s → %s" % [
				wagon.hp, wagon.max_hp, Board.coordinate(wagon.position), Board.coordinate(objective.destination)]
			if Board.alive(wagon) and _enemy_adjacent(state, wagon):
				line += " · Stalled: enemy adjacent"
			return {"text": line}
		"protect_shelter":
			var door := Board.entity(state, objective.subject)
			return {"text": "Cave door %d / %d HP · Siege %d / %d rounds%s" % [
				door.get("hp", 0), door.get("max_hp", 0),
				state.round if state.outcome == "victory" else state.round - 1, objective.turns,
				_dragon_wave_label(state) if include_dragon_wave else ""]}
		"dragon_escort":
			var dragon := Board.entity(state, objective.subject)
			var route := "%s → %s" % [Board.coordinate(dragon.position), Board.coordinate(objective.destination)]
			var cells := Board.occupied_cells(dragon)
			if cells.size() == 2:
				route = "%s/%s → %s/%s" % [Board.coordinate(cells[0]), Board.coordinate(cells[1]),
					Board.coordinate(objective.destination), Board.coordinate(objective.destination + cells[1] - cells[0])]
			return {"text": "Dragon %d / %d HP · %s · Pending channels: %d%s" % [
				dragon.get("hp", 0), dragon.get("max_hp", 0), route, objective.pending_channels.size(),
				_dragon_wave_label(state) if include_dragon_wave and state.get("mission_id") == "modest_retirement" else ""]}
	return {}


## Map board cells to objective marker labels and presentation kinds.
static func markers(state: Dictionary, include_dragon_wave := true) -> Dictionary:
	var objective: Dictionary = state.objective
	var result: Dictionary = {}
	match objective.handler:
		"stair_pursuit":
			for cell in objective.stairs:
				result[cell] = _marker("collapse", "Stair" if Board.passable(state, cell) else "Collapsed stair")
			result[objective.exit] = _marker("exit", "Guard escape")
		"stair_control":
			result[objective.control] = _marker("plate", "Stair control")
			for cell in objective.passage:
				result[cell] = _marker("destination", "Public passage")
		"report_race":
			result[objective.exit] = _marker("exit", "Report exit")
			var report_cell: Vector2i = objective.report_position
			var label := "Loose report"
			if not objective.report_carrier.is_empty():
				var carrier := Board.entity(state, objective.report_carrier)
				if Board.alive(carrier):
					report_cell = carrier.position
					label = "Report carried by " + Board.display_name(state, carrier)
			if report_cell == objective.exit:
				result[report_cell] = _marker("exit", "Report exit · " + label)
			else:
				result[report_cell] = _marker("treasure", label)
		"seller_chase":
			for cell in objective.exits:
				result[cell] = _marker("exit", "Seller's exit")
		"intervention":
			result[objective.exit] = _marker("exit", "Noble's exit")
		"pressure_gate":
			var open := Board.pressure_gate_open(state)
			result[objective.plate] = _marker("plate", "Pressure plate — held" if open else "Pressure plate — empty")
			result[objective.gate] = _marker("gate", _gate_label(state))
			result[objective.exit] = _marker("exit", "Exit")
		"herd_sheep":
			for cell in objective.pen:
				result[cell] = _marker("pen", "Sheep pen")
		"collapsing_bridge":
			for span in objective.collapses:
				for cell in span.cells:
					var label := "Collapses after round %d" % span.round if Board.passable(state, cell) else "Collapsed"
					result[cell] = _marker("collapse", label)
			result[objective.exit] = _marker("exit", "Far bank")
		"sabotaged_bridge":
			for cell in objective.hits:
				if Board.passable(state, cell):
					result[cell] = _marker("collapse", "Cracked bridge: one more hit drops it")
			result[objective.exit] = _marker("exit", "Far bank")
		"treasure_noise":
			result[objective.treasure] = _marker("treasure", "Treasure")
		"warning_bell":
			result[objective.treasure] = _marker("treasure", "Warning bell")
		"ritual":
			for cell in objective.circles:
				var label := "Ritual circle — occupied" if Board.living_character_at(state, cell) else "Ritual circle — empty"
				result[cell] = _marker("ritual", label)
		"wagon":
			result[objective.destination] = _marker("destination", "Village")
		"dragon_escort":
			result[objective.destination] = _marker("destination", "Dragon's roost")
			for cell in objective.channels:
				result[cell] = _marker("collapse", "Open channel" if not Board.passable(state, cell) else (
					"Pending channel" if cell in objective.pending_channels else "Irrigation channel"))
	if include_dragon_wave and state.get("mission_id") in ["unreasonable_eviction", "modest_retirement", "empty_mountain", "one_last_flight"]:
		var wave := next_dragon_wave(state)
		for cell in wave.get("cells", []):
			if not result.has(cell):
				result[cell] = _marker("exit", "Enemy entry, round %d if clear" % wave.round)
	return result


static func _next_wave_round(waves: Dictionary, current_round: int) -> int:
	var due := int(waves.get("start_round", waves.interval))
	if due <= current_round:
		due += (int((current_round - due) / int(waves.interval)) + 1) * int(waves.interval)
	return due if due <= int(waves.get("end_round", 2147483647)) else 0


static func shows_reinforcement_schedule(state: Dictionary) -> bool:
	var encounter: Dictionary = state.catalog.defs.encounters[state.encounter_id]
	return encounter.get("reinforcements", {}).get("show_schedule", false)


## Read-only; occupancy at the transition decides whether each entry succeeds.
static func next_reinforcement_wave(state: Dictionary) -> Dictionary:
	var encounter: Dictionary = state.catalog.defs.encounters[state.encounter_id]
	var waves: Dictionary = encounter.get("reinforcements", {})
	if waves.is_empty() or state.outcome != "ongoing":
		return {}
	var due := _next_wave_round(waves, state.round)
	if due == 0:
		return {}
	if state.objective.handler == "protect_shelter" and due > state.objective.turns:
		return {}
	var entries := _wave_entries(waves, due)
	var cells: Array[Vector2i] = []
	for id in waves.placements:
		cells.append(_entry_cell(_wave_placement(encounter, id), entries))
	return {"round": due, "cells": cells}


## Retain the chapter presentation entry point.
static func next_dragon_wave(state: Dictionary) -> Dictionary:
	return next_reinforcement_wave(state)


static func _dragon_wave_label(state: Dictionary) -> String:
	var wave := next_dragon_wave(state)
	if wave.is_empty():
		return ""
	var cells := PackedStringArray()
	for cell: Vector2i in wave.cells:
		cells.append(Board.coordinate(cell))
	return " · Next entry R%d: %s if clear" % [wave.round, ", ".join(cells)]


static func _marker(kind: String, label: String) -> Dictionary:
	return {"kind": kind, "label": label}


static func _gate_label(state: Dictionary) -> String:
	return "Gate open" if Board.pressure_gate_open(state) else "Gate closed"


static func _hero_at(state: Dictionary, cell: Vector2i) -> bool:
	for unit in state.units:
		if unit.position == cell and Board.alive(unit) and Board.deployed_hero(state, unit):
			return true
	return false


## Terrain connectivity ignores occupants because they can move or be removed.
## A nonlocal movement ability keeps the outcome open: future arrivals can
## provide a swap or jump target even when none is legal on this board yet.
static func _crossing_possible(state: Dictionary) -> bool:
	var reachable := {state.objective.exit: true}
	var queue: Array[Vector2i] = [state.objective.exit]
	var index := 0
	while index < queue.size():
		var current := queue[index]
		index += 1
		for direction: Vector2i in FLEE_STEPS:
			var next := current + direction
			if not reachable.has(next) and Board.passable(state, next):
				reachable[next] = true
				queue.append(next)
	for hero in state.units:
		if not Board.alive(hero) or not Board.deployed_hero(state, hero):
			continue
		if reachable.has(hero.position):
			return true
		for id in Board.profile(state, hero).get("abilities", []):
			var ability := Actions.owned_ability(state, hero, id)
			if not ability.is_empty() and Actions.has_uses_remaining(hero, ability, id) \
					and (ability.get("handler") in ["swap_furthest", "swap_ally"] \
					or ability.get("fitted_form") == "clear_jump"):
				return true
	return false


static func _admit_reserves(state: Dictionary, events: Array) -> void:
	var objective: Dictionary = state.objective
	var reserves: Array = objective.get("reserves", [])
	# Join the next round's initiative only; an occupied entry does not displace its occupant.
	var waiting: Array = []
	var arriving: Array = []
	for reserve in reserves:
		if reserve.reserve_round <= state.round and Board.is_vacant(state, reserve.position):
			reserve.erase("reserve_round")
			state.units.append(reserve)
			arriving.append(reserve)
			var profile := Board.profile(state, reserve)
			if profile.has("default_order"):
				state.orders[reserve.id] = profile.default_order
		else:
			waiting.append(reserve)
	objective.reserves = waiting
	for reserve in arriving:
		Board.event(events, "reserve_arrival", "%s enters at %s for round %d." % [
			Board.display_name(state, reserve), Board.coordinate(reserve.position), state.round],
			{"unit_id": reserve.id, "position": reserve.position, "round": state.round})


static func _admit_saboteur(state: Dictionary, events: Array) -> void:
	var objective: Dictionary = state.objective
	if state.round < 1 + objective.interval * objective.next_attacker:
		return
	if not Board.is_vacant(state, objective.entry):
		return
	var template := Board.entity(state, objective.subject)
	var suffix: int = objective.next_attacker
	var id := "%s_wave_%d" % [objective.subject, suffix]
	while not Board.entity(state, id).is_empty():
		suffix += 1
		id = "%s_wave_%d" % [objective.subject, suffix]
	var unit := {"id": id, "character_id": template.character_id, "position": objective.entry,
		"statuses": {}, "hp": template.max_hp, "max_hp": template.max_hp, "bridge_saboteur": true}
	state.units.append(unit)
	objective.next_attacker += 1
	Board.event(events, "reserve_arrival", "%s enters at %s for round %d." % [
		Board.display_name(state, unit), Board.coordinate(unit.position), state.round],
		{"unit_id": id, "position": unit.position, "round": state.round})


## Saboteurs act in initiative, so earlier commands and status effects can interrupt them.
static func sabotage_turn(state: Dictionary, actor: Dictionary, events: Array) -> bool:
	var objective: Dictionary = state.objective
	if objective.handler != "sabotaged_bridge" or \
			(actor.id not in objective.subjects and not actor.get("bridge_saboteur", false)):
		return false
	var target: Variant = null
	for cell: Vector2i in objective.cells:
		if Board.passable(state, cell) and Board.distance(actor.position, cell) == 1:
			if target == null or (objective.hits.has(cell) and not objective.hits.has(target)):
				target = cell
	if target != null:
		var hits: int = objective.hits.get(target, 0) + 1
		objective.hits[target] = hits
		var dropped := hits >= 2
		Board.event(events, "bridge_hit", "%s strikes %s: %s." % [
			Board.display_name(state, actor), Board.coordinate(target),
			"the bridge drops" if dropped else "the bridge cracks"],
			{"unit_id": actor.id, "position": target, "dropped": dropped})
		if dropped:
			_drop_cells(state, [target], events)
		return true
	var step := Board.step_to(state, actor.position, func(cell: Vector2i) -> bool:
		for bridge_cell: Vector2i in objective.cells:
			if Board.passable(state, bridge_cell) and Board.distance(cell, bridge_cell) == 1:
				return true
		return false)
	if step != actor.position and Actions.can_move(state, actor) \
			and not Movement.blocks_voluntary(state, actor, events):
		actor.position = step
		Board.event(events, "move", "%s rushes toward the bridge at %s." % [
			Board.display_name(state, actor), Board.coordinate(step)],
			{"unit_id": actor.id, "position": step})
	else:
		Board.event(events, "wait", "%s cannot reach a bridge section." % Board.display_name(state, actor),
			{"unit_id": actor.id})
	return true


static func _penned_count(state: Dictionary) -> int:
	var count := 0
	for id in state.objective.subjects:
		var sheep := Board.entity(state, id)
		if Board.alive(sheep) and sheep.position in state.objective.pen:
			count += 1
	return count


static func _flee_sheep(state: Dictionary, events: Array) -> void:
	var objective: Dictionary = state.objective
	var threats := Board.turn_order(state).filter(func(unit: Dictionary) -> bool:
		return Board.alive(unit) and unit.id not in objective.subjects)
	for id in objective.subjects:
		var sheep := Board.entity(state, id)
		if not Board.alive(sheep) or _skip_objective_movement(state, sheep, events) or sheep.position in objective.pen:
			continue
		var threat := Board.nearest(sheep, threats)
		if threat.is_empty() or Board.distance(sheep.position, threat.position) > 2:
			continue
		var best: Vector2i = sheep.position
		var distance := Board.distance(best, threat.position)
		for direction in FLEE_STEPS:
			var cell: Vector2i = sheep.position + direction
			var reach := Board.distance(cell, threat.position)
			if reach > distance and Board.is_vacant(state, cell):
				best = cell
				distance = reach
		var sidestepping: bool = best == sheep.position
		if sidestepping:
			best = _sheep_sidestep(state, sheep.position, objective.pen)
		if best != sheep.position:
			if sidestepping:
				if Movement.blocks_voluntary(state, sheep, events):
					continue
				Movement.relocate(state, sheep, best)
			else:
				if Movement.blocks_forced(state, sheep, events):
					continue
				best = Movement.displace(state, sheep, best, best - sheep.position, events)
			var sheep_name := Board.display_name(state, sheep)
			var cell_name := Board.coordinate(best)
			var text := "%s sidesteps toward the pen at %s." % [sheep_name, cell_name] if sidestepping \
				else "%s flees from %s to %s." % [sheep_name, Board.display_name(state, threat), cell_name]
			Board.event(events, "move", text, {"unit_id": id, "target_id": threat.id, "position": best,
				"objective_movement": "sheep_flee"})


static func _sheep_sidestep(state: Dictionary, position: Vector2i, pen: Array) -> Vector2i:
	var best := position
	var best_distance := _distance_to_pen(position, pen)
	for direction in FLEE_STEPS:
		var cell: Vector2i = position + direction
		if not Board.is_vacant(state, cell):
			continue
		var distance := _distance_to_pen(cell, pen)
		if distance < best_distance:
			best = cell
			best_distance = distance
	return best


static func _distance_to_pen(position: Vector2i, pen: Array) -> int:
	var distance := 2147483647
	for cell in pen:
		distance = mini(distance, Board.distance(position, cell))
	return distance


static func _next_collapse(state: Dictionary) -> int:
	var due := 0
	for span in state.objective.collapses:
		if (due == 0 or span.round < due) and span.cells.any(func(cell: Vector2i) -> bool:
				return Board.passable(state, cell)):
			due = span.round
	return due


static func _collapse_due_spans(state: Dictionary, events: Array) -> void:
	for span in state.objective.collapses:
		if span.round != state.round:
			continue
		var labels := PackedStringArray()
		for cell in span.cells:
			labels.append(Board.coordinate(cell))
		Board.event(events, "terrain_collapse", "The bridge collapses at %s." % ", ".join(labels),
			{"round": state.round, "cells": span.cells.duplicate()})
		_drop_cells(state, span.cells, events)


static func _drop_cells(state: Dictionary, cells: Array, events: Array) -> void:
	for cell: Vector2i in cells:
		Board.set_tile(state, cell, "void")
	# Resolve falls after all terrain changes, before any reactions.
	for occupant in state.units + state.obstacles:
		if not Board.alive(occupant):
			continue
		for cell: Vector2i in cells:
			if not Board.occupies_cell(occupant, cell):
				continue
			occupant.hp = 0
			FittingState.clear(occupant)
			Board.event(events, "collapse_fall", "%s falls with the bridge at %s." % [
				Board.display_name(state, occupant), Board.coordinate(cell)],
				{"unit_id": occupant.id, "position": cell})
			Summons.on_fall(state, occupant, events)
			break


static func _occupied_circles(state: Dictionary) -> int:
	var count := 0
	for cell in state.objective.circles:
		if Board.living_character_at(state, cell):
			count += 1
	return count


static func _hold_circles(state: Dictionary, events: Array) -> void:
	var objective: Dictionary = state.objective
	if _occupied_circles(state) == objective.circles.size():
		objective.held_turns += 1
		Board.event(events, "ritual_progress", "All circles held: %d / %d consecutive rounds." % [
			objective.held_turns, objective.required_turns], {"held_turns": objective.held_turns})
	elif objective.held_turns > 0:
		objective.held_turns = 0
		Board.event(events, "ritual_progress", "A circle is empty. Ritual progress resets.", {"held_turns": 0})


static func _enemy_adjacent(state: Dictionary, subject: Dictionary) -> bool:
	var cells := Board.occupied_cells(subject)
	for unit in state.units:
		if Board.alive(unit) and Board.team(state, unit) == "enemies":
			for cell in cells:
				if Board.distance(unit.position, cell) == 1:
					return true
	return false


static func _advance_wagon(state: Dictionary, events: Array) -> void:
	var objective: Dictionary = state.objective
	var wagon := Board.entity(state, objective.subject)
	if not Board.alive(wagon) or _skip_objective_movement(state, wagon, events) or wagon.position == objective.destination:
		return
	var data := {"unit_id": wagon.id, "position": wagon.position}
	if _enemy_adjacent(state, wagon):
		data["objective_movement"] = "wagon_stall"
		Board.event(events, "wait", "An adjacent enemy stalls the wagon.", data)
		return
	var step := Board.step_toward(state, wagon, objective.destination, 0)
	if step == wagon.position:
		data["objective_movement"] = "wagon_stall"
		Board.event(events, "wait", "The wagon's route is blocked.", data)
		return
	if Movement.blocks_voluntary(state, wagon, events):
		return
	wagon.position = step
	data.position = step
	data["objective_movement"] = "wagon_advance"
	Board.event(events, "move", "The wagon advances to %s." % Board.coordinate(step), data)


static func _advance_dragon(state: Dictionary, events: Array) -> void:
	var objective: Dictionary = state.objective
	var dragon := Board.entity(state, objective.subject)
	if not Board.alive(dragon):
		return
	var next_index: int = objective.route_index + 1
	if next_index < objective.route.size():
		var next: Vector2i = objective.route[next_index]
		var shift: Vector2i = next - dragon.position
		var room := Board.occupied_cells(dragon).all(
			func(cell: Vector2i) -> bool: return Board.is_vacant(state, cell + shift, dragon.id))
		if room and not _enemy_adjacent(state, dragon) \
				and not _skip_objective_movement(state, dragon, events) \
				and not Movement.blocks_voluntary(state, dragon, events):
			dragon.position = next
			objective.route_index = next_index
			Board.event(events, "move", "The dragon advances to %s." % Board.coordinate(next),
				{"unit_id": dragon.id, "position": next})
		else:
			Board.event(events, "wait", "The dragon waits: the route is blocked or an enemy is adjacent.",
				{"unit_id": dragon.id, "position": dragon.position})
	if not objective.channels_triggered and objective.route_index >= objective.trigger:
		objective.channels_triggered = true
		objective.pending_channels = objective.channels.duplicate()
	var waiting: Array = []
	for cell: Vector2i in objective.pending_channels:
		if Board.is_vacant(state, cell):
			Board.set_tile(state, cell, "void")
			Board.event(events, "terrain_collapse", "The channel opens at %s." % Board.coordinate(cell), {"cells": [cell]})
		else:
			waiting.append(cell)
			Board.event(events, "wait", "The channel at %s waits for the tile to clear." % Board.coordinate(cell), {"position": cell})
	objective.pending_channels = waiting


static func _skip_objective_movement(state: Dictionary, unit: Dictionary, events: Array) -> bool:
	return Statuses.consume_objective_skip(state, unit, events)
