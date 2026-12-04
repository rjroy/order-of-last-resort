extends "res://tests/journeys/commission_scene_test.gd"

# Run from the repository root:
# godot --headless --path games/company-of-unlikely-heroes --script res://tests/journeys/guild_honors_scene_test.gd
# Uses a unique disposable profile. Check the PASS marker as well as exit status.

func _run() -> void:
	viewport.size = VIEWPORT_SIZE
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var store = load("res://guild/guild_profile.gd")
	var created: Dictionary = store.create(profile_path, GUILD_NAME, BOARD_SEED)
	if created.has("error"):
		_check(false, "Create isolated guild: " + str(created))
		_cleanup()
		return
	await _launch_normal()
	if scene.current_screen() != "commissions":
		_check(false, "Existing guild opens the commission board")
		_cleanup()
		return
	await _empty_register()
	if not _write_v5_history():
		_cleanup()
		return
	await _launch_normal()
	var caught_up: Dictionary = store.load_profile(profile_path)
	var honors: Dictionary = caught_up.get("guild_honors", {})
	var earned: Array = honors.get("earned_ids", [])
	for id in ["goblin_slayer_1", "goblin_slayer_2", "goblin_slayer_3", "tall_order"]:
		_check(id in earned, "Normal launch catches up recorded award " + id)
	_check(honors.get("equipped_title_id") == null, "Catch-up does not equip a title")
	_check("Your guild record earned 4 titles." in _visible_text(),
		"Catch-up announces one summary for all four awards")
	for size in [Vector2i(1280, 820), Vector2i(960, 615)]:
		viewport.size = size
		await _launch_normal()
		_check(store.load_profile(profile_path) == caught_up, "Repeated launch does not rewrite awards")
		_check("Your guild record earned 4 titles." not in _visible_text(), "Catch-up notice does not repeat")
		if size == Vector2i(960, 615):
			_check_compact_board_illustrations()
		await _browse_and_equip(store, size)
		caught_up = store.load_profile(profile_path)
		if _node("GuildHonors") == null:
			break
	viewport.size = Vector2i(720, 615)
	await _launch_normal()
	_check_narrow_board_actions()
	await _narrow_keyboard_navigation()
	viewport.size = VIEWPORT_SIZE
	await _launch_normal()
	await _back_to_latest_board(store)
	await _unreadable_profile_back(store)
	await _blocked_catchup_and_reload(store)
	await _ambiguous_title_readback()
	await _incompatible_board_back(store)
	await _vignette_from_honors(store)
	_cleanup()


func _empty_register() -> void:
	var entry := _node("GuildHonors") as BaseButton
	_check(entry != null and entry.is_visible_in_tree() and not entry.disabled,
		"Board exposes Guild honors")
	_check(viewport.gui_get_focus_owner() == _node("Commission_0"),
		"First commission retains initial focus")
	if entry == null or entry.disabled:
		return
	var before := FileAccess.get_file_as_bytes(profile_path)
	await _press("GuildHonors")
	_check("No honors recorded yet. Titles appear as your company defeats enemies and returns to the guild." in _visible_text(),
		"Empty register explains how titles appear")
	_check(_node("Honor_goblin_slayer") == null, "Undiscovered families are hidden")
	_check(_node("Vignette_not_so_bad") == null, "Unearned vignette button is hidden")
	var back := _node("BackToCommissions") as BaseButton
	_check(back != null and viewport.gui_get_focus_owner() == back,
		"Empty register focuses page Back")
	if back != null and not back.disabled:
		await _press("BackToCommissions")
		_check(viewport.gui_get_focus_owner() == _node("GuildHonors"), "Back focuses Guild honors")
	_check(FileAccess.get_file_as_bytes(profile_path) == before, "Browsing empty honors does not write")


