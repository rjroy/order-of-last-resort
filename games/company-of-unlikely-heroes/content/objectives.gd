extends RefCounted
## Objective fields shared by catalog validation and snapshot construction.

const DRAGON_REAR_OFFSET := Vector2i.LEFT

const FIELDS := {
	"escort": {"subject": "subject", "destination": "location"},
	"leave_zone": {"subject": "subject", "zone": "start_zone"},
	"defeat_all": {"team": "optional_team"},
	"pressure_gate": {"plate": "location", "gate": "location", "exit": "location"},
	"survive": {"turns": "positive_integer"},
	"herd_sheep": {"subjects": "subjects", "pen": "zone"},
	"collapsing_bridge": {"exit": "location", "collapses": "collapse_schedule"},
	"sabotaged_bridge": {"exit": "location", "subject": "subject", "subjects": "subjects", "cells": "zone",
		"entry": "location", "interval": "positive_integer"},
	"treasure_noise": {"treasure": "location", "threshold": "nonnegative_integer"},
	"warning_bell": {"treasure": "location", "threshold": "nonnegative_integer"},
	"ritual": {"circles": "zone", "required_turns": "positive_integer"},
	"wagon": {"subject": "subject", "destination": "location"},
	"protect_shelter": {"subject": "subject", "turns": "positive_integer"},
	"intervention": {"subject": "subject", "protected": "subject", "guard": "subject", "exit": "location"},
	"witness_meeting": {"buyer": "subject", "watch": "location", "meeting": "location"},
	"report_race": {"subject": "subject", "report": "location", "exit": "location",
		"guard_character": "character", "guard_entries": "zone"},
	"stair_control": {"control": "location", "passage": "zone", "required_turns": "positive_integer"},
	"stair_pursuit": {"subjects": "subjects", "stairs": "zone", "exit": "location"},
	"dragon_escort": {"subject": "subject", "destination": "location", "route": "zone", "channels": "zone", "trigger": "positive_integer"},
}


static func build(objective: Dictionary, board: Dictionary) -> Dictionary:
	var result := {"handler": objective.handler}
	var schema: Dictionary = FIELDS[objective.handler]
	for field in schema:
		match schema[field]:
			"location":
				result[field] = position(board.locations[objective[field]])
			"zone":
				result[field] = _zone(board, objective[field])
			"collapse_schedule":
				var schedule: Array = []
				for entry in objective[field]:
					schedule.append({"round": int(entry.round), "cells": _zone(board, entry.cells)})
				result[field] = schedule
			"positive_integer", "nonnegative_integer":
				result[field] = int(objective[field])
			"subjects":
				result[field] = objective[field].duplicate()
			"optional_team":
				result[field] = objective.get(field, "enemies")
			"subject", "start_zone", "character":
				# leave_zone retains its zone ID.
				result[field] = objective[field]
	match objective.handler:
		"defeat_all":
			if objective.has("corpse_bell"):
				result["corpse_bell"] = {"character": objective.corpse_bell.character}
		"survive":
			# The catalog resolves these IDs into the runtime reserve queue.
			result["reserve_waves"] = objective.get("reserve_waves", []).duplicate(true)
			if objective.has("reserve_round"):
				result.reserve_waves.append({"round": int(objective.reserve_round),
					"placements": objective.reserve_placements.duplicate()})
		"sabotaged_bridge":
			result["hits"] = {}
			result["next_attacker"] = 1
		"treasure_noise", "warning_bell":
			result["noise"] = 0
		"ritual":
			result["held_turns"] = 0
		"stair_control":
			result["held_turns"] = 0
		"stair_pursuit":
			result["escaped"] = []
		"intervention":
			result["intervened"] = false
		"report_race":
			result["report_carrier"] = ""
			result["report_position"] = result.report
			result["guards_called"] = false
		"dragon_escort":
			if objective.get("two_tile", false):
				result["two_tile"] = true
			result["route_index"] = 0
			result["pending_channels"] = []
			result["channels_triggered"] = false
	return result


static func _zone(board: Dictionary, id: String) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for cell in board.zones[id]:
		cells.append(position(cell))
	return cells


static func position(value: Array) -> Vector2i:
	return Vector2i(int(value[0]), int(value[1]))
