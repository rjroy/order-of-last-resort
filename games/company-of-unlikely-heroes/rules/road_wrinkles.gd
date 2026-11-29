extends RefCounted
## Opt-in encounter pressure; these rules do not decide victory or defeat.

const Board = preload("res://rules/board.gd")
const Combat = preload("res://rules/combat.gd")
const FrontierObjectives = preload("res://rules/frontier_objectives.gd")
const Objectives = preload("res://content/objectives.gd")


static func open(state: Dictionary) -> void:
	var encounter: Dictionary = state.catalog.defs.encounters[state.encounter_id]
	var board: Dictionary = state.catalog.defs.boards[state.board_id] if encounter.has("ford_closure") \
		or encounter.has("rockfall") else {}
	if encounter.has("ford_closure"):
		var ford: Dictionary = encounter.ford_closure
		state["ford_closure"] = {"round": int(ford.round), "cells": _cells(board, ford.cells),
			"closed_tile": ford.closed_tile, "pending": {}}
	if encounter.has("rockfall"):
		var fall: Dictionary = encounter.rockfall
		state["rockfall"] = {"trigger": _cells(board, fall.trigger), "strip": _cells(board, fall.strip),
			"damage": int(fall.damage), "status": "ready"}
	if encounter.has("hunt_call"):
		state["hunt_call"] = encounter.hunt_call.duplicate(true)
		prepare_round(state)


static func _cells(board: Dictionary, zone: String) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for cell in board.zones[zone]:
		cells.append(Objectives.position(cell))
	return cells


static func prepare_round(state: Dictionary) -> void:
	if not state.has("hunt_call"):
		return
	var hunt: Dictionary = state.hunt_call
	hunt.erase("target_id")
	var caller := Board.entity(state, hunt.caller)
	if not Board.alive(caller):
		return
	# Party members are appended to the initial snapshot in deployment order.
	var heroes: Array = state.units.filter(func(unit: Dictionary) -> bool:
		return Board.alive(unit) and Board.deployed_hero(state, unit) and Board.team(state, unit) == "heroes")
	var target := Board.nearest(caller, heroes)
	if not target.is_empty():
		hunt["target_id"] = target.id


static func hunt_mark(state: Dictionary) -> Dictionary:
	var hunt: Dictionary = state.get("hunt_call", {})
	if state.outcome != "ongoing" or not hunt.has("target_id") or not Board.alive(Board.entity(state, hunt.caller)):
		return {}
	var target := Board.entity(state, hunt.target_id)
	return target if Board.alive(target) else {}


static func flanker_target(state: Dictionary, actor: Dictionary) -> Dictionary:
	return hunt_mark(state) if state.has("hunt_call") and actor.id in state.hunt_call.flankers else {}


static func report_hunt_mark(state: Dictionary, events: Array) -> void:
	var mark := hunt_mark(state)
	if mark.is_empty():
		return
	var caller := Board.entity(state, state.hunt_call.caller)
	Board.event(events, "hunt_mark", "%s marks %s for the flankers this round." % [
		Board.display_name(state, caller), Board.display_name(state, mark)],
		{"unit_id": caller.id, "target_id": mark.id, "position": mark.position, "round": state.round})


static func report_hunt_loss(state: Dictionary, events: Array) -> void:
	if not state.has("hunt_call"):
		return
	var hunt: Dictionary = state.hunt_call
	if not hunt.has("target_id") or not hunt_mark(state).is_empty():
		return
	var caller := Board.entity(state, hunt.caller)
	var fallen := Board.entity(state, hunt.target_id) if Board.alive(caller) else caller
	Board.event(events, "hunt_mark_lost", "%s falls. The flankers resume their usual pursuit." % [
		Board.display_name(state, fallen)], {"unit_id": hunt.caller, "target_id": hunt.target_id, "round": state.round})
	# No mid-round replacement, even if the body's cell later becomes occupied.
	hunt.erase("target_id")


static func report_rockfall_entry(state: Dictionary, events: Array) -> void:
	var fall: Dictionary = state.get("rockfall", {})
	if not fall.has("entry"):
		return
	var entry: Dictionary = fall.entry
	Board.event(events, "rockfall_armed", "%s enters the loose shelf at %s. Rockfall hits the marked strip at round end." % [
		Board.display_name(state, Board.entity(state, entry.unit_id)), Board.coordinate(entry.position)], entry)
	fall.erase("entry")


static func finish_round(state: Dictionary, events: Array) -> void:
	report_rockfall_entry(state, events)
	var fall: Dictionary = state.get("rockfall", {})
	if fall.get("status") == "armed":
		_strike(state, fall, events)
	var ford: Dictionary = state.get("ford_closure", {})
	if not ford.is_empty() and state.round >= ford.round:
		_close_ford(state, ford, events)
	report_hunt_loss(state, events)


