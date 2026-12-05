extends RefCounted

const Catalog = preload("res://content/catalog.gd")
const Upgrades = preload("res://rules/upgrades.gd")
const DIRECTIONS := [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.UP, Vector2i.LEFT]


static func entity(state: Dictionary, id: String) -> Dictionary:
	for candidate in state.units:
		if candidate.id == id:
			return candidate
	for candidate in state.obstacles:
		if candidate.id == id:
			return candidate
	return {}


static func profile(state: Dictionary, subject: Dictionary) -> Dictionary:
	var base := _base_profile(state, subject)
	if state.has("_guild"):
		var kit: Dictionary = state._guild.defs.kits.get(subject.get("id", ""), {})
		if not kit.is_empty():
			base.merge(kit, true)
	return Upgrades.with_grants(state, subject, base)


static func _base_profile(state: Dictionary, subject: Dictionary) -> Dictionary:
	if subject.has("character_id"):
		return Catalog.profile(state.catalog.defs, subject.character_id)
	if subject.has("object_id"):
		return state.catalog.defs.objects.get(subject.object_id, {})
	return {}


static func capable(state: Dictionary, subject: Dictionary, capability: String) -> bool:
	return capability in _base_profile(state, subject).get("capabilities", [])


static func team(state: Dictionary, subject: Dictionary) -> String:
	return _base_profile(state, subject).get("team", "")


static func opponents(state: Dictionary, first: Dictionary, second: Dictionary) -> bool:
	return second.has("character_id") and team(state, second) not in ["", "civilian", team(state, first)]


## Civilians are friendly to the company without being deployed heroes.
static func _allegiance(state: Dictionary, unit: Dictionary) -> String:
	var side := team(state, unit)
	return "heroes" if side == "civilian" else side


static func allied(state: Dictionary, first: Dictionary, second: Dictionary) -> bool:
	var a := _allegiance(state, first)
	return not a.is_empty() and a == _allegiance(state, second)


static func hostile(state: Dictionary, first: Dictionary, second: Dictionary) -> bool:
	var a := _allegiance(state, first)
	var b := _allegiance(state, second)
	return not a.is_empty() and not b.is_empty() and a != b


static func display_name(state: Dictionary, subject: Dictionary) -> String:
	var name: String = _base_profile(state, subject).get("label", subject.get("id", ""))
	for other in state.units + state.obstacles:
		if other.id != subject.get("id", "") and _base_profile(state, other).get("label", "") == name:
			return "%s (%s)" % [name, subject.id]
	return name


static func alive(subject: Dictionary) -> bool:
	return subject.get("hp", 0) > 0


## Fixed regression missions use commandable actors in place of a selected party.
static func deployed_hero(state: Dictionary, subject: Dictionary) -> bool:
	return subject.id in state.party if state.has("party") \
		else capable(state, subject, "commandable")


static func living_character_at(state: Dictionary, position: Vector2i) -> bool:
	for unit in state.units:
		if unit.position == position and alive(unit):
			return true
	return false


static func corpses(state: Dictionary, filters: Dictionary) -> Array:
	var result: Array = []
	for unit in state.units:
		if not alive(unit) and not unit.has("summoner_id") and not unit.get("corpse_consumed", false) \
				and not capable(state, unit, "minion") and _qualifies(state, unit, filters):
			result.append(unit)
	return result


## The order is captured before resolving a round, so new summons wait until the next one.
static func turn_order(state: Dictionary) -> Array:
	var order: Array = []
	var minions_by_summoner: Dictionary = {}
	for unit in state.units:
		if unit.has("summoner_id"):
			if alive(unit):
				var caster: String = unit.summoner_id
				if not minions_by_summoner.has(caster):
					minions_by_summoner[caster] = []
				minions_by_summoner[caster].append(unit)
	for unit in state.units:
		if unit.has("summoner_id"):
			continue
		order.append(unit)
		var minions: Array = minions_by_summoner.get(unit.id, [])
		minions.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return a.summon_priority < b.summon_priority if a.summon_priority != b.summon_priority else a.id < b.id)
		order.append_array(minions)
	return order