func _vignette_from_honors(store) -> void:
	var disk: Variant = JSON.parse_string(FileAccess.get_file_as_string(profile_path))
	if not disk is Dictionary:
		_check(false, "Vignette scene fixture reads the profile")
		return
	disk.guild_record.completed_outings = [
		{"hero_ids": ["bard", "healer", "knight"], "count": "1"},
		{"hero_ids": ["healer", "knight", "wizard"], "count": "2"},
	]
	if not _write_bytes(JSON.stringify(disk).to_utf8_buffer()):
		return
	await _launch_normal()
	var saved: Dictionary = store.load_profile(profile_path)
	_check("not_so_bad" in saved.get("guild_honors", {}).get("earned_ids", []),
		"Normal launch catches up the earned vignette")
	var entry := _node("GuildHonors") as BaseButton
	if entry == null or entry.disabled or not entry.is_visible_in_tree():
		_check(false, "Board exposes Honors for vignette")
		return
	var before := FileAccess.get_file_as_bytes(profile_path)
	await _press("GuildHonors")
	_check("Vignettes" in _visible_text(), "Honors shows the Vignettes section")
	var action := _node("Vignette_not_so_bad") as BaseButton
	_check(action != null and action.is_visible_in_tree() and not action.disabled,
		"Earned Not So Bad vignette is available")
	if action == null or not action.is_visible_in_tree() or action.disabled:
		return
	await _press("Vignette_not_so_bad")
	_check(scene.current_screen() == "vignette", "Honors opens the actual vignette")
	_check("You held the line, Edwin. Rather well." in _visible_text(),
		"Vignette displays Marta's complete caption")
	var replay := _node("VignetteReplay") as BaseButton
	_check(replay != null and replay.is_visible_in_tree() and not replay.disabled,
		"Book vignette offers Replay")
	if replay != null and replay.is_visible_in_tree() and not replay.disabled:
		await _press("VignetteReplay")
		_check("You held the line, Edwin. Rather well." in _visible_text(),
			"Replay retains the vignette caption")
	var close := _node("VignetteClose") as BaseButton
	_check(close != null and close.is_visible_in_tree() and not close.disabled,
		"Book vignette offers Close")
	if close != null and close.is_visible_in_tree() and not close.disabled:
		await _press("VignetteClose")
		action = _node("Vignette_not_so_bad") as BaseButton
		_check(action != null and action.is_visible_in_tree() and viewport.gui_get_focus_owner() == action,
			"Closing returns to Honors and focuses the vignette button")
	_check(FileAccess.get_file_as_bytes(profile_path) == before,
		"Opening, replaying and closing the vignette are read-only")


func _write_v5_history() -> bool:
	var text := FileAccess.get_file_as_string(profile_path)
	var data: Variant = JSON.parse_string(text)
	if not data is Dictionary or not data.has("story_board"):
		_check(false, "Fixture requires the prepared stock board")
		return false
	data["version"] = 5
	data.erase("guild_honors")
	data["guild_record"]["enemy_kills"] = {"goblin": "100", "ogre": "5"}
	var file := FileAccess.open(profile_path, FileAccess.WRITE)
	if file == null:
		_check(false, "Write test-owned v5 history")
		return false
	file.store_string(JSON.stringify(data))
	file.close()
	return true


