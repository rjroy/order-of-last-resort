extends "res://tests/journeys/commission_scene_test.gd"

# Run: godot --headless --path games/company-of-unlikely-heroes --script res://tests/presentation/commission_board_layout_test.gd
# Use a graphical display and -- --capture-dir=<absolute existing directory> to review these states.
const Profile = preload("res://guild/guild_profile.gd")
const Adventure = preload("res://expedition/adventure.gd")
const Commissions = preload("res://expedition/commissions.gd")
const Catalog = preload("res://content/catalog.gd")
const Rules = preload("res://rules/rules.gd")
const REVIEW_SEED := 677
const LONG_NAME := "The Very Unlikely Company of the Last Lantern and the Watch at the Northern Gate"
const REFRESH_WARNING := "The board wasn’t refreshed. These commissions are from the current saved guild."


func _run() -> void:
	viewport.size = VIEWPORT_SIZE
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var defs := Catalog.read_default()
	var settled := _earn_receipt(defs)
	if settled.has("error") or settled.get("points", 0) != 1:
		_check(false, "Fixture earns and settles a road victory: " + str(settled))
		_cleanup()
		return
	await _launch_normal()
	if scene.current_screen() != "commissions":
		_check(false, "The settled profile opens the board")
		_cleanup()
		return
	var canonical := Profile.load_profile(profile_path)
	var offers := Commissions.guild_board(defs, canonical)
	_check(offers.size() == 3 and offers.any(func(offer): return offer.get("origin") == "story"),
		"Saved board contains a featured story alongside ordinary offers")
	var summary := "Road: 1 point (1 win)  ·  Destination: 0 points (not reached)  ·  Total: 1 point"
	await _check_settlement_details(summary)
	for failed_refresh in [false, true]:
		# Exercise the combined presentation state without manufacturing an I/O error.
		if failed_refresh:
			scene.call("_open_commission_hub", true)
		for tick in 4:
			await process_frame
		var context := "Long guild and receipt" + (" with failed refresh" if failed_refresh else "")
		await _check_layout(context, offers, failed_refresh)
		await _capture("02-commissions-long-name-receipt" + ("-warning" if failed_refresh else ""))
	_check(Profile.load_profile(profile_path) == canonical, "Showing the warning does not replace the board or receipt")
	for size in [Vector2i(960, 615), Vector2i(720, 615)]:
		viewport.size = size
		await _launch_normal()
		for tick in 4:
			await process_frame
		await _check_layout("Settled board at %s" % size, offers, false)
	viewport.size = VIEWPORT_SIZE
	var long_summary := summary + " · " + "A particularly long settlement detail. ".repeat(30)
	_render_board_fixture(defs, canonical, offers, long_summary, false)
	for tick in 4:
		await process_frame
	await _check_settlement_details(long_summary)
	await _check_stock_return_copy(defs, canonical, summary)
	await _check_underneath_offerings(defs, canonical)
	_cleanup()


