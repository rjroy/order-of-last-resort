extends RefCounted
## The stock register, earned-title set, and read-only book rows.

const Catalog = preload("res://content/catalog.gd")
const GuildRecord = preload("res://guild/guild_record.gd")
const STOCK_PATH := "res://content/guild/honors.json"
const RANK_LABELS := ["", "I", "II", "III"]
const MAX_EXACT_JSON_INTEGER := 9007199254740991.0
# Stock-only illustration data. Paths are constructed from these trusted IDs and
# filenames, never from a custom catalog or an authored script path.
const STORY_VIGNETTES := {
	"source_of_the_powder": {
		"patches": [["patch-release.png", 100, 435, 1.8], ["patch-look.png", 100, 196, 3.0]],
		"dialogue": [[0.0, "The buyer went to Lord Aldren Voss’s estate.", "Seller"]]},
	"preventing_a_tragedy": {
		"patches": [["patch-pivot.png", 0, 110, 3.6], ["patch-exit.png", 0, 110, 4.16]],
		"dialogue": [[0.0, "Why go after him?", "Edwin"], [1.5, "You don’t understand.", "Bomber"], [3.6, "", ""]]},
	"bringing_this_to_an_beginning": {
		"patches": [["patch-final.png", 579, 462, 1.8]],
		"dialogue": [[0.0, "They work for Lord Voss’s steward. Why go this far?", ""]]},
	"learning_the_truth": {
		"patches": [["patch-final.png", 333, 492, 1.8]],
		"dialogue": [[0.0, "These are Lord Voss’s orders: cut the people of the Underneath off from their own farmland so he can take it. Kill anyone in his way.", ""]]},
	"noble_villainy": {
		"patches": [["patch-contact.png", 452, 510, 1.6]],
		"dialogue": [[0.0, "The stair passes to the ward stewards.", ""]]},
}

static var _stock_register: Dictionary = {}


## Loaded only by campaign honors, not by the mission or custom catalog loader.
static func read_stock() -> Dictionary:
	if not _stock_register.is_empty():
		return _stock_register
	var source := Catalog.read_json_object(STOCK_PATH)
	if source.has("error"):
		return source
	var stock := Catalog.read_source(Catalog.DEFAULT_PATH)
	if stock.has("error"):
		return stock
	var register := build_register(source.definitions, stock.definitions)
	if register.has("error"):
		return {"error": "Invalid guild honors in \"%s\": %s" % [STOCK_PATH, register.error]}
	_stock_register = register
	return _stock_register


## Validate authored entries against the effective stock character profiles.
## The result preserves author order and has a single label lookup by award ID.
static func build_register(data: Variant, defs: Dictionary) -> Dictionary:
	if not data is Dictionary or data.size() not in [1, 2] or not data.get("entries") is Array \
			or data.entries.is_empty() or (data.size() == 2 and not data.has("vignettes")) \
			or (data.has("vignettes") and not data.vignettes is Array):
		return {"error": "Expected a nonempty entries array."}
	var entries: Array[Dictionary] = []
	var family_ids := {}
	var titles := {}
	for i in data.entries.size():
		var entry := _build_entry(data.entries[i], defs)
		if entry.has("error"):
			return {"error": "Entry %d: %s" % [i + 1, entry.error]}
		if family_ids.has(entry.id):
			return {"error": "Duplicate honor entry '%s'." % entry.id}
		family_ids[entry.id] = true
		for award: Dictionary in entry.awards:
			if titles.has(award.id):
				return {"error": "Duplicate award '%s'." % award.id}
			titles[award.id] = award.label
		entries.append(entry)
	for entry in entries:
		if entry.category == "slayer" and titles.has(entry.id):
			return {"error": "Slayer entry '%s' also identifies another award." % entry.id}
	var vignettes: Array[Dictionary] = []
	var vignette_ids := {}
	var vignette_paths := {}
	for raw in data.get("vignettes", []):
		var vignette := _build_vignette(raw, defs)
		if vignette.has("error"):
			return vignette
		if family_ids.has(vignette.id) or titles.has(vignette.id) or vignette_ids.has(vignette.id):
			return {"error": "Duplicate honor ID '%s'." % vignette.id}
		if vignette_paths.has(vignette.vignette_id):
			return {"error": "Duplicate vignette '%s'." % vignette.vignette_id}
		vignette_ids[vignette.id] = vignette
		vignette_paths[vignette.vignette_id] = true
		vignettes.append(vignette)
	return Catalog.FrozenCatalog.new({"entries": entries, "titles": titles, "vignettes": vignettes,
		"vignette_by_id": vignette_ids}).defs