func _browse_and_equip(store, size: Vector2i) -> void:
	var entry := _node("GuildHonors") as BaseButton
	_check(entry != null and entry.is_visible_in_tree() and not entry.disabled,
		"Guild honors reachable at %s" % size)
	if entry == null or entry.disabled:
		return
	_check(Rect2(Vector2.ZERO, Vector2(size)).encloses(entry.get_global_rect()),
		"Guild honors fits the viewport at %s" % size)
	await _press("GuildHonors")
	var family := _node("Honor_goblin_slayer") as BaseButton
	_check(family != null and family.is_visible_in_tree(), "Earned Goblin family is listed")
	_check(_node("Honor_archer_slayer") == null, "Unrecorded Archer family remains hidden")
	if family == null:
		return
	var before := FileAccess.get_file_as_bytes(profile_path)
	await _press("Honor_goblin_slayer")
	var rank := _node("HonorRank_goblin_slayer_1") as BaseButton
	_check(rank != null and rank.is_visible_in_tree() and not rank.disabled,
		"Lower earned rank can be previewed")
	if rank == null or rank.disabled:
		return
	await _press("HonorRank_goblin_slayer_1")
	_check(FileAccess.get_file_as_bytes(profile_path) == before, "Selecting a family and rank does not write")
	var equip := _node("EquipTitle") as BaseButton
	_check(equip != null and equip.is_visible_in_tree() and not equip.disabled,
		"Explicit Equip title is available")
	if equip == null or equip.disabled:
		return
	await _press("EquipTitle")
	var equipped: Dictionary = store.load_profile(profile_path)
	_check(equipped.get("guild_honors", {}).get("equipped_title_id") == "goblin_slayer_1",
		"Equipping a lower rank persists that exact title")
	var back := _node("BackToCommissions") as BaseButton
	if back == null or back.disabled:
		_check(false, "Register provides page Back")
		return
	await _press("BackToCommissions")
	_check(viewport.gui_get_focus_owner() == _node("GuildHonors"), "Board return focuses honors")
	_check("Goblin Slayer I" in _visible_text() and GUILD_NAME in _visible_text(),
		"Board shows the equipped title under the unchanged guild name")
	_check(store.load_profile(profile_path) == equipped, "Back does not mutate the saved board")
	await _press("GuildHonors")
	var remove := _node("RemoveTitle") as BaseButton
	_check(remove != null and remove.is_visible_in_tree() and not remove.disabled, "Remove title is available")
	if remove == null or remove.disabled:
		return
	await _press("RemoveTitle")
	var cleared: Dictionary = store.load_profile(profile_path)
	_check(cleared.get("guild_honors", {}).get("equipped_title_id") == null,
		"Removing the title persists an empty selection")
	_check(cleared.get("board_seed") == equipped.get("board_seed")
		and cleared.get("points") == equipped.get("points")
		and cleared.get("name") == GUILD_NAME,
		"Title actions do not change guild name, points or board seed")
	await _press("BackToCommissions")
	_check("Goblin Slayer I" not in _visible_text(), "Cleared title disappears from the board")


func _narrow_keyboard_navigation() -> void:
	var entry := _node("GuildHonors") as BaseButton
	if entry == null or entry.disabled or not entry.is_visible_in_tree():
		_check(false, "Narrow board exposes Guild honors")
		return
	entry.grab_focus()
	await _honors_action("ui_accept")
	var row := _node("Honor_goblin_slayer") as BaseButton
	_check(row != null and row.is_visible_in_tree() and viewport.gui_get_focus_owner() == row,
		"Narrow register initially focuses the selected earned family")
	if row == null or not row.is_visible_in_tree() or viewport.gui_get_focus_owner() != row:
		return
	var before := FileAccess.get_file_as_bytes(profile_path)
	await _honors_action("ui_accept")
	var detail_back := _node("BackToRegister") as BaseButton
	_check(detail_back != null and detail_back.is_visible_in_tree()
		and viewport.gui_get_focus_owner() == detail_back,
		"Enter opens narrow detail with focus on Back to register, not Equip")
	if detail_back == null or not detail_back.is_visible_in_tree() \
			or viewport.gui_get_focus_owner() != detail_back:
		return
	await _honors_action("ui_accept")
	row = _node("Honor_goblin_slayer") as BaseButton
	_check(row != null and row.is_visible_in_tree() and viewport.gui_get_focus_owner() == row,
		"Keyboard detail Back restores the previously focused row")
	_check(FileAccess.get_file_as_bytes(profile_path) == before,
		"Keyboard navigation and detail preview do not write")


func _honors_action(action_name: String) -> void:
	for down in [true, false]:
		var event := InputEventAction.new()
		event.action = action_name
		event.pressed = down
		viewport.push_input(event, true)
		await process_frame


