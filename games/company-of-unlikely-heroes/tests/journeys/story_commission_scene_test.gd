extends "res://tests/journeys/commission_scene_test.gd"

# Run with fresh, matching OLR_TEST_SANDBOX and XDG_DATA_HOME directories:
# godot --headless --path games/company-of-unlikely-heroes --script res://tests/journeys/story_commission_scene_test.gd
# This uses the stock catalog and a real founded guild, never a player's profile.
# The arc below replaces each current battle's objective and opponents in memory
# before Forecast and Commit. It exercises the actual outing and settlement
# lifecycle, not the authored battles, their balance, or a playable win strategy.

const STORY_ID := "the_dragon_who_retired"
const CHAPTER_IDS := ["unreasonable_eviction", "modest_retirement", "empty_mountain", "one_last_flight"]
const CHAPTER_TITLES := ["An Unreasonable Eviction", "A Modest Retirement", "The Empty Mountain", "One Last Flight"]


func _run() -> void:
	var sandbox := OS.get_environment("OLR_TEST_SANDBOX")
	if sandbox.is_empty() or not sandbox.is_absolute_path() or sandbox != OS.get_environment("XDG_DATA_HOME"):
		_check(false, "Set OLR_TEST_SANDBOX and XDG_DATA_HOME to the same fresh absolute directory")
		_finish()
		return
	var container := SubViewportContainer.new()
	container.size = VIEWPORT_SIZE
	container.scale = Vector2(0.5, 0.5)
	viewport.size = VIEWPORT_SIZE
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	container.add_child(viewport)
	root.add_child(container)
	await _launch_normal()
	if scene.current_screen() != "guild_creation":
		_check(false, "Fresh guild opens creation")
		_cleanup()
		return
	var input := _node("GuildName") as LineEdit
	if input == null:
		_check(false, "Fresh guild has a name field")
		_cleanup()
		return
	input.text = GUILD_NAME
	input.text_changed.emit(input.text)
	await process_frame
	await _press("CreateGuild")
	if scene.current_screen() != "battle":
		_check(false, "Founding starts practice")
		_cleanup()
		return
	await _press("SkipPractice")
	if scene.current_screen() != "commissions":
		_check(false, "Skipping practice opens the stock board")
		_cleanup()
		return
	if not _check_first_chapter():
		_cleanup()
		return
	if not await _test_commission_back_and_forfeit():
		_cleanup()
		return
	if not _check_first_chapter():
		_cleanup()
		return
	if not await _story_arc():
		_cleanup()
		return
	var replay_complete: Variant = await _replay_preferences()
	_check(replay_complete == true, "Replay opt-in and opt-out lifecycle reached its final check")
	if replay_complete == true:
		await _underneath_resolution()
	_cleanup()


func _check_first_chapter() -> bool:
	var card := _commission_snapshot(0)
	var labels: String = "\n".join(card.get("labels", []))
	var accessible := str(card.get("title", "")) + " " + str(card.get("description", ""))
	var required := ["Story", "The Dragon Who Retired", "Chapter 1 of 4",
		"An Unreasonable Eviction", "5 missions", "village paid us to move a dragon"]
	var missing: Array[String] = []
	for item in required:
		if not item.to_lower() in labels.to_lower():
			missing.append(item)
	if not missing.is_empty():
		_check(false, "First stock posting features the opening story chapter; missing: " + str(missing))
		return false
	for item in required:
		if not item.to_lower() in accessible.to_lower():
			missing.append(item)
	if not missing.is_empty():
		_check(false, "Choose action exposes story metadata; missing: " + str(missing))
		return false
	_check(_node("Commission_3") == null, "Story replaces an ordinary offer, not a fourth card")
	_check(_node("Route_0") == null and _node("Route_1") == null,
		"Story uses the commission board, not an exposed route selector")
	return true