static func distance(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


static func dominant_step(from: Vector2i, to: Vector2i) -> Vector2i:
	var delta := to - from
	if absi(delta.x) >= absi(delta.y) and delta.x != 0:
		return Vector2i(signi(delta.x), 0)
	return Vector2i(0, signi(delta.y))


static func in_zone(state: Dictionary, zone_id: String, position: Vector2i) -> bool:
	var cells: Array = state.catalog.defs.boards[state.board_id].zones[zone_id]
	for cell in cells:
		if Catalog.Validator.position(cell) == position:
			return true
	return false


static func tile(state: Dictionary, position: Vector2i) -> Dictionary:
	var entry := _terrain_at(state, position)
	var definition: Dictionary = state.catalog.defs.tiles[entry.get("type", state.default_tile)]
	var objective: Dictionary = state.get("objective", {})
	if objective.get("handler") == "pressure_gate" and objective.gate == position:
		definition = definition.duplicate()
		definition["passable"] = pressure_gate_open(state)
	return definition


static func pressure_gate_open(state: Dictionary) -> bool:
	var objective: Dictionary = state.get("objective", {})
	return objective.get("handler") == "pressure_gate" and living_character_at(state, objective.plate)


static func set_tile(state: Dictionary, position: Vector2i, kind: String) -> void:
	var entry := _terrain_at(state, position)
	if entry.is_empty():
		state.terrain.append({"position": position, "type": kind})
	else:
		entry.type = kind


static func _terrain_at(state: Dictionary, position: Vector2i) -> Dictionary:
	for entry in state.terrain:
		if entry.position == position:
			return entry
	return {}


static func passable(state: Dictionary, position: Vector2i) -> bool:
	return position.x >= 0 and position.y >= 0 and position.x < state.width and position.y < state.height \
		and tile(state, position).passable


## Geometry only: the caller decides whether a fallen entity still matters.
## Optional footprint_offsets are distinct nonzero offsets from the canonical position.
static func occupied_cells(subject: Dictionary) -> Array[Vector2i]:
	var center: Vector2i = subject.position
	var cells: Array[Vector2i] = [center]
	for offset: Vector2i in subject.get("footprint_offsets", []):
		cells.append(center + offset)
	return cells


static func occupies_cell(subject: Dictionary, position: Vector2i) -> bool:
	var offset: Vector2i = position - subject.position
	return offset == Vector2i.ZERO \
		or (subject.has("footprint_offsets") and offset in subject.footprint_offsets)


static func can_enter(state: Dictionary, position: Vector2i, ignore := "") -> bool:
	if not passable(state, position):
		return false
	for candidate in state.units + state.obstacles:
		if candidate.id != ignore and occupies_cell(candidate, position) and alive(candidate) \
				and capable(state, candidate, "blocks_movement"):
			return false
	return true


static func is_vacant(state: Dictionary, position: Vector2i, ignore := "") -> bool:
	if not passable(state, position):
		return false
	for candidate in state.units + state.obstacles:
		if candidate.id != ignore and alive(candidate) and occupies_cell(candidate, position):
			return false
	return true


static func occupants(state: Dictionary, filters: Dictionary) -> Array:
	var result: Array = []
	for unit in state.units:
		if alive(unit) and _qualifies(state, unit, filters):
			result.append(unit)
	if filters.get("objects", false):
		for obstacle in state.obstacles:
			if alive(obstacle) and _qualifies(state, obstacle, filters, true):
				result.append(obstacle)
	return result


static func _qualifies(state: Dictionary, subject: Dictionary, filters: Dictionary, ignore_team := false) -> bool:
	var spec := _base_profile(state, subject)
	if not ignore_team and filters.has("teams") and spec.get("team", "") not in filters.teams:
		return false
	var capabilities: Array = spec.get("capabilities", [])
	for id in filters.get("capabilities", []):
		if id not in capabilities:
			return false
	return true


# Strict comparison preserves the supplied candidate order on ties.
static func nearest(origin: Dictionary, candidates: Array, include_self := false) -> Dictionary:
	var best: Dictionary = {}
	var best_distance := 2147483647
	for candidate in candidates:
		if not include_self and candidate.id == origin.id:
			continue
		var reach := distance(origin.position, candidate.position)
		if candidate.has("footprint_offsets"):
			for cell in occupied_cells(candidate):
				reach = mini(reach, distance(origin.position, cell))
		if reach < best_distance:
			best = candidate
			best_distance = reach
	return best


static func sorted(origin: Dictionary, candidates: Array, include_self := false) -> Array:
	if candidates.size() <= 1:
		return candidates
	var distances: Array = []
	var result: Array = []
	for candidate in candidates:
		if not include_self and candidate.id == origin.id:
			continue
		var reach := distance(origin.position, candidate.position)
		if candidate.has("footprint_offsets"):
			for cell in occupied_cells(candidate):
				reach = mini(reach, distance(origin.position, cell))
		var added : bool = false
		for i in range(distances.size()):
			if reach < distances[i]:
				distances.insert(i, reach)
				result.insert(i, candidate)
				added = true
				break
		if not added:
			distances.append(reach)
			result.append(candidate)
	return result


static func cell_id(position: Vector2i) -> String:
	return "%d,%d" % [position.x, position.y]


@warning_ignore("integer_division")
static func coordinate(position: Vector2i) -> String:
	if position.x < 0 or position.y < 0:
		return cell_id(position)
	var column := ""
	var index := position.x + 1
	while index > 0:
		index -= 1
		column = String.chr(65 + index % 26) + column
		index /= 26
	return "%s%d" % [column, position.y + 1]


# Breadth-first search with fixed neighbor order, bounded by the authored board.
static func step_toward(state: Dictionary, unit: Dictionary, goal: Vector2i, reach: int,
		extra_cost: Callable = Callable()) -> Vector2i:
	var is_goal := func(cell: Vector2i) -> bool: return distance(cell, goal) <= reach
	if extra_cost.is_valid():
		return _weighted_step_to(state, unit.position, is_goal, extra_cost)
	return step_to(state, unit.position, is_goal)


static func step_to(state: Dictionary, start: Vector2i, is_goal: Callable) -> Vector2i:
	var queue: Array[Vector2i] = [start]
	var previous := {start: start}
	var index := 0
	while index < queue.size():
		var current := queue[index]
		index += 1
		if is_goal.call(current):
			while previous[current] != start:
				current = previous[current]
			return current
		for direction in DIRECTIONS:
			var next: Vector2i = current + direction
			if not previous.has(next) and can_enter(state, next):
				previous[next] = current
				queue.append(next)
	return start


## Stable Dijkstra search. Equal-cost routes prefer a safe first step, then
## one with more safe onward exits, before the usual neighbor order.
static func _weighted_step_to(state: Dictionary, start: Vector2i, is_goal: Callable,
		extra_cost: Callable) -> Vector2i:
	var pending: Array[Vector2i] = [start]
	var routes := {start: {"cost": 0, "exposure": 0, "exits": 0, "first": start}}
	while not pending.is_empty():
		var best := 0
		for index in range(1, pending.size()):
			if _better_weighted_route(routes[pending[index]], routes[pending[best]]):
				best = index
		var current: Vector2i = pending.pop_at(best)
		if is_goal.call(current):
			return routes[current].first
		for direction in DIRECTIONS:
			var next: Vector2i = current + direction
			if not can_enter(state, next):
				continue
			var route: Dictionary = routes[current].duplicate()
			var exposure := int(extra_cost.call(next))
			route.cost += 1 + exposure
			if current == start:
				route.first = next
				route.exposure = exposure
				route.exits = 0
				for onward_direction in DIRECTIONS:
					var onward: Vector2i = next + onward_direction
					if onward != start and can_enter(state, onward) and int(extra_cost.call(onward)) == 0:
						route.exits += 1
			if not routes.has(next) or _better_weighted_route(route, routes[next]):
				routes[next] = route
				if next not in pending:
					pending.append(next)
	return start


static func _better_weighted_route(first: Dictionary, second: Dictionary) -> bool:
	if first.cost != second.cost:
		return first.cost < second.cost
	if first.exposure != second.exposure:
		return first.exposure < second.exposure
	return first.exits > second.exits


static func event(events: Array, type: String, text: String, data: Dictionary = {}) -> void:
	var entry := data.duplicate()
	entry["type"] = type
	entry["text"] = text
	events.append(entry)


static func format_text(template: String, substitutions: Dictionary) -> String:
	var values := substitutions.duplicate()
	for key in values:
		if values[key] is Vector2i:
			values[key] = coordinate(values[key])
	return template.format(values)


static func text(state: Dictionary, id: String, substitutions: Dictionary = {}) -> String:
	return format_text(state.catalog.defs.events[id].text, substitutions)


static func authored_event(state: Dictionary, events: Array, type: String, template_id: String,
		substitutions: Dictionary, data: Dictionary) -> void:
	event(events, type, text(state, template_id, substitutions), data)