func _back_to_latest_board(store) -> void:
	var entry := _node("GuildHonors") as BaseButton
	if entry == null or entry.disabled or not entry.is_visible_in_tree():
		_check(false, "Board exposes Guild honors for concurrent board test")
		return
	var original := _board_postings(scene)
	await _press("GuildHonors")
	var back := _node("BackToCommissions") as BaseButton
	if back == null or back.disabled or not back.is_visible_in_tree():
		_check(false, "Honors provides Back before concurrent board advance")
		return
	var profile: Dictionary = store.load_profile(profile_path)
	var updated: Dictionary = store.renew(profile_path, profile, int(profile.get("board_seed", 0)) + 1)
	if updated.has("error"):
		_check(false, "Other instance can advance the saved board: " + str(updated))
		return
	_check(updated.get("board_generation") != profile.get("board_generation"),
		"Other instance advances the board generation")
	# A second normal book reads the canonical postings while the first remains
	# on Honors. This compares public display output, not private scene state.
	var other_viewport := SubViewport.new()
	other_viewport.size = VIEWPORT_SIZE
	root.add_child(other_viewport)
	var other: Node = load("res://main.tscn").instantiate()
	other.configure_launch(PackedStringArray())
	other.configure_profile_path(profile_path)
	other_viewport.add_child(other)
	await process_frame
	await process_frame
	var expected := _board_postings(other)
	_check(expected.size() == 3, "Second book displays three canonical postings")
	_check(expected != original, "Controlled board advance produces different visible postings")
	other_viewport.queue_free()
	await process_frame
	var canonical: Dictionary = store.load_profile(profile_path)
	await _press("BackToCommissions")
	_check(_board_postings(scene) == expected, "Back displays the newer canonical postings")
	_check(viewport.gui_get_focus_owner() == _node("GuildHonors"), "Back to updated board focuses Guild honors")
	_check(store.load_profile(profile_path) == canonical,
		"Back neither renews the newer generation nor reconciles honors")


func _board_postings(book: Node) -> Array:
	var postings: Array = []
	for index in 3:
		var card := book.find_child("CommissionCard_%d" % index, true, false)
		var button := book.find_child("Commission_%d" % index, true, false) as BaseButton
		if card == null or button == null:
			continue
		var labels: Array[String] = []
		for label in card.find_children("*", "Label", true, false):
			if label.is_visible_in_tree():
				labels.append(str(label.text))
		postings.append({"title": button.accessibility_name,
			"description": button.accessibility_description, "labels": labels})
	return postings


func _check_compact_board_illustrations() -> void:
	var bounds := Rect2(Vector2.ZERO, Vector2(viewport.size))
	for index in 3:
		var posting := _node("CommissionCard_%d" % index) as Control
		var action := _node("Commission_%d" % index) as Button
		var paintings := posting.find_children("*", "TextureRect", true, false) if posting != null else []
		var painting := paintings[0] as TextureRect if not paintings.is_empty() else null
		_check(painting != null and painting.texture != null and painting.is_visible_in_tree()
			and action != null and action.is_visible_in_tree() and not action.disabled
			and painting.size.y > action.size.y and bounds.encloses(painting.get_global_rect())
			and bounds.encloses(action.get_global_rect()),
			"Compact posting %d fits a substantial painting and a visible commission action" % index)


func _check_narrow_board_actions() -> void:
	var bounds := Rect2(Vector2.ZERO, Vector2(viewport.size))
	for name_text in ["Commission_2", "ReplayPractice"]:
		var action := _node(name_text) as BaseButton
		_check(action != null and action.is_visible_in_tree() and not action.disabled
			and bounds.encloses(action.get_global_rect()),
			"At 720×615 %s is fully visible and actionable" % name_text)


func _unreadable_profile_back(store) -> void:
	var profile: Dictionary = store.load_profile(profile_path)
	if "goblin_slayer_1" not in profile.get("guild_honors", {}).get("earned_ids", []):
		_check(false, "Unreadable-profile fixture requires an earned title")
		return
	var equipped: Dictionary = store.equip_title(profile_path, profile, "goblin_slayer_1")
	if equipped.has("error"):
		_check(false, "Unreadable-profile fixture equips a saved title: " + str(equipped))
		return
	await _launch_normal()
	_check("Goblin Slayer I" in _visible_text(), "Fixture starts with a visible saved title")
	var entry := _node("GuildHonors") as BaseButton
	if entry == null or entry.disabled or not entry.is_visible_in_tree():
		_check(false, "Honors opens before canonical profile becomes unreadable")
		return
	await _press("GuildHonors")
	var back := _node("BackToCommissions") as BaseButton
	if back == null or back.disabled or not back.is_visible_in_tree():
		_check(false, "Honors has Back before canonical profile becomes unreadable")
		return
	var saved := FileAccess.get_file_as_bytes(profile_path)
	if not _write_bytes("{ invalid json".to_utf8_buffer()):
		return
	await _press("BackToCommissions")
	_check(scene.current_screen() == "profile_error",
		"Unreadable canonical profile on Honors Back opens profile recovery")
	var reload := _node("ReloadGuild") as BaseButton
	_check(reload != null and reload.is_visible_in_tree() and not reload.disabled,
		"Unreadable profile offers Reload profile")
	for index in 3:
		var offer := _node("Commission_%d" % index) as BaseButton
		_check(offer == null or not offer.is_visible_in_tree() or offer.disabled,
			"Unreadable profile does not expose stale commission %d" % index)
	_check("Goblin Slayer I" not in _visible_text(), "Unreadable profile does not show a stale title")
	_check(_write_bytes(saved), "Restore test-owned canonical profile after corruption")


