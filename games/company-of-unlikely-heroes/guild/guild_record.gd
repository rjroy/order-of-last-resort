extends RefCounted
## Lifetime aggregates and their on-disk representation. IDs don't depend on the current catalog.

const MAX_COUNT := 9223372036854775807
const COUNT_MAPS := ["mission_wins", "enemy_kills"]


static func empty() -> Dictionary:
	return {"mission_wins": {}, "enemy_kills": {}, "completed_outings": []}


## Decode a scoped record (v5 onward). An empty dictionary means it is invalid.
static func decode(value: Variant) -> Dictionary:
	if not value is Dictionary or value.size() != 3 or not value.get("completed_outings") is Array:
		return {}
	var record := empty()
	for field: String in COUNT_MAPS:
		var counts: Variant = value.get(field)
		if not counts is Dictionary:
			return {}
		for id in counts:
			var count: Variant = _read_count(counts[id])
			if not _is_id(id) or count == null:
				return {}
			record[field][id] = count
	var seen := {}
	for row in value.completed_outings:
		if not row is Dictionary or row.size() != 2:
			return {}
		var heroes: Variant = row.get("hero_ids")
		var count: Variant = _read_count(row.get("count"))
		if not _is_sorted_roster(heroes) or count == null:
			return {}
		var key := JSON.stringify(heroes)
		if seen.has(key):
			return {}
		seen[key] = true
		record.completed_outings.append({"hero_ids": heroes.duplicate(), "count": count})
	return record


## Called on the detached copy that will be serialized, never the live record.
static func encode_in_place(record: Dictionary) -> void:
	for field: String in COUNT_MAPS:
		var counts: Dictionary = record[field]
		for id in counts:
			counts[id] = str(counts[id])
	for row: Dictionary in record.completed_outings:
		row.count = str(row.count)


## The target is a candidate snapshot; discard it on failure.
static func add_counts(target: Dictionary, additions: Dictionary) -> bool:
	for id in additions:
		var amount: Variant = additions[id]
		var total: int = target.get(id, 0)
		if not amount is int or amount < 0 or total > MAX_COUNT - amount:
			return false
		target[id] = total + amount
	return true


## The caller owns the locked settlement and publishes the candidate only on success.
static func merge_outing(record: Dictionary, delta: Dictionary) -> bool:
	if delta.is_empty():
		return false
	for field: String in COUNT_MAPS:
		if not add_counts(record[field], delta[field]):
			return false
	for added: Dictionary in delta.completed_outings:
		if not _add_roster(record.completed_outings, added):
			return false
	return true


static func _add_roster(rows: Array, added: Dictionary) -> bool:
	for row: Dictionary in rows:
		if row.hero_ids == added.hero_ids:
			if row.count > MAX_COUNT - added.count:
				return false
			row.count += added.count
			return true
	rows.append(added.duplicate(true))
	return true


static func _read_count(value: Variant) -> Variant:
	if not value is String or not value.is_valid_int():
		return null
	# Roundtrip rejects overflow, leading zeros, signs and noncanonical digits.
	var count: int = value.to_int()
	return count if count >= 0 and str(count) == value else null


static func _is_sorted_roster(value: Variant) -> bool:
	if not value is Array or value.is_empty():
		return false
	var previous := ""
	for id in value:
		if not _is_id(id) or id <= previous:
			return false
		previous = id
	return true


static func _is_id(value: Variant) -> bool:
	return value is String and not value.strip_edges().is_empty()
