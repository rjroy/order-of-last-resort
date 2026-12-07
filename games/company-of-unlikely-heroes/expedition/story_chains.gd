extends RefCounted
## Authored chapter order and guild progress. No board RNG or persistence here.


static func destination_owners(defs: Dictionary) -> Dictionary:
	var owners := {}
	var stories: Dictionary = defs.get("story_chains", {})
	for story_id in stories:
		for chapter in stories[story_id].chapters:
			owners[chapter.destination_id] = story_id
	return owners


## The first missing win determines progress. Return -1 for a completed chain.
static func next_chapter(story: Dictionary, wins: Array) -> int:
	for index in story.chapters.size():
		if story.chapters[index].destination_id not in wins:
			return index
	return -1


static func is_complete(defs: Dictionary, profile: Dictionary, story_id: String) -> bool:
	var story: Dictionary = defs.get("story_chains", {}).get(story_id, {})
	return not story.is_empty() and next_chapter(story, _wins(profile, story_id)) == -1


static func eligible_destination(defs: Dictionary, profile: Dictionary, story_id: String) -> String:
	var story: Dictionary = defs.get("story_chains", {}).get(story_id, {})
	if story.is_empty() or profile.get("lifetime_points", 0) < int(story.unlock_points):
		return ""
	if story.has("unlock_mission_wins"):
		var gate: Dictionary = story.unlock_mission_wins
		var remaining: int = int(gate.count)
		var mission_wins: Dictionary = profile.get("guild_record", {}).get("mission_wins", {})
		for id in gate.mission_ids:
			remaining -= mini(remaining, int(mission_wins.get(id, 0)))
		if remaining > 0:
			return ""
	var index := next_chapter(story, _wins(profile, story_id))
	return "" if index == -1 else story.chapters[index].destination_id


static func next_snapshot(defs: Dictionary, profile: Dictionary, fingerprint: String) -> Dictionary:
	var story_ids: Array = defs.get("story_chains", {}).keys()
	story_ids.sort()
	var previous: String = profile.get("story_board", {}).get("story_id", "")
	var preferences: Array = profile.get("story_replay_preferences", [])
	var replay_ids: Array = []
	var featured := {}
	var first_eligible := {}
	for story_id: String in story_ids:
		if story_id in preferences and is_complete(defs, profile, story_id):
			replay_ids.append(story_id)
		var destination_id := eligible_destination(defs, profile, story_id)
		if destination_id.is_empty():
			continue
		if first_eligible.is_empty():
			first_eligible = {"story_id": story_id, "destination_id": destination_id}
		if featured.is_empty() and story_id > previous:
			featured = {"story_id": story_id, "destination_id": destination_id}
	if featured.is_empty():
		featured = first_eligible
	return {"story_id": featured.get("story_id", ""),
		"destination_id": featured.get("destination_id", ""), "replay_story_ids": replay_ids,
		"fingerprint": fingerprint}


static func _wins(profile: Dictionary, story_id: String) -> Array:
	return profile.get("story_wins", {}).get(story_id, [])