func _blocked_catchup_and_reload(store) -> void:
	var original_path := profile_path
	profile_path = "user://honors_blocked_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	var created: Dictionary = store.create(profile_path, GUILD_NAME, BOARD_SEED)
	if created.has("error"):
		_check(false, "Create separate blocked-catch-up guild: " + str(created))
		profile_path = original_path
		return
	await _launch_normal()
	if scene.current_screen() != "commissions" or not _write_v5_history():
		_check(false, "Prepare separate v5 catch-up fixture")
		_remove_blocked_fixture()
		profile_path = original_path
		return
	var v5_bytes := FileAccess.get_file_as_bytes(profile_path)
	var lock := ProjectSettings.globalize_path(profile_path + ".migration-lock")
	if DirAccess.make_dir_absolute(lock) != OK:
		_check(false, "Create test-owned profile lock")
		_remove_blocked_fixture()
		profile_path = original_path
		return
	await _launch_normal()
	_check(scene.current_screen() == "commissions", "Blocked catch-up leaves commissions available")
	_check("Couldn't update guild honors. Commissions are still available." in _visible_text(),
		"Blocked catch-up displays the nonblocking board warning")
	_check("Your guild record earned" not in _visible_text() and "New guild honors:" not in _visible_text(),
		"Blocked catch-up does not announce unconfirmed awards")
	_check(FileAccess.get_file_as_bytes(profile_path) == v5_bytes, "Blocked catch-up does not write")
	var entry := _node("GuildHonors") as BaseButton
	if entry != null and entry.is_visible_in_tree() and not entry.disabled:
		await _press("GuildHonors")
		_check("Requirement met · award not confirmed" in _visible_text(),
			"Eligible rank is identified as met but not confirmed")
		var details := _node("HonorProfileDetails") as BaseButton
		_check(details != null and details.is_visible_in_tree(), "Register exposes the profile diagnostic")
		if details != null and details.is_visible_in_tree() and not details.disabled:
			await _press("HonorProfileDetails")
			var diagnostic := _node("HonorsDiagnostic") as Label
			_check(diagnostic != null and diagnostic.is_visible_in_tree() and not diagnostic.text.is_empty(),
				"Profile details show the blocked catch-up diagnostic")
		var equip := _node("EquipTitle") as BaseButton
		_check(equip == null or not equip.is_visible_in_tree() or equip.disabled,
			"Unconfirmed award cannot be equipped")
		var back := _node("BackToCommissions") as BaseButton
		if DirAccess.remove_absolute(lock) != OK:
			_check(false, "Remove test-owned profile lock")
		if back != null and back.is_visible_in_tree() and not back.disabled:
			await _press("BackToCommissions")
			_check(FileAccess.get_file_as_bytes(profile_path) == v5_bytes,
				"Ordinary Honors Back does not reconcile after lock clears")
		else:
			_check(false, "Blocked register provides Back")
	else:
		_check(false, "Blocked catch-up still allows opening Honors")
		_check(DirAccess.remove_absolute(lock) == OK, "Remove test-owned profile lock")
	var replay := _node("ReplayPractice") as BaseButton
	if replay != null and replay.is_visible_in_tree() and not replay.disabled:
		await _press("ReplayPractice")
		var skip := _node("SkipPractice") as BaseButton
		if skip != null and skip.is_visible_in_tree() and not skip.disabled:
			await _press("SkipPractice")
			_check(scene.current_screen() == "commissions"
				and FileAccess.get_file_as_bytes(profile_path) == v5_bytes,
				"Practice exit does not reconcile eligible history")
		else:
			_check(false, "Practice offers Skip")
	else:
		_check(false, "Blocked catch-up board offers practice replay")
	if _write_bytes("{ invalid json".to_utf8_buffer()):
		await _launch_normal()
		_check(scene.current_screen() == "profile_error", "Corrupt fixture opens profile recovery")
		if _write_bytes(v5_bytes):
			var reload := _node("ReloadGuild") as BaseButton
			if reload != null and reload.is_visible_in_tree() and not reload.disabled:
				await _press("ReloadGuild")
				var reconciled: Dictionary = store.load_profile(profile_path)
				_check(scene.current_screen() == "commissions"
					and "goblin_slayer_3" in reconciled.get("guild_honors", {}).get("earned_ids", []),
					"Explicit profile Reload catches up eligible history after repair")
				_check("Your guild record earned 4 titles." in _visible_text(),
					"Successful explicit reload announces its new award batch")
			else:
				_check(false, "Recovery offers Reload profile")
	_remove_blocked_fixture()
	profile_path = original_path


