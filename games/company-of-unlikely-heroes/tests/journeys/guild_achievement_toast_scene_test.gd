extends "res://tests/journeys/commission_scene_test.gd"

# Run after editor import:
# godot --headless --path games/company-of-unlikely-heroes --script res://tests/journeys/guild_achievement_toast_scene_test.gd
# The profiles and their backups belong only to this test.

func _run() -> void:
	viewport.size = Vector2i(720, 615)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var store = load("res://guild/guild_profile.gd")
	await _catch_up(store, false)
	_remove_fixture()
	profile_path = "user://toast_mixed_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	await _catch_up(store, true)
	_remove_fixture()
	profile_path = "user://toast_blocked_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	await _blocked_catch_up(store)
	_remove_fixture()
	profile_path = "user://toast_pending_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	await _intermediate_milestone(store)
	_cleanup()


func _prepare_history(store, mixed: bool) -> bool:
	var created: Dictionary = store.create(profile_path, GUILD_NAME, BOARD_SEED)
	if created.has("error"):
		_check(false, "Create isolated toast profile: " + str(created))
		return false
	await _launch_normal()
	if scene.current_screen() != "commissions":
		_check(false, "Prepare a stock commission board")
		return false
	var disk: Variant = JSON.parse_string(FileAccess.get_file_as_string(profile_path))
	if not disk is Dictionary:
		_check(false, "Read test-owned profile")
		return false
	disk.guild_record.enemy_kills = {"goblin": "35"}
	disk.guild_honors.earned_ids = ["goblin_slayer_1"]
	disk.guild_honors.equipped_title_id = "goblin_slayer_1"
	if mixed:
		disk.guild_record.completed_outings = [
			{"hero_ids": ["healer", "knight", "wizard"], "count": "3"},
		]
	var file := FileAccess.open(profile_path, FileAccess.WRITE)
	if file == null:
		_check(false, "Write isolated recorded history")
		return false
	file.store_string(JSON.stringify(disk))
	file.close()
	return true


func _catch_up(store, mixed: bool) -> void:
	if not await _prepare_history(store, mixed):
		return
	var before := FileAccess.get_file_as_bytes(profile_path)
	await _launch_normal()
	_check(scene.current_screen() == "commissions", "Catch-up returns to the board")
	var saved: Dictionary = store.load_profile(profile_path)
	var honors: Dictionary = saved.get("guild_honors", {})
	var earned: Array = honors.get("earned_ids", [])
	_check("goblin_slayer_2" in earned, "The confirmed profile grants Goblin Slayer II")
	_check(("not_so_bad" in earned) == mixed, "The confirmed profile grants only the eligible vignette")
	_check(honors.get("equipped_title_id") == "goblin_slayer_1", "Catch-up keeps the lower equipped title")
	var committed := FileAccess.get_file_as_bytes(profile_path)
	_check(committed != before, "Catch-up publishes the grant to the canonical profile")
	var lead := "Not So Bad" if mixed else "Goblin Slayer II"
	_check_toast(lead, "3" if mixed else "35", "win" if mixed else "goblin", "" if mixed else "II")
	await _check_overlay_geometry()
	_check(viewport.gui_get_focus_owner() == _node("Commission_0"), "Toast does not steal board focus")
	await _press("Petitions")
	var entry := _node("GuildHonors") as BaseButton
	if entry == null or not entry.is_visible_in_tree() or entry.disabled:
		_check(false, "Board exposes Guild honors")
		return
	await _press("GuildHonors")
	if mixed:
		var vignette := _node("Vignette_not_so_bad") as BaseButton
		_check(vignette != null and viewport.gui_get_focus_owner() == vignette,
			"Mixed catch-up selects the exact vignette lead")
		_check(scene.current_screen() == "honors", "Vignette lead does not open the reward")
	else:
		var family := _node("Honor_goblin_slayer") as BaseButton
		_check(family != null and viewport.gui_get_focus_owner() == family,
			"Rank lead focuses its family row")
		if family != null:
			await _press("Honor_goblin_slayer")
			var preview := _node("HonorPreviewTitle") as Label
			_check(preview != null and preview.is_visible_in_tree() and preview.text == "Goblin Slayer II",
				"Narrow family detail previews the announced rank, not the equipped rank")
	var after_visit: Dictionary = store.load_profile(profile_path)
	_check(after_visit.get("guild_honors", {}).get("equipped_title_id") == "goblin_slayer_1",
		"Visiting Honors never equips the announced award")
	_check(FileAccess.get_file_as_bytes(profile_path) == committed, "Honors inspection does not write the profile")
	var back_register := _node("BackToRegister") as BaseButton
	if back_register != null and back_register.is_visible_in_tree() and not back_register.disabled:
		await _press("BackToRegister")
	var back := _node("BackToCommissions") as BaseButton
	if back == null or not back.is_visible_in_tree() or back.disabled:
		_check(false, "Honors provides Back")
		return
	await _press("BackToCommissions")
	var toast := _node("GuildAchievementToast") as Control
	_check(toast == null or not toast.is_visible_in_tree(), "Ordinary Back does not replay the toast")
	_check(FileAccess.get_file_as_bytes(profile_path) == committed, "Ordinary Back does not rewrite the grant")