static func _build_vignette(raw: Variant, defs: Dictionary) -> Dictionary:
	if not raw is Dictionary or raw.size() < 5 or raw.size() > 7 \
			or raw.size() != 5 + int(raw.has("hidden_until_earned")) + int(raw.has("deed_subject")) \
			or (raw.has("deed_subject") and not _has_text(raw.deed_subject)) \
			or not raw.get("hidden_until_earned", false) is bool or not _is_authored_id(raw.get("id")) \
			or not _has_text(raw.get("label")) or not raw.get("vignette_id") is String \
			or vignette_page_path(raw.vignette_id).is_empty() \
			or not raw.get("hero_ids") is Array or raw.hero_ids.is_empty() \
			or not _is_integer(raw.get("threshold")) or int(raw.threshold) <= 0:
		return {"error": "Invalid vignette honor definition."}
	var roster: Variant = defs.get("commission_settings", {}).get("recruitment_roster", [])
	if not roster is Array:
		return {"error": "Invalid commission recruitment roster."}
	var seen := {}
	var hero_labels := PackedStringArray()
	for id in raw.hero_ids:
		if not _is_authored_id(id) or seen.has(id) or id not in roster \
				or Catalog.profile(defs, id).get("team") != "heroes":
			return {"error": "Invalid or repeated vignette hero ID in '%s'." % raw.id}
		seen[id] = true
		hero_labels.append(Catalog.profile(defs, id).get("label", id))
	return {"id": raw.id, "label": raw.label, "vignette_id": raw.vignette_id,
		"hero_ids": raw.hero_ids.duplicate(), "threshold": int(raw.threshold),
		"hidden_until_earned": raw.get("hidden_until_earned", false),
		"deed_subject": raw.get("deed_subject", "wins with %s" % " and ".join(hero_labels)),
		"requirement": "Finish %d commission wins with %s together." % [
			int(raw.threshold), " and ".join(hero_labels)]}


static func vignette_page_path(id: String) -> String:
	match id:
		"marta-edwin":
			return "res://presentation/book/vignette_page.gd"
	return ""


## Resolve only our stock registry and load every texture before changing pages.
static func story_vignette(id: String) -> Dictionary:
	if not STORY_VIGNETTES.has(id):
		return {}
	var spec: Dictionary = STORY_VIGNETTES[id].duplicate(true)
	var directory := "res://assets/vignettes/" + id + "/"
	var rest := directory + "rest.png"
	if not ResourceLoader.exists(rest):
		return {}
	spec["rest"] = load(rest) as Texture2D
	if spec.rest == null:
		return {}
	for patch: Array in spec.patches:
		var path: String = directory + patch[0]
		if not ResourceLoader.exists(path):
			return {}
		var texture := load(path) as Texture2D
		if texture == null:
			return {}
		patch[0] = texture
	return spec


static func _build_entry(raw: Variant, defs: Dictionary) -> Dictionary:
	if not raw is Dictionary or raw.size() != 6 + int(raw.has("deed_subject")) \
			or (raw.has("deed_subject") and not _has_text(raw.deed_subject)) \
			or not _is_authored_id(raw.get("id")) \
			or not _has_text(raw.get("label")) or not _has_text(raw.get("requirement")) \
			or not raw.get("category") is String or raw.category not in ["slayer", "other"] \
			or not raw.get("member_ids") is Array or raw.member_ids.is_empty() \
			or not raw.get("awards") is Array:
		return {"error": "Expected an ID, category, label, requirement, member IDs and awards."}
	var members := {}
	for id in raw.member_ids:
		if not _is_authored_id(id) or members.has(id):
			return {"error": "Invalid or repeated member ID in '%s'." % raw.id}
		if Catalog.profile(defs, id).get("team") != "enemies":
			return {"error": "'%s' in '%s' is not a stock enemy character." % [id, raw.id]}
		members[id] = true
	var ladder: bool = raw.category == "slayer"
	if raw.awards.size() != (3 if ladder else 1):
		return {"error": "'%s' must have %d award(s)." % [raw.id, 3 if ladder else 1]}
	var awards: Array[Dictionary] = []
	var previous := 0
	for i in raw.awards.size():
		var rank: int = i + 1 if ladder else 0
		var id: String = "%s_%d" % [raw.id, rank] if ladder else raw.id
		var award: Variant = raw.awards[i]
		if not award is Dictionary or award.size() not in [3, 4] \
				or (award.size() == 4 and not award.has("hidden_until_earned")) \
				or not award.get("hidden_until_earned", false) is bool \
				or not is_same(award.get("id"), id) \
				or not _is_integer(award.get("rank")) or int(award.rank) != rank \
				or not _is_integer(award.get("threshold")) or int(award.threshold) <= previous:
			return {"error": "Invalid award '%s': check ID, rank and ascending positive threshold." % id}
		previous = int(award.threshold)
		var rank_label: String = RANK_LABELS[rank]
		var label: String = "%s %s" % [raw.label, rank_label] if ladder else raw.label
		awards.append({"id": id, "rank": rank, "rank_label": rank_label, "label": label,
			"threshold": previous, "hidden_until_earned": award.get("hidden_until_earned", false)})
	return {"id": raw.id, "category": raw.category, "label": raw.label,
		"requirement": raw.requirement, "deed_subject": raw.get("deed_subject", "defeats"),
		"member_ids": raw.member_ids.duplicate(), "awards": awards}


