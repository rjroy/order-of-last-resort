extends SceneTree

# Run: godot --headless --path games/company-of-unlikely-heroes --script res://tests/content/catalog_bundle_test.gd
const Catalog = preload("res://content/catalog.gd")
const Commissions = preload("res://expedition/commissions.gd")
const StoryChains = preload("res://expedition/story_chains.gd")
const RulesFixture = preload("res://tests/fixtures/rules_catalog.gd")
const Rules = preload("res://rules/rules.gd")
var failures: Array[String] = []


func _initialize() -> void:
	var loaded := Catalog.read_source(Catalog.DEFAULT_PATH)
	_check(not loaded.has("error"), "built-in manifest loads")
	if not loaded.has("error"):
		var defs: Dictionary = loaded.definitions
		_check(defs.missions.bridge_patrol.encounter == "road_patrol", "mission references assembled encounter")
		_check(defs.encounters.company_crossing.board == "bridge", "encounter references shared board")
		_check(not defs.encounters.company_crossing.has("deadline") \
			and not defs.missions.company_rescue.failures.any(func(failure): return failure.handler == "deadline"),
			"stock Ferryman rescue has no deadline")
		_check(defs.commission_settings.recruitment_roster == [
			"knight", "healer", "wizard", "alchemist", "rogue", "necromancer", "bard", "blacksmith"],
			"assembled commission eligibility retains all eight heroes in order")
		_check(not defs.has("adventures"), "built-in catalog has no fixed routes")
		var party := ["knight", "healer", "alchemist"]
		var encounter: Dictionary = defs.encounters[defs.missions.bridge_patrol.encounter]
		var expected_units := []
		for i in party.size():
			var slot: Array = encounter.party_slots[i]
			expected_units.append({"id": party[i], "character_id": party[i], "position": Vector2i(int(slot[0]), int(slot[1]))})
		for placement in encounter.placements:
			if placement.has("character"):
				var at: Array = placement.at
				expected_units.append({"id": placement.id, "character_id": placement.character,
					"position": Vector2i(int(at[0]), int(at[1]))})
		var deployed := Catalog.build(defs, "bridge_patrol", party)
		var actual_units := []
		for unit in deployed.get("units", []):
			actual_units.append({"id": unit.id, "character_id": unit.character_id, "position": unit.position})
		_check(actual_units == expected_units, "assembled party and encounter characters deploy in order and at authored positions")
		_check(deployed.objective.team == "enemies", "combat target team materializes its default")
		_check(Catalog.build(defs, "bridge_patrol").is_empty(), "company mission rejects omitted party")
		_check(Catalog.build(defs, "bridge_patrol", ["knight", "healer"]).is_empty(),
			"company mission rejects partial party")
		_check(Catalog.build(defs, "bridge_patrol", ["knight", "healer", "wizard", "alchemist"]).is_empty(),
			"company mission rejects oversized party")
		var fixed_defs: Dictionary = preload("res://tests/fixtures/rules_catalog.gd").add_fixed_escort(defs.duplicate(true))
		_check(not Catalog.build(fixed_defs, "test_escort").is_empty(), "custom fixed mission builds without party")
		_check(Catalog.build(fixed_defs, "test_escort", ["knight"]).is_empty(), "custom fixed mission rejects supplied party")
		_test_reachable_content(defs)
		_test_distinct_witness_cells(defs)
		_test_report_race_roles(defs)
		var brewer: Dictionary = Catalog.profile(defs, "alchemist")
		_check("alchemist_splash" not in brewer.get("abilities", [])
			and "knight_aura" not in brewer.get("abilities", [])
			and brewer.get("abilities", []) != Catalog.profile(defs, "healer").get("abilities", []),
			"alchemist has a distinct kit rather than the old splash-and-ward mix-in")
		var invalid := defs.duplicate(true)
		invalid.missions.bridge_patrol.tier = 0
		_check(not Catalog.validate(invalid).is_empty(), "tier must be positive")
		_test_full_catalog(defs)
		_test_full_catalog(fixed_defs)
		_test_custom_bundle(fixed_defs)
		_test_invalid_full_catalogs(defs)
	_test_duplicate_parts()
	_test_intervention_provider()
	var practice := Catalog.read_source("res://content/practice/catalog.json")
	_check(not practice.has("error") and practice.get("definitions", {}).get("missions", {}).has("founders_practice"),
		"separate practice manifest loads its encounter")
	for failure in failures:
		push_error("FAIL: " + failure)
	if failures.is_empty():
		print("PASS: catalog bundle")
	quit(1 if not failures.is_empty() else 0)