func _write_bytes(bytes: PackedByteArray) -> bool:
	var file := FileAccess.open(profile_path, FileAccess.WRITE)
	if file == null:
		_check(false, "Write test-owned profile bytes")
		return false
	file.store_buffer(bytes)
	file.close()
	return true


func _remove_blocked_fixture() -> void:
	for path in [profile_path, profile_path + ".backup"]:
		if FileAccess.file_exists(path):
			_check(DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK,
				"Remove test-owned blocked-catch-up file " + path)


func _ambiguous_title_readback() -> void:
	await _launch_normal()
	var entry := _node("GuildHonors") as BaseButton
	if entry == null or entry.disabled or not entry.is_visible_in_tree():
		_check(false, "Ambiguous title fixture can open Honors")
		return
	await _press("GuildHonors")
	if not scene.has_method("_handle_guild_title_result"):
		_check(false, "Title mutation exposes its actual result handler")
		return
	var saved := FileAccess.get_file_as_bytes(profile_path)
	var ambiguous := {"error": "test-owned ambiguous publication", "publication_unknown": true}
	# The canonical title already matches this ambiguous request. Readback,
	# rather than the error alone, determines the confirmed presentation.
	scene.call("_handle_guild_title_result", "goblin_slayer_1", ambiguous)
	await process_frame
	_check("Current title: Goblin Slayer I" in _visible_text()
		and "Title wasn't saved. Try again." not in _visible_text(),
		"Ambiguous result matching canonical title is confirmed, not reported as a failure")
	_check(FileAccess.get_file_as_bytes(profile_path) == saved,
		"Confirming an ambiguous result does not write")
	if not _write_bytes("{ invalid json".to_utf8_buffer()):
		return
	var corrupt := FileAccess.get_file_as_bytes(profile_path)
	scene.call("_handle_guild_title_result", null, ambiguous)
	await process_frame
	var current := _node("CurrentGuildTitle") as Label
	_check(current != null and "Title not confirmed" in current.text,
		"Failed ambiguous readback hides the previously equipped title")
	_check("Couldn't confirm the guild title." in _visible_text(),
		"Failed ambiguous readback explains the unconfirmed selection")
	_check("Equipped" not in _visible_text(), "Unconfirmed selection has no Equipped marker")
	for action_name in ["EquipTitle", "RemoveTitle"]:
		var action := _node(action_name) as BaseButton
		_check(action == null or not action.is_visible_in_tree() or action.disabled,
			"Unconfirmed selection disables " + action_name)
	if not _write_bytes(saved):
		return
	# Clearing the valid, currently equipped canonical title would write if the
	# unconfirmed guard were absent. The repaired file alone must not unlock it.
	scene.call("_save_guild_title", null)
	_check(FileAccess.get_file_as_bytes(profile_path) == saved,
		"Further title writes are refused until successful Reload title, even after profile repair")
	var reload := _node("ReloadTitle") as BaseButton
	if reload == null or reload.disabled or not reload.is_visible_in_tree():
		_check(false, "Unconfirmed selection offers Reload title")
		return
	await _press("ReloadTitle")
	current = _node("CurrentGuildTitle") as Label
	_check(current != null and "Goblin Slayer I" in current.text,
		"Reload title restores the canonical saved selection")
	_check(FileAccess.get_file_as_bytes(profile_path) == saved,
		"Reload title is read-only and does not grant awards")
	# Repeat the failed readback and leave the page while still unreadable.
	if not _write_bytes(corrupt):
		return
	scene.call("_handle_guild_title_result", null, ambiguous)
	await process_frame
	var back := _node("BackToCommissions") as BaseButton
	if back != null and back.is_visible_in_tree() and not back.disabled:
		await _press("BackToCommissions")
		_check("Goblin Slayer I" not in _visible_text(),
			"Leaving with an unconfirmed title never shows a stale board title")
	else:
		_check(false, "Unconfirmed title page offers Back")
	_check(_write_bytes(saved), "Restore canonical profile after ambiguous readback")