func _check_settlement_details(summary: String) -> void:
	var details := _node("SettlementDetails") as BaseButton
	var heading := _node("SettlementSummary") as Control
	_check(heading != null and heading.is_visible_in_tree()
		and Rect2(Vector2.ZERO, Vector2(viewport.size)).encloses(heading.get_global_rect()),
		"Settlement summary appears within the board header")
	_check(details != null and details.is_visible_in_tree() and not details.disabled
		and details.text in ["...", "…"] and details.focus_mode != Control.FOCUS_NONE
		and not details.accessibility_name.is_empty(),
		"Settlement details has an accessible, keyboard-focusable ellipsis")
	if details == null:
		return
	details.grab_focus()
	await _press("SettlementDetails")
	var dialog := _node("SettlementDialog") as Control
	var dialog_copy := ""
	if dialog != null:
		for label in dialog.find_children("*", "Label", true, false):
			if label.is_visible_in_tree():
				dialog_copy += label.text
	_check(dialog != null and dialog.is_visible_in_tree() and summary in dialog_copy,
		"Settlement dialog reveals the complete earned receipt")
	if dialog != null:
		_check(Rect2(Vector2.ZERO, Vector2(viewport.size)).encloses(dialog.get_global_rect()),
			"Settlement dialog fits the viewport")
		var panels := dialog.find_children("*", "PanelContainer", true, false)
		var paper: Control = panels[0] as Control if not panels.is_empty() else null
		_check(paper != null and paper.is_visible_in_tree(), "Settlement modal has a visible paper panel")
		var board_action: BaseButton
		if paper != null:
			for index in 3:
				var candidate := _node("Commission_%d" % index) as BaseButton
				if candidate == null or not candidate.is_visible_in_tree():
					continue
				var center := candidate.get_global_rect().get_center()
				if dialog.get_global_rect().has_point(center) and not paper.get_global_rect().has_point(center):
					board_action = candidate
					break
		_check(board_action != null, "Settlement shade exposes a commission center outside the paper")
		if board_action != null:
			var point := board_action.get_global_rect().get_center()
			for down in [true, false]:
				var click := InputEventMouseButton.new()
				click.button_index = MOUSE_BUTTON_LEFT
				click.position = point
				click.global_position = point
				click.pressed = down
				click.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
				viewport.push_input(click, true)
				await process_frame
			_check(scene.current_screen() == "commissions" and is_instance_valid(dialog) and dialog.is_visible_in_tree(),
				"Clicking the shade neither activates a commission nor closes the settlement modal")
			if not is_instance_valid(dialog) or not dialog.is_visible_in_tree():
				await _press("SettlementDetails")
				dialog = _node("SettlementDialog") as Control
				if dialog == null:
					_check(false, "Settlement details can reopen after outside click")
					return
		var regions := dialog.find_children("*", "ScrollContainer", true, false)
		if not regions.is_empty():
			var region := regions[0] as ScrollContainer
			var bar := region.get_v_scroll_bar()
			if summary.length() > 300:
				_check(bar.max_value - bar.page > bar.min_value,
					"Long receipt actually overflows into its reading region")
			if bar.max_value - bar.page > bar.min_value:
				_check(bar.focus_mode != Control.FOCUS_NONE and not bar.accessibility_name.is_empty(),
					"Overflowing receipt has a named keyboard scroll control")
				region.scroll_vertical = int(bar.max_value)
				await process_frame
				var last_label: Label
				for label in region.find_children("*", "Label", true, false):
					if label.is_visible_in_tree() and summary in label.text:
						last_label = label
				_check(last_label != null
					and last_label.get_global_rect().end.y <= region.get_global_rect().end.y + 1.0,
					"Scrolling reveals the end of the complete receipt")
		elif summary.length() > 300:
			_check(false, "Long receipt provides a scrollable reading region")
	var close := _node("SettlementClose") as BaseButton
	_check(close != null and close.is_visible_in_tree() and not close.disabled,
		"Settlement dialog has an accessible close action")
	if close != null:
		if dialog != null and not await _check_modal_directional_focus(dialog, close):
			return
		await _press("SettlementClose")
		_check(scene.current_screen() == "commissions"
			and (not is_instance_valid(dialog) or not dialog.is_visible_in_tree()),
			"Closing settlement details returns to the board")
		_check(viewport.gui_get_focus_owner() == details, "Closing details restores focus to the ellipsis")
		await _press("SettlementDetails")
		for down in [true, false]:
			var event := InputEventKey.new()
			event.keycode = KEY_ESCAPE
			event.pressed = down
			viewport.push_input(event, true)
			await process_frame
		dialog = _node("SettlementDialog") as Control
		_check(dialog == null or not dialog.is_visible_in_tree(), "Escape closes settlement details")
		_check(viewport.gui_get_focus_owner() == details, "Escape restores focus to the ellipsis")


