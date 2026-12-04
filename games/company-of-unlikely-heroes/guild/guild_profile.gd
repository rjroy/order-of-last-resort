extends RefCounted

## Guild progress and preparation persist, not active missions or outing rewards.
const DEFAULT_PATH := "user://guild_profile_v1.json"
const CUSTOM_PATH := "user://custom_guild_profile_v1.json"
const MAX_NAME_LENGTH := 80
const FORMAT_VERSION := 6
const RECORD_FORMAT_VERSION := 5
const STORY_FORMAT_VERSION := 4
const UNSCOPED_FORMAT_VERSION := 3
const FOUNDERS := ["knight", "healer", "wizard"]
const LEGACY_ROSTER := ["knight", "healer", "wizard", "alchemist", "rogue", "necromancer", "bard"]
const MAX_COUNTER := 9223372036854775807
const Adventure = preload("res://expedition/adventure.gd")
const Catalog = preload("res://content/catalog.gd")
const Commissions = preload("res://expedition/commissions.gd")
const GuildHonors = preload("res://guild/guild_honors.gd")
const GuildRecord = preload("res://guild/guild_record.gd")
const Progression = preload("res://guild/guild_progression.gd")
const StoryChains = preload("res://expedition/story_chains.gd")


## Copy the old profile only when the new location is absent. Leave the source
## intact, and surface errors rather than offering to create a replacement.
static func migrate_location(path: String) -> Dictionary:
	var destination := ProjectSettings.globalize_path(path)
	if _path_exists(destination):
		return {}
	if _path_exists(destination + ".backup"):
		return _backup_recovery_error(destination)
	var lock := destination + ".migration-lock"
	var error := DirAccess.make_dir_absolute(lock)
	if error != OK:
		# A completed profile takes precedence even over a stale lock.
		if _path_exists(destination):
			return {}
		return {"error": "Could not acquire migration lock %s: %s. If no game is running, remove this empty lock directory and retry." % [lock, error_string(error)]}
	var result := _migrate_locked(destination)
	error = DirAccess.remove_absolute(lock)
	if error != OK and not result.has("error"):
		return {"error": "Could not release migration lock %s: %s. If no game is running, remove this empty directory and retry." % [lock, error_string(error)]}
	return result


static func _path_exists(path: String) -> bool:
	return FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path)


static func _backup_recovery_error(path: String) -> Dictionary:
	return {"error": "The profile is missing but a backup exists at %s.backup. With the game closed, inspect and restore that backup before retrying." % path}


static func _with_write_lock(path: String, operation: Callable) -> Dictionary:
	var absolute := ProjectSettings.globalize_path(path)
	var error := DirAccess.make_dir_recursive_absolute(absolute.get_base_dir())
	if error != OK:
		return {"error": "Could not create profile directory: %s" % error_string(error)}
	var lock := absolute + ".migration-lock"
	error = DirAccess.make_dir_absolute(lock)
	if error != OK:
		return {"error": "Could not acquire profile lock %s: %s. If no game is running, remove this empty lock directory and retry." % [lock, error_string(error)]}
	var result: Dictionary = operation.call()
	error = DirAccess.remove_absolute(lock)
	if error != OK:
		var diagnostic := "Could not release profile lock %s: %s. If no game is running, remove this empty directory and retry." % [lock, error_string(error)]
		if result.has("error"):
			return {"error": "%s\n%s" % [result.error, diagnostic]}
		# The operation may already have replaced the canonical file. Don't
		# return its candidate snapshot or any per-transaction award delta.
		return {"error": diagnostic, "publication_unknown": true}
	return result