func _test_duplicate_parts() -> void:
	# Test-owned data exercises assembly before full-catalog validation.
	var prefix := "user://catalog_bundle_test_"
	var manifest := prefix + "manifest.json"
	var first := prefix + "first.json"
	var second := prefix + "second.json"
	_write(first, '{"characters":{"same":{}}}')
	_write(second, '{"characters":{"same":{}}}')
	_write(manifest, '{"parts":["catalog_bundle_test_first.json","catalog_bundle_test_second.json"]}')
	var result := Catalog.read_source(manifest)
	_check(result.has("error") and "Duplicate characters ID 'same'" in result.get("error", ""),
		"duplicate IDs across parts are rejected")
	for path in [manifest, first, second]:
		if DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) != OK:
			failures.append("could not remove test file " + path)


func _test_reachable_content(defs: Dictionary) -> void:
	var retained_missions := [
		"bridge_patrol", "company_rescue", "goblin_mob", "harpoon_squad", "unwelcome_guest",
		"shield_wall", "wrong_side_of_the_door", "cowardly_captain", "explosive_situation",
		"bridge_is_out", "last_wagon", "duelists", "great_sheep_escape", "odd_couple",
		"unfortunate_healer", "dont_wake_the_giant", "hold_the_line", "last_one_standing",
		"unfortunate_ritual", "mirror_company",
	]
	for mission in retained_missions:
		_check(defs.missions.has(mission), "retained mission is assembled: " + mission)
	var story_destinations := [
		"unreasonable_eviction", "modest_retirement", "empty_mountain", "one_last_flight",
	]
	for mission in story_destinations:
		_check(defs.missions.has(mission), "story destination is assembled: " + mission)
		_check(not defs.mission_reports.get(mission, {}).get("destination_descriptors", []).is_empty(),
			"story destination has a replay report: " + mission)
	var standalone_missions := ["preventing_a_tragedy", "source_of_the_powder", "learning_the_truth",
		"noble_villainy", "bringing_this_to_an_beginning"]
	for mission in defs.missions:
		if mission not in standalone_missions:
			_check(defs.mission_reports.has(mission), "shipped mission has a commission report: " + mission)
	_check(defs.missions.has("preventing_a_tragedy"), "standalone confrontation is assembled")
	_check(not defs.mission_reports.has("preventing_a_tragedy"), "standalone confrontation has no commission report")
	_check(not StoryChains.destination_owners(defs).has("preventing_a_tragedy"),
		"standalone confrontation has no story owner")
	_check(not Commissions.valid_offer(defs, {"destination_id": "preventing_a_tragedy",
		"length": 5, "seed": 1, "description": "Fixture offer"}),
		"standalone confrontation cannot be an ordinary offer")
	_check(defs.missions.has("source_of_the_powder"), "standalone market mission is assembled")
	_check(not defs.mission_reports.has("source_of_the_powder"), "standalone market mission has no commission report")
	_check(not StoryChains.destination_owners(defs).has("source_of_the_powder"),
		"standalone market mission has no story owner")
	_check(not Commissions.valid_offer(defs, {"destination_id": "source_of_the_powder",
		"length": 5, "seed": 1, "description": "Fixture offer"}),
		"standalone market mission cannot be an ordinary offer")
	_check(defs.missions.has("learning_the_truth"), "standalone report mission is assembled")
	_check(not defs.mission_reports.has("learning_the_truth"), "standalone report mission has no commission report")
	_check(not StoryChains.destination_owners(defs).has("learning_the_truth"),
		"standalone report mission has no story owner")
	_check(not Commissions.valid_offer(defs, {"destination_id": "learning_the_truth",
		"length": 5, "seed": 1, "description": "Fixture offer"}),
		"standalone report mission cannot be an ordinary offer")
	_check(defs.missions.has("noble_villainy"), "standalone stair mission is assembled")
	_check(not defs.mission_reports.has("noble_villainy"), "standalone stair mission has no commission report")
	_check(not StoryChains.destination_owners(defs).has("noble_villainy"),
		"standalone stair mission has no story owner")
	_check(not Commissions.valid_offer(defs, {"destination_id": "noble_villainy",
		"length": 5, "seed": 1, "description": "Fixture offer"}),
		"standalone stair mission cannot be an ordinary offer")
	_check(defs.missions.has("bringing_this_to_an_beginning"), "standalone pursuit mission is assembled")
	_check(not defs.mission_reports.has("bringing_this_to_an_beginning"),
		"standalone pursuit mission has no commission report")
	_check(not StoryChains.destination_owners(defs).has("bringing_this_to_an_beginning"),
		"standalone pursuit mission has no story owner")
	_check(not Commissions.valid_offer(defs, {"destination_id": "bringing_this_to_an_beginning",
		"length": 5, "seed": 1, "description": "Fixture offer"}),
		"standalone pursuit mission cannot be an ordinary offer")
	var encounters := {}
	for mission in defs.missions.values():
		encounters[mission.encounter] = true
	for encounter in defs.encounters:
		_check(encounters.has(encounter), "shipped encounter is reachable: " + encounter)
	for retired in ["ferryman", "extra_knight", "necromancer_wave"]:
		_check(not defs.missions.has(retired), "retired fixture is not shipped: " + retired)
	_check(defs.missions.has("company_rescue") and defs.characters.has("ferryman"),
		"company rescue and its ferryman character remain available")
	var placements: Array = defs.encounters[defs.missions.company_rescue.encounter].placements
	_check(placements.any(func(placement): return placement.get("character") == "ferryman"),
		"company rescue still places the ferryman")