func _check_overlay_geometry(card_name := "CommissionCard_0") -> void:
	var toast := _node("GuildAchievementToast") as Control
	var card := _node(card_name) as Control
	if toast == null or card == null:
		_check(false, "Overlay geometry has a toast and a stable card")
		return
	for tick in 3:
		await process_frame
	var shown := card.get_global_rect()
	var toast_rect := toast.get_global_rect()
	var viewport_rect := Rect2(Vector2.ZERO, Vector2(viewport.size))
	_check(viewport_rect.encloses(toast_rect) and toast_rect.get_center().x > viewport_rect.get_center().x
		and toast_rect.get_center().y > viewport_rect.get_center().y,
		"Achievement notification floats in the bottom-right viewport quadrant")
	for action in scene.find_children("*", "BaseButton", true, false):
		if action.is_visible_in_tree() and (str(action.name).begins_with("Commission_")
				or str(action.name).begins_with("Reward_")):
			_check(not toast_rect.intersects(action.get_global_rect()),
				"Achievement notification does not visually cover " + str(action.name))
	toast.hide()
	for tick in 3:
		await process_frame
	_check(card.get_global_rect().is_equal_approx(shown),
		"Showing or hiding the notification does not reflow " + card_name)
	toast.show()


func _check_toast(lead: String, amount: String, deed: String, rank_label := "") -> void:
	var toast := _node("GuildAchievementToast") as Control
	_check(toast != null and toast.is_visible_in_tree(), "Board presents a GuildAchievementToast")
	if toast == null or not toast.is_visible_in_tree():
		return
	var visible := ""
	var accessible := ""
	for node in [toast] + toast.find_children("*", "", true, false):
		if not node is Control or not node.is_visible_in_tree():
			continue
		accessible += " " + str(node.accessibility_name) + " " + str(node.accessibility_description)
		if node is Label or node is RichTextLabel or node is BaseButton:
			visible += " " + str(node.text)
		_check(node.mouse_filter == Control.MOUSE_FILTER_IGNORE, "Toast content does not intercept pointer input")
		_check(node.focus_mode == Control.FOCUS_NONE, "Toast content is not a focus stop")
	_check(lead in visible and amount in visible and deed in visible.to_lower(),
		"Visible toast names the exact award and recorded deed")
	_check(lead in accessible and amount in accessible and deed in accessible.to_lower(),
		"Accessible toast names the exact award and recorded deed")
	if not rank_label.is_empty():
		_check_ranked_stamp(toast, rank_label)


func _check_ranked_stamp(toast: Control, rank_label: String) -> void:
	var stamp := toast.find_child("HonorIcon", true, false) as Control
	var motif: Texture2D = stamp.get("motif") as Texture2D if stamp != null else null
	_check(stamp != null and stamp.is_visible_in_tree()
		and stamp.custom_minimum_size.x > stamp.custom_minimum_size.y
		and is_equal_approx(stamp.custom_minimum_size.y, 24.0)
		and stamp.get("rank_beside") == true and stamp.get("rank_label") == rank_label
		and motif != null and motif.resource_path.begins_with("res://assets/achievements/"),
		"Ranked toast places the packaged motif beside its numeral in a wider 24 px stamp")