static func _migrate_locked(destination: String) -> Dictionary:
	if _path_exists(destination):
		return {}
	if _path_exists(destination + ".backup"):
		return _backup_recovery_error(destination)
	var base := ProjectSettings.globalize_path("user://").trim_suffix("/").get_base_dir()
	var components := ["The Company of Unlikely Heroes", "company_of_unlikely_heroes", destination.get_file()]
	var directory := base
	for index in components.size():
		var component: String = components[index]
		var candidate := directory.path_join(component)
		# First use the filesystem's own path lookup, including its case rules.
		var opened := false
		if index < components.size() - 1:
			opened = DirAccess.open(candidate) != null
		else:
			var file := FileAccess.open(candidate, FileAccess.READ)
			opened = file != null
			if opened:
				file.close()
		if opened:
			directory = candidate
			continue
		# An unsuccessful open may mean absence or denied access. Inspect the
		# accessible parent, including hidden entries, before calling it absent.
		var dir := DirAccess.open(directory)
		if dir == null:
			return {"error": "Could not inspect legacy save directory %s: %s" % [directory, error_string(DirAccess.get_open_error())]}
		dir.include_hidden = true
		var list_error := dir.list_dir_begin()
		if list_error != OK:
			return {"error": "Could not inspect legacy save directory %s: %s" % [directory, error_string(list_error)]}
		var found := false
		var entry := dir.get_next()
		while not entry.is_empty():
			if entry.to_lower() == component.to_lower():
				found = true
				break
			entry = dir.get_next()
		dir.list_dir_end()
		if not found:
			return {}
		return {"error": "Could not access legacy save path %s. Check its permissions and retry." % candidate}
	var legacy := directory
	print_verbose("Migrating guild profile from %s to %s." % [legacy, destination])
	var loaded := load_profile(legacy)
	if loaded.has("error") or loaded.is_empty():
		return {"error": "Could not migrate legacy profile at %s: %s" % [
			legacy, loaded.get("error", "Profile is missing.")]}
	var temp := "%s.migrate.%d.%d" % [destination, OS.get_process_id(), Time.get_ticks_usec()]
	var error := DirAccess.copy_absolute(legacy, temp)
	if error != OK:
		DirAccess.remove_absolute(temp)
		return {"error": "Could not copy legacy profile at %s: %s" % [legacy, error_string(error)]}
	# Confirm the copied bytes before publishing. The legacy file remains untouched.
	var source := _read_copy_bytes(legacy)
	var copy := _read_copy_bytes(temp)
	if not _complete_copies_match(source, copy):
		DirAccess.remove_absolute(temp)
		return {"error": "Could not verify legacy profile copy from %s." % legacy}
	if _path_exists(destination):
		DirAccess.remove_absolute(temp)
		return {}
	error = DirAccess.rename_absolute(temp, destination)
	if error != OK:
		DirAccess.remove_absolute(temp)
		return {"error": "Could not place legacy profile from %s: %s" % [legacy, error_string(error)]}
	print_verbose("Guild profile migration completed; legacy profile retained at %s." % legacy)
	return {}


## Serialize creation with first-time migration for the default profile paths.
static func create_default(path: String, guild_name: String, seed: int, defs: Dictionary = {}) -> Dictionary:
	return _with_write_lock(path, func() -> Dictionary:
		var result := _migrate_locked(ProjectSettings.globalize_path(path))
		return _create_locked(path, guild_name, seed, defs) if result.is_empty() else result
	)


## Returns {} for a missing profile, {"error": ...} for invalid or unreadable
## data, or a profile dictionary for a valid file. Reading does not rewrite saves.
static func load_profile(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		var absolute := ProjectSettings.globalize_path(path)
		if DirAccess.dir_exists_absolute(absolute):
			return {"error": "Profile path is a directory."}
		if _path_exists(absolute + ".backup"):
			return _backup_recovery_error(absolute)
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"error": "Could not read profile: %s" % error_string(FileAccess.get_open_error())}
	var contents := file.get_as_text()
	var read_error := file.get_error()
	file.close()
	if read_error != OK and read_error != ERR_FILE_EOF:
		return {"error": "Could not read profile: %s" % error_string(read_error)}
	var json := JSON.new()
	if json.parse(contents) != OK or not json.data is Dictionary:
		return {"error": "Invalid profile data."}
	var data: Dictionary = json.data
	var version: Variant = data.get("version")
	# JSON numbers arrive as floats; Array membership uses strict variant types.
	if not (version is int or version is float) \
			or float(version) not in [1.0, 2.0, float(UNSCOPED_FORMAT_VERSION),
				float(STORY_FORMAT_VERSION), float(RECORD_FORMAT_VERSION), float(FORMAT_VERSION)]:
		return {"error": "Unsupported or invalid profile format."}
	if not data.get("name") is String or not data.get("board_seed") is String:
		return {"error": "Invalid profile fields."}
	var guild_name: String = data["name"]
	var seed_value: Variant = _parse_int(data.board_seed)
	if not _valid_name(guild_name) or seed_value == null:
		return {"error": "Invalid profile fields."}
	if float(version) == 1.0:
		if data.size() != 3:
			return {"error": "Unsupported or invalid profile format."}
		var legacy_id := ("legacy\n%s\n%s" % [guild_name, data.board_seed]).sha256_text()
		return _migrate_legacy(_new_profile(guild_name, seed_value, legacy_id, LEGACY_ROSTER))
	var result := _read_progression(data, seed_value, int(version))
	if float(version) == 2.0 and not result.has("error"):
		return _migrate_legacy(result)
	return result


static func _migrate_legacy(profile: Dictionary) -> Dictionary:
	# Existing recruits already had this order, whether or not it was selected.
	if "alchemist" in profile.recruited_ids and "alchemist_throw_samples" not in profile.purchased_ids:
		profile.purchased_ids.append("alchemist_throw_samples")
	return profile


