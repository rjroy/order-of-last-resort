extends RefCounted
## Movement reactions are consumed only when the original move could happen.

const Board = preload("res://rules/board.gd")
const Statuses = preload("res://rules/statuses.gd")


static func voluntary_blocked(state: Dictionary, unit: Dictionary) -> bool:
	return not Statuses.alchemy_status(unit, "boot_toffee").is_empty() \
		or not Statuses.ids_with_handler(state, unit, "block_voluntary_move").is_empty()


static func blocks_voluntary(state: Dictionary, unit: Dictionary, events: Array, forced_recipient := {}) -> bool:
	# Keep existing movement reactions ahead of a persistent block. A swap can
	# also fail when the other unit resists its forced half of the move.
	if Statuses.consume_alchemy(state, unit, "boot_toffee", "sticks in place instead of moving", events):
		return true
	if not forced_recipient.is_empty() and blocks_forced(state, forced_recipient, events):
		return true
	return Statuses.consume_voluntary_move_block(state, unit, events)


static func blocks_forced(state: Dictionary, unit: Dictionary, events: Array) -> bool:
	if state.objective.get("handler") in ["dragon_escort", "protect_shelter"] \
			and unit.get("id") == state.objective.subject:
		var subject := "The dragon" if state.objective.handler == "dragon_escort" else "The shelter"
		Board.event(events, "wait", "%s cannot be displaced." % subject, {"unit_id": unit.id})
		return true
	return Statuses.consume_alchemy(state, unit, "cork_soles", "resists the forced move", events)


## Record entry against actual steps, not just the unit's final position or a
## projected path. Jumps and swaps enter only their landing cells.
static func relocate(state: Dictionary, unit: Dictionary, destination: Vector2i) -> void:
	var origin: Vector2i = unit.position
	unit.position = destination
	if origin != destination:
		sync_report(state, unit)
	if not state.has("rockfall") or state.rockfall.status != "ready" \
			or not unit.has("character_id") or origin == destination or not Board.alive(unit):
		return
	# Translate each candidate into the moved footprint to check old occupancy.
	var shift := destination - origin
	for cell: Vector2i in state.rockfall.trigger:
		if Board.occupies_cell(unit, cell) and not Board.occupies_cell(unit, cell + shift):
			state.rockfall.status = "armed"
			state.rockfall["entry"] = {"unit_id": unit.id, "position": cell, "round": state.round}
			return


## Track actual entries and falls, including forced movement and multi-step moves.
static func sync_report(state: Dictionary, unit: Dictionary) -> void:
	var objective: Dictionary = state.get("objective", {})
	if objective.get("handler") != "report_race" or unit.is_empty():
		return
	if objective.report_carrier == unit.id:
		if not Board.alive(unit):
			objective.report_position = unit.position
			objective.report_carrier = ""
		return
	if objective.report_carrier.is_empty() and Board.alive(unit) \
			and unit.position == objective.report_position \
			and (unit.id == objective.subject or Board.deployed_hero(state, unit)):
		objective.report_carrier = unit.id


static func displace(state: Dictionary, unit: Dictionary, destination: Vector2i,
		direction: Vector2i, events: Array) -> Vector2i:
	var landing := destination
	if not Statuses.alchemy_status(unit, "ball_bearings").is_empty():
		var extra := destination + direction
		var can_extend := direction != Vector2i.ZERO and Board.is_vacant(state, extra)
		var effect := "slides an extra tile to " + Board.coordinate(extra) if can_extend \
			else "cannot slide an extra tile"
		Statuses.consume_alchemy(state, unit, "ball_bearings", effect, events)
		if can_extend:
			landing = extra
	relocate(state, unit, destination)
	if landing != destination:
		relocate(state, unit, landing)
	return landing
