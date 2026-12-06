extends RefCounted
## Authored destinations and deterministic scouting. No combat or reward RNG is consumed here.

const Catalog = preload("res://content/catalog.gd")
const StoryChains = preload("res://expedition/story_chains.gd")
const BOARD_LENGTHS := [5, 5, 10]
const ROAD_TIERS := [1, 1, 2, 2, 3, 4, 4, 5, 5]


static func board(defs: Dictionary, seed_value: int) -> Array:
	if not defs.has("mission_reports") or not Catalog.validate(defs).is_empty():
		return []
	return _draw_board(defs, seed_value, {}, [])


## Read only the saved generation. Pending preferences never change posted jobs.
static func guild_board(defs: Dictionary, profile: Dictionary) -> Array:
	var snapshot: Variant = profile.get("story_board")
	var board_seed: Variant = profile.get("board_seed")
	var generation: Variant = profile.get("board_generation")
	var guild_id: Variant = profile.get("guild_id")
	if not snapshot is Dictionary or not board_seed is int or not generation is int \
			or generation < 0 or not guild_id is String or guild_id.is_empty() or not defs.has("mission_reports") \
			or not Catalog.validate(defs).is_empty() \
			or snapshot.get("fingerprint") != offer_fingerprint(defs):
		return []
	var story_id: Variant = snapshot.get("story_id")
	var destination_id: Variant = snapshot.get("destination_id")
	var replay_story_ids: Variant = snapshot.get("replay_story_ids")
	if not story_id is String or not destination_id is String or not replay_story_ids is Array:
		return []
	var featured := _story_offer(defs, board_seed, story_id, destination_id) if not story_id.is_empty() else {}
	if featured.is_empty() and (not story_id.is_empty() or not destination_id.is_empty()):
		return []
	var offers := _draw_board(defs, board_seed, featured, replay_story_ids)
	for offer: Dictionary in offers:
		offer["origin"] = offer.get("origin", "ordinary")
		offer["guild_id"] = guild_id
		offer["board_seed"] = board_seed
		offer["board_generation"] = generation
	return offers


## Stable semantic inputs to board generation and posting copy, not encounter
## layout, art, road reports, or return notes.
static func offer_fingerprint(defs: Dictionary) -> String:
	var tiered: bool = defs.commission_settings.get("tiered", false)
	var reports: Dictionary = defs.mission_reports
	var ids := reports.keys()
	ids.sort()
	var destinations: Array = []
	for id in ids:
		if not reports[id].has("destination_descriptors"):
			continue
		var mission: Dictionary = defs.missions[id]
		destinations.append([id, int(mission.tier) if tiered else 0,
			mission.title, reports[id].destination_descriptors])
	var stories: Dictionary = defs.get("story_chains", {})
	var story_ids := stories.keys()
	story_ids.sort()
	var chains: Array = []
	for story_id in story_ids:
		var story: Dictionary = stories[story_id]
		var chapters: Array = []
		for chapter in story.chapters:
			chapters.append([chapter.destination_id, chapter.description])
		var chain := [story_id, story.title, int(story.unlock_points), chapters]
		if story.has("unlock_mission_wins"):
			var gate: Dictionary = story.unlock_mission_wins
			var mission_ids: Array = gate.mission_ids.duplicate()
			mission_ids.sort()
			chain.append([mission_ids, int(gate.count)])
		chains.append(chain)
	return JSON.stringify([BOARD_LENGTHS, tiered, destinations, chains]).sha256_text()


static func _story_offer(defs: Dictionary, board_seed: int, story_id: String, destination_id: String) -> Dictionary:
	var story: Dictionary = defs.get("story_chains", {}).get(story_id, {})
	if story.is_empty():
		return {}
	for index in story.chapters.size():
		var chapter: Dictionary = story.chapters[index]
		if chapter.destination_id != destination_id:
			continue
		var seed_text := JSON.stringify([str(board_seed), story_id, destination_id])
		return {"origin": "story", "story_id": story_id, "story_title": story.title,
			"destination_id": destination_id, "length": 5 if defs.missions[destination_id].tier == 3 else 10,
			"chapter_number": index + 1, "chapter_count": story.chapters.size(),
			"description": chapter.description, "seed": seed_text.sha256_text().substr(0, 8).hex_to_int()}
	return {}


