extends SceneTree

## Export a small, story-free external commission catalog for test_guild_location.py.
const RulesCatalog = preload("res://tests/fixtures/rules_catalog.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not args[0].is_absolute_path():
		printerr("Expected an absolute output path for the guild location fixture.")
		quit(1)
		return
	var file := FileAccess.open(args[0], FileAccess.WRITE)
	if file == null:
		printerr("Could not open the guild location fixture: " + args[0])
		quit(1)
		return
	var written := file.store_string(JSON.stringify(_definitions()))
	file.close()
	if not written:
		printerr("Could not write the guild location fixture: " + args[0])
	quit(0 if written else 1)


func _definitions() -> Dictionary:
	var defs := RulesCatalog.definitions()
	var encounter: Dictionary = defs.encounters.fixture
	encounter.party_slots = encounter.placements.slice(0, 3).map(func(p: Dictionary) -> Array: return p.at)
	encounter.placements = encounter.placements.slice(3)
	var mission: Dictionary = defs.missions.fixture
	mission.failures.append({"handler": "party_wiped", "event": "Party lost"})
	defs.commission_settings = {"recruitment_roster": ["knight", "healer", "wizard"]}
	defs.mission_kinds = {}
	defs.mission_reports = {}
	# Untiered commissions need two road kinds and three distinct destinations.
	for index in range(2):
		var kind := "test_kind_%d" % index
		defs.mission_kinds[kind] = {"label": kind, "descriptors": ["Fixture clue"]}
		var id := "road_%d" % index
		defs.missions[id] = mission
		defs.mission_reports[id] = {"kind": kind, "descriptors": ["Fixture road"]}
	for index in range(3):
		var id := "destination_%d" % index
		defs.missions[id] = mission
		defs.mission_reports[id] = {"kind": "test_kind_%d" % (index % 2),
			"descriptors": ["Fixture report"], "destination_descriptors": ["Fixture destination"]}
	return defs