## Creates a profile only when no file already exists. Returns the same shapes
## as load_profile, with validation and write failures reported as errors.
static func create(path: String, guild_name: String, seed: int, defs: Dictionary = {}) -> Dictionary:
	return _with_write_lock(path, func() -> Dictionary: return _create_locked(path, guild_name, seed, defs))


static func _create_locked(path: String, guild_name: String, seed: int, defs: Dictionary) -> Dictionary:
	guild_name = guild_name.strip_edges()
	if not _valid_name(guild_name):
		return {"error": "Guild name must contain 1 to %d characters." % MAX_NAME_LENGTH}
	if FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(path)):
		return {"error": "A guild profile already exists."}
	if _path_exists(ProjectSettings.globalize_path(path) + ".backup"):
		return _backup_recovery_error(ProjectSettings.globalize_path(path))
	var guild_id := Crypto.new().generate_random_bytes(32).hex_encode()
	if guild_id.is_empty():
		return {"error": "Could not create a guild identity."}
	var profile := _new_profile(guild_name, seed, guild_id, FOUNDERS)
	if not defs.is_empty():
		var catalog_error := _board_catalog_error(defs)
		if not catalog_error.is_empty():
			return {"error": catalog_error}
		_initialize_story_board(profile, defs, Commissions.offer_fingerprint(defs))
	return _write_profile(path, profile)


## The stock campaign calls this before showing or accepting offers. Unchanged
## boards remain readable even if another process holds the write lock.
static func prepare_story_board(path: String, profile: Dictionary, defs: Dictionary) -> Dictionary:
	var catalog_error := _board_catalog_error(defs)
	if not catalog_error.is_empty():
		return {"error": catalog_error}
	var fingerprint := Commissions.offer_fingerprint(defs)
	var current := _load_story_guild(path, profile)
	if current.has("error") or current.get("story_board", {}).get("fingerprint") == fingerprint:
		return current
	return _with_write_lock(path, func() -> Dictionary:
		return _prepare_story_board_locked(path, profile, defs, fingerprint))


static func _load_story_guild(path: String, profile: Dictionary) -> Dictionary:
	var current := _load_existing_profile(path)
	if current.has("error"):
		return current
	if not is_same(current.guild_id, profile.get("guild_id")):
		return {"error": "The saved guild has changed. Reload the profile."}
	return current


static func _prepare_story_board_locked(path: String, profile: Dictionary, defs: Dictionary,
		fingerprint: String) -> Dictionary:
	var current := _load_story_guild(path, profile)
	if current.has("error") or current.get("story_board", {}).get("fingerprint") == fingerprint:
		return current
	var next: Dictionary
	if not current.has("story_board"):
		next = current.duplicate(true)
		_initialize_story_board(next, defs, fingerprint)
	else:
		var new_seed := randi()
		if new_seed == current.board_seed:
			new_seed ^= 1
		next = _renewed_profile(current, new_seed)
		if next.has("error"):
			return next
		next.story_board = StoryChains.next_snapshot(defs, next, fingerprint)
	print_verbose("Saving updated commission content for board generation %d." % next.board_generation)
	return _write_profile(path, next)


static func _board_catalog_error(defs: Dictionary) -> String:
	if not defs.has("mission_reports"):
		return "The guild catalog has no commission reports."
	var errors := Catalog.validate(defs)
	return "" if errors.is_empty() else "Invalid guild commission catalog:\n" + "\n".join(errors)


static func _initialize_story_board(profile: Dictionary, defs: Dictionary, fingerprint: String) -> void:
	# The old ledger can only establish the unspent balance as lifetime earnings.
	profile["lifetime_points"] = profile.points
	profile["story_wins"] = {}
	profile["story_replay_preferences"] = []
	profile["guild_record"] = GuildRecord.empty()
	profile["guild_honors"] = GuildHonors.empty()
	profile["story_board"] = StoryChains.next_snapshot(defs, profile, fingerprint)


static func set_story_replay_preference(path: String, profile: Dictionary, defs: Dictionary,
		story_id: String, enabled: bool) -> Dictionary:
	var catalog_error := _board_catalog_error(defs)
	if not catalog_error.is_empty():
		return {"error": catalog_error}
	var fingerprint := Commissions.offer_fingerprint(defs)
	return _with_write_lock(path, func() -> Dictionary:
		var current := _current_profile(path, profile)
		if current.has("error"):
			return current
		if current.get("story_board", {}).get("fingerprint") != fingerprint:
			return {"error": "The commission board has changed. Reload it before editing the Play set."}
		if not StoryChains.is_complete(defs, current, story_id):
			return {"error": "Only completed stories can be added to the Play set."}
		var next := current.duplicate(true)
		var preferences: Array = next.story_replay_preferences
		if enabled == (story_id in preferences):
			return current
		if enabled:
			preferences.append(story_id)
			preferences.sort()
		else:
			preferences.erase(story_id)
		return _write_profile(path, next)
	)