static func empty() -> Dictionary:
	return {"earned_ids": [], "equipped_title_id": null}


static func _is_authored_id(value: Variant) -> bool:
	return value is String and value.is_valid_identifier()


## The profile has already validated individual counters; the sum is for honors
## only and never changes the original per-character totals.
static func count_for(record: Dictionary, member_ids: Array) -> int:
	var counts: Dictionary = record.get("enemy_kills", {})
	var total := 0
	for id in member_ids:
		var count: int = counts.get(id, 0)
		if total >= GuildRecord.MAX_COUNT - count:
			return GuildRecord.MAX_COUNT
		total += count
	return total


static func eligible_ids(register: Dictionary, record: Dictionary) -> Array[String]:
	var result: Array[String] = []
	for entry: Dictionary in register.get("entries", []):
		var count := count_for(record, entry.member_ids)
		for award: Dictionary in entry.awards:
			if count >= award.threshold:
				result.append(award.id)
	for vignette: Dictionary in register.get("vignettes", []):
		var count := _vignette_count(record, vignette.hero_ids)
		if count >= vignette.threshold:
			result.append(vignette.id)
	return result


static func _vignette_count(record: Dictionary, hero_ids: Array) -> int:
	var count := 0
	for row: Dictionary in record.get("completed_outings", []):
		var matches := true
		for hero in hero_ids:
			if hero not in row.hero_ids:
				matches = false
				break
		if matches:
			if count >= GuildRecord.MAX_COUNT - row.count:
				return GuildRecord.MAX_COUNT
			count += row.count
	return count


## Only mutate a detached candidate under the profile lock.
static func grant_eligible(register: Dictionary, profile: Dictionary) -> Array[String]:
	var earned: Array = profile.guild_honors.earned_ids
	var added: Array[String] = []
	for id in eligible_ids(register, profile.guild_record):
		if id not in earned:
			added.append(id)
	if not added.is_empty():
		earned.append_array(added)
		earned.sort()
	return added


static func title_label(register: Dictionary, title_id: Variant) -> String:
	return register.get("titles", {}).get(title_id, "") if title_id is String else ""


static func equipped_title_label(register: Dictionary, profile: Dictionary) -> String:
	return title_label(register, profile.get("guild_honors", {}).get("equipped_title_id"))


## Summarize only the supplied confirmed or provisional IDs, in authored order.
static func notification_batch(register: Dictionary, ids: Array) -> Dictionary:
	var groups: Array[Dictionary] = []
	for entry: Dictionary in register.get("entries", []):
		for i in range(entry.awards.size() - 1, -1, -1):
			var award: Dictionary = entry.awards[i]
			if award.id in ids:
				groups.append({"lead_id": award.id, "icon_id": entry.id,
					"rank_label": award.rank_label, "label": award.label,
					"deed": "%d recorded %s" % [award.threshold, entry.deed_subject],
					"compact_deed": "%d %s" % [award.threshold, entry.deed_subject],
					"reward_kind": "title"})
				break
	var first_vignette := -1
	for vignette: Dictionary in register.get("vignettes", []):
		if vignette.id in ids:
			if first_vignette == -1:
				first_vignette = groups.size()
			groups.append({"lead_id": vignette.id, "icon_id": vignette.id,
				"rank_label": "", "label": vignette.label,
				"deed": "%d recorded %s" % [vignette.threshold, vignette.deed_subject],
				"compact_deed": "%d wins together" % vignette.threshold,
				"reward_kind": "vignette"})
	if groups.is_empty():
		return {}
	var lead: Dictionary = groups[first_vignette if first_vignette >= 0 else 0]
	lead["extra_count"] = groups.size() - 1
	return lead


