extends SceneTree

const Catalog = preload("res://content/catalog.gd")
const Rules = preload("res://rules/rules.gd")
const Runner = preload("res://tools/road_balance/road_playtester.gd")
const Progression = preload("res://guild/guild_progression.gd")
const STANDALONE = ["no_room_to_swing", "last_crate_on_the_road", "longbows_blind_spot",
	"friars_last_favor", "wrong_twin", "hired_hammer", "borrowed_armor",
	"empty_helmets", "very_long_spear", "big_windup"]
const PARTY_MISSIONS = ["duelists", "harpoon_squad"]


func _initialize() -> void:
	var suite := "pilot"
	var path := ""
	var round_limit := 0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--suite="):
			suite = arg.trim_prefix("--suite=")
		elif arg.begins_with("--report="):
			path = arg.trim_prefix("--report=")
		elif arg.begins_with("--round-limit="):
			var value := arg.trim_prefix("--round-limit=")
			if not value.is_valid_int() or int(value) < 1:
				_fail("Round limit must be a positive integer")
				return
			round_limit = int(value)
		else:
			_fail("Unknown option: " + arg)
			return
	if suite not in ["pilot", "catalog", "destination", "party"] or path.is_empty():
		_fail("Supply --suite=pilot|catalog|destination|party and --report=<JSON path>")
		return
	if round_limit == 0:
		round_limit = 25 if suite == "party" else (20 if suite == "destination" else 12)
	if FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path):
		_fail("Report destination already exists: " + path)
		return
	var defs: Dictionary = Catalog.read_default()
	if defs.is_empty():
		_fail("Unable to load stock catalog")
		return
	var cases: Array = []
	if suite == "pilot":
		for mission in ["big_windup", "big_windup_t3", "big_windup_t4", "big_windup_t5"]:
			if not _cases(cases, defs, mission, "catalog", round_limit):
				return
		for mission in ["bridge_patrol", "explosive_situation"]:
			if not _cases(cases, defs, mission, "reference", round_limit):
				return
	elif suite == "destination":
		var ids: Array = []
		for id in defs.mission_reports:
			if defs.mission_reports[id].has("destination_descriptors"):
				ids.append(id)
		ids.sort()
		for id in ids:
			if not _cases(cases, defs, id, "catalog", round_limit, true):
				return
	elif suite == "party":
		if not _party_cases(cases, defs, round_limit):
			return
	else:
		var selected := {}
		for id in defs.mission_reports:
			if not defs.mission_reports[id].has("destination_descriptors"):
				selected[id] = true
		for id in STANDALONE:
			selected[id] = true
		# Only variants of the in-scope roots, not destinations or unrelated missions.
		var roots := selected.duplicate()
		for id in defs.missions:
			var base_id: String = defs.missions[id].get("base_mission_id", "")
			if roots.has(base_id):
				selected[id] = true
		var ids: Array = selected.keys()
		ids.sort()
		for id in ids:
			if not _cases(cases, defs, id, "catalog", round_limit):
				return
	if FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path):
		_fail("Report destination appeared during simulation: " + path)
		return
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_fail("Cannot write report: " + path)
		return
	file.store_string(JSON.stringify({"suite": suite, "round_limit": round_limit, "cases": cases}, "\t"))
	if file.get_error() != OK:
		_fail("Failed writing report: " + path)
		return
	file.close()
	print("Wrote %d cases to %s" % [cases.size(), path])
	quit(0)


func _cases(cases: Array, defs: Dictionary, mission: String, variant: String,
		round_limit: int, fresh_kits := false) -> bool:
	var rules := Rules.new()
	var runner := Runner.new()
	for roster in [["knight", "healer", "wizard"], ["knight", "alchemist", "bard"]]:
		if not _roster_cases(cases, defs, mission, variant, round_limit, roster,
				[false, true], ["wizard_first", "forecast_first", "objective_first"] if fresh_kits
				else ["wizard_first", "forecast_first"], fresh_kits, rules, runner):
			return false
	return true