func _check_modal_directional_focus(dialog: Control, close: BaseButton) -> bool:
	var background := _node("Commission_0") as BaseButton
	_check(background != null and background.is_visible_in_tree(),
		"Settlement fixture has a visible background commission")
	if background != null and background.is_visible_in_tree():
		close.grab_focus()
		await process_frame
		background.grab_focus()
		await process_frame
		var attempted_focus := viewport.gui_get_focus_owner()
		_check(attempted_focus != null and (attempted_focus == dialog or dialog.is_ancestor_of(attempted_focus)),
			"Settlement dialog prevents programmatic focus on a background commission")
		close.grab_focus()
		await process_frame
	for direction in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
		close.grab_focus()
		await process_frame
		_check(viewport.gui_get_focus_owner() == close, "Settlement Close accepts keyboard focus")
		for down in [true, false]:
			var event := InputEventKey.new()
			event.keycode = direction
			event.pressed = down
			viewport.push_input(event, true)
			await process_frame
		var focused := viewport.gui_get_focus_owner()
		_check(focused != null and (focused == dialog or dialog.is_ancestor_of(focused)),
			"Settlement dialog keeps directional keyboard focus inside the modal")
		if focused is BaseButton and str(focused.name).begins_with("Commission_"):
			# If focus escapes, test the real keyboard activation path before
			# restoring the fixture; emitting pressed would bypass modal input.
			for down in [true, false]:
				var accept := InputEventKey.new()
				accept.keycode = KEY_ENTER
				accept.pressed = down
				viewport.push_input(accept, true)
				await process_frame
			var stayed: bool = scene.current_screen() == "commissions"
			_check(stayed, "Enter cannot activate a background commission while settlement is open")
			if not stayed:
				await _launch_normal()
				return false
	return true


func _earn_receipt(defs: Dictionary) -> Dictionary:
	var profile := Profile.create(profile_path, LONG_NAME, BOARD_SEED, defs)
	if profile.has("error"):
		return profile
	var rules := Rules.new()
	var board := Commissions.guild_board(defs, profile)
	var run := Adventure.start_guild_commission(defs, board[0], FOUNDER_PARTY, profile, {}, 12345)
	run = Adventure.begin_mission(Adventure.choose_route(run, run.reports[0].mission_id))
	# Controlled road victory, then a real forfeit and settlement on a fresh board.
	var state: Dictionary = run.mission
	for unit in state.units:
		if rules.entity_profile(state, unit.id).get("team") == "enemies":
			unit.hp = 0
	run = Adventure.settle_mission(run, rules.commit_round(state, rules.preview_round(state)))
	if run.get("phase") != "reward":
		return {"error": "Controlled road victory did not reach its reward."}
	var reward: Dictionary = run.reward_offers[0]
	run = Adventure.choose_reward(run, reward.hero_id, reward.upgrade_id)
	run = Adventure.begin_mission(Adventure.choose_route(run, run.reports[0].mission_id))
	run = Adventure.settle_mission(run, rules.forfeit(run.mission))
	return Profile.settle_return(profile_path, profile, run, REVIEW_SEED)


func _check_stock_return_copy(defs: Dictionary, profile: Dictionary, summary: String) -> void:
	# Cover every authored destination description without pinning a seed list
	# to today's catalog contents. Reduce the search to boards that add coverage.
	var remaining := {}
	var story_destinations := {}
	for chain in defs.get("story_chains", {}).values():
		for chapter in chain.chapters:
			story_destinations[chapter.destination_id] = true
	for id in defs.mission_reports:
		if story_destinations.has(id):
			continue
		for copy in defs.mission_reports[id].get("destination_descriptors", []):
			remaining[[id, copy]] = true
	var sampled := 0
	for seed in 256:
		var offers := Commissions.board(defs, seed)
		var previous := remaining.size()
		for offer in offers:
			remaining.erase([offer.destination_id, offer.description])
		if remaining.size() == previous:
			continue
		var fixture := profile.duplicate(true)
		fixture.board_seed = seed
		for guild_name in [GUILD_NAME, LONG_NAME]:
			fixture.name = guild_name
			for failed_refresh in [false, true]:
				_render_board_fixture(defs, fixture, offers, summary, failed_refresh)
				for tick in 4:
					await process_frame
				var context := "Seed %d, %d-character name, warning %s" % [seed, guild_name.length(), failed_refresh]
				await _check_layout(context, offers, failed_refresh, guild_name)
		sampled += 1
		if remaining.is_empty():
			break
	_check(remaining.is_empty(), "Stock return fixture covers every authored destination description")
	print("Checked stock return descriptions on %d boards with short and long names, with and without the warning." % sampled)