func _story_arc() -> bool:
	var store = load("res://guild/guild_profile.gd")
	var defs: Dictionary = scene.get("_definitions")
	var chapters: Array = defs.get("story_chains", {}).get(STORY_ID, {}).get("chapters", [])
	if chapters.size() != CHAPTER_IDS.size():
		_check(false, "Stock catalog contains all four authored chapters")
		return false
	for chapter_index in CHAPTER_IDS.size():
		var destination: String = CHAPTER_IDS[chapter_index]
		var length := 10 if chapter_index == 3 else 5
		var index := 2 if length == 10 else 0
		var card := _commission_snapshot(index)
		var printed: String = "\n".join(card.get("labels", []))
		var accessible := str(card.get("title", "")) + " " + str(card.get("description", ""))
		for detail in ["Story", "The Dragon Who Retired", "Chapter %d of 4" % (chapter_index + 1),
				CHAPTER_TITLES[chapter_index], "%d missions" % length, str(chapters[chapter_index].description)]:
			if not detail.to_lower() in printed.to_lower() or not detail.to_lower() in accessible.to_lower():
				_check(false, "Chapter %d posting and Choose action expose: %s" % [chapter_index + 1, detail])
				return false
		var before: Dictionary = store.load_profile(profile_path)
		await _press("Commission_%d" % index)
		if scene.current_screen() != "guild":
			_check(false, "Chapter %d opens normal recruitment" % (chapter_index + 1))
			return false
		for hero in FOUNDER_PARTY:
			await _press("Recruit_" + hero)
		await _press("StartAdventure")
		var run: Dictionary = scene.get("_run")
		if scene.current_screen() != "routes" or run.get("destination_id") != destination \
				or run.get("mission_count") != length:
			_check(false, "Chapter %d departs to its authored destination and length" % (chapter_index + 1))
			return false
		for stage in length:
			if stage < length - 1:
				if scene.current_screen() != "routes":
					_check(false, "Chapter %d road %d opens a fork" % [chapter_index + 1, stage + 1])
					return false
				if stage == length - 2:
					for route_index in 2:
						var route := _node("Route_%d" % route_index) as BaseButton
						if route == null or not CHAPTER_TITLES[chapter_index].to_lower() in _text_under(route.get_parent()).to_lower():
							_check(false, "Both last-fork reports name " + CHAPTER_TITLES[chapter_index])
							return false
				await _press("Route_0")
			if scene.current_screen() != "battle":
				_check(false, "Chapter %d stage %d enters battle" % [chapter_index + 1, stage + 1])
				return false
			if stage == length - 1 and scene.battle_snapshot().get("mission_id") != destination:
				_check(false, "Final battle is " + destination)
				return false
			if not await _controlled_victory():
				return false
			if stage == length - 1:
				break
			if scene.current_screen() != "debrief":
				_check(false, "Road victory opens its real reward debrief")
				return false
			for hero in FOUNDER_PARTY:
				var reward := _node("Reward_" + hero) as BaseButton
				if reward != null and reward.is_visible_in_tree() and not reward.disabled:
					await _press(str(reward.name))
					break
			var continuation := _node("ContinueAdventure") as BaseButton
			if continuation == null or continuation.disabled:
				_check(false, "Road reward permits continuation")
				return false
			await _press("ContinueAdventure")
		var result := _node("RunOutcome")
		if scene.current_screen() != "result" or result == null or result.get_meta("outcome", "") != "victory":
			_check(false, "Chapter %d reaches a victory result" % (chapter_index + 1))
			return false
		if store.load_profile(profile_path).get("story_wins", {}) != before.get("story_wins", {}):
			_check(false, "Chapter win is not persisted before return")
			return false
		var ordinary_return := _node("ReturnToGuild") as BaseButton
		_check(ordinary_return != null and ordinary_return.is_visible_in_tree() and not ordinary_return.disabled
			and "return" in ordinary_return.text.to_lower()
			and ordinary_return.text.to_lower() != "watch vignette",
			"Story chapter without a resolution vignette keeps its return action")
		await _press("ReturnToGuild")
		if scene.current_screen() != "commissions":
			_check(false, "Settled chapter returns to the commission board")
			return false
		var saved: Dictionary = store.load_profile(profile_path)
		var wins: Array = saved.get("story_wins", {}).get(STORY_ID, [])
		if wins != CHAPTER_IDS.slice(0, chapter_index + 1):
			_check(false, "Confirmed return persists exactly the won chapters in order")
			return false
		var receipt: Dictionary = saved.get("last_receipt", {})
		_check(receipt.get("destination_outcome") == "victory" and receipt.get("road_wins") == length - 1,
			"Return records the actual road and destination victories")
		var note := str(chapters[chapter_index].get("return_note", ""))
		var settlement_text := await _settlement_details_text()
		if not note.is_empty():
			_check(note in settlement_text, "Confirmed return displays the authored chapter note")
		if chapter_index < CHAPTER_IDS.size() - 1:
			_check("chapter" in settlement_text.to_lower(),
				"Confirmed return announces story progress separately from the next card")
	return true