func _party_cases(cases: Array, defs: Dictionary, round_limit: int) -> bool:
	var roster: Variant = defs.get("commission_settings", {}).get("recruitment_roster")
	if not roster is Array or roster.size() < 3:
		_fail("Party suite requires a stock recruitment roster with at least three heroes")
		return false
	var seen := {}
	for id in roster:
		if not id is String or id.is_empty() or seen.has(id):
			_fail("Party suite recruitment roster must contain distinct nonempty hero IDs")
			return false
		seen[id] = true
		if Progression.fresh_kit(defs, id).is_empty():
			_fail("Hero '%s' has no valid starting guild kit" % id)
			return false
	for mission in PARTY_MISSIONS:
		if not defs.get("missions", {}).has(mission):
			_fail("Party suite mission '%s' is missing" % mission)
			return false
	var rules := Rules.new()
	var runner := Runner.new()
	for mission in PARTY_MISSIONS:
		print("Running party suite: %s" % mission)
		for first in roster:
			for second in roster:
				for third in roster:
					if first == second or first == third or second == third:
						continue
					if not _roster_cases(cases, defs, mission, "catalog", round_limit,
							[first, second, third], [false], ["forecast_first"], true, rules, runner, true):
						return false
	return true


func _roster_cases(cases: Array, defs: Dictionary, mission: String, variant: String,
		round_limit: int, roster: Array, wound_states: Array, policies: Array,
		fresh_kits: bool, rules, runner, full_health := false) -> bool:
	for wounded in wound_states:
		var state: Dictionary = Rules.open_mission(defs, mission, roster)
		if state.is_empty():
			_fail("Cannot open %s with %s" % [mission, str(roster)])
			return false
		if fresh_kits:
			var kits := {}
			for id in roster:
				var kit := Progression.fresh_kit(defs, id)
				if kit.is_empty():
					_fail("Hero '%s' has no valid starting guild kit" % id)
					return false
				kits[id] = kit
				state.orders[id] = kit.default_order
			state["_guild"] = Catalog.FrozenCatalog.new({"kits": kits})
		if full_health:
			for id in roster:
				var heroes: Array = state.units.filter(func(unit): return unit.id == id)
				if heroes.size() != 1:
					_fail("Cannot deploy hero '%s' in %s" % [id, mission])
					return false
				heroes[0].hp = heroes[0].max_hp
		if wounded:
			for unit in state.units:
				if unit.id in roster:
					unit.hp = maxi(1, unit.hp - 2)
		var opening: Array = []
		for unit in state.units:
			opening.append({"id": unit.id, "character_id": unit.character_id,
				"position": unit.position, "hp": unit.hp, "max_hp": unit.max_hp})
		for policy in policies:
			# Without a Wizard, wizard_first falls back to forecast_first.
			if policy == "wizard_first" and "wizard" not in roster:
				continue
			var result: Dictionary = runner.run_case(rules, state, policy, round_limit)
			if result.has("error"):
				_fail("%s: %s" % [mission, result.error])
				return false
			cases.append({"mission": mission, "variant": variant, "roster": roster,
				"wounded": wounded, "opening": opening, "orders": state.orders,
				"settings": _settings(state), "tier": defs.missions[mission].get("tier"),
				"policy": policy, "result": result})
	return true


func _settings(state: Dictionary) -> Dictionary:
	var defs: Dictionary = state.catalog.defs
	var heal: Dictionary = defs.abilities.get("healer_heal", {})
	var aura: Dictionary = defs.abilities.get("knight_aura", {})
	var aura_id: String = aura.get("params", {}).get("status", "")
	var aura_params: Dictionary = defs.statuses.get(aura_id, {}).get("params", {})
	var aura_cap := int(aura_params.get("max_reflect_damage_per_round", -1))
	var settings := {
		"heal_amount": heal.get("params", {}).get("amount"),
		"heal_range": heal.get("targeting", {}).get("range"),
		"aura_cap": aura_cap if aura_cap >= 0 else "uncapped",
	}
	var windups := {}
	for unit in state.units:
		var profile: Dictionary = Catalog.profile(defs, unit.character_id)
		for trait_spec in profile.get("traits", []):
			if trait_spec.get("kind") == "big_windup":
				windups[unit.id] = trait_spec.damage
	if not windups.is_empty():
		settings["windup_hit_damage"] = windups
	return settings


func _fail(message: String) -> void:
	printerr("ERROR: " + message)
	quit(1)