static func _draw_board(defs: Dictionary, seed_value: int, featured: Dictionary, replay_story_ids: Array) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var destinations: Array = []
	var tiered: bool = defs.get("commission_settings", {}).get("tiered", false) == true
	var tier_destinations := {3: [], 6: []}
	var owners := StoryChains.destination_owners(defs)
	for id in defs.mission_reports:
		if not defs.mission_reports[id].has("destination_descriptors") \
				or (owners.has(id) and owners[id] not in replay_story_ids) \
				or id == featured.get("destination_id"):
			continue
		if tiered:
			tier_destinations[int(defs.missions[id].tier)].append(id)
		else:
			destinations.append(id)
	destinations.sort()
	for pool in tier_destinations.values():
		pool.sort()
	var offers: Array = []
	for slot in BOARD_LENGTHS.size():
		var length: int = BOARD_LENGTHS[slot]
		if not featured.is_empty() and slot == (0 if featured.length == 5 else 2):
			offers.append(featured)
			continue
		var pool: Array = tier_destinations[3 if length == 5 else 6] if tiered else destinations
		var index := rng.randi_range(0, pool.size() - 1)
		var id: String = pool.pop_at(index)
		var descriptions: Array = defs.mission_reports[id].destination_descriptors
		offers.append({"destination_id": id, "length": length,
			"description": _pick(descriptions, rng), "seed": rng.randi()})
	return offers


## Accept a structurally valid offer for this validated catalog.
static func valid_offer(defs: Dictionary, offer: Dictionary) -> bool:
	var id: Variant = offer.get("destination_id")
	var length: Variant = offer.get("length")
	if not id is String or not length is int or length not in BOARD_LENGTHS \
			or not offer.get("seed") is int or not offer.get("description") is String \
			or offer.get("origin", "ordinary") != "ordinary":
		return false
	var report: Dictionary = defs.get("mission_reports", {}).get(id, {})
	if defs.get("commission_settings", {}).get("tiered", false) == true:
		var mission: Dictionary = defs.get("missions", {}).get(id, {})
		var tier: Variant = mission.get("tier")
		if not (tier is int or tier is float) or tier != (3 if length == 5 else 6):
			return false
	return offer.description in report.get("destination_descriptors", [])


static func starting_rng_state(seed_value: int) -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng.state


## Authored classification, independent of current eligibility. Never resolves a base alias.
static func is_story_reward_road(defs: Dictionary, mission_id: String) -> bool:
	return defs.get("mission_reports", {}).get(mission_id, {}).has("requires_chapter_win")


## Derive road eligibility at departure from confirmed chapter wins in the guild save.
static func unlocked_reward_roads(defs: Dictionary, profile: Dictionary) -> Dictionary:
	var owners := StoryChains.destination_owners(defs)
	var wins: Variant = profile.get("story_wins", {})
	var unlocked: Dictionary = {}
	if owners.is_empty() or not wins is Dictionary:
		return unlocked
	for id in defs.mission_reports:
		var chapter: String = defs.mission_reports[id].get("requires_chapter_win", "")
		if not owners.has(chapter):
			continue
		var story_wins: Variant = wins.get(owners[chapter], [])
		if story_wins is Array and chapter in story_wins:
			unlocked[id] = true
	return unlocked


## The catalog and offer have already been checked when a run is created.
## Without a departure snapshot, only unconditional roads are eligible.
static func draw_reports(defs: Dictionary, destination_id: String, penultimate: bool,
		traversed: Array, promised_kind: String, rng_state: int, position := -1,
		unlocked_road_ids := {}) -> Dictionary:
	var tiered: bool = defs.get("commission_settings", {}).get("tiered", false) == true
	var tier := 0
	var next_tier := 0
	var bases: Dictionary = {}
	if tiered:
		if position == -1:
			position = traversed.size()
		if position != traversed.size() or position < 0 or position >= ROAD_TIERS.size() \
				or (position == ROAD_TIERS.size() - 1 and not penultimate) \
				or (penultimate and position not in [3, 8]) \
				or (position == 0 and not promised_kind.is_empty()) \
				or (position > 0 and promised_kind.is_empty()):
			return {"reports": [], "rng_state": rng_state}
		tier = ROAD_TIERS[position]
		if not penultimate:
			next_tier = ROAD_TIERS[position + 1]
		for id in defs.missions:
			bases[id] = defs.missions[id].get("base_mission_id", id)
	var transit := _transit_by_kind(defs.mission_reports, defs.missions, tier, unlocked_road_ids)
	var kinds := transit.keys()
	kinds.sort()
	var next_transit := _transit_by_kind(defs.mission_reports, defs.missions, next_tier, unlocked_road_ids) \
		if tiered and not penultimate else transit
	var next_kinds := next_transit.keys()
	next_kinds.sort()
	if kinds.size() < 2 or (not promised_kind.is_empty() and not transit.has(promised_kind)) \
			or (not penultimate and next_kinds.size() < 2):
		return {"reports": [], "rng_state": rng_state}
	var rng := RandomNumberGenerator.new()
	rng.state = rng_state

	var first_kind := promised_kind
	if first_kind.is_empty():
		first_kind = _choose_kind(transit, kinds, traversed, rng, false, bases)
	var other_kinds := kinds.duplicate()
	other_kinds.erase(first_kind)
	var second_kind := _choose_kind(transit, other_kinds, traversed, rng, false, bases)
	var reports: Array = []
	for kind in [first_kind, second_kind]:
		var id := _choose_mission(transit[kind], traversed, rng, bases)
		var hint_kind: String
		var hint_text: String
		if penultimate:
			hint_kind = defs.mission_reports[destination_id].kind
			hint_text = "This route leads to %s, your destination." % defs.missions[destination_id].title
		else:
			hint_kind = _choose_kind(next_transit, next_kinds, traversed + [id], rng, true, bases)
			hint_text = _pick(defs.mission_kinds[hint_kind].descriptors, rng)
		reports.append({"mission_id": id, "description": _pick(defs.mission_reports[id].descriptors, rng),
			"hint_kind": hint_kind, "hint_text": hint_text})
	# The promise is about a kind, not which side of the next fork it appears on.
	if rng.randi_range(0, 1) == 1:
		reports.reverse()
	return {"reports": reports, "rng_state": rng.state}