func _controlled_victory() -> bool:
	var state: Dictionary = scene.battle_snapshot().duplicate(true)
	var heroes: Array = []
	for unit: Dictionary in state.get("units", []):
		if unit.get("id") in state.get("party", []):
			unit.hp = unit.max_hp
			heroes.append(unit)
	state.units = heroes
	state.objective = {"handler": "defeat_all", "team": "__fixture_no_such_team__"}
	scene.set("_state", state)
	scene.set("_planned_state", state.duplicate(true))
	scene.call("_sync_actors")
	scene.call("_refresh")
	await process_frame
	var plan: Dictionary = scene.get("_plan")
	if not plan.get("valid", false) or plan.get("result", {}).get("outcome") != "victory":
		_check(false, "Controlled battle forecasts a terminal victory before Commit")
		return false
	await _press("Commit")
	if scene.current_screen() not in ["debrief", "result"]:
		_check(false, "Committed controlled victory opens the real debrief or result")
		return false
	return true


func _underneath_resolution() -> void:
	var store = load("res://guild/guild_profile.gd")
	var adventure = load("res://expedition/adventure.gd")
	var disk: Variant = JSON.parse_string(FileAccess.get_file_as_string(profile_path))
	if not disk is Dictionary:
		_check(false, "Underneath fixture reads its isolated guild")
		return
	# Qualify for the next board without changing the already posted offers.
	disk.guild_record.mission_wins["explosive_situation"] = "3"
	var file := FileAccess.open(profile_path, FileAccess.WRITE)
	if file == null:
		_check(false, "Underneath fixture writes its isolated history")
		return
	file.store_string(JSON.stringify(disk))
	file.close()
	await _launch_normal()
	if not await _test_commission_back_and_forfeit():
		return
	var index := -1
	for candidate in 3:
		if "The Source of the Powder" in str(_commission_snapshot(candidate)):
			index = candidate
			break
	if index < 0:
		_check(false, "Renewed stock board features the first Underneath chapter")
		return
	var before: Dictionary = store.load_profile(profile_path)
	_check("source_of_the_powder" not in before.get("story_wins", {}).get("the_underneath_rising", []),
		"First Underneath win is absent before departure")
	await _press("Commission_%d" % index)
	for hero in FOUNDER_PARTY:
		await _press("Recruit_" + hero)
	await _press("StartAdventure")
	var run: Dictionary = scene.get("_run")
	if scene.current_screen() != "routes" or run.get("destination_id") != "source_of_the_powder":
		_check(false, "Featured Underneath chapter starts its real commission")
		return
	var length: int = run.get("mission_count", 0)
	for stage in length:
		if stage < length - 1:
			await _press("Route_0")
		if scene.current_screen() != "battle" or not await _controlled_victory():
			_check(false, "Underneath stage %d commits a controlled victory" % (stage + 1))
			return
		if stage == length - 1:
			break
		for hero in FOUNDER_PARTY:
			var reward := _node("Reward_" + hero) as BaseButton
			if reward != null and reward.is_visible_in_tree() and not reward.disabled:
				await _press(str(reward.name))
				break
		var continuation := _node("ContinueAdventure") as BaseButton
		if continuation == null or continuation.disabled:
			_check(false, "Underneath road debrief permits continuation")
			return
		await _press("ContinueAdventure")
	run = scene.get("_run")
	var receipt: Dictionary = adventure.terminal_receipt(run)
	if scene.current_screen() != "result" or receipt.is_empty():
		_check(false, "Underneath victory produces a genuine terminal receipt")
		return
	_check(receipt.get("origin") == "story" and receipt.get("destination_id") == "source_of_the_powder"
		and receipt.get("destination_outcome") == "victory",
		"Terminal receipt identifies the won Underneath story destination")
	_check(store.load_profile(profile_path).get("story_wins", {}) == before.get("story_wins", {}),
		"Winning without returning does not unlock the resolution")
	var watch := _node("ReturnToGuild") as BaseButton
	_check(watch != null and watch.is_visible_in_tree() and not watch.disabled
		and watch.text == "Watch vignette",
		"First story resolution offers Watch vignette on the result")
	# Refuse the actual save first; no resolution may play for an unconfirmed return.
	var lock := ProjectSettings.globalize_path(profile_path + ".migration-lock")
	if DirAccess.make_dir_absolute(lock) != OK:
		_check(false, "Create isolated settlement lock")
		return
	await _press("ReturnToGuild")
	_check(scene.current_screen() == "result",
		"Blocked settlement stays on result instead of playing a vignette")
	_check(store.load_profile(profile_path).get("story_wins", {}) == before.get("story_wins", {}),
		"Blocked settlement does not record the win")
	var retry := _node("ReturnToGuild") as BaseButton
	_check(retry != null and retry.is_visible_in_tree() and not retry.disabled and retry.text == "Retry return",
		"Failed vignette settlement offers Retry return rather than promising playback")
	if DirAccess.remove_absolute(lock) != OK:
		_check(false, "Remove isolated settlement lock")
		return
	await _press("ReturnToGuild")
	var saved: Dictionary = store.load_profile(profile_path)
	_check(saved.get("last_receipt", {}) == receipt,
		"Resolution follows confirmation of the exact terminal receipt")
	_check(saved.get("story_wins", {}).get("the_underneath_rising", []) == ["source_of_the_powder"],
		"Confirmed return records the first chapter win")
	if scene.current_screen() != "vignette":
		_check(false, "First confirmed Underneath win opens its resolution before the board")
		return
	var continue_button: BaseButton
	for button in scene.find_children("*", "BaseButton", true, false):
		if button.is_visible_in_tree() and not button.disabled and button.text == "Continue":
			continue_button = button
			break
	if continue_button == null:
		_check(false, "Automatic resolution offers Continue")
		return
	continue_button.pressed.emit()
	await process_frame
	_check(scene.current_screen() == "commissions", "Continue returns to the renewed commission board")
	_check(store.load_profile(profile_path) == saved, "Continuing does not settle the return again")
	await _launch_normal()
	_check(scene.current_screen() == "commissions", "Reload after the win does not autoplay the resolution")