func _test_distinct_witness_cells(defs: Dictionary) -> void:
	var control := defs.duplicate(true)
	var control_errors := Catalog.validate(control)
	_check(control_errors.is_empty(), "Witness cell validation control is valid: " + str(control_errors))
	var invalid := control.duplicate(true)
	invalid.boards.powder_market.locations.meeting = invalid.boards.powder_market.locations.watch.duplicate()
	var errors := Catalog.validate(invalid)
	_check(not errors.is_empty(), "Witness watch and meeting locations cannot resolve to the same cell")


func _test_report_race_roles(defs: Dictionary) -> void:
	var control := defs.duplicate(true)
	var baseline := Catalog.validate(control)
	_check(baseline.is_empty(), "Report race catalog control is valid: " + str(baseline))
	var inert := control.duplicate(true)
	var objective: Dictionary = inert.missions.learning_the_truth.objective
	var encounter: Dictionary = inert.encounters[inert.missions.learning_the_truth.encounter]
	var bailiff_character := ""
	for placement in encounter.placements:
		if placement.get("id") == objective.subject:
			bailiff_character = placement.get("character", "")
			break
	_check(not bailiff_character.is_empty(), "Report race control identifies the Bailiff profile")
	if not bailiff_character.is_empty():
		inert.characters[bailiff_character]["behavior"] = "hold"
		var errors := Catalog.validate(inert)
		var diagnostic := "\n".join(errors).to_lower()
		_check(errors.size() == 1 and ("missions.learning_the_truth.objective.subject" in diagnostic
			or bailiff_character.to_lower() in diagnostic),
			"Report race rejects a Bailiff whose effective behavior is hold")
	var friendly := control.duplicate(true)
	friendly.missions.learning_the_truth.objective.guard_character = "knight"
	var guard_errors := Catalog.validate(friendly)
	var guard_diagnostic := "\n".join(guard_errors).to_lower()
	_check(guard_errors.size() == 1 and "missions.learning_the_truth.objective.guard_character" in guard_diagnostic,
		"Report race rejects a friendly hero as the guard character")


func _test_intervention_provider() -> void:
	# Test-owned catalog and participants, independent of the shipped mission.
	var defs: Dictionary = RulesFixture.definitions()
	for profile in defs.classes.values():
		profile.erase("behavior")
	defs.missions.fixture.failures = [{"handler": "party_wiped", "event": "Party lost"}]
	defs.encounters.fixture.placements.append({"id": "guard", "character": "harpooner", "at": [7, 1]})
	defs.boards.fixture.locations.exit = [0, 2]
	defs.missions.fixture.objective = {"handler": "intervention", "subject": "civilian",
		"protected": "harpooner", "guard": "guard", "exit": "exit", "text": "Intervene or escort.",
		"victory_text": "Won.", "defeat_text": "Lost.", "victory_event": "Won."}
	defs.abilities["intervene"] = {"label": "Intervene", "help": "Intervene nearby.",
		"handler": "intervene", "params": {}, "targeting": {"kind": "entity", "range": 1}}
	var baseline := Catalog.validate(defs)
	_check(baseline.is_empty(), "controlled intervention provider is valid: " + str(baseline))
	var state := Rules.new().new_game(defs, "fixture")
	_check(not state.is_empty(), "controlled intervention fixture opens")
	if not state.is_empty():
		var targets := Rules.new().targets(state, "knight", "intervene")
		_check(targets.any(func(target: Dictionary) -> bool: return target.get("id") == "civilian"),
			"valid Intervene provider targets the adjacent civilian")
	var civilian_only := defs.duplicate(true)
	civilian_only.abilities.intervene.targeting["teams"] = ["civilian"]
	var control_errors := Catalog.validate(civilian_only)
	_check(control_errors.is_empty(), "civilian-only provider with civilian subject validates: " + str(control_errors))
	var excluded_subject := civilian_only.duplicate(true)
	for placement in excluded_subject.encounters.fixture.placements:
		if placement.id == "civilian":
			placement.character = "harpooner"
	var subject_errors := Catalog.validate(excluded_subject)
	var subject_diagnostic := "\n".join(subject_errors).to_lower()
	_check(subject_errors.size() == 1 and "missions.fixture.objective.subject" in subject_diagnostic
		and "civilian" in subject_diagnostic,
		"non-civilian intervention subject is rejected with a subject diagnostic")
	var absent := defs.duplicate(true)
	absent.abilities.erase("intervene")
	var absent_errors := "\n".join(Catalog.validate(absent)).to_lower()
	_check("intervene" in absent_errors, "missing reserved Intervene provider is rejected with a relevant diagnostic")
	for variant in ["absent", "too_far"]:
		var invalid := defs.duplicate(true)
		if variant == "absent":
			invalid.abilities.intervene.targeting.erase("range")
		else:
			invalid.abilities.intervene.targeting.range = 2
		var errors := "\n".join(Catalog.validate(invalid)).to_lower()
		_check("intervene" in errors and "range" in errors,
			"Intervene " + variant + " range is rejected with a relevant diagnostic")
	var excluded_team := defs.duplicate(true)
	excluded_team.abilities.intervene.targeting["teams"] = ["heroes"]
	var team_errors := "\n".join(Catalog.validate(excluded_team)).to_lower()
	_check("intervene" in team_errors and ("teams" in team_errors or "targeting" in team_errors),
		"Intervene provider excluding the civilian team is rejected with a relevant diagnostic")
	var excluded_capability := defs.duplicate(true)
	excluded_capability.abilities.intervene.targeting["capabilities"] = ["commandable"]
	var capability_errors := "\n".join(Catalog.validate(excluded_capability)).to_lower()
	_check("intervene" in capability_errors and ("capabilities" in capability_errors or "targeting" in capability_errors),
		"Intervene provider requiring a capability the civilian lacks is rejected with a relevant diagnostic")