func _incompatible_board_back(store) -> void:
	await _launch_normal()
	var entry := _node("GuildHonors") as BaseButton
	if entry == null or entry.disabled or not entry.is_visible_in_tree():
		_check(false, "Fingerprint fixture can open Honors")
		return
	await _press("GuildHonors")
	var back := _node("BackToCommissions") as BaseButton
	if back == null or back.disabled or not back.is_visible_in_tree():
		_check(false, "Fingerprint fixture has Honors Back")
		return
	var saved := FileAccess.get_file_as_bytes(profile_path)
	var disk: Variant = JSON.parse_string(saved.get_string_from_utf8())
	if not disk is Dictionary or not disk.get("story_board") is Dictionary:
		_check(false, "Fingerprint fixture has a saved scoped board")
		return
	var original_fingerprint := str(disk.story_board.get("fingerprint", ""))
	disk.story_board.fingerprint = "b".repeat(64) if original_fingerprint == "a".repeat(64) else "a".repeat(64)
	if not _write_bytes(JSON.stringify(disk).to_utf8_buffer()):
		return
	var altered := FileAccess.get_file_as_bytes(profile_path)
	var readable: Dictionary = store.load_profile(profile_path)
	_check(not readable.has("error") and readable.get("guild_id") == disk.get("guild_id")
		and readable.get("story_board", {}).get("fingerprint") == disk.story_board.fingerprint,
		"Different-fingerprint canonical profile is valid and belongs to the same guild")
	await _press("BackToCommissions")
	_check(scene.current_screen() == "profile_error",
		"Honors Back opens recovery for an incompatible saved board fingerprint")
	var reload := _node("ReloadGuild") as BaseButton
	_check(reload != null and reload.is_visible_in_tree() and not reload.disabled,
		"Incompatible board recovery offers Reload profile")
	for index in 3:
		var offer := _node("Commission_%d" % index) as BaseButton
		_check(offer == null or not offer.is_visible_in_tree() or offer.disabled,
			"Incompatible board exposes no stale actionable commission %d" % index)
	_check(FileAccess.get_file_as_bytes(profile_path) == altered,
		"Honors Back does not prepare or write the incompatible canonical board")
	# A locked reconciliation can adopt this same valid snapshot after board
	# preparation. Exercise the shared render boundary independently of Back.
	if not readable.has("error"):
		scene.set("_guild_profile", readable)
		scene.call("_render_commissions")
		await process_frame
		_check(scene.current_screen() == "profile_error",
			"Common stock renderer rejects an adopted incompatible board snapshot")
		reload = _node("ReloadGuild") as BaseButton
		_check(reload != null and reload.is_visible_in_tree() and not reload.disabled,
			"Common renderer fingerprint recovery offers Reload profile")
		_check(_node("Commission_0") == null or not (_node("Commission_0") as Control).is_visible_in_tree(),
			"Common renderer does not expose a commission screen for incompatible content")
		_check(FileAccess.get_file_as_bytes(profile_path) == altered,
			"Common renderer rejects incompatible content without preparing or writing the board")
	_check(_write_bytes(saved), "Restore canonical board after fingerprint test")
