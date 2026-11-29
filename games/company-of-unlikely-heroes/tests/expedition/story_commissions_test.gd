extends SceneTree

# Run: godot --headless --path games/company-of-unlikely-heroes --script res://tests/expedition/story_commissions_test.gd
const Catalog = preload("res://content/catalog.gd")
const Commissions = preload("res://expedition/commissions.gd")
const GuildProfile = preload("res://guild/guild_profile.gd")
const Adventure = preload("res://expedition/adventure.gd")
const Rules = preload("res://rules/rules.gd")
const Controlled = preload("res://tests/fixtures/controlled_commission.gd")
const CHAPTERS := ["unreasonable_eviction", "modest_retirement", "empty_mountain", "one_last_flight"]
const SIDE_ROADS := ["slayers_yard_sale", "ditch_right_of_way", "knock_before_opening",
	"scree_run", "make_an_example"]
const ROAD_SLOTS := [1, 2, 4, 5, 7]
const PARTY := ["knight", "healer", "wizard"]

var failures: Array[String] = []
var commissions: Script = Commissions
var guild_profile: Script = GuildProfile


func _initialize() -> void:
	var source := Catalog.read_source(Catalog.DEFAULT_PATH)
	if source.has("error"):
		_check(false, "Stock catalog loads: " + str(source.error))
	else:
		var defs: Dictionary = source.definitions
		_test_reports(defs)
		_test_saved_first_board(defs)
		_test_story_returns(defs)
		_test_story_rotation(defs)
		_test_legacy_profile(defs)
		_test_unprepared_departure(defs)
		_test_external_story_rejection(defs)
	if failures.is_empty():
		print("PASS: story commissions")
	else:
		for failure in failures:
			push_error("FAIL: " + failure)
	quit(0 if failures.is_empty() else 1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _test_reports(defs: Dictionary) -> void:
	for index in CHAPTERS.size():
		var id: String = CHAPTERS[index]
		var report: Dictionary = defs.get("mission_reports", {}).get(id, {})
		_check(not report.get("destination_descriptors", []).is_empty(),
			id + ": authored destination has an ordinary replay listing")
		_check(defs.get("missions", {}).get(id, {}).get("tier") == (6 if index == 3 else 3),
			id + ": destination uses its authored outing tier")
	# A seed sweep exercises actual ordinary draws, rather than inspecting private
	# pool representation. The chain is not opted in to a fresh guild.
	for seed_value in range(64):
		var offers: Array = Commissions.board(defs, seed_value)
		_check(offers.size() == 3, "Ordinary board remains valid with the story excluded")
		for offer in offers:
			_check(offer.get("destination_id") not in CHAPTERS,
				"Uncompleted story destination does not leak into ordinary offers")


func _test_saved_first_board(defs: Dictionary) -> void:
	if not guild_profile.has_method("prepare_story_board") or not commissions.has_method("guild_board"):
		_check(false, "Saved story board can be prepared and read through the guild boundary")
		return
	var path := "user://story_commissions_test_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	var created: Dictionary = GuildProfile.create(path, "Story Test Guild", 147258)
	_check(not created.has("error") and created.get("points") == 0,
		"Fresh disposable guild starts at zero points")
	if not created.has("error"):
		var prepared: Dictionary = guild_profile.call("prepare_story_board", path, created, defs)
		_check(not prepared.has("error"), "Fresh guild prepares its story board: " + str(prepared))
		if not prepared.has("error"):
			var offers: Array = commissions.call("guild_board", defs, prepared)
			_check(offers.size() == 3, "Fresh saved board has exactly three offers")
			if offers.size() == 3:
				var lengths: Array = []
				var featured := 0
				for offer in offers:
					lengths.append(offer.get("length"))
					if offer.get("destination_id") in CHAPTERS:
						featured += 1
						_check(offer.get("destination_id") == CHAPTERS[0],
							"Zero-point story offer is the first chapter")
				_check(lengths == [5, 5, 10], "Featuring the story preserves 5/5/10 lengths")
				_check(featured == 1, "Zero-point guild sees exactly one featured story chapter")
			var reloaded: Dictionary = GuildProfile.load_profile(path)
			_check(not reloaded.has("error"), "Prepared guild reloads")
			if not reloaded.has("error"):
				_check(offers == commissions.call("guild_board", defs, reloaded),
					"Reloading the saved guild does not reroll the board")
	for owned_path in [path, path + ".backup"]:
		if FileAccess.file_exists(owned_path):
			_check(DirAccess.remove_absolute(ProjectSettings.globalize_path(owned_path)) == OK,
				"Remove disposable profile: " + owned_path)


# Keep the authored routes, tiers, reports and story, but use one controlled
# defeat-all encounter. Only committed Rules outcomes may settle a return.
func _controlled_stock(source: Dictionary) -> Dictionary:
	var defs := Controlled.build(source)
	defs.commission_settings = source.commission_settings.duplicate(true)
	defs.mission_reports = source.mission_reports.duplicate(true)
	defs.mission_kinds = source.mission_kinds.duplicate(true)
	defs["story_chains"] = source.get("story_chains", {}).duplicate(true)
	var template: Dictionary = defs.missions.test_commission_road_0_0
	var controlled_ids: Array = defs.mission_reports.keys()
	for id in SIDE_ROADS:
		if id not in controlled_ids:
			controlled_ids.append(id)
	for id in controlled_ids:
		var mission: Dictionary = defs.missions[id]
		mission.encounter = template.encounter
		mission.objective = template.objective.duplicate(true)
		mission.failures = template.failures.duplicate(true)
		mission.erase("enemy_max_hp")
	return defs


func _featured(board: Array) -> Dictionary:
	for offer in board:
		if offer.get("origin") == "story":
			return offer
	return {}


func _play(defs: Dictionary, profile: Dictionary, offer: Dictionary, wins_before_forfeit := -1,
		defeat := false) -> Dictionary:
	var run := Adventure.start_guild_commission(defs, offer, PARTY, profile, {}, 444)
	if run.get("phase") != "route":
		_check(false, "Featured guild outing starts: " + str(offer))
		return {}
	var rules := Rules.new()
	for index in int(offer.length):
		if run.get("phase") == "route":
			var reports: Array = run.get("reports", [])
			if reports.size() != 2:
				_check(false, "Each road supplies two reports")
				return {}
			run = Adventure.choose_route(run, reports[0].mission_id)
		var deployed := Adventure.begin_mission(run)
		if deployed.get("phase") != "mission":
			_check(false, "Controlled route deploys mission %d" % index)
			return {}
		if index == int(offer.length) - 1:
			_check(deployed.mission.get("mission_id") == offer.destination_id,
				"Final slot deploys the named destination, not a side road")
		var state: Dictionary = deployed.mission.duplicate(true)
		var terminal: Dictionary
		if index == wins_before_forfeit:
			if defeat:
				for unit in state.units:
					if unit.id in PARTY:
						unit.hp = 0
				terminal = rules.commit_round(state, rules.preview_round(state))
			else:
				terminal = rules.forfeit(state)
		else:
			for unit in state.units:
				if rules.entity_profile(state, unit.id).get("team") == "enemies":
					unit.hp = 0
			terminal = rules.commit_round(state, rules.preview_round(state))
			if terminal.get("outcome") != "victory":
				_check(false, "Controlled mission commits victory at %d" % index)
				return {}
		run = Adventure.settle_mission(deployed, terminal)
		if run.get("phase") == "finished":
			return run
		if run.get("phase") == "reward":
			var rewards: Array = run.get("reward_offers", [])
			if rewards.is_empty():
				_check(false, "Road reward is available")
				return {}
			run = Adventure.choose_reward(run, rewards[0].hero_id, rewards[0].upgrade_id)
	_check(false, "Controlled outing reaches a terminal result")
	return {}


# Exercise the actual guild departure and route transitions. Change only the
# scouting RNG at the reward boundary, so every sample retains its real
# profile, offer, traversed missions and previous clue.
func _sample_side_roads(defs: Dictionary, profile: Dictionary, completed: int, label: String) -> void:
	var board: Array = Commissions.guild_board(defs, profile)
	for road_index in SIDE_ROADS.size():
		var id: String = SIDE_ROADS[road_index]
		var slot: int = ROAD_SLOTS[road_index]
		var unlocked := completed >= mini(road_index + 1, 4)
		var origins := {}
		for offer in board:
			if int(offer.length) > slot + 1:
				origins[offer.get("origin", "ordinary")] = offer
		for origin in origins:
			var seen := 0
			var absent := 0
			# A smaller locked sweep checks exclusion; unlocked roads need more
			# samples because they compete with the existing ordinary pool.
			for seed_value in range(32 if unlocked else 8):
				var reports := _sample_fork(defs, profile, origins[origin], slot, seed_value, label)
				if reports.size() != 2:
					continue
				var ids: Array = reports.map(func(report): return report.get("mission_id", ""))
				if id in ids:
					seen += 1
				else:
					absent += 1
			_check(seen == 0 if not unlocked else seen > 0,
				"%s: %s is %s on %s forks at road slot %d" % [
					label, id, "eligible" if unlocked else "locked", origin, slot + 1])
			if unlocked:
				_check(absent > 0, "%s: %s is not a guaranteed %s fork" % [label, id, origin])


func _sample_fork(defs: Dictionary, profile: Dictionary, offer: Dictionary,
		target_slot: int, seed_value: int, label: String) -> Array:
	var run := Adventure.start_guild_commission(defs, offer, PARTY, profile, {}, 444)
	var rules := Rules.new()
	var promised := ""
	var visited: Array = []
	for index in range(target_slot + 1):
		var reports: Array = run.get("reports", [])
		_check(run.get("phase") == "route" and reports.size() == 2,
			"%s: seeded slot %d has two routes" % [label, index + 1])
		if reports.size() != 2:
			return []
		var kinds: Array = []
		for report in reports:
			var id: String = report.get("mission_id", "")
			var info: Dictionary = defs.mission_reports.get(id, {})
			kinds.append(info.get("kind", ""))
			_check(defs.missions.get(id, {}).get("tier") == [1, 1, 2, 2, 3, 4, 4, 5, 5][index],
				"%s: %s obeys tier at slot %d" % [label, id, index + 1])
			var base: String = defs.missions.get(id, {}).get("base_mission_id", id)
			var visited_bases: Array = visited.map(func(old_id):
				return defs.missions.get(old_id, {}).get("base_mission_id", old_id))
			if base in visited_bases:
				for candidate in defs.mission_reports:
					var other: Dictionary = defs.mission_reports[candidate]
					if not other.has("destination_descriptors") and other.get("kind") == info.get("kind") \
							and defs.missions[candidate].get("tier") == defs.missions[id].get("tier"):
						# Locked roads are not alternatives to an eligible repeat.
						if candidate not in SIDE_ROADS:
							var candidate_base: String = defs.missions[candidate].get("base_mission_id", candidate)
							_check(candidate_base in visited_bases, "%s: repeat avoids fresh ordinary roads of its kind" % label)
		_check(kinds[0] != kinds[1] and (promised.is_empty() or kinds.count(promised) == 1),
			"%s: fork has distinct kinds and keeps its previous clue" % label)
		if index == target_slot:
			return reports
		var selected: Dictionary = reports[0]
		visited.append(selected.mission_id)
		promised = selected.hint_kind
		run = Adventure.choose_route(run, selected.mission_id)
		var deployed := Adventure.begin_mission(run)
		if deployed.get("phase") != "mission":
			_check(false, label + ": sampled road deploys")
			return []
		var state: Dictionary = deployed.mission.duplicate(true)
		for unit in state.units:
			if rules.entity_profile(state, unit.id).get("team") == "enemies":
				unit.hp = 0
		var terminal := rules.commit_round(state, rules.preview_round(state))
		run = Adventure.settle_mission(deployed, terminal)
		var rewards: Array = run.get("reward_offers", [])
		if run.get("phase") != "reward" or rewards.is_empty():
			_check(false, label + ": sampled road reaches reward")
			return []
		# Give each sampled next fork a reproducible independent scouting state.
		run.route_rng_state = Commissions.starting_rng_state(seed_value * 37 + index)
		run = Adventure.choose_reward(run, rewards[0].hero_id, rewards[0].upgrade_id)
	return []


func _test_story_returns(stock: Dictionary) -> void:
	if not guild_profile.has_method("prepare_story_board") or not commissions.has_method("guild_board") \
			or not guild_profile.has_method("set_story_replay_preference"):
		_check(false, "Story settlement and replay boundaries are available")
		return
	var defs := _controlled_stock(stock)
	var story_id := ""
	for id in defs.get("story_chains", {}):
		var chapters: Array = defs.story_chains[id].get("chapters", [])
		if not chapters.is_empty() and chapters[0].get("destination_id") == CHAPTERS[0]:
			story_id = id
	if story_id.is_empty():
		_check(false, "Stock story contains the ordered dragon chapters")
		return
	var path := "user://story_returns_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	var profile := GuildProfile.create(path, "Story Return Test", 1601)
	if not profile.has("error"):
		profile = guild_profile.call("prepare_story_board", path, profile, defs)
	if profile.has("error"):
		_check(false, "Story return profile is prepared: " + str(profile))
	else:
		_exercise_story_returns(path, profile, defs, story_id)
	for owned_path in [path, path + ".backup"]:
		if FileAccess.file_exists(owned_path):
			_check(DirAccess.remove_absolute(ProjectSettings.globalize_path(owned_path)) == OK,
				"Remove disposable profile: " + owned_path)


func _exercise_story_returns(path: String, profile: Dictionary, defs: Dictionary, story_id: String) -> void:
	var board: Array = commissions.call("guild_board", defs, profile)
	var first := _featured(board)
	if first.is_empty():
		_check(false, "First story chapter is featured")
		return
	var forged := first.duplicate(true)
	forged.destination_id = CHAPTERS[1]
	_check(Adventure.start_guild_commission(defs, forged, PARTY, profile, {}, 444).is_empty(),
		"Changing a featured offer cannot launch a later chapter")
	var loss := _play(defs, profile, first, 4)
	if loss.is_empty():
		return
	var prior := profile.duplicate(true)
	_sample_side_roads(defs, profile, 0, "before settlement")
	var settled := GuildProfile.settle_return(path, profile, loss, 1602)
	if settled.has("error"):
		_check(false, "Destination forfeit settles: " + str(settled))
		return
	profile = GuildProfile.load_profile(path)
	_check(profile.get("points") == 4 and profile.get("lifetime_points") == 4,
		"Forfeit retains four road points in balance and lifetime total")
	_check(profile.get("story_wins", {}).get(story_id, []).is_empty(), "Forfeit does not win the chapter")
	_sample_side_roads(defs, profile, 0, "after forfeit")
	_check(_featured(commissions.call("guild_board", defs, profile)).get("destination_id") == CHAPTERS[0],
		"Destination forfeit keeps the first chapter eligible")
	GuildProfile.settle_return(path, prior, loss, 1602)
	_check(GuildProfile.load_profile(path) == profile, "Retry cannot credit a forfeit twice")
	_check(Adventure.start_guild_commission(defs, first, PARTY, profile, {}, 444).is_empty(),
		"An offer from a settled board is stale")
	var defeat_offer := _featured(commissions.call("guild_board", defs, profile))
	var defeated := _play(defs, profile, defeat_offer, 4, true)
	if defeated.is_empty() or defeated.get("outcome") != "defeat":
		_check(false, "Controlled destination defeat commits")
		return
	var defeat_result := GuildProfile.settle_return(path, profile, defeated, 16020)
	if defeat_result.has("error"):
		_check(false, "Destination defeat settles: " + str(defeat_result))
		return
	profile = GuildProfile.load_profile(path)
	_sample_side_roads(defs, profile, 0, "after defeat")
	for index in CHAPTERS.size():
		board = commissions.call("guild_board", defs, profile)
		var offer := _featured(board)
		_check(offer.get("destination_id") == CHAPTERS[index]
			and offer.get("chapter_number") == index + 1 and offer.get("chapter_count") == 4,
			"Chapter %d is the featured eligible chapter" % (index + 1))
		if offer.is_empty() or offer.get("destination_id") != CHAPTERS[index]:
			return
		_check(offer.get("length") == (10 if index == 3 else 5), "Chapter has its authored length")
		_check(offer.get("story_id") == story_id
			and offer.get("story_title") == defs.story_chains[story_id].title
			and offer.get("description") == defs.story_chains[story_id].chapters[index].description,
			"Story card identifies the story and authored chapter listing")
		var run := _play(defs, profile, offer)
		if run.is_empty():
			return
		var before := profile.duplicate(true)
		_sample_side_roads(defs, before, index, "chapter %d victory not yet settled" % (index + 1))
		var result := GuildProfile.settle_return(path, profile, run, 1603 + index)
		if result.has("error"):
			_check(false, "Chapter victory settles: " + str(result))
			return
		profile = GuildProfile.load_profile(path)
		_check(profile.get("story_wins", {}).get(story_id, []) == CHAPTERS.slice(0, index + 1),
			"Settled victory records exactly the ordered chapter prefix")
		_check(profile.get("lifetime_points") == before.get("lifetime_points", 0) + (14 if index == 3 else 9),
			"Settled chapter credits its earned lifetime points")
		_sample_side_roads(defs, profile, index + 1, "chapter %d settled and reloaded" % (index + 1))
		GuildProfile.settle_return(path, before, run, 1603 + index)
		_check(GuildProfile.load_profile(path) == profile, "Retry cannot duplicate a chapter win or payout")
		if index == 0:
			var purchased := GuildProfile.purchase(path, profile, defs, "order_knight_advance")
			_check(not purchased.has("error"), "A chapter payout can be spent on a petition")
			if not purchased.has("error"):
				profile = GuildProfile.load_profile(path)
				_sample_side_roads(defs, profile, 1, "chapter 1 after spending and reload")
	_check(_featured(commissions.call("guild_board", defs, profile)).is_empty(),
		"Completed story no longer occupies a featured slot")
	_check(story_id not in profile.get("story_replay_preferences", []), "Replay starts unchecked")
	var snapshot: Array = commissions.call("guild_board", defs, profile)
	var enabled: Dictionary = guild_profile.call("set_story_replay_preference", path, profile, defs, story_id, true)
	_check(not enabled.has("error"), "Completed story can be opted in")
	if not enabled.has("error"):
		_sample_side_roads(defs, enabled, 4, "Play set enabled")
		_check(commissions.call("guild_board", defs, enabled) == snapshot,
			"Enabling replay does not change the already offered board")
		_check(commissions.call("guild_board", defs, GuildProfile.load_profile(path)) == snapshot,
			"Pending replay preference survives reload without a reroll")
		_test_replay_after_renewal(path, enabled, defs, story_id)


func _test_replay_after_renewal(path: String, profile: Dictionary, defs: Dictionary, story_id: String) -> void:
	var wins: Array = profile.get("story_wins", {}).get(story_id, []).duplicate()
	var replay := {}
	for index in range(40):
		var board: Array = commissions.call("guild_board", defs, profile)
		if board.size() != 3:
			_check(false, "Completed story has a normal board")
			return
		for offer in board:
			if offer.get("destination_id") in CHAPTERS:
				replay = offer
				break
		if not replay.is_empty():
			break
		var run := _play(defs, profile, board[0], 0)
		if run.is_empty():
			return
		var result := GuildProfile.settle_return(path, profile, run, 1700 + index)
		if result.has("error"):
			_check(false, "Ordinary return renews replay-enabled board: " + str(result))
			return
		profile = GuildProfile.load_profile(path)
	_check(not replay.is_empty(), "Opted-in story destinations can appear in later ordinary draws")
	if replay.is_empty():
		return
	_check(replay.get("origin") == "ordinary", "Replay has ordinary origin")
	var replay_run := _play(defs, profile, replay)
	if replay_run.is_empty():
		return
	var replay_result := GuildProfile.settle_return(path, profile, replay_run, 1800)
	if replay_result.has("error"):
		_check(false, "Ordinary replay settles: " + str(replay_result))
		return
	profile = GuildProfile.load_profile(path)
	_check(profile.get("story_wins", {}).get(story_id, []) == wins,
		"Winning an ordinary replay does not restart or advance the story")
	_sample_side_roads(defs, profile, 4, "ordinary replay settled")
	var offered: Array = commissions.call("guild_board", defs, profile)
	var disabled: Dictionary = guild_profile.call("set_story_replay_preference", path, profile, defs, story_id, false)
	if disabled.has("error"):
		_check(false, "Replay can be disabled: " + str(disabled))
		return
	_sample_side_roads(defs, disabled, 4, "Play set disabled")
	_check(commissions.call("guild_board", defs, disabled) == offered,
		"Disabling replay leaves current offers unchanged")
	var run := _play(defs, disabled, offered[0], 0)
	if run.is_empty():
		return
	var result := GuildProfile.settle_return(path, disabled, run, 1801)
	if result.has("error"):
		_check(false, "Return after disabling replay settles: " + str(result))
		return
	for offer in commissions.call("guild_board", defs, GuildProfile.load_profile(path)):
		_check(offer.get("destination_id") not in CHAPTERS,
			"Disabled story destinations are excluded on the next board")


func _test_story_rotation(stock: Dictionary) -> void:
	if not guild_profile.has_method("prepare_story_board") or not commissions.has_method("guild_board"):
		return
	var defs := _controlled_stock(stock)
	var original := {}
	for chain in defs.get("story_chains", {}).values():
		if not chain.get("chapters", []).is_empty() \
				and chain.chapters[0].get("destination_id") == CHAPTERS[0]:
			original = chain.duplicate(true)
	if original.is_empty():
		return
	var second: Dictionary = original.duplicate(true)
	second.title = "A second test story"
	second.unlock_points = 4
	second.chapters = [second.chapters[0]]
	second.chapters[0].destination_id = "test_second_story_destination"
	defs.missions["test_second_story_destination"] = defs.missions[CHAPTERS[0]].duplicate(true)
	defs.mission_reports["test_second_story_destination"] = defs.mission_reports[CHAPTERS[0]].duplicate(true)
	original.unlock_points = 0
	defs["story_chains"] = {"a_test_story": original, "z_test_story": second}
	defs.guild_progression.petitions.order_knight_advance.cost = 4
	var path := "user://story_rotation_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	var profile := GuildProfile.create(path, "Story Rotation Test", 2100)
	if not profile.has("error"):
		profile = guild_profile.call("prepare_story_board", path, profile, defs)
	if profile.has("error"):
		_check(false, "Rotation profile is prepared: " + str(profile))
	else:
		_exercise_rotation(path, profile, defs)
	for owned_path in [path, path + ".backup"]:
		if FileAccess.file_exists(owned_path):
			_check(DirAccess.remove_absolute(ProjectSettings.globalize_path(owned_path)) == OK,
				"Remove disposable profile: " + owned_path)


func _exercise_rotation(path: String, profile: Dictionary, defs: Dictionary) -> void:
	var first := _featured(commissions.call("guild_board", defs, profile))
	_check(first.get("story_id") == "a_test_story",
		"Only the zero-threshold story is eligible below the second threshold")
	if first.is_empty():
		return
	var run := _play(defs, profile, first, 4)
	if run.is_empty():
		return
	var result := GuildProfile.settle_return(path, profile, run, 2101)
	if result.has("error"):
		_check(false, "Four-road return settles at the threshold: " + str(result))
		return
	profile = GuildProfile.load_profile(path)
	var board: Array = commissions.call("guild_board", defs, profile)
	var featured := _featured(board)
	_check(profile.get("lifetime_points") == 4 and featured.get("story_id") == "z_test_story",
		"At the exact earned threshold, rotation features the newly eligible story")
	_check(Adventure.start_guild_commission(defs, first, PARTY, profile, {}, 444).is_empty(),
		"An eligible but unfeatured chapter cannot depart using the previous offer")
	var purchased := GuildProfile.purchase(path, profile, defs, "order_knight_advance")
	if purchased.has("error"):
		_check(false, "Earned points buy the controlled petition: " + str(purchased))
		return
	profile = GuildProfile.load_profile(path)
	_check(profile.get("points") == 0 and profile.get("lifetime_points") == 4,
		"Spending points does not reduce lifetime earnings")
	_check(commissions.call("guild_board", defs, profile) == board,
		"Purchase and reload do not reroll the existing board")
	var ordinary := {}
	for offer in board:
		if offer.get("origin") == "ordinary":
			ordinary = offer
			break
	if ordinary.is_empty():
		_check(false, "Two-story board retains ordinary offers")
		return
	run = _play(defs, profile, ordinary, 0)
	if run.is_empty():
		return
	result = GuildProfile.settle_return(path, profile, run, 2102)
	if result.has("error"):
		_check(false, "Ordinary return rotates the story board: " + str(result))
		return
	profile = GuildProfile.load_profile(path)
	_check(_featured(commissions.call("guild_board", defs, profile)).get("story_id") == "a_test_story",
		"An ordinary return rotates to the next eligible story without a story win")
	board = commissions.call("guild_board", defs, profile)
	ordinary = {}
	for offer in board:
		if offer.get("origin") == "ordinary":
			ordinary = offer
			break
	if ordinary.is_empty():
		_check(false, "Rotated board retains an ordinary offer")
		return
	run = _play(defs, profile, ordinary, 0)
	if run.is_empty():
		return
	result = GuildProfile.settle_return(path, profile, run, 2103)
	if result.has("error"):
		_check(false, "Second ordinary return rotates the story board: " + str(result))
		return
	profile = GuildProfile.load_profile(path)
	_check(_featured(commissions.call("guild_board", defs, profile)).get("story_id") == "z_test_story",
		"Previously earned threshold remains eligible after spending and reload")


func _test_legacy_profile(defs: Dictionary) -> void:
	if not guild_profile.has_method("prepare_story_board"):
		return
	var path := "user://story_legacy_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	var stored := {"version": 2, "name": "Legacy Story Guild", "board_seed": "2200",
		"guild_id": "a".repeat(64), "points": "7", "board_generation": "2",
		"recruited_ids": ["knight", "healer", "wizard", "alchemist"],
		"purchased_ids": [],
		"preferred_loadouts": {"alchemist": {"slots": {"offense": "alchemist_acid",
			"utility": "alchemist_potion"}, "order_id": "order_throw_samples"}},
		"last_receipt": {}}
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_check(false, "Legacy test fixture can be written")
		return
	file.store_string(JSON.stringify(stored))
	file.close()
	var legacy := GuildProfile.load_profile(path)
	if legacy.has("error"):
		_check(false, "Legacy profile loads: " + str(legacy))
	else:
		var prepared: Dictionary = guild_profile.call("prepare_story_board", path, legacy, defs)
		if prepared.has("error"):
			_check(false, "Legacy story board prepares: " + str(prepared))
		else:
			var reloaded := GuildProfile.load_profile(path)
			_check(reloaded.get("points") == 7 and reloaded.get("lifetime_points") == 7,
				"Legacy balance is the known lifetime lower bound")
			_check(reloaded.get("recruited_ids") == legacy.get("recruited_ids")
				and reloaded.get("purchased_ids") == legacy.get("purchased_ids")
				and reloaded.get("preferred_loadouts") == stored.preferred_loadouts,
				"Migration preserves recruits, purchases and preferred loadouts")
			var recorded_wins: Dictionary = reloaded.get("story_wins", {})
			_check(recorded_wins.values().all(func(wins): return wins is Array and wins.is_empty())
				and reloaded.get("story_replay_preferences", []).is_empty(),
				"Legacy guild starts without chapter wins or replay opt-ins")
	for owned_path in [path, path + ".backup"]:
		if FileAccess.file_exists(owned_path):
			_check(DirAccess.remove_absolute(ProjectSettings.globalize_path(owned_path)) == OK,
				"Remove disposable legacy profile: " + owned_path)