## Renew without crediting a receipt. The game invokes this for unscoped
## commissions; a prepared stock guild still gets a coherent next snapshot.
static func renew(path: String, profile: Dictionary, new_seed: int) -> Dictionary:
	return _with_write_lock(path, func() -> Dictionary: return _renew_locked(path, profile, new_seed))


static func _renew_locked(path: String, profile: Dictionary, new_seed: int) -> Dictionary:
	var current := _current_profile(path, profile)
	if current.has("error"):
		return current
	var next := _renewed_profile(current, new_seed)
	if next.has("error"):
		return next
	if current.has("story_board"):
		var source := Catalog.read_source(Catalog.DEFAULT_PATH)
		if source.has("error"):
			return source
		var fingerprint := Commissions.offer_fingerprint(source.definitions)
		if current.story_board.fingerprint != fingerprint:
			return {"error": "The commission content has changed. Reload the board before renewing."}
		next.story_board = StoryChains.next_snapshot(source.definitions, next, fingerprint)
	return _write_profile(path, next)


static func balance(profile: Dictionary) -> int:
	return profile.get("points", 0)


static func roster(defs: Dictionary, profile: Dictionary) -> Array[String]:
	return Progression.roster(defs, profile)


static func petitions(defs: Dictionary, profile: Dictionary) -> Array[Dictionary]:
	return Progression.petitions(defs, profile)


static func purchase(path: String, profile: Dictionary, defs: Dictionary, petition_id: String) -> Dictionary:
	return _with_write_lock(path, func() -> Dictionary: return _purchase_locked(path, profile, defs, petition_id))


static func _purchase_locked(path: String, profile: Dictionary, defs: Dictionary, petition_id: String) -> Dictionary:
	var current := _current_profile(path, profile)
	if current.has("error"):
		return current
	if not Catalog.validate(defs).is_empty() or not Catalog.validate_guild_progression(defs).is_empty():
		return {"error": "This catalog does not have valid guild petitions."}
	var next := Progression.purchased_profile(defs, current, petition_id)
	return next if next.has("error") else _write_profile(path, next)


static func slot_options(defs: Dictionary, profile: Dictionary, hero_id: String) -> Dictionary:
	return Progression.slot_options(defs, profile, hero_id)


static func default_loadout(defs: Dictionary, profile: Dictionary, hero_id: String) -> Dictionary:
	return Progression.default_loadout(defs, profile, hero_id)


static func order_options(defs: Dictionary, profile: Dictionary, hero_id: String,
		loadout: Dictionary) -> Array[Dictionary]:
	return Progression.order_options(defs, profile, hero_id, loadout)


static func save_loadouts(path: String, profile: Dictionary, defs: Dictionary, loadouts: Dictionary) -> Dictionary:
	return _with_write_lock(path, func() -> Dictionary: return _save_loadouts_locked(path, profile, defs, loadouts))


static func _save_loadouts_locked(path: String, profile: Dictionary, defs: Dictionary, loadouts: Dictionary) -> Dictionary:
	var current := _current_profile(path, profile)
	if current.has("error"):
		return current
	if not Catalog.validate(defs).is_empty() or not Catalog.validate_guild_progression(defs).is_empty() \
			or not Progression.valid_loadouts(defs, current, loadouts):
		return {"error": "The company has an invalid or incompatible loadout."}
	var next := current.duplicate(true)
	next.preferred_loadouts.merge(loadouts.duplicate(true), true)
	return current if next == current else _write_profile(path, next)


static func valid_loadouts(defs: Dictionary, profile: Dictionary, loadouts: Dictionary) -> bool:
	return Progression.valid_loadouts(defs, profile, loadouts)


## Read back the same scoped guild without preparing a board or awarding titles.
static func load_honors_profile(path: String, expected_profile: Dictionary) -> Dictionary:
	var current := _load_story_guild(path, expected_profile)
	if not current.has("error") and not current.has("story_board"):
		return {"error": "Guild honors are only available to a stock campaign guild."}
	return current


## Explicit catch-up for stock campaign entry. Rebase on the locked record
## and write only when the current earned set gains an award.
static func reconcile_honors(path: String, expected_profile: Dictionary) -> Dictionary:
	print_verbose("Reconciling guild honors from the saved record.")
	var result := _with_write_lock(path, func() -> Dictionary:
		return _reconcile_honors_locked(path, expected_profile))
	if result.has("error"):
		print_verbose("Could not confirm guild honors reconciliation: %s" % result.error)
	else:
		print_verbose("Guild honors reconciliation confirmed %d new awards." % result.newly_earned_ids.size())
	return result