static func _strike(state: Dictionary, fall: Dictionary, events: Array) -> void:
	fall.status = "spent"
	Board.event(events, "rockfall_strike", "Rockfall sweeps the marked strip: %d damage to friends and foes still there." % fall.damage,
		{"positions": fall.strip.duplicate(), "round": state.round})
	# Walk living characters once, not the strip cells: a large creature only
	# takes one rockfall hit. Normal damage chains still resolve in turn order.
	for unit: Dictionary in Board.occupants(state, {"capabilities": ["damageable"]}):
		for cell: Vector2i in Board.occupied_cells(unit):
			if cell in fall.strip:
				Combat.hurt(state, {"id": "", "position": cell}, unit, fall.damage, "Rockfall", "", events,
					{"data": {"damage_cause": "rockfall", "impact_position": cell}, "copy": {}})
				break


static func _close_ford(state: Dictionary, ford: Dictionary, events: Array) -> void:
	var candidates: Array = ford.cells if state.round == ford.round else ford.pending.keys()
	for cell: Vector2i in candidates:
		if Board.is_vacant(state, cell):
			Board.set_tile(state, cell, ford.closed_tile)
			ford.pending.erase(cell)
			Board.event(events, "ford_closed", "The ford at %s closes. It is no longer passable." % Board.coordinate(cell),
				{"position": cell, "round": state.round})
		elif cell not in ford.pending:
			ford.pending[cell] = true
			Board.event(events, "ford_closure_pending", "The ford at %s is held open. It closes at a round end once clear." % Board.coordinate(cell),
				{"position": cell, "round": state.round})


static func markers(state: Dictionary) -> Dictionary:
	var result := {}
	if state.has("ford_closure"):
		var ford: Dictionary = state.ford_closure
		for cell: Vector2i in ford.cells:
			var label := "Ford — closes at end of round %d" % ford.round
			if not Board.passable(state, cell):
				label = "Ford — closed"
			elif cell in ford.pending:
				label = "Ford — held open; closes at a round end when clear"
			result[cell] = {"kind": "ford", "label": label}
	if state.has("rockfall") and state.rockfall.status != "spent":
		for cell: Vector2i in state.rockfall.trigger:
			result[cell] = {"kind": "shelf", "label": "Loose shelf — entering can trigger rockfall"}
		for cell: Vector2i in state.rockfall.strip:
			var label := "Rockfall strip — %d damage to anyone here if triggered" % state.rockfall.damage
			if cell in state.rockfall.trigger:
				label = "Loose shelf and " + label.to_lower()
			result[cell] = {"kind": "rockfall", "label": label}
	if FrontierObjectives.shows_reinforcement_schedule(state):
		var wave := FrontierObjectives.next_reinforcement_wave(state)
		for cell: Vector2i in wave.get("cells", []):
			result[cell] = {"kind": "entry", "label": "Enemy entry for round %d — skipped if blocked" % wave.round}
	var mark := hunt_mark(state)
	if not mark.is_empty():
		result[mark.position] = {"kind": "hunt", "label": "Marked by the caller for this round"}
	return result


static func status_text(state: Dictionary) -> String:
	if state.outcome != "ongoing":
		return ""
	var labels := PackedStringArray()
	if state.has("ford_closure"):
		var ford: Dictionary = state.ford_closure
		var text := "Ford closes at end of R%d" % ford.round
		if not ford.pending.is_empty():
			text = "Ford closes when clear: %s" % _coordinates(ford.pending.keys())
		elif state.round > ford.round:
			text = "Ford closed"
		labels.append(text)
	if state.has("rockfall"):
		var fall: Dictionary = state.rockfall
		match fall.status:
			"ready":
				labels.append("Shelf triggers %d damage in the strip" % fall.damage)
			"armed":
				labels.append("Rockfall at round end")
			"spent":
				labels.append("Rockfall spent")
	if FrontierObjectives.shows_reinforcement_schedule(state):
		var wave := FrontierObjectives.next_reinforcement_wave(state)
		labels.append("No more enemy entries" if wave.is_empty() else
			"Next entry R%d: %s if clear" % [wave.round, _coordinates(wave.cells)])
	if state.has("hunt_call"):
		var mark := hunt_mark(state)
		if not mark.is_empty():
			labels.append("Marked this round: %s" % Board.display_name(state, mark))
		elif not Board.alive(Board.entity(state, state.hunt_call.caller)):
			labels.append("Hunt call broken")
		else:
			labels.append("No hero marked this round")
	return " · ".join(labels)


static func _coordinates(cells: Array) -> String:
	var labels := PackedStringArray()
	for cell: Vector2i in cells:
		labels.append(Board.coordinate(cell))
	return ", ".join(labels)