static func vignette_rows(register: Dictionary, profile: Dictionary, defs: Dictionary = {}) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var earned: Array = profile.get("guild_honors", {}).get("earned_ids", [])
	for vignette: Dictionary in register.get("vignettes", []):
		var is_earned: bool = vignette.id in earned
		var identity_only: bool = vignette.hidden_until_earned and not is_earned
		var row := {"id": vignette.id, "label": vignette.label,
			"earned": is_earned, "identity_only": identity_only}
		if not identity_only:
			var count := _vignette_count(profile.get("guild_record", {}), vignette.hero_ids)
			row["requirement"] = vignette.requirement
			row["count"] = count
			row["threshold"] = vignette.threshold
			row["requirement_met"] = count >= vignette.threshold
			if is_earned:
				row["vignette_id"] = vignette.vignette_id
		result.append(row)
	for story_id in defs.get("story_chains", {}):
		var wins: Array = profile.get("story_wins", {}).get(story_id, [])
		var story: Dictionary = defs.story_chains[story_id]
		for index in story.chapters.size():
			var chapter: Dictionary = story.chapters[index]
			var id: String = chapter.get("resolution_vignette", "")
			var destination: String = chapter.destination_id
			if id.is_empty() or destination not in wins or story_vignette(id).is_empty():
				continue
			var title: String = defs.get("missions", {}).get(destination, {}).get("title", destination)
			result.append({"id": id, "label": title,
				"earned": true, "identity_only": false, "vignette_id": id,
				"requirement": "Earned by winning %s, chapter %d of %s." % [title, index + 1, story.title]})
	return result


## Preview state never replaces confirmed equip state.
## ID fields in a row use an empty string when no matching rank exists.
static func rows(register: Dictionary, profile: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var honors: Dictionary = profile.get("guild_honors", {})
	var earned: Array = honors.get("earned_ids", [])
	var equipped: Variant = honors.get("equipped_title_id")
	var record: Dictionary = profile.get("guild_record", {})
	for entry: Dictionary in register.get("entries", []):
		var row := _entry_row(entry, count_for(record, entry.member_ids), earned, equipped)
		result.append(row)
	return result


static func _entry_row(entry: Dictionary, count: int, earned: Array, equipped: Variant) -> Dictionary:
	var ranks: Array[Dictionary] = []
	var strongest_id := ""
	var next_id := ""
	var equipped_id := ""
	var has_visible_rank := false
	for award: Dictionary in entry.awards:
		var is_earned: bool = award.id in earned
		var identity_only: bool = award.hidden_until_earned and not is_earned
		var rank := {"id": award.id, "rank": award.rank, "rank_label": award.rank_label,
			"label": award.label, "earned": is_earned, "identity_only": identity_only}
		rank["equipped"] = rank.earned and is_same(award.id, equipped)
		if not identity_only:
			has_visible_rank = true
			rank["threshold"] = award.threshold
			rank["requirement_met"] = count >= award.threshold
		if rank.earned:
			strongest_id = award.id
		elif not identity_only and next_id.is_empty():
			next_id = award.id
		if rank.equipped:
			equipped_id = award.id
		ranks.append(rank)
	var default_id := equipped_id if not equipped_id.is_empty() else strongest_id
	var row := {"id": entry.id, "category": entry.category, "label": entry.label,
		"identity_only": not has_visible_rank, "ranks": ranks,
		"strongest_earned_id": strongest_id, "next_rank_id": next_id,
		"equipped_title_id": equipped_id, "default_title_id": next_id if default_id.is_empty() else default_id}
	if has_visible_rank:
		row["requirement"] = entry.requirement
		row["count"] = count
	return row


static func is_hidden_award(register: Dictionary, award_id: String) -> bool:
	for entry: Dictionary in register.get("entries", []):
		for award: Dictionary in entry.awards:
			if award.id == award_id:
				return award.hidden_until_earned
	for vignette: Dictionary in register.get("vignettes", []):
		if vignette.id == award_id:
			return vignette.hidden_until_earned
	return false


static func _has_text(value: Variant) -> bool:
	return value is String and not value.strip_edges().is_empty()


static func _is_integer(value: Variant) -> bool:
	return value is int or (value is float and absf(value) <= MAX_EXACT_JSON_INTEGER \
		and floorf(value) == value)