func _test_full_catalog(defs: Dictionary) -> void:
	defs = defs.duplicate(true)
	defs.erase("story_chains")
	preload("res://tests/fixtures/controlled_commission.gd").remove_story_reward_reports(defs)
	var path := "user://catalog_bundle_test_full.json"
	_write(path, JSON.stringify(defs))
	var result := Catalog.read_source(path)
	_check(not result.has("error") and result.get("definitions", {}) == defs,
		"full catalog input remains supported")
	if DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) != OK:
		failures.append("could not remove test file " + path)


func _test_custom_bundle(defs: Dictionary) -> void:
	defs = defs.duplicate(true)
	defs.erase("story_chains")
	preload("res://tests/fixtures/controlled_commission.gd").remove_story_reward_reports(defs)
	var manifest := "user://catalog_bundle_test_custom_manifest.json"
	var part := "user://catalog_bundle_test_custom_part.json"
	_write(part, JSON.stringify(defs))
	_write(manifest, '{"parts":["catalog_bundle_test_custom_part.json"]}')
	var result := Catalog.read_source(manifest)
	_check(not result.has("error") and result.get("definitions", {}) == defs,
		"custom bundle preserves fixed encounter definitions")
	if not result.has("error"):
		_check(not Catalog.build(result.definitions, "test_escort").is_empty(),
			"custom bundle fixed encounter builds")
	for path in [manifest, part]:
		if DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) != OK:
			failures.append("could not remove test file " + path)


func _test_invalid_full_catalogs(defs: Dictionary) -> void:
	defs = defs.duplicate(true)
	defs.erase("story_chains")
	preload("res://tests/fixtures/controlled_commission.gd").remove_story_reward_reports(defs)
	var path := "user://catalog_bundle_test_invalid.json"
	var invalid := defs.duplicate(true)
	invalid.encounters.road_patrol.party_slots.append([0, 0])
	_check_full_error(path, invalid, "must have exactly 3 party slots", "inconsistent commission slots")
	invalid = defs.duplicate(true)
	invalid.missions.company_rescue.failures.append({"handler": "deadline", "event": "Fixture deadline"})
	invalid.encounters.company_crossing.deadline = 0
	_check_full_error(path, invalid, "deadline failure requires a positive encounter deadline", "zero deadline failure")
	invalid.encounters.company_crossing.erase("deadline")
	_check_full_error(path, invalid, "deadline failure requires a positive encounter deadline", "absent deadline failure")
	invalid = defs.duplicate(true)
	invalid.missions.bridge_patrol.objective.handler = []
	_check_full_error(path, invalid, "missions.bridge_patrol.objective.handler: expected one of", "malformed objective handler")
	if DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) != OK:
		failures.append("could not remove test file " + path)


func _check_full_error(path: String, defs: Dictionary, diagnostic: String, message: String) -> void:
	_write(path, JSON.stringify(defs))
	var result := Catalog.read_source(path)
	_check(result.has("error") and diagnostic in result.get("error", ""), message + " returns a diagnostic")


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		failures.append("could not write test file " + path)
	else:
		file.store_string(text)


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