func _check_underneath_offerings(defs: Dictionary, profile: Dictionary) -> void:
	var ids := [
		"source_of_the_powder", "preventing_a_tragedy", "bringing_this_to_an_beginning",
		"learning_the_truth", "noble_villainy",
	]
	# Synthetic postings exercise the board without adding campaign listings.
	for start in [0, 3]:
		var offers: Array = []
		for id in ids.slice(start, mini(start + 3, ids.size())):
			offers.append({"destination_id": id, "length": 5, "description": "A commission awaits."})
		_render_board_fixture(defs, profile, offers, "", false)
		for tick in 4:
			await process_frame
		for index in offers.size():
			var id: String = offers[index].destination_id
			var expected: Texture2D = scene.call("_destination_plate", id)
			var card := _node("CommissionCard_%d" % index)
			var shown := false
			if card != null and expected != null:
				for node in card.find_children("*", "TextureRect", true, false):
					if node.texture == expected:
						shown = true
			_check(shown, id + " offering displays its destination painting")


func _render_board_fixture(defs: Dictionary, profile: Dictionary, offers: Array,
		summary: String, failed_refresh: bool) -> void:
	# Render synthetic offer combinations directly; the real scene boundary
	# deliberately reloads the saved board instead of accepting in-memory seeds.
	var board = load("res://presentation/book/commission_board_page.gd").new()
	var page: VBoxContainer = scene.call("_book_page", "commissions", -1.0, board)
	var postings: Array[Dictionary] = []
	for offer in offers:
		postings.append({"title": defs.missions[offer.destination_id].title,
			"painting": scene.call("_destination_plate", offer.destination_id),
			"length": offer.length, "description": offer.description,
			"story_title": offer.get("story_title", ""),
			"chapter_number": offer.get("chapter_number", 0),
			"chapter_count": offer.get("chapter_count", 0),
			"choose": Callable(scene, "_select_commission").bind(offer)})
	board.populate(page, {"guild_name": profile.name, "balance": profile.points,
		"petitions": Callable(scene, "_show_petitions"), "refresh_failed": failed_refresh,
		"receipt": summary, "postings": postings})