func _text_under(parent: Node) -> String:
	var text := ""
	for node in parent.find_children("*", "", true, false):
		if (node is Label or node is RichTextLabel or node is BaseButton) and node.is_visible_in_tree():
			text += str(node.text) + "\n"
	return text


func _settlement_details_text() -> String:
	var details := _node("SettlementDetails") as BaseButton
	if details == null or not details.is_visible_in_tree() or details.disabled:
		_check(false, "Confirmed return offers settlement details")
		return ""
	details.grab_focus()
	await _press("SettlementDetails")
	var dialog := _node("SettlementDialog") as Control
	if dialog == null or not dialog.is_visible_in_tree():
		_check(false, "Settlement details opens its dialog")
		return ""
	var text := _text_under(dialog)
	var close := _node("SettlementClose") as BaseButton
	if close == null or not close.is_visible_in_tree() or close.disabled:
		_check(false, "Settlement dialog offers Close")
		return text
	await _press("SettlementClose")
	_check(scene.current_screen() == "commissions" and viewport.gui_get_focus_owner() == details,
		"Closing settlement details restores the board and its details focus")
	return text


func _replay_preferences() -> bool:
	var store = load("res://guild/guild_profile.gd")
	for index in 3:
		var marker := _node("StoryLabel_%d" % index) as Control
		_check(marker == null or not marker.is_visible_in_tree(),
			"Completed story no longer occupies a featured posting")
	var completed: Dictionary = store.load_profile(profile_path)
	if STORY_ID in completed.get("story_replay_preferences", []):
		_check(false, "Completed story starts opted out of the play set")
		return false
	var original_cards := _board_cards()
	if not await _set_replay(true):
		return false
	await _launch_normal()
	if _board_cards() != original_cards:
		_check(false, "Opting in and reloading does not change current offers")
		return false
	var pending: Dictionary = store.load_profile(profile_path)
	_check(STORY_ID in pending.get("story_replay_preferences", [])
		and STORY_ID not in pending.get("story_board", {}).get("replay_story_ids", []),
		"Opt-in is pending, not part of the current board snapshot")
	if not await _test_commission_back_and_forfeit():
		return false
	var included: Dictionary = store.load_profile(profile_path)
	_check(STORY_ID in included.get("story_board", {}).get("replay_story_ids", []),
		"The next board generation includes opted-in story destinations")
	_check(included.get("story_wins", {}) == completed.get("story_wins", {}),
		"An ordinary outing does not change completed story progress")
	var included_cards := _board_cards()
	if not await _set_replay(false):
		return false
	await _launch_normal()
	if _board_cards() != included_cards:
		_check(false, "Opting out and reloading does not change current offers")
		return false
	pending = store.load_profile(profile_path)
	_check(STORY_ID not in pending.get("story_replay_preferences", [])
		and STORY_ID in pending.get("story_board", {}).get("replay_story_ids", []),
		"Opt-out is pending while the current board keeps its snapshot")
	if not await _test_commission_back_and_forfeit():
		return false
	var excluded: Dictionary = store.load_profile(profile_path)
	_check(STORY_ID not in excluded.get("story_board", {}).get("replay_story_ids", [])
		and excluded.get("story_wins", {}) == completed.get("story_wins", {}),
		"The next board excludes replays without resetting story wins")
	return true