func _blocked_catch_up(store) -> void:
	if not await _prepare_history(store, true):
		return
	var before := FileAccess.get_file_as_bytes(profile_path)
	var lock := ProjectSettings.globalize_path(profile_path + ".migration-lock")
	if DirAccess.make_dir_absolute(lock) != OK:
		_check(false, "Create test-owned profile lock")
		return
	await _launch_normal()
	_check(scene.current_screen() == "commissions", "Failed catch-up keeps the board available")
	_check(FileAccess.get_file_as_bytes(profile_path) == before, "Failed catch-up publishes no grant")
	var toast := _node("GuildAchievementToast") as Control
	_check(toast == null or not toast.is_visible_in_tree(), "Failed catch-up announces no award")
	_check("Couldn't update guild honors" in _visible_text(), "Failed catch-up retains the warning")
	_check(DirAccess.remove_absolute(lock) == OK, "Remove test-owned profile lock")
	await _press("Petitions")
	var entry := _node("GuildHonors") as BaseButton
	if entry != null and entry.is_visible_in_tree() and not entry.disabled:
		await _press("GuildHonors")
		var back := _node("BackToCommissions") as BaseButton
		if back != null and back.is_visible_in_tree() and not back.disabled:
			await _press("BackToCommissions")
			_check(FileAccess.get_file_as_bytes(profile_path) == before,
				"Ordinary Back after failure does not reconcile")
			toast = _node("GuildAchievementToast") as Control
			_check(toast == null or not toast.is_visible_in_tree(), "Ordinary Back does not announce an unconfirmed award")
		else:
			_check(false, "Blocked Honors provides Back")
	else:
		_check(false, "Blocked board exposes Honors")
	await _launch_normal()
	var recovered: Dictionary = store.load_profile(profile_path)
	_check("not_so_bad" in recovered.get("guild_honors", {}).get("earned_ids", []),
		"Fresh stock entry confirms the recovered grant")
	_check_toast("Not So Bad", "3", "win")


