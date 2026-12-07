extends SceneTree

# Run: godot --headless --path games/company-of-unlikely-heroes --script res://tests/guild/guild_profile_test.gd
const PROFILE_SCRIPT := "res://guild/guild_profile.gd"
const GUILD_NAME := "The Test Company"
const INITIAL_SEED := 147258
const RENEWED_SEED := 369121
const FOUNDERS := ["knight", "healer", "wizard"]
const LEGACY_ROSTER := ["knight", "healer", "wizard", "alchemist", "rogue", "necromancer", "bard"]

var failures: Array[String] = []
var profile_store: Script
var completed: Dictionary = {}


func _initialize() -> void:
	var expected_dir := OS.get_environment("TEST_EXPECTED_USER_DIR")
	if not expected_dir.is_empty() and (OS.get_user_data_dir().simplify_path() != expected_dir.simplify_path()
			or ProjectSettings.globalize_path("user://").simplify_path().trim_suffix("/") != expected_dir.simplify_path().trim_suffix("/")):
		printerr("Refusing fixture with unexpected user data directory: " + OS.get_user_data_dir())
		quit(1)
		return
	if not ResourceLoader.exists(PROFILE_SCRIPT):
		_check(false, "Missing guild_profile.gd")
	else:
		profile_store = load(PROFILE_SCRIPT)
		var args := OS.get_cmdline_user_args()
		if args.size() == 2 and args[0] == "--check-relaunch":
			_check_profile(_load_profile(args[1]), INITIAL_SEED, "Relaunched process")
		elif args.size() == 2 and args[0] == "--check-write-failure":
			var original := _load_profile(args[1])
			_check_profile(original, INITIAL_SEED, "Before limited write")
			var result: Dictionary = profile_store.call("renew", args[1], original, RENEWED_SEED)
			_check(result.has("error"), "Limited write reports an error: " + str(result))
			var message: String = result.get("error", "")
			_check(message.begins_with("Could not write profile") or message.begins_with("Written profile did not match"),
				"Limited write fails during writing or verification: " + str(result))
			_check_profile(_load_profile(args[1]), INITIAL_SEED, "After limited write")
		else:
			_test_complete_copy_comparison()
			_test_profile()
			_check(completed.get("profile", false), "Profile test body completed")
	if failures.is_empty():
		print("PASS: guild profile")
	else:
		for failure in failures:
			push_error("FAIL: " + failure)
	quit(0 if failures.is_empty() else 1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _test_complete_copy_comparison() -> void:
	var full := {"ok": true, "length": 4, "bytes": PackedByteArray([1, 2, 3, 4])}
	var short := {"ok": true, "length": 4, "bytes": PackedByteArray([1, 2])}
	var short_copy := {"ok": true, "length": 4, "bytes": PackedByteArray([1, 2])}
	var empty := {"ok": true, "length": 0, "bytes": PackedByteArray()}
	var failed := {"ok": false}
	_check(short.bytes == short_copy.bytes, "Old byte-only comparison accepts matching truncated reads")
	_check(not profile_store._complete_copies_match(short, short_copy),
		"Matching truncated source and copy are rejected")
	_check(not profile_store._complete_copies_match(short, full),
		"Truncated source is rejected")
	_check(not profile_store._complete_copies_match(full, short),
		"Truncated staged or published copy is rejected")
	_check(not profile_store._complete_copies_match(failed, empty),
		"Read failure is not mistaken for an empty file")
	_check(not profile_store._complete_copies_match(empty, empty), "Empty guild copies are rejected")
	_check(profile_store._complete_copies_match(full, full), "Complete matching copies match")
	var different := {"ok": true, "length": 4, "bytes": PackedByteArray([1, 2, 3, 5])}
	_check(not profile_store._complete_copies_match(full, different), "Different complete copies do not match")


func _remove_profile_fixture(path: String, required := false) -> void:
	if required:
		_check(FileAccess.file_exists(path), "Disposable profile exists for cleanup: " + path)
	for owned_path in [path, path + ".backup"]:
		if FileAccess.file_exists(owned_path):
			_check(DirAccess.remove_absolute(ProjectSettings.globalize_path(owned_path)) == OK,
				"Remove disposable profile file " + owned_path)


func _load_profile(path: String) -> Dictionary:
	return profile_store.call("load_profile", path)


func _check_profile(profile: Dictionary, seed_value: int, label: String) -> void:
	_check(profile.get("name") == GUILD_NAME and profile.get("board_seed") == seed_value,
		label + ": expected guild identity and board seed; got " + str(profile))


func _check_roster(profile: Dictionary, expected: Array, label: String) -> void:
	var roster: Variant = profile.get("recruited_ids")
	_check(roster is Array, label + ": profile exposes recruited_ids: " + str(profile))
	if roster is Array:
		var actual: Array = roster.duplicate()
		var wanted := expected.duplicate()
		actual.sort()
		wanted.sort()
		_check(actual == wanted, label + ": expected roster " + str(wanted) + "; got " + str(actual))


func _check_zero_points(profile: Dictionary, label: String, expected_purchases: Array = []) -> void:
	_check(profile.has("points") and profile.get("points") == 0,
		label + ": no points are invented: " + str(profile))
	_check(profile.get("purchased_ids") is Array and profile.get("purchased_ids") == expected_purchases,
		label + ": only expected entitlements are recorded: " + str(profile))
	_check(profile.get("board_generation") is int and profile.get("board_generation", -1) >= 0,
		label + ": profile exposes a nonnegative board generation: " + str(profile))


func _check_renewed_progression(before: Dictionary, after: Dictionary, label: String) -> void:
	for key in ["recruited_ids", "points", "purchased_ids"]:
		_check(before.has(key) and after.has(key) and before[key] == after[key],
			label + ": renewal preserves " + key)
	var previous_generation: Variant = before.get("board_generation")
	var next_generation: Variant = after.get("board_generation")
	_check(previous_generation is int and next_generation is int,
		label + ": renewal exposes board generations")
	if previous_generation is int and next_generation is int:
		_check(next_generation == previous_generation + 1,
			label + ": renewal increments board generation exactly once")


func _test_profile() -> void:
	# A unique test-owned file avoids touching any player's real profile or parallel test.
	var path := "user://guild_profile_test_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	_check(_load_profile(path).is_empty(), "Missing profile loads as an empty dictionary")
	for blank in ["", " ", "\t\n"]:
		var rejected: Dictionary = profile_store.call("create", path, blank, INITIAL_SEED)
		_check(rejected.has("error"), "Blank guild name is rejected: " + str(blank))
		_check(_load_profile(path).is_empty(), "Rejected name does not create a profile")

	var created: Dictionary = profile_store.call("create", path, GUILD_NAME, INITIAL_SEED)
	_check_profile(created, INITIAL_SEED, "Created profile")
	_check_roster(created, FOUNDERS, "Fresh profile")
	_check_zero_points(created, "Fresh profile")
	var reloaded := _load_profile(path)
	_check_profile(reloaded, INITIAL_SEED, "Reloaded profile before an outing")
	_check(reloaded == created, "Creation round-trips every progression field")

	_test_write_failure(path)
	_check(completed.get("write_failure", false), "Write failure test completed or was skipped")
	_test_unicode_and_int64()
	_check(completed.get("unicode", false), "Unicode and int64 test completed")
	_test_invalid_versions()
	_check(completed.get("versions", false), "Invalid versions test completed")
	_test_legacy_migration()
	_check(completed.get("migration", false), "Legacy migration test completed")
	_test_v2_preference()
	_test_honors_schema()
	_test_honors_return()
	_test_honors_catalog()
	_test_honors_catalog_rows()
	_test_honors_mutations()
	_test_vignette_catchup()

	# Launch a new Godot process, rather than relying on a cached in-memory dictionary.
	var output: Array = []
	var exit_code := OS.execute(OS.get_executable_path(), [
		"--headless", "--path", ProjectSettings.globalize_path("res://"),
		"--script", "res://tests/guild/guild_profile_test.gd", "--", "--check-relaunch", path
	], output, true)
	_check(exit_code == 0, "Profile survives a process relaunch: " + str(output))

	var unchanged := _load_profile(path)
	_check_profile(unchanged, INITIAL_SEED, "Loading again does not refresh the board")
	# Renewal must preserve all progression while replacing the board seed.
	var renewed: Dictionary = profile_store.call("renew", path, unchanged, RENEWED_SEED)
	_check_profile(renewed, RENEWED_SEED, "Renewal after return")
	_check_renewed_progression(unchanged, renewed, "Renewal after return")
	_check(_load_profile(path) == renewed, "Renewed progression survives disk round-trip")
	var before_stale := FileAccess.get_file_as_bytes(path)
	var stale: Dictionary = profile_store.call("renew", path, unchanged, INITIAL_SEED)
	_check(stale.has("error"), "Stale profile cannot overwrite a newer update")
	_check(FileAccess.get_file_as_bytes(path) == before_stale, "Stale update leaves file unchanged")

	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_check(false, "Could not write corrupt profile fixture")
	else:
		file.store_string("{ invalid json")
		file.close()
		_check(_load_profile(path).has("error"), "Corrupt profile reports an error")
		var rejected_create: Dictionary = profile_store.call("create", path, GUILD_NAME, INITIAL_SEED)
		_check(rejected_create.has("error"), "Create does not overwrite a corrupt profile")
		var rejected_renew: Dictionary = profile_store.call("renew", path, renewed, INITIAL_SEED)
		_check(rejected_renew.has("error"), "Renew does not overwrite a corrupt profile")
		_check(FileAccess.get_file_as_string(path) == "{ invalid json", "Corrupt file remains available for recovery")

	_remove_profile_fixture(path)
	completed["profile"] = true


func _test_write_failure(path: String) -> void:
	if OS.get_name() != "Linux" or not FileAccess.file_exists("/bin/bash"):
		print("SKIP: write failure regression requires Linux and /bin/bash")
		completed["write_failure"] = true
		return
	var output: Array = []
	var original_bytes := FileAccess.get_file_as_bytes(path)
	# The child inherits the ignored SIGXFSZ and a zero-byte file size limit.
	# Positional arguments avoid interpolating test paths into shell code.
	var exit_code := OS.execute("/bin/bash", [
		"-c", "trap '' XFSZ; ulimit -f 0 || exit 77; exec \"$@\"", "guild-profile-test",
		OS.get_executable_path(), "--headless", "--path", ProjectSettings.globalize_path("res://"),
		"--script", "res://tests/guild/guild_profile_test.gd", "--", "--check-write-failure", path
	], output, true)
	if exit_code == 77:
		print("SKIP: could not set file size limit")
		completed["write_failure"] = true
		return
	_check(exit_code == 0, "Failed write preserves profile: " + str(output))
	_check_profile(_load_profile(path), INITIAL_SEED, "Profile preserved after failed write")
	_check(FileAccess.get_file_as_bytes(path) == original_bytes, "Failed write preserves original bytes")
	var absolute_path := ProjectSettings.globalize_path(path)
	var directory := DirAccess.open(absolute_path.get_base_dir())
	if directory == null:
		_check(false, "Could not inspect profile directory for temporary files")
		return
	for entry in directory.get_files():
		_check(not entry.begins_with(absolute_path.get_file() + ".tmp."),
			"Failed write leaves no temporary file: " + entry)
	completed["write_failure"] = true


func _test_unicode_and_int64() -> void:
	var path := "user://guild_profile_unicode_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	var expected := {"name": "Étoile 雪 🐉", "board_seed": 9223372036854775807}
	var created: Dictionary = profile_store.call("create", path, expected["name"], expected["board_seed"])
	_check(created.get("name") == expected["name"] and created.get("board_seed") == expected["board_seed"],
		"Unicode and maximum int64 creation: " + str(created))
	_check(_load_profile(path) == created, "Unicode and maximum int64 reload")
	var renewed: Dictionary = profile_store.call("renew", path, created, -9223372036854775807 - 1)
	_check(renewed.get("name") == expected["name"] and renewed.get("board_seed") == -9223372036854775807 - 1,
		"Minimum int64 renewal: " + str(renewed))
	_check_renewed_progression(created, renewed, "Unicode profile renewal")
	_check(_load_profile(path) == renewed, "Unicode and minimum int64 reload")
	_remove_profile_fixture(path)
	completed["unicode"] = true


func _test_invalid_versions() -> void:
	var path := "user://guild_profile_versions_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	var current_version: int = profile_store.get_script_constant_map().get("FORMAT_VERSION", 1)
	_check(current_version > 1, "Progression uses a new profile format version")
	for version in ["1", true, [], {}, null, 1.5, current_version + 1]:
		var contents := JSON.stringify({"version": version, "name": GUILD_NAME, "board_seed": str(INITIAL_SEED)})
		var file := FileAccess.open(path, FileAccess.WRITE)
		if file == null:
			_check(false, "Could not write invalid version fixture")
			return
		file.store_string(contents)
		file.close()
		_check(_load_profile(path).has("error"), "Invalid version reports error: " + str(version))
		var created: Dictionary = profile_store.call("create", path, GUILD_NAME, INITIAL_SEED)
		_check(created.has("error"), "Invalid version cannot be overwritten by create")
		var renewed: Dictionary = profile_store.call("renew", path,
			{"name": GUILD_NAME, "board_seed": INITIAL_SEED}, RENEWED_SEED)
		_check(renewed.has("error"), "Invalid version cannot be overwritten by renew")
		_check(FileAccess.get_file_as_string(path) == contents, "Invalid version file remains unchanged")
	_remove_profile_fixture(path, true)
	completed["versions"] = true


func _test_honors_return() -> void:
	var path := "user://guild_honors_return_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	var defs: Dictionary = preload("res://content/catalog.gd").read_default()
	var commissions: Script = load("res://expedition/commissions.gd")
	var adventure: Script = load("res://expedition/adventure.gd")
	var rules: RefCounted = load("res://rules/rules.gd").new()
	var profile: Dictionary = profile_store.call("create", path, GUILD_NAME, INITIAL_SEED)
	profile = profile_store.call("prepare_story_board", path, profile, defs)
	if profile.has("error"):
		_check(false, "Honors return fixture prepares a board")
		_remove_profile_fixture(path)
		return
	var disk: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	disk.version = 6
	disk.guild_record.enemy_kills = {"goblin": "9"}
	disk.guild_record.completed_outings = [
		{"hero_ids": ["healer", "knight", "wizard"], "count": "2"}]
	disk["guild_honors"] = {"earned_ids": ["goblin_slayer_1"], "equipped_title_id": "goblin_slayer_1"}
	_write_fixture(path, disk)
	profile = _load_profile(path)
	if profile.has("error"):
		_check(false, "Honors return fixture loads v6")
		_remove_profile_fixture(path)
		return
	var board: Array = commissions.call("guild_board", defs, profile)
	if board.is_empty():
		_check(false, "Honors return fixture has an offer")
		_remove_profile_fixture(path)
		return
	var run: Dictionary = adventure.call("start_guild_commission", defs, board[0], FOUNDERS, profile, {}, 444)
	if run.get("phase") != "route" or run.get("reports", []).is_empty():
		_check(false, "Honors return fixture starts a route")
		_remove_profile_fixture(path)
		return
	run = adventure.call("choose_route", run, run.reports[0].mission_id)
	var deployed: Dictionary = adventure.call("begin_mission", run)
	if deployed.get("phase") != "mission":
		_check(false, "Honors return fixture deploys")
		_remove_profile_fixture(path)
		return
	var terminal: Dictionary = rules.call("forfeit", deployed.mission)
	run = adventure.call("settle_mission", deployed, terminal)
	if run.get("phase") != "finished":
		_check(false, "Forfeit produces a confirmed return")
		_remove_profile_fixture(path)
		return
	var rival: Dictionary = adventure.call("start_guild_commission", defs, board[0], FOUNDERS, profile, {}, 445)
	if rival.get("phase") == "route" and not rival.get("reports", []).is_empty():
		rival = adventure.call("choose_route", rival, rival.reports[0].mission_id)
		var rival_deployed: Dictionary = adventure.call("begin_mission", rival)
		if rival_deployed.get("phase") == "mission":
			rival = adventure.call("settle_mission", rival_deployed, rules.call("forfeit", rival_deployed.mission))
	_check(rival.get("phase") == "finished", "Competing attempt reaches a genuine terminal return")
	# Inject a controlled outing aggregate at the settlement boundary. Combat
	# attribution itself is covered by the guild-record tests.
	run.guild_record_delta.enemy_kills = {"goblin": 26, "sale_shield_slayer": 5}
	var backup := ProjectSettings.globalize_path(path + ".backup")
	var saved_backup := backup + ".fixture-saved"
	var original_bytes := FileAccess.get_file_as_bytes(path)
	var moved_backup := false
	if FileAccess.file_exists(backup):
		moved_backup = DirAccess.rename_absolute(backup, saved_backup) == OK
		_check(moved_backup, "Honors fixture preserves existing backup")
	var obstructed := false
	if not FileAccess.file_exists(backup) and (moved_backup or not FileAccess.file_exists(saved_backup)):
		obstructed = DirAccess.make_dir_absolute(backup) == OK
	_check(obstructed, "Honors fixture obstructs backup publication")
	if obstructed:
		var failed: Dictionary = profile_store.call("settle_return", path, profile, run, RENEWED_SEED)
		_check(str(failed.get("error", "")).contains("backup path is a directory")
			and failed.get("newly_earned_ids", []).is_empty(),
			"Failed award publication reports the backup error without an award delta")
		var unchanged := _load_profile(path)
		_check(FileAccess.get_file_as_bytes(path) == original_bytes and unchanged == profile
			and unchanged.get("guild_honors") == profile.get("guild_honors")
			and profile_store.call("return_status", path, run).get("status") == "retryable",
			"Failed award publication preserves canonical bytes and earned set, and remains retryable")
		_check(DirAccess.remove_absolute(backup) == OK, "Honors fixture removes backup obstruction")
	if moved_backup:
		_check(DirAccess.rename_absolute(saved_backup, backup) == OK, "Honors fixture restores the original backup")
	var result: Dictionary = profile_store.call("settle_return", path, profile, run, RENEWED_SEED)
	var saved: Dictionary = _load_profile(path)
	var expected := ["goblin_slayer_2", "shield_complaint_department", "slayer_of_slayers_1"]
	var delta: Array = result.get("newly_earned_ids", [])
	delta.sort()
	_check(not result.has("error") and delta == expected,
		"One return reports only its newly earned IDs across both overlapping families")
	_check("not_so_bad" not in saved.get("guild_honors", {}).get("earned_ids", [])
		and saved.get("guild_record", {}).get("completed_outings", []) == [
			{"hero_ids": ["healer", "knight", "wizard"], "count": 2}],
		"Forfeit with Marta and Edwin does not count as a completed outing")
	_check(saved.get("guild_record", {}).get("enemy_kills", {}) == {"goblin": 35, "sale_shield_slayer": 5}
		and saved.get("guild_honors", {}).get("earned_ids", []) == [
			"goblin_slayer_1", "goblin_slayer_2", "shield_complaint_department", "slayer_of_slayers_1"]
		and saved.get("guild_honors", {}).get("equipped_title_id") == "goblin_slayer_1",
		"Record and all awards publish together without replacing the selected lower rank")
	_check(not saved.has("newly_earned_ids") and not saved.get("last_receipt", {}).has("newly_earned_ids"),
		"Per-write delta is not serialized in profile or receipt")
	var retry: Dictionary = profile_store.call("settle_return", path, profile, run, RENEWED_SEED)
	_check(retry.get("newly_earned_ids", []).is_empty() and _load_profile(path) == saved,
		"Already-settled retry neither repeats the delta nor changes the save")
	if rival.get("phase") == "finished":
		rival.guild_record_delta.enemy_kills = {"goblin": 100}
		var conflict: Dictionary = profile_store.call("settle_return", path, profile, rival, RENEWED_SEED + 1)
		_check(conflict.has("error") and conflict.get("newly_earned_ids", []).is_empty()
			and profile_store.call("return_status", path, rival).get("status") == "conflict"
			and _load_profile(path) == saved,
			"Competing return grants no awards or delta after another attempt settles")
	_remove_profile_fixture(path, true)


func _test_legacy_migration() -> void:
	var path := "user://guild_profile_legacy_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_check(false, "Could not write legacy profile fixture")
		return
	file.store_string('{"version":1,"name":"The Test Company","board_seed":"147258"}')
	file.close()
	var migrated := _load_profile(path)
	_check_profile(migrated, INITIAL_SEED, "Migrated v1 profile")
	_check_roster(migrated, LEGACY_ROSTER, "Migrated v1 profile")
	_check_zero_points(migrated, "Migrated v1 profile", ["alchemist_throw_samples"])
	var defs: Dictionary = preload("res://content/catalog.gd").read_default()
	for hero in LEGACY_ROSTER:
		var kit: Dictionary = profile_store.call("default_loadout", defs, migrated, hero)
		_check(not kit.is_empty(), "Migrated v1 retains a usable kit for " + hero)
		for row in profile_store.call("petitions", defs, migrated):
			if row.get("id") == "recruit_" + hero:
				_check(row.get("owned", false), "Migrated v1 does not pay twice for " + hero)
	if not migrated.has("error") and not migrated.is_empty():
		var renewed: Dictionary = profile_store.call("renew", path, migrated, RENEWED_SEED)
		_check_profile(renewed, RENEWED_SEED, "Renewed migrated profile")
		_check_renewed_progression(migrated, renewed, "Migrated profile")
		_check(_load_profile(path) == renewed, "Migrated progression survives disk round-trip")
	_remove_profile_fixture(path, true)
	completed["migration"] = true


func _test_v2_preference() -> void:
	var path := "user://guild_profile_v2_preference_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	# This is an already-written v2 preference, not a fresh guild purchase.
	var stored := {"version": 2, "name": GUILD_NAME, "board_seed": str(INITIAL_SEED),
		"guild_id": "a".repeat(64), "points": "0", "board_generation": "0",
		"recruited_ids": LEGACY_ROSTER, "purchased_ids": [],
		"preferred_loadouts": {"alchemist": {"slots": {"offense": "alchemist_acid",
			"utility": "alchemist_potion"}, "order_id": "order_throw_samples"}},
		"last_receipt": {}}
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_check(false, "Could not write existing v2 profile")
		return
	file.store_string(JSON.stringify(stored))
	file.close()
	var loaded := _load_profile(path)
	var defs: Dictionary = preload("res://content/catalog.gd").read_default()
	_check(not loaded.has("error"), "Existing v2 profile loads")
	if not loaded.has("error"):
		_check_zero_points(loaded, "Migrated v2 profile", ["alchemist_throw_samples"])
		_check(profile_store.call("default_loadout", defs, loaded, "alchemist") == stored.preferred_loadouts.alchemist,
			"Existing v2 Throw Samples preference remains valid without another purchase")
		var renewed: Dictionary = profile_store.call("renew", path, loaded, RENEWED_SEED)
		_check(not renewed.has("error") and _load_profile(path) == renewed
			and renewed.get("preferred_loadouts", {}) == stored.preferred_loadouts,
			"Existing v2 preference survives save and reload")
	_remove_profile_fixture(path, true)


func _write_fixture(path: String, data: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_check(false, "Could not write honors fixture")
		return
	file.store_string(JSON.stringify(data))
	file.close()


func _test_honors_schema() -> void:
	var path := "user://guild_honors_schema_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	var defs: Dictionary = preload("res://content/catalog.gd").read_default()
	var created: Dictionary = profile_store.call("create", path, GUILD_NAME, INITIAL_SEED)
	var prepared: Dictionary = profile_store.call("prepare_story_board", path, created, defs)
	if prepared.has("error"):
		_check(false, "Honors fixture prepares a scoped board: " + str(prepared))
		_remove_profile_fixture(path)
		return
	var disk: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not disk is Dictionary:
		_check(false, "Honors fixture has a readable scoped profile")
		_remove_profile_fixture(path)
		return
	var empty := {"earned_ids": [], "equipped_title_id": null}
	_check(disk.get("version") == 6 and disk.get("guild_honors") == empty,
		"Fresh scoped guild writes v6 with exactly empty honors")

	var v5: Dictionary = disk.duplicate(true)
	v5.version = 5
	v5.erase("guild_honors")
	v5.guild_record = {"mission_wins": {"bridge_patrol": "3"},
		"enemy_kills": {"goblin": "100", "sale_shield_slayer": "5"},
		"completed_outings": [{"hero_ids": ["healer", "knight", "wizard"], "count": "2"}]}
	_write_fixture(path, v5)
	var before := FileAccess.get_file_as_bytes(path)
	var loaded: Dictionary = _load_profile(path)
	_check(not loaded.has("error") and loaded.get("guild_honors") == empty,
		"Populated v5 loads with empty unconfirmed honors")
	_check(loaded.get("guild_record", {}).get("enemy_kills", {}) == {"goblin": 100, "sale_shield_slayer": 5},
		"V5 migration retains recorded kills")
	_check(FileAccess.get_file_as_bytes(path) == before, "Reading v5 does not write or reconcile")
	if not loaded.has("error"):
		var renewed: Dictionary = profile_store.call("renew", path, loaded, RENEWED_SEED)
		var after: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		_check(not renewed.has("error") and after is Dictionary and after.get("version") == 6
			and after.get("guild_honors") == empty and after.get("guild_record") == v5.guild_record,
			"Next scoped write preserves v5 history and emits v6")

	var v4: Dictionary = v5.duplicate(true)
	v4.version = 4
	v4.erase("guild_record")
	_write_fixture(path, v4)
	before = FileAccess.get_file_as_bytes(path)
	loaded = _load_profile(path)
	_check(not loaded.has("error") and loaded.get("guild_honors") == empty
		and loaded.get("guild_record") == {"mission_wins": {}, "enemy_kills": {}, "completed_outings": []},
		"V4 loads empty record and honors without inventing history")
	_check(FileAccess.get_file_as_bytes(path) == before, "Reading v4 does not rewrite")

	var v6: Dictionary = v5.duplicate(true)
	v6.version = 6
	v6["guild_honors"] = {"earned_ids": ["goblin_slayer_1", "retired-title.2024"],
		"equipped_title_id": "retired-title.2024"}
	_write_fixture(path, v6)
	loaded = _load_profile(path)
	_check(not loaded.has("error") and loaded.get("guild_honors") == v6.guild_honors,
		"Unknown well-formed earned and equipped title survives v6 load")
	if not loaded.has("error"):
		var renewed: Dictionary = profile_store.call("renew", path, loaded, RENEWED_SEED)
		var after: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		_check(not renewed.has("error") and after is Dictionary and after.get("guild_honors") == v6.guild_honors,
			"Unrelated write preserves unknown equipped title")
		if not renewed.has("error"):
			var cleared: Dictionary = profile_store.call("equip_title", path, renewed, null)
			var cleared_profile := _load_profile(path)
			_check(not cleared.has("error") and cleared_profile.get("guild_honors", {}) == {
				"earned_ids": ["goblin_slayer_1", "retired-title.2024"], "equipped_title_id": null},
				"Clearing an unknown equipped title preserves the retired earned ID")
	var unordered: Dictionary = v6.duplicate(true)
	unordered.guild_honors.earned_ids = ["retired-title.2024", "goblin_slayer_1"]
	_write_fixture(path, unordered)
	loaded = _load_profile(path)
	if not loaded.has("error"):
		var renewed: Dictionary = profile_store.call("renew", path, loaded, RENEWED_SEED)
		var after: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		_check(not renewed.has("error") and after is Dictionary
			and after.get("guild_honors", {}).get("earned_ids") == ["goblin_slayer_1", "retired-title.2024"],
			"V6 decodes earned IDs as a set and writes them in ID order")
	else:
		_check(false, "V6 accepts well-formed earned IDs regardless of input order")

	var invalid: Array = [
		null, [], {}, {"earned_ids": []}, {"equipped_title_id": null},
		{"earned_ids": [], "equipped_title_id": null, "extra": 1},
		{"earned_ids": "goblin_slayer_1", "equipped_title_id": null},
		{"earned_ids": [1], "equipped_title_id": null},
		{"earned_ids": [" \t"], "equipped_title_id": null},
		{"earned_ids": ["goblin_slayer_1", "goblin_slayer_1"], "equipped_title_id": null},
		{"earned_ids": [], "equipped_title_id": "goblin_slayer_1"},
		{"earned_ids": [], "equipped_title_id": 1},
	]
	for value in invalid:
		var malformed: Dictionary = v6.duplicate(true)
		malformed.guild_honors = value
		_write_fixture(path, malformed)
		_check(_load_profile(path).has("error"), "V6 rejects malformed honors: " + str(value))
	var missing: Dictionary = v6.duplicate(true)
	missing.erase("guild_honors")
	_write_fixture(path, missing)
	_check(_load_profile(path).has("error"), "V6 requires honors")
	_remove_profile_fixture(path, true)


func _test_honors_catalog() -> void:
	var honors: Script = load("res://guild/guild_honors.gd")
	var catalog: Script = load("res://content/catalog.gd")
	var defs: Dictionary = catalog.read_default()
	var register: Dictionary = honors.read_stock()
	if register.has("error"):
		_check(false, "Stock honor register loads: " + str(register))
		return
	var expected := {
		"goblin_slayer": [["goblin"], [10, 35, 100]],
		"bruiser_slayer": [["bruiser", "road_windup_bruiser"], [5, 20, 50]],
		"grunt_slayer": [["grunt", "underneath_road_grunt"], [10, 35, 100]],
		"archer_slayer": [["archer", "road_crate_archer", "road_longbow_archer", "underneath_road_archer"], [5, 20, 50]],
		"harpooner_slayer": [["harpooner"], [5, 15, 40]],
		"hookhand_slayer": [["hookhand"], [3, 10, 25]],
		"raider_slayer": [["frontier_wagon_raider", "road_valley_raider", "dragon_valley_raider"], [3, 10, 25]],
		"slayer_of_slayers": [["dragon_slayer", "sale_shield_slayer"], [3, 10, 25]],
		"tall_order": [["road_swing_giant", "ogre"], [5]],
		"no_more_encores": [["frontier_war_drummer"], [3]],
		"shield_complaint_department": [["shieldbearer", "sale_shield_slayer"], [5]],
		"three_points_of_disagreement": [["road_long_spearman"], [5]],
		"duel_process": [["duelist"], [4]],
		"the_other_company": [["rival_knight", "rival_wizard", "rival_healer"], [6]],
		"collections_department": [["road_armor_lender"], [3]],
		"out_of_office_permanently": [["captain", "underneath_road_captain"], [3]],
	}
	var entries: Array = register.get("entries", [])
	_check(entries.size() == 16 and register.get("titles", {}).size() == 32,
		"Stock register contains the approved 16 families and 32 awards")
	var seen := {}
	for entry: Dictionary in entries:
		var id: String = entry.id
		_check(expected.has(id) and not seen.has(id), "Known unique stock family: " + id)
		seen[id] = true
		if not expected.has(id):
			continue
		var thresholds: Array = []
		for award: Dictionary in entry.awards:
			thresholds.append(award.threshold)
		_check(entry.member_ids == expected[id][0] and thresholds == expected[id][1],
			"Stock members and thresholds match approved family: " + id)
		for member in entry.member_ids:
			_check(catalog.profile(defs, member).get("team") == "enemies",
				"Honor member resolves to a stock enemy: " + member)

	# Controlled authored criteria isolate the algorithm from stock tuning.
	var source := {"entries": [
		{"id": "test_ladder", "category": "slayer", "label": "Test", "requirement": "Test",
			"member_ids": ["goblin", "bruiser"], "awards": [
				{"id": "test_ladder_1", "rank": 1, "threshold": 3},
				{"id": "test_ladder_2", "rank": 2, "threshold": 5},
				{"id": "test_ladder_3", "rank": 3, "threshold": 8}]},
		{"id": "test_single", "category": "other", "label": "Single", "requirement": "Test",
			"member_ids": ["bruiser"], "awards": [{"id": "test_single", "rank": 0, "threshold": 2}]},
	]}
	var synthetic: Dictionary = honors.build_register(source, defs)
	if synthetic.has("error"):
		_check(false, "Synthetic honor register validates: " + str(synthetic))
		return
	for example in [
		[2, []], [3, ["test_ladder_1"]], [4, ["test_ladder_1"]],
		[5, ["test_ladder_1", "test_ladder_2"]],
		[6, ["test_ladder_1", "test_ladder_2"]],
		[7, ["test_ladder_1", "test_ladder_2"]],
		[8, ["test_ladder_1", "test_ladder_2", "test_ladder_3"]],
		[9, ["test_ladder_1", "test_ladder_2", "test_ladder_3"]],
	]:
		var actual: Array = honors.eligible_ids(synthetic, {"enemy_kills": {"goblin": example[0]}})
		_check(actual == example[1], "Synthetic cutoff evaluates count %s" % example[0])
	var overlap: Array = honors.eligible_ids(synthetic, {"enemy_kills": {"goblin": 1, "bruiser": 2}})
	_check(overlap == ["test_ladder_1", "test_single"], "Variants sum and overlapping member advances both families")
	_check(honors.count_for({"enemy_kills": {"goblin": 9223372036854775807, "bruiser": 2}},
		["goblin", "bruiser"]) == 9223372036854775807, "Grouped count saturates without wrapping")
	var invalid: Dictionary = source.duplicate(true)
	invalid.entries[0].member_ids = ["goblin", "goblin"]
	_check(honors.build_register(invalid, defs).has("error"), "Duplicate member IDs are rejected")
	invalid = source.duplicate(true)
	invalid.entries[0].member_ids = ["knight"]
	_check(honors.build_register(invalid, defs).has("error"), "Non-enemy members are rejected")
	invalid = source.duplicate(true)
	invalid.entries[0].awards[1].threshold = 3
	_check(honors.build_register(invalid, defs).has("error"), "Nonascending thresholds are rejected")
	invalid = source.duplicate(true)
	invalid.entries.append(invalid.entries[0].duplicate(true))
	_check(honors.build_register(invalid, defs).has("error"), "Duplicate family and award IDs are rejected")
	var authored: Dictionary = catalog.read_json_object("res://content/guild/honors.json")
	if authored.has("error") or not authored.get("definitions") is Dictionary:
		_check(false, "Stock vignette authored fixture loads")
		return
	var stock: Dictionary = authored.definitions
	if not stock.get("vignettes") is Array or stock.vignettes.is_empty():
		_check(false, "Stock vignette authored fixture has a vignette")
		return
	_check(not honors.build_register(stock, defs).has("error"), "Unmodified stock vignette definition validates")
	invalid = stock.duplicate(true)
	invalid.vignettes[0].vignette_id = "marta-edwn"
	_check(honors.build_register(invalid, defs).has("error"),
		"Unknown but syntactically valid vignette route is rejected")
	for summon in ["skeleton", "zombie"]:
		invalid = stock.duplicate(true)
		invalid.vignettes[0].hero_ids = ["healer", summon]
		_check(honors.build_register(invalid, defs).has("error"),
			"Non-recruitable stock hero %s is rejected from vignette requirements" % summon)
	_check(stock.vignettes[0].get("hidden_until_earned") == true,
		"Not So Bad authors its hidden-until-earned disclosure")
	invalid = stock.duplicate(true)
	invalid.vignettes[0]["hidden_until_earned"] = "yes"
	_check(honors.build_register(invalid, defs).has("error"),
		"Vignette hidden-until-earned must be boolean")


func _test_honors_catalog_rows() -> void:
	var honors: Script = load("res://guild/guild_honors.gd")
	var register: Dictionary = honors.read_stock()
	if register.has("error"):
		_check(false, "Catalog rows fixture loads stock honors")
		return
	var profile := {"guild_record": {"enemy_kills": {}, "completed_outings": []},
		"guild_honors": {"earned_ids": [], "equipped_title_id": null}}
	var rows: Array = honors.rows(register, profile)
	var actual_ids: Array = []
	var award_ids: Array = []
	for row: Dictionary in rows:
		actual_ids.append(row.get("id"))
		_check(row.get("count", -1) == 0 and not str(row.get("requirement", "")).is_empty(),
			"Fresh public family exposes zero progress and requirement: " + str(row.get("id")))
		for rank: Dictionary in row.get("ranks", []):
			award_ids.append(rank.get("id"))
			_check(rank.get("earned") == false and rank.get("equipped") == false
				and rank.get("requirement_met") == false and rank.get("threshold", 0) > 0,
				"Fresh public award is unearned with its threshold: " + str(rank.get("id")))
	var expected_ids: Array = []
	var expected_awards: Array = []
	for entry: Dictionary in register.entries:
		expected_ids.append(entry.id)
		for award: Dictionary in entry.awards:
			expected_awards.append(award.id)
	_check(rows.size() == 16 and actual_ids == expected_ids,
		"Fresh catalog lists all 16 title families in authored order")
	_check(award_ids.size() == 32 and award_ids == expected_awards,
		"Fresh catalog lists all 32 title awards in authored order")

	var locked: Array = honors.vignette_rows(register, profile)
	_check(locked.size() == 1, "Fresh catalog includes the hidden vignette")
	if locked.size() == 1:
		var row: Dictionary = locked[0]
		_check(row.get("id") == "not_so_bad" and row.get("label") == "Not So Bad",
			"Hidden vignette retains its real identity")
		for key in ["requirement", "progress", "count", "threshold", "hero_ids",
				"vignette_id", "action", "reward", "caption"]:
			_check(not row.has(key) or row[key] == null or row[key] == "",
				"Unearned hidden vignette does not expose " + key)
	profile.guild_record.completed_outings = [{"hero_ids": ["healer", "knight"], "count": 3}]
	_check("not_so_bad" in honors.eligible_ids(register, profile.guild_record),
		"Hidden vignette remains eligible from its recorded criterion")
	var added: Array = honors.grant_eligible(register, profile)
	_check("not_so_bad" in added and honors.grant_eligible(register, profile).is_empty(),
		"Hidden vignette grants once")
	_check(honors.title_label(register, "not_so_bad").is_empty(),
		"Vignette grant is not an equippable title")
	var unlocked: Array = honors.vignette_rows(register, profile)
	_check(unlocked.size() == 1 and unlocked[0].get("id") == "not_so_bad"
		and unlocked[0].get("label") == "Not So Bad"
		and unlocked[0].get("vignette_id") == "marta-edwin",
		"Earned vignette exposes its real opening action without changing identity")


func _test_vignette_catchup() -> void:
	var path := "user://vignette_honors_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	var defs: Dictionary = preload("res://content/catalog.gd").read_default()
	var profile: Dictionary = profile_store.call("create", path, GUILD_NAME, INITIAL_SEED)
	profile = profile_store.call("prepare_story_board", path, profile, defs)
	if profile.has("error"):
		_check(false, "Vignette catch-up fixture prepares a board")
		_remove_profile_fixture(path, true)
		return
	var disk: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	disk.version = 5
	disk.erase("guild_honors")
	disk.guild_record.completed_outings = [
		{"hero_ids": ["bard", "healer", "knight"], "count": "1"},
		{"hero_ids": ["healer", "knight", "wizard"], "count": "1"},
		{"hero_ids": ["bard", "healer", "wizard"], "count": "20"},
	]
	_write_fixture(path, disk)
	profile = _load_profile(path)
	if profile.has("error"):
		_check(false, "Vignette below-threshold history loads")
		_remove_profile_fixture(path, true)
		return
	var result: Dictionary = profile_store.call("reconcile_honors", path, profile)
	var saved := _load_profile(path)
	_check(not result.has("error") and "not_so_bad" not in saved.get("guild_honors", {}).get("earned_ids", []),
		"Two matching outings plus unrelated outings do not unlock Not So Bad")
	disk = JSON.parse_string(FileAccess.get_file_as_string(path))
	disk.guild_record.completed_outings[1].count = "2"
	_write_fixture(path, disk)
	profile = _load_profile(path)
	if profile.has("error"):
		_check(false, "Vignette threshold history loads")
		_remove_profile_fixture(path, true)
		return
	result = profile_store.call("reconcile_honors", path, profile)
	saved = _load_profile(path)
	_check(not result.has("error") and "not_so_bad" in result.get("newly_earned_ids", [])
		and "not_so_bad" in saved.get("guild_honors", {}).get("earned_ids", []),
		"Three matching completed outings across lineups persist Not So Bad")
	var before := FileAccess.get_file_as_bytes(path)
	result = profile_store.call("reconcile_honors", path, saved)
	_check(not result.has("error") and result.get("newly_earned_ids", []).is_empty()
		and FileAccess.get_file_as_bytes(path) == before, "Vignette catch-up is idempotent")
	result = profile_store.call("equip_title", path, saved, "not_so_bad")
	_check(result.has("error") and FileAccess.get_file_as_bytes(path) == before,
		"Earned vignette cannot be equipped as a title")
	_remove_profile_fixture(path, true)


func _test_honors_mutations() -> void:
	var path := "user://guild_honors_mutation_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	var defs: Dictionary = preload("res://content/catalog.gd").read_default()
	var profile: Dictionary = profile_store.call("create", path, GUILD_NAME, INITIAL_SEED)
	profile = profile_store.call("prepare_story_board", path, profile, defs)
	if profile.has("error"):
		_check(false, "Catch-up fixture prepares a scoped profile")
		_remove_profile_fixture(path)
		return
	var disk: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	disk.version = 5
	disk.erase("guild_honors")
	disk.guild_record.enemy_kills = {"goblin": "100"}
	_write_fixture(path, disk)
	profile = _load_profile(path)
	if profile.has("error"):
		_check(false, "Populated v5 catch-up fixture loads")
		_remove_profile_fixture(path)
		return
	var caught: Dictionary = profile_store.call("reconcile_honors", path, profile)
	var delta: Array = caught.get("newly_earned_ids", [])
	delta.sort()
	_check(not caught.has("error") and delta == ["goblin_slayer_1", "goblin_slayer_2", "goblin_slayer_3"],
		"Catch-up grants every eligible rank from the saved v5 record")
	var saved := _load_profile(path)
	_check(saved.get("guild_honors", {}).get("equipped_title_id") == null,
		"Catch-up does not equip a title")
	for key in ["name", "guild_id", "points", "board_seed", "board_generation", "story_board", "last_receipt"]:
		_check(saved.get(key) == profile.get(key), "Catch-up preserves " + key)
	var before := FileAccess.get_file_as_bytes(path)
	var again: Dictionary = profile_store.call("reconcile_honors", path, saved)
	_check(not again.has("error") and again.get("newly_earned_ids", []).is_empty()
		and FileAccess.get_file_as_bytes(path) == before, "No-op catch-up neither writes nor announces")
	var equipped: Dictionary = profile_store.call("equip_title", path, saved, "goblin_slayer_1")
	var selected := _load_profile(path)
	_check(not equipped.has("error") and selected.get("guild_honors", {}).get("equipped_title_id") == "goblin_slayer_1",
		"An earned lower rank can be equipped after a higher rank")
	for key in ["name", "guild_id", "points", "board_seed", "board_generation", "story_board", "last_receipt", "guild_record"]:
		_check(selected.get(key) == saved.get(key), "Equip preserves " + key)
	before = FileAccess.get_file_as_bytes(path)
	var rejected: Dictionary = profile_store.call("equip_title", path, selected, "future_title")
	_check(rejected.has("error") and FileAccess.get_file_as_bytes(path) == before,
		"Unknown title cannot be equipped and causes no write")
	rejected = profile_store.call("equip_title", path, selected, "bruiser_slayer_1")
	_check(rejected.has("error") and FileAccess.get_file_as_bytes(path) == before,
		"Known unearned title cannot be equipped and causes no write")
	var cleared: Dictionary = profile_store.call("equip_title", path, selected, null)
	var after := _load_profile(path)
	_check(not cleared.has("error") and after.get("guild_honors", {}).get("equipped_title_id") == null
		and after.get("guild_honors", {}).get("earned_ids") == selected.get("guild_honors", {}).get("earned_ids"),
		"Clearing a title preserves the earned set")
	_remove_profile_fixture(path, true)