static func _reconcile_honors_locked(path: String, expected_profile: Dictionary) -> Dictionary:
	var current := load_honors_profile(path, expected_profile)
	if current.has("error"):
		return current
	var register := GuildHonors.read_stock()
	if register.has("error"):
		return register
	var next := current.duplicate(true)
	var added := GuildHonors.grant_eligible(register, next)
	if added.is_empty():
		return {"profile": current, "newly_earned_ids": added}
	var written := _write_profile(path, next)
	return written if written.has("error") else {"profile": written, "newly_earned_ids": added}


## Select a known earned title (or clear with null) against the latest same guild.
static func equip_title(path: String, expected_profile: Dictionary, title_id: Variant) -> Dictionary:
	print_verbose("Updating guild title selection to %s." % str(title_id))
	var result := _with_write_lock(path, func() -> Dictionary:
		return _equip_title_locked(path, expected_profile, title_id))
	if result.has("error"):
		print_verbose("Could not confirm guild title selection: %s" % result.error)
	else:
		print_verbose("Guild title selection confirmed.")
	return result


static func _equip_title_locked(path: String, expected_profile: Dictionary, title_id: Variant) -> Dictionary:
	var current := load_honors_profile(path, expected_profile)
	if current.has("error"):
		return current
	if title_id != null:
		var register := GuildHonors.read_stock()
		if register.has("error"):
			return register
		if GuildHonors.title_label(register, title_id).is_empty() \
				or title_id not in current.guild_honors.earned_ids:
			return {"error": "Choose a known title this guild has earned."}
	if is_same(current.guild_honors.equipped_title_id, title_id):
		return {"profile": current}
	var next := current.duplicate(true)
	next.guild_honors.equipped_title_id = title_id
	var written := _write_profile(path, next)
	return written if written.has("error") else {"profile": written}


## Success keeps the flat profile result, with newly_earned_ids present only
## when this transaction wrote new honors and lock release succeeded.
static func settle_return(path: String, profile: Dictionary, run: Dictionary, new_seed: int) -> Dictionary:
	return _with_write_lock(path, func() -> Dictionary: return _settle_return_locked(path, profile, run, new_seed))


static func _settle_return_locked(path: String, profile: Dictionary, run: Dictionary, new_seed: int) -> Dictionary:
	var current := _load_existing_profile(path)
	if current.has("error"):
		return current
	# Only a return can rebase: validate the run against the caller's board,
	# then apply the payout and record to the latest snapshot of that exact board.
	if not Adventure.matches_guild(run, profile) or not Adventure.matches_guild(run, current):
		return {"error": "This commission cannot be settled on the current board."}
	if not Adventure.matches_board(run, profile) or not Adventure.matches_board(run, current):
		if _matches_settled_attempt(current, Adventure.terminal_receipt(run)):
			return current
		return {"error": "This commission cannot be settled on the current board."}
	var receipt := Adventure.settlement_receipt(run, current)
	if receipt.is_empty():
		return {"error": "This commission cannot be settled on the current board."}
	if new_seed == current.board_seed:
		return {"error": "Returning requires a fresh commission board seed."}
	var next := _renewed_profile(current, new_seed)
	if next.has("error"):
		return next
	if current.points > MAX_COUNTER - receipt.points:
		return {"error": "The guild point balance is too large."}
	next.points += receipt.points
	next.last_receipt = receipt
	var added: Array[String] = []
	if current.has("story_board"):
		if current.lifetime_points > MAX_COUNTER - receipt.points:
			return {"error": "The guild lifetime point total is too large."}
		if not GuildRecord.merge_outing(next.guild_record, run.get("guild_record_delta", {})):
			return {"error": "The outing could not be added to the guild record."}
		var register := GuildHonors.read_stock()
		if register.has("error"):
			return register
		added = GuildHonors.grant_eligible(register, next)
		next.lifetime_points += receipt.points
		if _is_story_win(receipt):
			if not next.story_wins.has(receipt.story_id):
				next.story_wins[receipt.story_id] = []
			next.story_wins[receipt.story_id].append(receipt.destination_id)
		next.story_board = StoryChains.next_snapshot(run.catalog.defs, next, current.story_board.fingerprint)
	var written := _write_profile(path, next)
	if written.has("error") or added.is_empty():
		return written
	# Keep the transient notice outside the candidate passed to the writer.
	var result := written.duplicate()
	result["newly_earned_ids"] = added
	return result


