extends SceneTree

# Run: godot --headless --path games/company-of-unlikely-heroes --script res://tests/expedition/story_commissions_test.gd
const Catalog = preload("res://content/catalog.gd")
const Commissions = preload("res://expedition/commissions.gd")
const GuildProfile = preload("res://guild/guild_profile.gd")
const Adventure = preload("res://expedition/adventure.gd")
const Rules = preload("res://rules/rules.gd")
const Controlled = preload("res://tests/fixtures/controlled_commission.gd")
const StoryChains = preload("res://expedition/story_chains.gd")
const CHAPTERS := ["unreasonable_eviction", "modest_retirement", "empty_mountain", "one_last_flight"]
const UNDERNEATH := ["source_of_the_powder", "preventing_a_tragedy",
	"bringing_this_to_an_beginning", "learning_the_truth", "noble_villainy"]
const UNDERNEATH_ROADS := [
	["one_sack_left", "ambush"],
	["a_toll_for_your_own_good", "formation"],
	["the_long_way_round", "skirmish"],
	["who_sent_the_collectors", "rival_band"],
	["bread_at_first_bell", "ambush"],
]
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
		if "--multiround-only" in OS.get_cmdline_user_args():
			_test_multiround_return(defs)
			for failure in failures:
				push_error("FAIL: " + failure)
			if failures.is_empty():
				print("PASS: multi-round guild record")
			quit(0 if failures.is_empty() else 1)
			return
		_test_reports(defs)
		_test_underneath_unlock(defs)
		_test_underneath_reward_roads(defs)
		_test_mission_gate_fingerprint(defs)
		_test_underneath_saved_board(defs)
		_test_saved_first_board(defs)
		_test_story_returns(defs)
		_test_multiround_return(defs)
		_test_story_rotation(defs)
		_test_legacy_profile(defs)
		_test_unprepared_departure(defs)
		_test_external_story_rejection(defs)
		_test_custom_record_boundary(defs)
	if failures.is_empty():
		print("PASS: story commissions")
	else:
		for failure in failures:
			push_error("FAIL: " + failure)
	quit(0 if failures.is_empty() else 1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _test_underneath_reward_roads(defs: Dictionary) -> void:
	var reports: Dictionary = defs.get("mission_reports", {})
	var missions: Dictionary = defs.get("missions", {})
	for index in UNDERNEATH_ROADS.size():
		var id: String = UNDERNEATH_ROADS[index][0]
		var kind: String = UNDERNEATH_ROADS[index][1]
		var tier := index + 1
		var report: Dictionary = reports.get(id, {})
		var mission: Dictionary = missions.get(id, {})
		_check(not report.is_empty() and report.get("kind") == kind
			and report.get("requires_chapter_win") == UNDERNEATH[index]
			and not report.has("destination_descriptors"),
			id + " is an ordinary road report gated by its chapter")
		_check(not mission.is_empty() and mission.get("tier") == tier
			and mission.get("objective", {}).get("handler") == "defeat_all",
			id + " is a defeat-all mission at its road tier")
		var wiped := false
		for failure in mission.get("failures", []):
			if failure.get("handler") == "party_wiped":
				wiped = true
		_check(wiped, id + " loses on party wipe")

		# A saved chapter win alone must unlock the road, with no replay setting.
		for enabled in [false, true]:
			var profile := {"story_wins": {"the_underneath_rising": [UNDERNEATH[index]]},
				"story_replay_preferences": ["the_underneath_rising"] if enabled else []}
			var unlocked := Commissions.unlocked_reward_roads(defs, profile)
			_check(unlocked.has(id), id + " unlocks from a recorded win regardless of Play set")
			for other in UNDERNEATH_ROADS:
				if other[0] != id:
					_check(not unlocked.has(other[0]), str(other[0]) + " needs its own chapter win")
			if not report.is_empty() and not mission.is_empty():
				var available := Commissions._transit_by_kind(reports, missions, tier, unlocked)
				var locked := Commissions._transit_by_kind(reports, missions, tier, {})
				_check(id in available.get(kind, []), id + " enters the matching fork pool")
				_check(id not in locked.get(kind, []), id + " is absent without its chapter win")
				for other_tier in range(1, 6):
					if other_tier != tier:
						var other_pool := Commissions._transit_by_kind(reports, missions, other_tier, unlocked)
						_check(id not in other_pool.get(kind, []), id + " stays out of other tiers")


func _test_underneath_unlock(defs: Dictionary) -> void:
	var story_id := "the_underneath_rising"
	var chain: Dictionary = defs.get("story_chains", {}).get(story_id, {})
	_check(not chain.is_empty(), "Underneath has an authored story chain")
	if chain.is_empty():
		return
	var gate: Variant = chain.get("unlock_mission_wins")
	var count: Variant = gate.get("count") if gate is Dictionary else null
	_check(chain.get("unlock_points") == 0 and gate is Dictionary
		and gate.get("mission_ids") == ["explosive_situation", "veteran_explosive_situation"]
		and (count is int or count is float) and count == 3,
		"Underneath requires three wins across the two explosive missions")
	var chapters: Array = chain.get("chapters", [])
	var destinations: Array = chapters.map(func(chapter): return chapter.get("destination_id"))
	_check(destinations == UNDERNEATH, "Underneath chapter order matches the authored campaign")
	for index in UNDERNEATH.size():
		var id: String = UNDERNEATH[index]
		_check(defs.get("missions", {}).get(id, {}).get("tier") == (6 if index == 4 else 3)
			and not defs.get("mission_reports", {}).get(id, {}).get("destination_descriptors", []).is_empty(),
			id + " has its authored destination tier and an ordinary replay report")
	var profile := {"lifetime_points": 0, "guild_record": {
		"mission_wins": {}, "enemy_kills": {}, "completed_outings": []}, "story_wins": {}}
	for wins in [{}, {"explosive_situation": 2}, {"veteran_explosive_situation": 2},
			{"explosive_situation": 1, "veteran_explosive_situation": 1, "bridge_patrol": 99}]:
		profile.guild_record.mission_wins = wins
		_check(StoryChains.eligible_destination(defs, profile, story_id) == "",
			"Fewer than three qualifying recorded wins stay locked: " + str(wins))
	for wins in [{"explosive_situation": 2, "veteran_explosive_situation": 1},
			{"explosive_situation": 1, "veteran_explosive_situation": 2},
			{"explosive_situation": 3}, {"veteran_explosive_situation": 3}]:
		profile.guild_record.mission_wins = wins
		_check(StoryChains.eligible_destination(defs, profile, story_id) == UNDERNEATH[0],
			"Existing qualifying wins unlock regardless of variant order: " + str(wins))
	_check(StoryChains.eligible_destination(defs, profile, "the_dragon_who_retired") == CHAPTERS[0],
		"The original zero-point story remains eligible")
	for index in UNDERNEATH.size():
		profile.story_wins[story_id] = UNDERNEATH.slice(0, index)
		_check(StoryChains.eligible_destination(defs, profile, story_id) == UNDERNEATH[index],
			"Underneath advances to chapter %d only after preceding wins" % (index + 1))
		var posted := profile.duplicate(true)
		posted["guild_id"] = "underneath-length-fixture"
		posted["board_seed"] = 4040
		posted["board_generation"] = index
		posted["story_board"] = {"fingerprint": Commissions.offer_fingerprint(defs),
			"story_id": story_id, "destination_id": UNDERNEATH[index], "replay_story_ids": []}
		var board := Commissions.guild_board(defs, posted)
		_check(board.size() == 3 and board.map(func(offer): return offer.get("length")) == [5, 5, 10],
			"Underneath chapter %d preserves the 5/5/10 board" % (index + 1))
		if board.size() == 3:
			var slot := 2 if index == 4 else 0
			_check(board[slot].get("origin") == "story"
				and board[slot].get("destination_id") == UNDERNEATH[index]
				and board[slot].get("length") == (10 if index == 4 else 5),
				"Underneath chapter %d features its destination in the correct length slot" % (index + 1))
	profile.story_wins[story_id] = UNDERNEATH.duplicate()
	_check(StoryChains.eligible_destination(defs, profile, story_id) == "",
		"Completed Underneath no longer has a featured chapter")
	var replay_profile := profile.duplicate(true)
	replay_profile["guild_id"] = "underneath-replay-length-fixture"
	replay_profile["board_generation"] = 0
	replay_profile["story_board"] = {"fingerprint": Commissions.offer_fingerprint(defs),
		"story_id": "", "destination_id": "", "replay_story_ids": [story_id]}
	var found_finale := false
	for seed_value in 64:
		replay_profile["board_seed"] = seed_value
		var board := Commissions.guild_board(defs, replay_profile)
		_check(board.size() == 3, "Opted-in Underneath replay produces a valid board")
		if board.size() != 3:
			break
		for index in board.size():
			if board[index].get("destination_id") == UNDERNEATH.back():
				found_finale = true
				_check(index == 2 and board[index].get("length") == 10
					and board[index].get("origin") == "ordinary",
					"Opted-in Noble Villainy replay occupies the ten-mission slot")
		if found_finale:
			break
	_check(found_finale, "Opted-in ordinary draws can offer the Underneath finale")
	var gated := defs.duplicate(true)
	gated.story_chains[story_id].unlock_points = 5
	profile.story_wins = {}
	_check(StoryChains.eligible_destination(gated, profile, story_id) == "",
		"Mission wins do not bypass a separate points requirement")
	profile.lifetime_points = 5
	_check(StoryChains.eligible_destination(gated, profile, story_id) == UNDERNEATH[0],
		"Both points and mission wins satisfy a combined gate")


func _test_mission_gate_fingerprint(defs: Dictionary) -> void:
	var story_id := "the_underneath_rising"
	if not defs.get("story_chains", {}).has(story_id):
		_check(false, "Fingerprint fixture requires the Underneath story")
		return
	var original := Commissions.offer_fingerprint(defs)
	var threshold := defs.duplicate(true)
	threshold.story_chains[story_id].unlock_mission_wins.count = 5
	_check(Commissions.offer_fingerprint(threshold) != original,
		"Changing the mission-win threshold changes the board fingerprint")
	var mission_set := defs.duplicate(true)
	mission_set.story_chains[story_id].unlock_mission_wins.mission_ids = [
		"explosive_situation", "bridge_patrol"]
	_check(Commissions.offer_fingerprint(mission_set) != original,
		"Changing qualifying missions changes the board fingerprint")
	var reordered := defs.duplicate(true)
	reordered.story_chains[story_id].unlock_mission_wins.mission_ids.reverse()
	_check(Commissions.offer_fingerprint(reordered) == original,
		"Reordering the same qualifying missions preserves the board fingerprint")


func _test_underneath_saved_board(stock: Dictionary) -> void:
	if not stock.get("story_chains", {}).has("the_underneath_rising"):
		return
	var defs := _controlled_stock(stock)
	var path := "user://underneath_board_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	var profile := GuildProfile.create(path, "Underneath Board", 4040)
	if not profile.has("error"):
		profile = GuildProfile.prepare_story_board(path, profile, defs)
	if profile.has("error"):
		_check(false, "Underneath board fixture prepares: " + str(profile))
	else:
		var snapshot := Commissions.guild_board(defs, profile)
		var disk: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		disk.guild_record.mission_wins = {"explosive_situation": "2", "veteran_explosive_situation": "1"}
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(JSON.stringify(disk))
		file.close()
		profile = GuildProfile.load_profile(path)
		var reopened := GuildProfile.prepare_story_board(path, profile, defs)
		_check(not reopened.has("error") and Commissions.guild_board(defs, reopened) == snapshot,
			"Stored qualifying wins do not reroll the posted board on reopen or reload")
		if not reopened.has("error") and not snapshot.is_empty():
			var run := _play(defs, reopened, snapshot[0], 0)
			if not run.is_empty():
				var settled := GuildProfile.settle_return(path, reopened, run, 4041)
				_check(not settled.has("error"), "Forfeited outing renews the qualifying board")
				if not settled.has("error"):
					var board := Commissions.guild_board(defs, GuildProfile.load_profile(path))
					_check(_featured(board).get("destination_id") == UNDERNEATH[0],
						"Next normal renewal rotates to Underneath using stored wins")
	for owned_path in [path, path + ".backup"]:
		if FileAccess.file_exists(owned_path):
			_check(DirAccess.remove_absolute(ProjectSettings.globalize_path(owned_path)) == OK,
				"Remove disposable Underneath profile: " + owned_path)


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
				_test_record_schema(path, reloaded, defs)
	for owned_path in [path, path + ".backup"]:
		if FileAccess.file_exists(owned_path):
			_check(DirAccess.remove_absolute(ProjectSettings.globalize_path(owned_path)) == OK,
				"Remove disposable profile: " + owned_path)


func _test_record_schema(path: String, profile: Dictionary, defs: Dictionary) -> void:
	var empty := {"mission_wins": {}, "enemy_kills": {}, "completed_outings": []}
	_check(profile.get("guild_record", {}) == empty, "Scoped guild starts with an empty record")
	var file := FileAccess.open(path, FileAccess.READ)
	var data: Dictionary = JSON.parse_string(file.get_as_text())
	file.close()
	data.version = 4
	data.erase("guild_record")
	data.erase("guild_honors")
	var story_id := "the_dragon_who_retired"
	var expected_board := {"fingerprint": Commissions.offer_fingerprint(defs),
		"story_id": story_id, "destination_id": CHAPTERS[1], "replay_story_ids": []}
	var expected_receipt := {"board_seed": 147257, "board_generation": 0,
		"road_wins": 4, "road_points": 4, "destination_outcome": "victory",
		"destination_points": 5, "points": 9, "attempt_id": "a".repeat(64),
		"origin": "story", "destination_id": CHAPTERS[0], "story_id": story_id}
	var expected_progress := {"name": "Story Test Guild", "guild_id": "b".repeat(64),
		"board_seed": 147258, "board_generation": 1, "points": 9, "lifetime_points": 14,
		"recruited_ids": ["knight", "healer", "wizard"], "purchased_ids": ["order_knight_advance"],
		"story_replay_preferences": [], "story_board": expected_board, "last_receipt": expected_receipt}
	var expected_wins := {}
	expected_wins[story_id] = [CHAPTERS[0]]
	expected_progress["story_wins"] = expected_wins
	data.guild_id = "b".repeat(64)
	data.board_seed = "147258"
	data.story_board = expected_board.duplicate(true)
	data.points = "9"
	data.lifetime_points = "14"
	data.board_generation = "1"
	data.purchased_ids = ["order_knight_advance"]
	data.story_wins = expected_wins.duplicate(true)
	data.last_receipt = {"board_seed": "147257", "board_generation": "0",
		"road_wins": 4, "road_points": 4, "destination_outcome": "victory",
		"destination_points": 5, "points": 9, "attempt_id": "a".repeat(64),
		"origin": "story", "destination_id": CHAPTERS[0], "story_id": story_id}
	file = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	var old_bytes := FileAccess.get_file_as_bytes(path)
	var migrated := GuildProfile.load_profile(path)
	_check(not migrated.has("error") and migrated.get("guild_record", {}) == empty,
		"Reading a v4 scoped guild exposes an empty record")
	_check(FileAccess.get_file_as_bytes(path) == old_bytes, "Reading v4 does not rewrite the profile")
	for field in expected_progress:
		_check(migrated.get(field) == expected_progress[field],
			"V4 migration preserves fixture " + field)
	_check(migrated.get("preferred_loadouts") == {}, "V4 migration preserves empty saved loadouts")
	if migrated.has("error"):
		return
	var loadout := GuildProfile.default_loadout(defs, migrated, "knight")
	var saved_profile := GuildProfile.save_loadouts(path, migrated, defs, {"knight": loadout})
	_check(not saved_profile.has("error") and saved_profile.get("guild_record", {}) == empty,
		"A non-board loadout write preserves the migrated empty record")
	var reloaded := GuildProfile.load_profile(path)
	for field in expected_progress:
		_check(reloaded.get(field) == expected_progress[field], "V5 loadout write preserves fixture " + field)
	_check(reloaded.get("preferred_loadouts", {}).get("knight") == loadout,
		"V5 loadout write actually persists the unrelated preference")
	file = FileAccess.open(path, FileAccess.READ)
	var written: Dictionary = JSON.parse_string(file.get_as_text())
	file.close()
	_check(written.get("version") == 6 and written.get("guild_record", {}) == empty
		and written.get("guild_honors") == {"earned_ids": [], "equipped_title_id": null},
		"Next scoped write emits v6 with the required record and empty honors")

	# Use unknown IDs deliberately: history must survive catalog changes.
	data.version = 5
	data["guild_record"] = {"mission_wins": {"retired_road": "9007199254740993"},
		"enemy_kills": {"retired_enemy": "9223372036854775807"},
		"completed_outings": [{"hero_ids": ["healer", "knight", "wizard"], "count": "9223372036854775807"}]}
	file = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	var large := GuildProfile.load_profile(path)
	var record: Dictionary = large.get("guild_record", {})
	_check(record.get("mission_wins", {}).get("retired_road") == 9007199254740993
		and record.get("enemy_kills", {}).get("retired_enemy") == 9223372036854775807
		and record.get("completed_outings", []) == [{"hero_ids": ["healer", "knight", "wizard"], "count": 9223372036854775807}],
		"V5 loads exact int64 counts and retains unknown historical IDs")
	if not large.has("error"):
		var saved := GuildProfile.renew(path, large, large.board_seed + 2)
		_check(not saved.has("error") and saved.get("guild_record", {}) == record,
			"Unrelated board renewal preserves all large record totals")
		file = FileAccess.open(path, FileAccess.READ)
		var roundtrip: Dictionary = JSON.parse_string(file.get_as_text())
		file.close()
		_check(roundtrip.get("guild_record", {}) == data.guild_record,
			"V5 writes every large count as the exact canonical decimal string")
	for malformed in [1, "01", "-1", "9223372036854775808"]:
		data.guild_record.mission_wins.retired_road = malformed
		file = FileAccess.open(path, FileAccess.WRITE)
		file.store_string(JSON.stringify(data))
		file.close()
		_check(GuildProfile.load_profile(path).has("error"),
			"V5 rejects noncanonical or overflowing count " + str(malformed))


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


func _test_multiround_return(stock: Dictionary) -> void:
	var defs := _controlled_stock(stock)
	var path := "user://story_multiround_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	var profile := GuildProfile.create(path, "Multi-round record", 3001)
	if not profile.has("error"):
		profile = GuildProfile.prepare_story_board(path, profile, defs)
	if profile.has("error"):
		_check(false, "Multi-round guild fixture prepares: " + str(profile))
	else:
		_exercise_multiround_return(path, profile, defs)
	for owned_path in [path, path + ".backup"]:
		if FileAccess.file_exists(owned_path):
			_check(DirAccess.remove_absolute(ProjectSettings.globalize_path(owned_path)) == OK,
				"Remove disposable multi-round profile: " + owned_path)


func _exercise_multiround_return(path: String, profile: Dictionary, defs: Dictionary) -> void:
	var offer := _featured(Commissions.guild_board(defs, profile))
	var run := Adventure.start_guild_commission(defs, offer, PARTY, profile, {}, 444)
	var reports: Array = run.get("reports", [])
	if reports.size() != 2:
		_check(false, "Multi-round outing has a road to deploy")
		return
	run = Adventure.choose_route(run, reports[0].mission_id)
	var deployed := Adventure.begin_mission(run)
	if deployed.get("phase") != "mission":
		_check(false, "Multi-round road deploys")
		return
	var state: Dictionary = deployed.mission.duplicate(true)
	var foe: Dictionary = {}
	for unit in state.units:
		if unit.id == "healer":
			unit.position = Vector2i(5, 6)
		elif unit.id == "fixture_foe":
			unit.hp = 1
			foe = unit.duplicate(true)
	if foe.is_empty():
		_check(false, "Multi-round road has its first enemy")
		return
	foe.id = "fixture_second_foe"
	foe.position = Vector2i(7, 6)
	state.units.append(foe)
	# Blast can hit the Knight and his aura can redirect it to a distant enemy.
	state.orders["wizard"] = "order_cautious"
	var rules := Rules.new()
	state = rules.choose_manual(state, "healer", "healer_bonk", "fixture_foe")
	state = rules.commit_round(state, rules.preview_round(state))
	var one_kill := {"test_commission_enemy": 1}
	var first_ok: bool = state.get("outcome") == "ongoing" and state.get("enemy_kills", {}) == one_kill
	_check(first_ok, "First committed round kills one enemy and leaves the mission ongoing")
	if not first_ok:
		return
	state = rules.choose_manual(state, "healer", "move", "6,6")
	state = rules.commit_round(state, rules.preview_round(state))
	var second_ok: bool = state.get("outcome") == "ongoing" and state.get("enemy_kills", {}) == one_kill
	_check(second_ok, "Second committed round retains the earlier kill exactly once")
	if not second_ok:
		return
	var before_forecast := state.duplicate(true)
	var planned := rules.choose_manual(state, "healer", "healer_bonk", "fixture_second_foe")
	var discarded: Dictionary = rules.preview_round(planned)
	_check(discarded.get("result", {}).get("enemy_kills", {}) == {"test_commission_enemy": 2},
		"Discarded forecast projects the second enemy kill")
	_check(state == before_forecast and state.get("enemy_kills", {}) == one_kill,
		"Discarded forecast does not credit the live mission")
	var terminal := rules.forfeit(state)
	_check(rules.is_forfeit(terminal), "Multi-round mission actually ends in forfeit")
	var finished := Adventure.settle_mission(deployed, terminal)
	var settled := GuildProfile.settle_return(path, profile, finished, 3002)
	_check(not settled.has("error"), "Multi-round forfeit return settles: " + str(settled))
	if settled.has("error"):
		return
	var record: Dictionary = GuildProfile.load_profile(path).get("guild_record", {})
	_check(record.get("enemy_kills", {}) == one_kill and record.get("mission_wins", {}).is_empty()
		and record.get("completed_outings", []).is_empty(),
		"Reload records the committed kill, not the discarded forecast or a win")


func _play(defs: Dictionary, profile: Dictionary, offer: Dictionary, wins_before_forfeit := -1,
		defeat := false, picks: Array = PARTY, custom := false) -> Dictionary:
	var run := Adventure.start_commission(defs, offer, picks, 444) if custom \
		else Adventure.start_guild_commission(defs, offer, picks, profile, {}, 444)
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
					if unit.id in picks:
						unit.hp = 0
				terminal = rules.commit_round(state, rules.preview_round(state))
			else:
				terminal = rules.forfeit(state)
		else:
			for unit in state.units:
				if unit.id == "healer":
					unit.position = Vector2i(5, 6)
				elif rules.entity_profile(state, unit.id).get("team") == "enemies":
					unit.hp = 1
			state = rules.choose_manual(state, "healer", "healer_bonk", "fixture_foe")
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
	var owners := StoryChains.destination_owners(defs)
	var story_wins: Dictionary = profile.get("story_wins", {})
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
						# Only roads unlocked in this departure can prevent a repeat.
						var chapter: String = other.get("requires_chapter_win", "")
						var owner: String = owners.get(chapter, "")
						if chapter.is_empty() or chapter in story_wins.get(owner, []):
							var candidate_base: String = defs.missions[candidate].get("base_mission_id", candidate)
							_check(candidate_base in visited_bases, "%s: repeat avoids fresh eligible roads of its kind" % label)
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


func _test_record_overflow(path: String, profile: Dictionary, loss: Dictionary, victory: Dictionary) -> void:
	var original := FileAccess.get_file_as_bytes(path)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	data.erase("guild_honors")
	for aggregate in ["mission_wins", "enemy_kills", "completed_outings"]:
		data.version = 5
		data["guild_record"] = {"mission_wins": {}, "enemy_kills": {}, "completed_outings": []}
		if aggregate == "mission_wins":
			data.guild_record.mission_wins[loss.mission_ids[0]] = "9223372036854775807"
		elif aggregate == "enemy_kills":
			data.guild_record.enemy_kills["test_commission_enemy"] = "9223372036854775807"
		else:
			data.guild_record.completed_outings = [{"hero_ids": ["healer", "knight", "wizard"],
				"count": "9223372036854775807"}]
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(JSON.stringify(data))
		file.close()
		var before := FileAccess.get_file_as_bytes(path)
		var loaded := GuildProfile.load_profile(path)
		_check(not loaded.has("error"), "Overflow fixture loads valid max " + aggregate)
		if not loaded.has("error"):
			var run: Dictionary = victory if aggregate == "completed_outings" else loss
			var result := GuildProfile.settle_return(path, loaded, run, profile.board_seed + 77)
			_check(result.has("error"), "Overflowing " + aggregate + " rejects settlement")
			_check(FileAccess.get_file_as_bytes(path) == before,
				"Overflowing " + aggregate + " leaves previous profile bytes untouched")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(original)
	file.close()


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
	var rival := _play(defs, profile, first, 1)
	if rival.is_empty():
		return
	var victory := _play(defs, profile, first)
	if victory.is_empty():
		return
	_test_record_overflow(path, profile, loss, victory)
	var prior := profile.duplicate(true)
	_sample_side_roads(defs, profile, 0, "before settlement")
	var lock := ProjectSettings.globalize_path(path + ".migration-lock")
	_check(DirAccess.make_dir_absolute(lock) == OK, "Fixture acquires the return lock")
	var blocked := GuildProfile.settle_return(path, profile, loss, 1602)
	_check(blocked.has("error") and GuildProfile.return_status(path, loss).get("status") == "retryable",
		"Failed locked return remains retryable without granting credit")
	_check(GuildProfile.load_profile(path) == profile, "Failed return leaves profile and record unchanged")
	_check(DirAccess.remove_absolute(lock) == OK, "Fixture releases the return lock")
	var backup := ProjectSettings.globalize_path(path + ".backup")
	var saved_backup := backup + ".fixture-saved"
	var original_bytes := FileAccess.get_file_as_bytes(path)
	var moved_backup := false
	if FileAccess.file_exists(backup):
		moved_backup = DirAccess.rename_absolute(backup, saved_backup) == OK
		_check(moved_backup, "Fixture preserves the existing backup before obstruction")
	if not FileAccess.file_exists(backup) and (moved_backup or not FileAccess.file_exists(saved_backup)):
		var obstructed := DirAccess.make_dir_absolute(backup) == OK
		_check(obstructed, "Fixture obstructs backup publication with a directory")
		if obstructed:
			var failed_write := GuildProfile.settle_return(path, profile, loss, 1602)
			_check(str(failed_write.get("error", "")).contains("backup path is a directory"),
				"Return reaches backup publication after merging and reports its failure")
			_check(FileAccess.get_file_as_bytes(path) == original_bytes
				and GuildProfile.return_status(path, loss).get("status") == "retryable",
				"Failed publication leaves canonical bytes unchanged and the receipt retryable")
			_check(DirAccess.remove_absolute(backup) == OK, "Fixture removes the backup obstruction")
	if moved_backup:
		_check(DirAccess.rename_absolute(saved_backup, backup) == OK, "Fixture restores the original backup")
	var settled := GuildProfile.settle_return(path, profile, loss, 1602)
	if settled.has("error"):
		_check(false, "Destination forfeit settles: " + str(settled))
		return
	profile = GuildProfile.load_profile(path)
	var loss_record: Dictionary = profile.get("guild_record", {})
	var expected_wins := {}
	for id in loss.mission_ids.slice(0, 4):
		expected_wins[id] = expected_wins.get(id, 0) + 1
	_check(loss_record.get("mission_wins", {}) == expected_wins,
		"Destination forfeit records each earlier road win by its exact mission ID")
	_check(loss_record.get("completed_outings", []) == [],
		"Destination forfeit does not record a completed lineup")
	_check(loss_record.get("enemy_kills", {}) == {"test_commission_enemy": 4},
		"Forfeit preserves the four company kills from committed road wins")
	_check(profile.get("points") == 4 and profile.get("lifetime_points") == 4,
		"Forfeit retains four road points in balance and lifetime total")
	_check(profile.get("story_wins", {}).get(story_id, []).is_empty(), "Forfeit does not win the chapter")
	_sample_side_roads(defs, profile, 0, "after forfeit")
	_check(_featured(commissions.call("guild_board", defs, profile)).get("destination_id") == CHAPTERS[0],
		"Destination forfeit keeps the first chapter eligible")
	GuildProfile.settle_return(path, prior, loss, 1602)
	_check(GuildProfile.load_profile(path) == profile, "Retry cannot credit a forfeit twice")
	_check(GuildProfile.return_status(path, loss).get("status") == "settled",
		"Retried return remains confirmed by the original receipt")
	_check(GuildProfile.return_status(path, rival).get("status") == "conflict",
		"Another attempt on the same board is a conflict")
	_check(GuildProfile.settle_return(path, prior, rival, 16021).has("error")
		and GuildProfile.load_profile(path) == profile,
		"Conflicting attempt cannot add a second payout or record delta")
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
	var defeat_wins: Dictionary = expected_wins.duplicate()
	for id in defeated.mission_ids.slice(0, 4):
		defeat_wins[id] = defeat_wins.get(id, 0) + 1
	_check(profile.get("guild_record", {}).get("mission_wins", {}) == defeat_wins
		and profile.get("guild_record", {}).get("enemy_kills", {}) == {"test_commission_enemy": 8}
		and profile.get("guild_record", {}).get("completed_outings", []) == [],
		"Later defeat retains earlier road wins and kills but adds no completion")
	_check(GuildProfile.return_status(path, loss).get("status") == "unconfirmed",
		"Superseded receipt cannot confirm an older attempt")
	var after_defeat := profile.duplicate(true)
	_check(GuildProfile.settle_return(path, prior, loss, 16022).has("error")
		and GuildProfile.load_profile(path) == after_defeat,
		"An unconfirmed old attempt has no second credit path")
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
		var picks: Array = PARTY
		if index == 1:
			picks = ["wizard", "healer", "knight"]
		elif index == 2:
			picks = ["knight", "healer", "alchemist"]
		_check("healer" in picks and "knight" in picks,
			"Every chapter victory fixture includes Marta and Edwin")
		var run := _play(defs, profile, offer, -1, false, picks)
		if run.is_empty():
			return
		var before := profile.duplicate(true)
		_sample_side_roads(defs, before, index, "chapter %d victory not yet settled" % (index + 1))
		var result := GuildProfile.settle_return(path, profile, run, 1603 + index)
		if result.has("error"):
			_check(false, "Chapter victory settles: " + str(result))
			return
		profile = GuildProfile.load_profile(path)
		var prior_record: Dictionary = before.get("guild_record", {})
		var current_record: Dictionary = profile.get("guild_record", {})
		var expected: Dictionary = prior_record.get("mission_wins", {}).duplicate()
		for id in run.mission_ids:
			expected[id] = expected.get(id, 0) + 1
		_check(current_record.get("mission_wins", {}) == expected,
			"Victory adds every committed road and finale by exact mission ID")
		var rows: Array = current_record.get("completed_outings", [])
		var exact_count: int = [1, 2, 2, 3][index]
		_check({"hero_ids": ["healer", "knight", "wizard"], "count": exact_count} in rows,
			"Deployment permutations aggregate under the same sorted lineup")
		if index >= 2:
			_check({"hero_ids": ["alchemist", "healer", "knight"], "count": 1} in rows,
				"A different third hero keeps a separate completed lineup")
		var shared_pair := 0
		for row in rows:
			if "healer" in row.get("hero_ids", []) and "knight" in row.get("hero_ids", []):
				shared_pair += int(row.get("count", 0))
		_check(shared_pair == index + 1, "A later criterion can sum all lineups sharing a pair")
		var earned: Array = profile.get("guild_honors", {}).get("earned_ids", [])
		var new_honors: Array = result.get("newly_earned_ids", [])
		_check(("not_so_bad" in earned) == (index >= 2),
			"Not So Bad persists only after the third matching victory")
		_check(("not_so_bad" in new_honors) == (index == 2),
			"Only the third matching victory reports Not So Bad")
		_check(profile.get("story_wins", {}).get(story_id, []) == CHAPTERS.slice(0, index + 1),
			"Settled victory records exactly the ordered chapter prefix")
		_check(profile.get("lifetime_points") == before.get("lifetime_points", 0) + (14 if index == 3 else 9),
			"Settled chapter credits its earned lifetime points")
		_sample_side_roads(defs, profile, index + 1, "chapter %d settled and reloaded" % (index + 1))
		var settled_bytes := FileAccess.get_file_as_bytes(path)
		var retry := GuildProfile.settle_return(path, before, run, 1603 + index)
		_check(not retry.has("error") and retry.get("newly_earned_ids", []).is_empty()
			and FileAccess.get_file_as_bytes(path) == settled_bytes
			and GuildProfile.load_profile(path) == profile,
			"Retry writes no revision or honor delta and cannot duplicate a chapter win or payout")
		if index == 0:
			var purchased := GuildProfile.purchase(path, profile, defs, "order_knight_advance")
			_check(not purchased.has("error"), "A chapter payout can be spent on a petition")
			if not purchased.has("error"):
				profile = GuildProfile.load_profile(path)
				_sample_side_roads(defs, profile, 1, "chapter 1 after spending and reload")
			purchased = GuildProfile.purchase(path, profile, defs, "recruit_alchemist")
			_check(not purchased.has("error"), "The third lineup can recruit the Alchemist")
			if not purchased.has("error"):
				profile = GuildProfile.load_profile(path)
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
	# This fixture retains only the original chain's chapter gates.
	for id in defs.mission_reports.keys():
		var chapter: String = defs.mission_reports[id].get("requires_chapter_win", "")
		if not chapter.is_empty() and chapter not in CHAPTERS:
			defs.mission_reports.erase(id)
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


func _test_custom_record_boundary(stock: Dictionary) -> void:
	var path := "user://custom_record_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	var custom := Controlled.build(stock)
	var profile := GuildProfile.create(path, "Custom Boundary", 2220)
	if profile.has("error"):
		_check(false, "Custom profile fixture is created")
		return
	var offers := Commissions.board(custom, profile.board_seed)
	_check(offers.size() == 3, "Custom catalog supplies a commission")
	if offers.size() == 3:
		var custom_run := _play(custom, profile, offers[0], -1, false, PARTY, true)
		_check(not custom_run.is_empty() and Adventure.terminal_receipt(custom_run).is_empty(),
			"Custom outing does not carry a guild settlement receipt")
		var renewed := GuildProfile.renew(path, profile, 2221)
		var disk: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		_check(not renewed.has("error") and not renewed.has("guild_record")
			and disk is Dictionary and disk.get("version") == 3 and not disk.has("guild_record"),
			"Custom unscoped play renews v3 without recording facts")
		profile = GuildProfile.prepare_story_board(path, renewed, stock)
		_check(not profile.has("error") and profile.get("guild_record", {}) == {
			"mission_wins": {}, "enemy_kills": {}, "completed_outings": []},
			"Joining stock initializes an empty scoped record")
		if not profile.has("error"):
			var scoped_disk: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
			scoped_disk.version = 5
			scoped_disk.erase("guild_honors")
			scoped_disk["guild_record"] = {"mission_wins": {"retired_road": "2"},
				"enemy_kills": {"retired_enemy": "3"}, "completed_outings": [
					{"hero_ids": ["healer", "knight", "wizard"], "count": "1"}]}
			var file := FileAccess.open(path, FileAccess.WRITE)
			file.store_string(JSON.stringify(scoped_disk))
			file.close()
			profile = GuildProfile.load_profile(path)
			_check(not profile.has("error"), "Custom scoped preservation fixture loads")
		if not profile.has("error"):
			var scoped_offers := Commissions.board(custom, profile.board_seed)
			if scoped_offers.size() == 3:
				var scoped_run := _play(custom, profile, scoped_offers[0], -1, false, PARTY, true)
				_check(not scoped_run.is_empty(), "Custom outing on a scoped profile finishes")
				var before_record: Dictionary = profile.get("guild_record", {}).duplicate(true)
				var after := GuildProfile.renew(path, profile, 2222)
				_check(not after.has("error") and after.get("guild_record", {}) == before_record,
					"Custom play preserves a scoped guild's record without credit")
	for owned_path in [path, path + ".backup"]:
		if FileAccess.file_exists(owned_path):
			_check(DirAccess.remove_absolute(ProjectSettings.globalize_path(owned_path)) == OK,
				"Remove disposable custom profile: " + owned_path)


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