static func _choose_kind(transit: Dictionary, kinds: Array, traversed: Array,
		rng: RandomNumberGenerator, prefer_spare := false, bases := {}) -> String:
	var fresh: Array = []
	var spare: Array = []
	var without_immediate_repeat: Array = []
	var last: String = _identity(traversed.back(), bases) if not traversed.is_empty() else ""
	var visited := _identities(traversed, bases)
	for kind in kinds:
		var ids: Array = transit[kind]
		var identities := _identities(ids, bases)
		var unplayed := _unplayed(identities, visited).size()
		if unplayed > 0:
			fresh.append(kind)
		if unplayed > 1:
			spare.append(kind)
		if identities.size() > 1 or identities[0] != last:
			without_immediate_repeat.append(kind)
	# For a future promise, prefer kinds that won't run out if played once.
	if prefer_spare and not spare.is_empty():
		return _pick(spare, rng)
	if not fresh.is_empty():
		return _pick(fresh, rng)
	if not without_immediate_repeat.is_empty():
		return _pick(without_immediate_repeat, rng)
	return _pick(kinds, rng)


static func _choose_mission(ids: Array, traversed: Array, rng: RandomNumberGenerator,
		bases := {}) -> String:
	if not bases.is_empty():
		var visited := _identities(traversed, bases)
		var fresh_bases := ids.filter(func(id): return _identity(id, bases) not in visited)
		if not fresh_bases.is_empty():
			return _pick(fresh_bases, rng)
		var last_base := _identity(traversed.back(), bases) if not traversed.is_empty() else ""
		var alternatives := ids.filter(func(id): return _identity(id, bases) != last_base)
		var eligible: Array = alternatives if not alternatives.is_empty() else ids
		var unplayed_ids := _unplayed(eligible, traversed)
		return _pick(unplayed_ids if not unplayed_ids.is_empty() else eligible, rng)
	var fresh := _unplayed(ids, traversed)
	if not fresh.is_empty():
		return _pick(fresh, rng)
	# Repeats keep every promised kind available, but never immediately replay
	# the same battle if another battle of that kind can fill the report.
	var last: String = traversed.back()
	var alternatives := ids.filter(func(id: String) -> bool: return id != last)
	return _pick(alternatives if not alternatives.is_empty() else ids, rng)


static func _unplayed(ids: Array, traversed: Array) -> Array:
	return ids.filter(func(id: String) -> bool: return id not in traversed)


static func _identity(id: String, bases: Dictionary) -> String:
	return str(bases.get(id, id))


static func _identities(ids: Array, bases: Dictionary) -> Array:
	var result: Array = []
	for id in ids:
		var identity := _identity(id, bases)
		if identity not in result:
			result.append(identity)
	return result


static func _pick(choices: Array, rng: RandomNumberGenerator) -> String:
	return choices[rng.randi_range(0, choices.size() - 1)]


## The reports opt missions into the pool; standalone fixtures have no reports.
static func _transit_by_kind(reports: Dictionary, missions: Dictionary, tier: int,
		unlocked_road_ids: Dictionary) -> Dictionary:
	var transit: Dictionary = {}
	for id in reports:
		var report: Dictionary = reports[id]
		if report.has("destination_descriptors") \
				or (report.has("requires_chapter_win") and not unlocked_road_ids.has(id)):
			continue
		if tier != 0 and missions[id].get("tier") != tier:
			continue
		if not transit.has(report.kind):
			transit[report.kind] = []
		transit[report.kind].append(id)
	for ids in transit.values():
		ids.sort()
	return transit