## Verify readback separately from the write diagnostic. A failed lock release
## may follow a successful rename, and a later return can replace its evidence.
static func return_status(path: String, run: Dictionary) -> Dictionary:
	var expected := Adventure.terminal_receipt(run)
	if expected.is_empty():
		return {"status": "unconfirmed"}
	var current := load_profile(path)
	if current.is_empty() or current.has("error"):
		return {"status": "retryable"}
	if not Adventure.matches_guild(run, current):
		return {"status": "unconfirmed", "profile": current}
	if _matches_settled_attempt(current, expected):
		return {"status": "settled", "profile": current}
	if Adventure.matches_board(run, current):
		return {"status": "retryable", "profile": current}
	var latest: Dictionary = current.last_receipt
	if latest.get("board_generation") == expected.board_generation \
			and latest.get("board_seed") == expected.board_seed \
			and latest.has("attempt_id") and latest.attempt_id != expected.get("attempt_id"):
		return {"status": "conflict", "profile": current}
	return {"status": "unconfirmed", "profile": current}


static func _matches_settled_attempt(current: Dictionary, expected: Dictionary) -> bool:
	return expected.has("attempt_id") and current.last_receipt == expected \
		and (not _is_story_win(expected) or expected.destination_id in \
			current.get("story_wins", {}).get(expected.story_id, []))


static func _is_story_win(receipt: Dictionary) -> bool:
	return receipt.get("origin") == "story" and receipt.destination_outcome == "victory"


static func _current_profile(path: String, profile: Dictionary) -> Dictionary:
	var current := _load_existing_profile(path)
	if current.has("error"):
		return current
	var expected := profile
	if profile.has("newly_earned_ids"):
		expected = profile.duplicate()
		expected.erase("newly_earned_ids")
	if current != expected:
		return {"error": "Guild profile has changed or is invalid."}
	return current


static func _load_existing_profile(path: String) -> Dictionary:
	var current := load_profile(path)
	if current.is_empty():
		return {"error": "Guild profile does not exist."}
	return current


static func _renewed_profile(current: Dictionary, new_seed: int) -> Dictionary:
	if current.board_generation == MAX_COUNTER:
		return {"error": "The guild board generation is too large."}
	var next := current.duplicate(true)
	next.board_seed = new_seed
	next.board_generation += 1
	return next


static func _new_profile(guild_name: String, seed: int, guild_id: String, recruits: Array) -> Dictionary:
	return {"name": guild_name, "board_seed": seed, "guild_id": guild_id, "points": 0,
		"recruited_ids": recruits.duplicate(), "purchased_ids": [], "board_generation": 0,
		"preferred_loadouts": {}, "last_receipt": {}}


static func _read_progression(data: Dictionary, seed: int, version: int) -> Dictionary:
	var story_format := version >= STORY_FORMAT_VERSION
	var has_record := version >= RECORD_FORMAT_VERSION
	var has_honors := version >= FORMAT_VERSION
	var field_count := (14 if story_format else 10) + int(has_record) + int(has_honors)
	var points: Variant = _parse_int(data.get("points"))
	var generation: Variant = _parse_int(data.get("board_generation"))
	var guild_id: Variant = data.get("guild_id")
	if data.size() != field_count \
			or points == null or points < 0 or generation == null or generation < 0 \
			or not guild_id is String or guild_id.length() != 64 or not guild_id.is_valid_hex_number() \
			or not _is_id_array(data.get("recruited_ids")) or not _is_id_array(data.get("purchased_ids")) \
			or not _valid_stored_loadouts(data.get("preferred_loadouts"), data.get("recruited_ids")):
		return {"error": "Invalid guild progression fields."}
	var receipt := _read_receipt(data.get("last_receipt"), generation, story_format)
	if receipt.has("error"):
		return receipt
	var result := data.duplicate(true)
	result.erase("version")
	result.board_seed = seed
	result.points = points
	result.board_generation = generation
	result.last_receipt = receipt
	if story_format:
		if not _read_story_progress(result):
			return {"error": "Invalid guild story progression fields."}
		var record := GuildRecord.decode(data.get("guild_record")) if has_record else GuildRecord.empty()
		if record.is_empty():
			return {"error": "Invalid guild record fields."}
		result["guild_record"] = record
		var honors := _read_honors(data.get("guild_honors")) if has_honors else GuildHonors.empty()
		if honors.is_empty():
			return {"error": "Invalid guild honors fields."}
		result["guild_honors"] = honors
	return result


## Stored honors use profile IDs, not the narrower current catalogue syntax.
## Preserve unknown earned IDs, including an equipped one.
static func _read_honors(value: Variant) -> Dictionary:
	if not value is Dictionary or value.size() != 2 or not value.has("equipped_title_id") \
			or not _is_id_array(value.get("earned_ids")):
		return {}
	var equipped: Variant = value.equipped_title_id
	if equipped != null and (not _is_id(equipped) or equipped not in value.earned_ids):
		return {}
	var earned: Array = value.earned_ids.duplicate()
	earned.sort()
	return {"earned_ids": earned, "equipped_title_id": equipped}