func _check_layout(context: String, offers: Array, failed_refresh: bool,
		guild_name := LONG_NAME) -> void:
	var bounds := Rect2(Vector2.ZERO, Vector2(viewport.size))
	var book := _node("CommissionsScreen") as Control
	_check(book.get_global_rect().is_equal_approx(bounds),
		"%s: binding fits %s, got %s" % [context, bounds.size, book.size])
	var visible := _visible_text()
	_check(guild_name in visible and "Guild points: 1" in visible,
		context + ": guild identity and current balance remain present")
	_check((REFRESH_WARNING in visible) == failed_refresh, context + ": notice reflects the refresh result")
	_check("The mission count includes the final mission." not in visible,
		context + ": board has no footer filler")
	for utility in ["GuildHonors", "PlaySet", "ReplayPractice"]:
		var action := _node(utility) as Control
		_check(action == null or not action.is_visible_in_tree(),
			context + ": " + utility + " is not in the board footer")
	var petitions := _node("Petitions") as Button
	_check(petitions != null and not petitions.disabled and bounds.encloses(petitions.get_global_rect()),
		context + ": Guild petitions remains reachable")
	var summary := _node("SettlementSummary") as Label
	if summary != null and summary.text.begins_with("Last commission:"):
		var ledger := _node("GuildLedger") as Control
		var more := _node("SettlementDetails") as Button
		var printed := summary.get_theme_font("font").get_string_size(summary.text, HORIZONTAL_ALIGNMENT_LEFT,
			-1, summary.get_theme_font_size("font_size"))
		_check(summary.size.x >= printed.x and ledger != null
			and is_equal_approx(ledger.global_position.x, summary.global_position.x)
			and ledger.get_global_rect().end.y <= summary.get_global_rect().position.y,
			context + ": complete last commission headline sits beneath guild points and Guild Hall")
		var gap := more.global_position.x - summary.get_global_rect().end.x
		_check(gap >= 0 and gap < summary.get_theme_font_size("font_size"),
			context + ": details button immediately follows the headline")
	var art_height := -1.0
	for index in offers.size():
		var copy := _node("CommissionText_%d" % index) as Label
		var details := _node("CommissionDetails_%d" % index) as ScrollContainer
		var action := _node("Commission_%d" % index) as Button
		var card := _node("CommissionCard_%d" % index) as Control
		if copy == null or details == null or action == null or card == null:
			_check(false, "%s: posting %d exposes its text, scroll region, and action" % [context, index])
			continue
		_check(copy.text == offers[index].description and copy.max_lines_visible < 0
			and offers[index].description in action.accessibility_description
			and ("%d missions" % offers[index].length) in action.accessibility_description,
			"%s: posting %d retains complete authored copy and mission count" % [context, index])
		_check(details.is_visible_in_tree() and bounds.encloses(details.get_global_rect())
			and card.get_global_rect().encloses(details.get_global_rect()),
			"%s: posting %d reading region fits the card" % [context, index])
		_check(action.is_visible_in_tree() and not action.disabled and bounds.encloses(action.get_global_rect())
			and card.get_global_rect().encloses(action.get_global_rect()),
			"%s: posting %d action remains fully reachable" % [context, index])
		var paintings := card.find_children("*", "TextureRect", true, false)
		if not paintings.is_empty():
			var painting := paintings[0] as TextureRect
			_check(painting.is_visible_in_tree() and painting.texture != null
				and painting.size.y > action.size.y and card.get_global_rect().encloses(painting.get_global_rect()),
				"%s: posting %d has a substantial uncropped art area" % [context, index])
			if art_height >= 0.0:
				_check(is_equal_approx(painting.size.y, art_height), context + ": posting paintings share one height")
			art_height = painting.size.y
		else:
			_check(false, "%s: posting %d has a destination painting" % [context, index])
		var action_rect := action.get_global_rect()
		var bar := details.get_v_scroll_bar()
		if bar.max_value - bar.page > bar.min_value:
			_check(bar.focus_mode != Control.FOCUS_NONE and not bar.accessibility_name.is_empty(),
				"%s: posting %d overflow supports named keyboard scrolling" % [context, index])
			bar.grab_focus()
			for down in [true, false]:
				var event := InputEventKey.new()
				event.keycode = KEY_DOWN
				event.pressed = down
				viewport.push_input(event, true)
				await process_frame
			_check(details.scroll_vertical > 0, "%s: posting %d scrolls by keyboard" % [context, index])
			details.scroll_vertical = int(bar.max_value)
			await process_frame
		var reading := details.get_global_rect()
		var text_rect := copy.get_global_rect()
		_check(text_rect.position.x >= reading.position.x - 1.0
			and text_rect.end.x <= reading.end.x + 1.0 and text_rect.end.y <= reading.end.y + 1.0,
			"%s: posting %d reveals the end of its copy without horizontal clipping" % [context, index])
		_check(action.get_global_rect().is_equal_approx(action_rect),
			"%s: posting %d action stays fixed while reading" % [context, index])
		details.scroll_vertical = 0