func _set_replay(enabled: bool) -> bool:
	await _press("Petitions")
	var play_set := _node("PlaySet") as BaseButton
	if not _reachable(play_set) or play_set.disabled:
		_check(false, "Completed story exposes Play set in Guild Hall")
		return false
	await _window_click(play_set)
	if scene.current_screen() != "play_set" or _node("PlaySetScreen") == null:
		_check(false, "Play set opens its own settings page")
		return false
	var toggle := _node("StoryReplay_" + STORY_ID) as BaseButton
	if toggle == null or not toggle.is_visible_in_tree() or toggle.disabled or toggle.button_pressed == enabled:
		_check(false, "Play set has the expected initial story checkbox state")
		return false
	await _window_click(toggle)
	toggle = _node("StoryReplay_" + STORY_ID) as BaseButton
	if toggle == null or not is_instance_valid(toggle) or not toggle.is_visible_in_tree():
		_check(false, "Play set redraw retains the visible story checkbox after changing it")
		return false
	if toggle.button_pressed != enabled:
		_check(false, "The story checkbox can be changed")
		return false
	var back := _node("BackToCommissions") as BaseButton
	if not _reachable(back) or back.disabled:
		_check(false, "Play set exposes a visible return button")
		return false
	_check(is_equal_approx(back.get_global_rect().position.x, toggle.get_global_rect().position.x),
		"Back aligns with the left edge of the Play set content")
	await _window_click(back)
	play_set = _node("PlaySet") as BaseButton
	if not _reachable(play_set) or play_set.disabled or viewport.gui_get_focus_owner() != play_set:
		_check(false, "Play set Back returns to Guild Hall and focuses Play set")
		return false
	back = _node("BackToCommissions") as BaseButton
	if not _reachable(back) or back.disabled:
		_check(false, "Guild Hall exposes a visible return to the board")
		return false
	await _window_click(back)
	if scene.current_screen() != "commissions":
		_check(false, "Guild Hall Back returns to the commission board without hitting the toolbar")
		return false
	return true


func _board_cards() -> Array:
	var cards := []
	for index in 3:
		cards.append(_commission_snapshot(index))
	return cards