static func _read_story_progress(profile: Dictionary) -> bool:
	var lifetime: Variant = _parse_int(profile.get("lifetime_points"))
	var wins: Variant = profile.get("story_wins")
	var snapshot: Variant = profile.get("story_board")
	if lifetime == null or lifetime < profile.points or not wins is Dictionary \
			or not _is_id_array(profile.get("story_replay_preferences")) \
			or not snapshot is Dictionary or snapshot.size() != 4 \
			or not _is_digest(snapshot.get("fingerprint")) \
			or not _is_id_array(snapshot.get("replay_story_ids")):
		return false
	var story_id: Variant = snapshot.get("story_id")
	var destination_id: Variant = snapshot.get("destination_id")
	if not ((story_id == "" and destination_id == "") \
			or (_is_id(story_id) and _is_id(destination_id) and story_id not in snapshot.replay_story_ids)):
		return false
	var sorted_ids: Array = snapshot.replay_story_ids.duplicate()
	sorted_ids.sort()
	if sorted_ids != snapshot.replay_story_ids:
		return false
	for id in wins:
		if not _is_id(id) or not _is_id_array(wins[id]):
			return false
	profile.lifetime_points = lifetime
	return true


static func _valid_stored_loadouts(value: Variant, recruits: Array) -> bool:
	if not value is Dictionary:
		return false
	for hero_id in value:
		var loadout: Variant = value[hero_id]
		if hero_id not in recruits or not loadout is Dictionary \
				or loadout.size() != 2 or not _is_id(loadout.get("order_id")):
			return false
		var slots: Variant = loadout.get("slots")
		if not slots is Dictionary or slots.is_empty():
			return false
		for slot_id in slots:
			if not _is_id(slot_id) or not _is_id(slots[slot_id]):
				return false
	return true


static func _read_receipt(value: Variant, generation: int, story_format: bool) -> Dictionary:
	if value is Dictionary and value.is_empty():
		return {}
	var invalid := {"error": "Invalid guild receipt."}
	if not value is Dictionary or (value.size() != 7 and not (story_format and value.size() == 11)):
		return invalid
	var source_seed: Variant = _parse_int(value.get("board_seed"))
	var source_generation: Variant = _parse_int(value.get("board_generation"))
	if source_seed == null or source_generation == null or source_generation < 0 or source_generation >= generation:
		return invalid
	var destination: Variant = value.get("destination_outcome")
	var roads: Variant = value.get("road_wins")
	if not destination is String or destination not in ["not_reached", "victory", "defeat", "forfeit"] \
			or not (roads is int or roads is float) or roads < 0 or roads > 9 or float(roads) != floorf(roads):
		return invalid
	var receipt := Adventure.accounting(source_seed, source_generation, int(roads), destination)
	for key in ["road_points", "destination_points", "points"]:
		var amount: Variant = value.get(key)
		if not (amount is int or amount is float) or float(amount) != float(receipt[key]):
			return invalid
	if value.size() == 11:
		var origin: Variant = value.get("origin")
		var story_id: Variant = value.get("story_id")
		if not _is_digest(value.get("attempt_id")) or not _is_id(value.get("destination_id")) \
				or not ((origin == "ordinary" and story_id == "") or (origin == "story" and _is_id(story_id))):
			return invalid
		for key in ["attempt_id", "origin", "destination_id", "story_id"]:
			receipt[key] = value[key]
	return receipt


static func _is_digest(value: Variant) -> bool:
	return value is String and value.length() == 64 and value.is_valid_hex_number()


static func _parse_int(value: Variant) -> Variant:
	if not value is String or not value.is_valid_int():
		return null
	var number: int = value.to_int()
	# Reject overflow and noncanonical decimals instead of accepting clamped values.
	return number if str(number) == value else null


static func _is_id_array(value: Variant) -> bool:
	if not value is Array:
		return false
	var seen := {}
	for id in value:
		if not _is_id(id) or seen.has(id):
			return false
		seen[id] = true
	return true


static func _is_id(value: Variant) -> bool:
	return value is String and not value.strip_edges().is_empty()


static func _valid_name(guild_name: String) -> bool:
	return not guild_name.strip_edges().is_empty() and guild_name.length() <= MAX_NAME_LENGTH


## Preserve the expected length alongside the observed bytes: successful opens
## and equal partial reads are not evidence that a copy is complete.
static func _read_copy_bytes(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"ok": false}
	var length := file.get_length()
	var bytes := file.get_buffer(length) if length > 0 else PackedByteArray()
	var ok := file.get_error() == OK
	var final_length := file.get_length()
	ok = ok and file.get_error() == OK and final_length == length
	file.close()
	return {"ok": ok, "length": length, "bytes": bytes}