func _test_unprepared_departure(defs: Dictionary) -> void:
	var path := "user://story_departure_legacy_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	# Creating without catalog definitions writes the pre-story v3 format.
	var legacy := GuildProfile.create(path, "Unprepared Guild", 147258)
	if legacy.has("error"):
		_check(false, "Unprepared guild fixture is created: " + str(legacy))
	else:
		var stored: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		_check(stored is Dictionary and stored.get("version") == 3 and not legacy.has("story_board"),
			"Departure fixture is a real unprepared v3 profile")
		var ordinary := Commissions.board(defs, legacy.board_seed)
		_check(ordinary.size() == 3, "Legacy board offers ordinary jobs for the bypass check")
		if ordinary.size() == 3:
			_check(Adventure.start_guild_commission(defs, ordinary[0], PARTY, legacy, {}, 444).is_empty(),
				"Unprepared legacy guild cannot depart against a story-enabled catalog")
			var story_free := defs.duplicate(true)
			story_free.erase("story_chains")
			for id in story_free.mission_reports.keys():
				if story_free.mission_reports[id].has("requires_chapter_win"):
					story_free.mission_reports.erase(id)
			var legacy_board := Commissions.board(story_free, legacy.board_seed)
			_check(legacy_board.size() == 3 and not Adventure.start_guild_commission(
				story_free, legacy_board[0], PARTY, legacy, {}, 444).is_empty(),
				"Story-free legacy catalogs still accept their ordinary guild offers")
		var prepared := GuildProfile.prepare_story_board(path, legacy, defs)
		if prepared.has("error"):
			_check(false, "Legacy guild prepares before departure: " + str(prepared))
		else:
			var featured := _featured(Commissions.guild_board(defs, prepared))
			_check(not featured.is_empty() and not Adventure.start_guild_commission(
				defs, featured, PARTY, prepared, {}, 444).is_empty(),
				"Prepared legacy guild can depart on its featured chapter")
	for owned_path in [path, path + ".backup"]:
		if FileAccess.file_exists(owned_path):
			_check(DirAccess.remove_absolute(ProjectSettings.globalize_path(owned_path)) == OK,
				"Remove disposable departure profile: " + owned_path)


func _test_external_story_rejection(defs: Dictionary) -> void:
	var path := "user://external_story_catalog_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_check(false, "External story catalog fixture can be written")
		return
	file.store_string(JSON.stringify(defs))
	file.close()
	var loaded := Catalog.read_source(path, false)
	_check(loaded.has("error") and "story_chains" in str(loaded.get("error", "")),
		"External story declarations are rejected with a clear diagnostic")
	_check(DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK,
		"Remove disposable external catalog")