func _intermediate_milestone(store) -> void:
	var created: Dictionary = store.create(profile_path, GUILD_NAME, BOARD_SEED)
	if created.has("error"):
		_check(false, "Create isolated provisional-toast profile")
		return
	await _launch_normal()
	var disk: Variant = JSON.parse_string(FileAccess.get_file_as_string(profile_path))
	if scene.current_screen() != "commissions" or not disk is Dictionary:
		_check(false, "Prepare stock board for provisional milestone")
		return
	disk.guild_record.enemy_kills = {"goblin": "9"}
	var file := FileAccess.open(profile_path, FileAccess.WRITE)
	if file == null:
		_check(false, "Write provisional test history")
		return
	file.store_string(JSON.stringify(disk))
	file.close()
	await _launch_normal()
	await _press("Commission_0")
	for id in FOUNDER_PARTY:
		await _press("Recruit_" + id)
	await _press("StartAdventure")
	await _press("Route_0")
	if scene.current_screen() != "battle":
		_check(false, "Stock first road reaches battle")
		return
	var before := FileAccess.get_file_as_bytes(profile_path)
	var run: Dictionary = scene.get("_run")
	_check(run.get("phase") == "mission" and int(run.get("mission_index", -1)) == 0,
		"Crossing occurs on the first intermediate mission")
	# Retain the stock mission identity and party. One kill represents an earlier
	# committed round; the controlled objective finishes this mission on commit.
	var state: Dictionary = scene.battle_snapshot().duplicate(true)
	state.enemy_kills = {"goblin": 1}
	state.objective = {"handler": "defeat_all", "team": "__toast_test_no_team"}
	scene.call("_show_battle", state)
	var plan: Dictionary = scene.get("_plan")
	if not plan.get("valid", false) or plan.get("result", {}).get("outcome") != "victory":
		_check(false, "Controlled intermediate forecast ends in victory")
		return
	_check(_node("GuildAchievementToast") == null, "Forecast alone does not announce a milestone")
	_check(FileAccess.get_file_as_bytes(profile_path) == before, "Forecast does not write the guild record")
	var commit := _node("Commit") as BaseButton
	if commit == null or commit.disabled:
		_check(false, "Controlled intermediate round can be committed")
		return
	commit.pressed.emit()
	run = scene.get("_run")
	if scene.current_screen() != "debrief" or run.get("phase") != "reward":
		_check(false, "Real commit settles the intermediate mission to its debrief")
		return
	_check(int(run.get("guild_record_delta", {}).get("enemy_kills", {}).get("goblin", 0)) >= 1,
		"Accepted mission settlement carries the crossing kill")
	var page: Node = scene.get("_screen_root")
	# The production transition mounts the debrief before installing its replay.
	# Supply a cosmetic replay in the same call stack when no real cues exist.
	if scene.get("_terminal_replay") == null:
		var board = load("res://presentation/battle/bridge_art.gd").new()
		scene.call("_show_terminal_replay", board)
	scene.set_process(false)
	var replay := _node("TerminalCastReplay") as Control
	_check(replay != null and replay.is_visible_in_tree(), "Final-action replay is active on the debrief")
	var toast := _node("GuildAchievementToast") as Control
	_check(toast == null or not toast.is_visible_in_tree(), "Milestone waits until replay is dismissed")
	_check(FileAccess.get_file_as_bytes(profile_path) == before, "Pending milestone grants nothing on disk")
	if replay == null:
		return
	# Signal activation opens the real GlobalHelp without also delivering a key
	# or pointer event that would dismiss the final-action replay first.
	var help := _node("GlobalHelp")
	var open_help := _help_button(help, "?")
	if open_help == null:
		_check(false, "Debrief offers GlobalHelp")
		return
	open_help.pressed.emit()
	await process_frame
	_check(scene.get("_screen_root") == page and scene.current_screen() == "debrief",
		"Opening Help preserves the same debrief")
	_check(bool(page.get("_help_covered")), "GlobalHelp covers the debrief")
	_check(_node("TerminalCastReplay") == replay, "Opening Help by its action leaves replay active")
	var close_help := _help_button(help, "Close")
	if close_help == null:
		_check(false, "GlobalHelp offers Close")
		return
	scene.call("_clear_terminal_replay")
	await process_frame
	_check(scene.get("_screen_root") == page and scene.current_screen() == "debrief",
		"Replay dismissal under Help retains the same debrief instance")
	_check(bool(page.get("_help_covered")), "Debrief remains covered after replay dismissal")
	_check(_node("GuildAchievementToast") == null,
		"Pending milestone is not mounted or timed behind Help")
	_check(FileAccess.get_file_as_bytes(profile_path) == before, "Covered replay dismissal grants nothing on disk")
	close_help.pressed.emit()
	await process_frame
	_check(scene.get("_screen_root") == page and not bool(page.get("_help_covered")),
		"Closing Help uncovers the same debrief")
	toast = _node("GuildAchievementToast") as Control
	_check(toast != null and toast.is_visible_in_tree(), "Uncovering reveals the pending milestone")
	if toast != null and toast.is_visible_in_tree():
		var copy := ""
		for node in [toast] + toast.find_children("*", "", true, false):
			if node is Control and node.is_visible_in_tree() and (node is Label or node is RichTextLabel):
				copy += " " + str(node.text)
		_check("Milestone reached" in copy and "Goblin Slayer I" in copy,
			"Pending slip names the reached rank, not a confirmed award")
		_check("saved on return" in copy.to_lower(), "Pending slip explains the return-to-guild boundary")
		_check_ranked_stamp(toast, "I")
		for node in [toast] + toast.find_children("*", "", true, false):
			if node is Control and node.is_visible_in_tree():
				_check(node.mouse_filter == Control.MOUSE_FILTER_IGNORE and node.focus_mode == Control.FOCUS_NONE,
					"Pending notification does not intercept pointer or keyboard focus")
		if not run.reward_offers.is_empty():
			await _check_overlay_geometry("RewardCard_" + str(run.reward_offers[0].hero_id))
		else:
			_check(false, "Pending milestone has a reward card for overlay geometry")
	scene.call("_clear_terminal_replay")
	await process_frame
	_check(_node("GuildAchievementToast") == toast, "Repeated dismissal does not create a second toast")
	scene.call("_show_settled_mission")
	await process_frame
	toast = _node("GuildAchievementToast") as Control
	_check(toast == null or not toast.is_visible_in_tree(), "Reopening the same settled result does not replay the milestone")
	_check(FileAccess.get_file_as_bytes(profile_path) == before, "Pending display and reopening do not grant credit")
	var saved: Dictionary = store.load_profile(profile_path)
	_check("goblin_slayer_1" not in saved.get("guild_honors", {}).get("earned_ids", []),
		"Pending milestone is absent from canonical earned awards")


func _help_button(help: Node, caption: String) -> BaseButton:
	if help == null:
		return null
	for node in help.find_children("*", "Button", true, false):
		if node is BaseButton and node.is_visible_in_tree() and node.text == caption:
			return node
	return null


func _remove_fixture() -> void:
	if FileAccess.file_exists(profile_path):
		_check(DirAccess.remove_absolute(ProjectSettings.globalize_path(profile_path)) == OK,
			"Remove test-owned profile")
	_remove_test_backup()