static func _complete_copies_match(source: Dictionary, copy: Dictionary) -> bool:
	if not source.get("ok", false) or not copy.get("ok", false):
		return false
	var source_bytes: PackedByteArray = source.bytes
	var copy_bytes: PackedByteArray = copy.bytes
	# Guild JSON is never empty. A failed length query can also report zero.
	return source.length > 0 and copy.length > 0 \
		and source_bytes.size() == source.length and copy_bytes.size() == copy.length \
		and source_bytes == copy_bytes


## Publish a verified copy of the current canonical bytes before replacement.
## If backup publication fails, the canonical profile is still untouched.
static func _preserve_backup(absolute_path: String) -> Dictionary:
	var backup := absolute_path + ".backup"
	var temp := "%s.tmp.%d.%d" % [backup, OS.get_process_id(), Time.get_ticks_usec()]
	var error := DirAccess.copy_absolute(absolute_path, temp)
	if error != OK:
		DirAccess.remove_absolute(temp)
		return {"error": "Could not copy the current profile to a backup: %s" % error_string(error)}
	var original := _read_copy_bytes(absolute_path)
	var copied := _read_copy_bytes(temp)
	if not _complete_copies_match(original, copied):
		DirAccess.remove_absolute(temp)
		return {"error": "Could not verify the current profile backup."}
	if DirAccess.dir_exists_absolute(backup):
		DirAccess.remove_absolute(temp)
		return {"error": "Profile backup path is a directory: %s" % backup}
	error = DirAccess.rename_absolute(temp, backup)
	if error != OK:
		DirAccess.remove_absolute(temp)
		return {"error": "Could not publish the current profile backup: %s" % error_string(error)}
	var saved := _read_copy_bytes(backup)
	if not _complete_copies_match(original, saved):
		return {"error": "Could not verify the published profile backup at %s." % backup}
	return {}


static func _write_profile(path: String, profile: Dictionary) -> Dictionary:
	var absolute_path := ProjectSettings.globalize_path(path)
	var directory := absolute_path.get_base_dir()
	var error := DirAccess.make_dir_recursive_absolute(directory)
	if error != OK:
		return {"error": "Could not create profile directory: %s" % error_string(error)}
	# A sibling ensures the final rename stays on the same filesystem.
	var temp_path := "%s.tmp.%d.%d" % [absolute_path, OS.get_process_id(), Time.get_ticks_usec()]
	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		return {"error": "Could not write profile: %s" % error_string(FileAccess.get_open_error())}
	# Decimal strings preserve 64-bit values through JSON's floating-point parser.
	var persisted := profile.duplicate(true)
	persisted.version = FORMAT_VERSION if persisted.has("story_board") else UNSCOPED_FORMAT_VERSION
	for field in ["board_seed", "board_generation", "points"]:
		persisted[field] = str(persisted[field])
	if persisted.has("story_board"):
		persisted.lifetime_points = str(persisted.lifetime_points)
		GuildRecord.encode_in_place(persisted.guild_record)
	if not persisted.last_receipt.is_empty():
		for field in ["board_seed", "board_generation"]:
			persisted.last_receipt[field] = str(persisted.last_receipt[field])
	var contents := JSON.stringify(persisted)
	var stored := file.store_string(contents)
	file.flush()
	error = file.get_error()
	file.close()
	if not stored or error != OK:
		DirAccess.remove_absolute(temp_path)
		return {"error": "Could not write profile%s" % (": " + error_string(error) if error != OK else ".")}
	# A successful buffered write or flush does not guarantee the closed file
	# contains the data. Verify bounded bytes before replacing the old profile.
	var expected := contents.to_utf8_buffer()
	var check := FileAccess.open(temp_path, FileAccess.READ)
	if check == null:
		DirAccess.remove_absolute(temp_path)
		return {"error": "Could not verify written profile."}
	var matches := check.get_length() == expected.size()
	if matches:
		matches = check.get_buffer(expected.size()) == expected and check.get_error() == OK
	check.close()
	if not matches:
		DirAccess.remove_absolute(temp_path)
		return {"error": "Written profile did not match expected data."}
	if FileAccess.file_exists(absolute_path):
		var backup_result := _preserve_backup(absolute_path)
		if backup_result.has("error"):
			DirAccess.remove_absolute(temp_path)
			return backup_result
	elif _path_exists(absolute_path + ".backup"):
		DirAccess.remove_absolute(temp_path)
		return _backup_recovery_error(absolute_path)
	error = DirAccess.rename_absolute(temp_path, absolute_path)
	if error != OK:
		DirAccess.remove_absolute(temp_path)
		return {"error": "Could not replace profile: %s" % error_string(error)}
	return profile
