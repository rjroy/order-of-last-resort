extends SceneTree
## Controlled presentation contracts, plus the stock Risen Soldier strike integration.
## godot --headless --path games/company-of-unlikely-heroes --script res://tests/presentation/road_cast_cues_test.gd

const Fixtures = preload("res://tests/fixtures/rules_catalog.gd")
const Cues = preload("res://presentation/cast/cast_cues.gd")
const Sprites = preload("res://presentation/cast/cast_sprites.gd")
const Playback = preload("res://presentation/cast/cast_playback.gd")
const Rules = preload("res://rules/rules.gd")
const Catalog = preload("res://content/catalog.gd")
const Board = preload("res://rules/board.gd")
const Combat = preload("res://rules/frontier_combat.gd")

var defs: Dictionary = Fixtures.definitions()
var failures: Array[String] = []


func _initialize() -> void:
	_bind("lender", {"events": {"borrowed_armor": "lend_armor"}})
	_bind("friar", {"events": {"death_heal": "last_heal", "tactical_retreat": "retreat"},
		"defeat": "defeat"})
	_bind("bruiser", {"events": {"windup_strike": "delayed_heavy_strike"}})
	_bind("risen", {"events": {"corpse_bell_raised": "bell_rise"}})
	_bind("giant", {"actions": {"fixture_sweep": {"handler": "sweep", "clip": "sweep"}}})
	_bind("twin", {"events": {"health_damage_bonus": "resolve"},
		"actions": {"fixture_strike": {"handler": "attack", "clip": "close_strike"}},
		"defeat": "defeat"})
	defs.abilities["fixture_sweep"] = {"handler": "sweep"}
	defs.abilities["fixture_strike"] = {"handler": "attack"}
	_armor()
	_last_heal()
	_windup()
	_bell()
	_stock_risen_strike()
	_sweep()
	_twin()
	_retreat()
	_resolve_after_landing()
	_last_heal_after_boundary(true)
	_last_heal_after_boundary(false)
	for failure in failures:
		push_error("FAIL: " + failure)
	if failures.is_empty():
		print("PASS: road cast event cues")
	quit(0 if failures.is_empty() else 1)


func _bind(id: String, presentation: Dictionary) -> void:
	defs.characters[id] = {"class": "enemy", "label": id, "cast_key": id,
		"cast_art_key": "unit", "cast_team": "enemies", "cast_presentation": presentation}


func _unit(id: String, character: String, cell: Vector2i, hp := 5) -> Dictionary:
	return {"id": id, "character_id": character, "position": cell,
		"hp": hp, "max_hp": 5, "statuses": {}}


func _state(units: Array) -> Dictionary:
	return {"catalog": {"defs": defs}, "units": units, "obstacles": [],
		"round": 1, "objective": {}}


func _clips(cues: Array, id: String, clip: String) -> Array:
	return cues.filter(func(cue): return cue.get("unit_id") == id and cue.get("clip") == clip)


func _armor() -> void:
	var before := _state([_unit("owner", "lender", Vector2i(2, 2)),
		_unit("ward", "harpooner", Vector2i(3, 2)), _unit("other", "lender", Vector2i(5, 2))])
	var grant := {"type": "borrowed_armor", "unit_id": "owner", "target_id": "ward"}
	var cues := Cues.build(before, before, [grant])
	var lends := _clips(cues, "owner", "lend_armor")
	_check(lends.size() == 1 and lends[0].get("target_cell") == Vector2i(3, 2),
		"Armor grant plays once for the lending owner, aimed at the borrower")
	_check(_clips(cues, "ward", "lend_armor").is_empty() and _clips(cues, "other", "lend_armor").is_empty(),
		"Neither borrower nor another lender performs the grant")
	var block := grant.duplicate()
	block["amount"] = 2
	_check(_clips(Cues.build(before, before, [block]), "owner", "lend_armor").is_empty(),
		"Armor blocking a hit is not another lending gesture")


func _last_heal() -> void:
	var before := _state([_unit("attacker", "healer", Vector2i(1, 2)),
		_unit("fallen", "friar", Vector2i(2, 2), 1),
		_unit("ally_a", "harpooner", Vector2i(3, 2), 2),
		_unit("ally_b", "harpooner", Vector2i(3, 3), 3)])
	var after := before.duplicate(true)
	after.units[1].hp = 0
	after.units[2].hp = 4
	after.units[3].hp = 4
	var damage := {"type": "damage", "source_id": "attacker", "target_id": "fallen", "amount": 1,
		"resolved_action": {"unit_id": "attacker", "ability_id": "healer_bonk",
			"source_cell": Vector2i(1, 2), "actor_cell": Vector2i(1, 2), "event_count": 3}}
	var heal_a := {"type": "heal", "unit_id": "fallen", "source_id": "fallen", "target_id": "ally_a", "amount": 2}
	var heal_b := {"type": "heal", "unit_id": "fallen", "source_id": "fallen", "target_id": "ally_b", "amount": 1}
	var cues := Cues.build(before, after, [damage, heal_a, heal_b], true)
	var falls := _clips(cues, "fallen", "last_heal")
	_check(falls.size() == 1 and _clips(cues, "fallen", "defeat").is_empty(),
		"Positive death heals select one alternate fall, not an additional defeat")
	if falls.size() == 1:
		var effects: Array = falls[0].get("performance", {}).get("effects", [])
		var targets := []
		for effect: Dictionary in effects:
			if effect.get("kind") == "heal" and effect.get("source_id") == "fallen":
				targets.append(effect.get("target_id"))
		_check(targets == ["ally_a", "ally_b"],
			"Both actual heals belong to the last-heal performance at its mark")
	var damage_only := damage.duplicate(true)
	damage_only.resolved_action.event_count = 1
	var no_heal := Cues.build(before, after, [damage_only], true)
	_check(_clips(no_heal, "fallen", "defeat").size() == 1 \
		and _clips(no_heal, "fallen", "last_heal").is_empty(),
		"Fall with no successful heal uses ordinary defeat")
	var zero := heal_a.duplicate()
	zero.amount = 0
	var damage_zero := damage.duplicate(true)
	damage_zero.resolved_action.event_count = 2
	_check(_clips(Cues.build(before, after, [damage_zero, zero], true), "fallen", "last_heal").is_empty(),
		"A zero heal does not select the alternate fall")


func _windup() -> void:
	var before := _state([_unit("crusher", "bruiser", Vector2i(2, 2))])
	var cell := Vector2i(4, 2)
	var strike := {"type": "windup_strike", "unit_id": "crusher", "position": cell}
	var hits := _clips(Cues.build(before, before, [strike]), "crusher", "delayed_heavy_strike")
	_check(hits.size() == 1 and hits[0].get("target_cell") == cell,
		"Actual windup strike aims at the stored tile even when empty")
	for kind in ["windup_mark", "windup_delayed"]:
		_check(_clips(Cues.build(before, before, [{"type": kind, "unit_id": "crusher", "position": cell}]),
			"crusher", "delayed_heavy_strike").is_empty(), "%s does not play the strike" % kind)
	var timed := before.duplicate(true)
	timed.catalog.defs.characters.bruiser.cast_presentation.events.windup_strike = {
		"clip": "delayed_heavy_strike", "impact_frame": 17}
	var timed_hits := _clips(Cues.build(timed, timed, [strike]), "crusher", "delayed_heavy_strike")
	_check(timed_hits.size() == 1 and timed_hits[0].get("impact_frame") == 17,
		"Object-form windup event passes its authored contact frame to the cue")


func _bell() -> void:
	var before := _state([_unit("corpse_bell_risen", "harpooner", Vector2i(1, 1), 0)])
	var after := before.duplicate(true)
	after.units.append(_unit("corpse_bell_risen_", "risen", Vector2i(4, 3)))
	var event := {"type": "corpse_bell_raised", "unit_id": "corpse_bell_risen_", "position": Vector2i(4, 3)}
	var rises := _clips(Cues.build(before, after, [event]), "corpse_bell_risen_", "bell_rise")
	_check(rises.size() == 1 and rises[0].get("source_cell") == Vector2i(4, 3),
		"Newly allocated bell soldier owns its rise at the event cell")
	for kind in ["corpse_bell_marked", "corpse_bell_blocked"]:
		_check(_clips(Cues.build(before, after, [{"type": kind, "position": Vector2i(4, 3)}]),
			"corpse_bell_risen_", "bell_rise").is_empty(), "%s is not a rise" % kind)


func _sweep() -> void:
	var before := _state([_unit("giant", "giant", Vector2i(2, 2)),
		_unit("first", "healer", Vector2i(3, 2)), _unit("second", "knight", Vector2i(2, 3))])
	var after := before.duplicate(true)
	after.units[1].hp = 4
	after.units[2].hp = 4
	var action := {"unit_id": "giant", "ability_id": "fixture_sweep", "source_cell": Vector2i(2, 2),
		"actor_cell": Vector2i(2, 2), "event_count": 3}
	var events := [{"type": "sweep", "unit_id": "giant", "resolved_action": action},
		{"type": "damage", "source_id": "giant", "target_id": "first", "amount": 1},
		{"type": "damage", "source_id": "giant", "target_id": "second", "amount": 1}]
	var swings := _clips(Cues.build(before, after, events), "giant", "sweep")
	_check(swings.size() == 1, "Actual sweep handler starts one Giant sweep")
	if swings.size() == 1:
		_check(swings[0].get("recipients", []) == [
			{"id": "first", "cell": Vector2i(3, 2), "kind": "hit"},
			{"id": "second", "cell": Vector2i(2, 3), "kind": "hit"}],
			"Sweep marks each actual damage recipient once")


func _twin() -> void:
	var before := _state([_unit("twin", "twin", Vector2i(2, 2)),
		_unit("other", "twin", Vector2i(5, 2)), _unit("target", "healer", Vector2i(3, 2))])
	var after := before.duplicate(true)
	after.units[2].hp = 4
	var action := {"unit_id": "twin", "ability_id": "fixture_strike", "source_cell": Vector2i(2, 2),
		"actor_cell": Vector2i(2, 2), "event_count": 2}
	var bonus := {"type": "health_damage_bonus", "unit_id": "twin", "amount": 1, "condition": "full",
		"resolved_action": action}
	var damage := {"type": "damage", "source_id": "twin", "target_id": "target", "amount": 1}
	var cues := Cues.build(before, after, [bonus, damage])
	var resolves := _clips(cues, "twin", "resolve")
	var attacks := _clips(cues, "twin", "close_strike")
	_check(resolves.size() == 1 and attacks.size() == 1 and cues.find(resolves[0]) < cues.find(attacks[0]),
		"Health bonus is a prelude to, not a replacement for, the melee action")
	if resolves.size() == 1:
		_check(resolves[0].get("recipients", []).is_empty(), "Resolve does not mark a hit")
	_check(_clips(cues, "other", "resolve").is_empty(), "Only the actual bonus owner plays Resolve")
	_check(_clips(Cues.build(before, before, [{"type": "damage", "source_id": "target",
		"target_id": "twin", "amount": 5}]), "twin", "resolve").is_empty(),
		"Death alone does not play Resolve")


func _retreat() -> void:
	var before := _state([_unit("friar", "friar", Vector2i(2, 2))])
	var after := before.duplicate(true)
	after.units[0].position = Vector2i(1, 2)
	var action := {"unit_id": "friar", "ability_id": "move", "source_cell": Vector2i(2, 2),
		"actor_cell": Vector2i(1, 2), "event_count": 1}
	var event := {"type": "move", "unit_id": "friar", "position": Vector2i(1, 2),
		"tactical_retreat": true, "resolved_action": action}
	_check(_clips(Cues.build(before, after, [event]), "friar", "retreat").size() == 1,
		"Actual tactical retreat plays the retreat take")
	event.erase("tactical_retreat")
	_check(_clips(Cues.build(before, after, [event]), "friar", "retreat").is_empty(),
		"Ordinary movement does not borrow the tactical retreat take")


func _test_clip() -> Sprites.Clip:
	var clip := Sprites.Clip.new()
	clip.frames.append_array([Rect2(0, 0, 1, 1), Rect2(1, 0, 1, 1)])
	clip.frame_ends.append_array([500.0, 1000.0])
	clip.source_frames.append_array([1, 11])
	clip.total_ms = 1000.0
	return clip


func _resolve_after_landing() -> void:
	_bind("pusher", {"actions": {"fixture_push": {"handler": "push", "clip": "shove"}}})
	defs.abilities["fixture_push"] = {"handler": "push"}
	var before := _state([_unit("pusher", "pusher", Vector2i(1, 2)),
		_unit("twin", "twin", Vector2i(2, 2)), _unit("target", "healer", Vector2i(4, 2))])
	var after := before.duplicate(true)
	after.units[1].position = Vector2i(3, 2)
	after.units[2].hp = 4
	var push := {"unit_id": "pusher", "ability_id": "fixture_push", "source_cell": Vector2i(1, 2),
		"actor_cell": Vector2i(1, 2), "event_count": 1}
	var attack := {"unit_id": "twin", "ability_id": "fixture_strike", "source_cell": Vector2i(3, 2),
		"actor_cell": Vector2i(3, 2), "event_count": 2}
	var events := [
		{"type": "push", "unit_id": "pusher", "target_id": "twin", "position": Vector2i(3, 2),
			"resolved_action": push},
		{"type": "health_damage_bonus", "unit_id": "twin", "amount": 1, "condition": "full",
			"resolved_action": attack},
		{"type": "damage", "source_id": "twin", "target_id": "target", "amount": 1}]
	var cues := Cues.build(before, after, events, true)
	_check(_clips(cues, "twin", "resolve").size() == 1 \
		and _clips(cues, "twin", "close_strike").size() == 1,
		"Displaced twin retains both its real bonus prelude and attack")
	var clip := _test_clip()
	var art := Sprites.new()
	art.set("_actors", {"pusher": {"shove": clip}, "twin": {"resolve": clip, "close_strike": clip}})
	var playback := Playback.new()
	playback.enqueue(cues, art)
	var motions: Array = playback.get("_motions").filter(
		func(motion): return motion.get("unit_id") == "twin")
	var resolves: Array = playback.get("_entries").filter(
		func(entry): return entry.cue.get("unit_id") == "twin" and entry.cue.get("clip") == "resolve")
	var strikes: Array = playback.get("_entries").filter(
		func(entry): return entry.cue.get("unit_id") == "twin" and entry.cue.get("clip") == "close_strike")
	_check(motions.size() == 1 and resolves.size() == 1 and strikes.size() == 1,
		"Playback schedules the displacement, Resolve and melee")
	if motions.size() != 1 or resolves.size() != 1 or strikes.size() != 1:
		return
	var motion: Dictionary = motions[0]
	var landing: float = motion.duration_ms - motion.elapsed_ms
	var resolve_start: float = -resolves[0].elapsed_ms
	var strike_start: float = -strikes[0].elapsed_ms
	_check(motion.from == Vector2i(2, 2) and motion.to == Vector2i(3, 2) and strike_start >= landing,
		"Horizontal displacement reaches its real destination before the main attack")
	_check(resolve_start >= landing,
		"Resolve begins after landing: start %.1f ms, landing %.1f ms" % [resolve_start, landing])


func _last_heal_after_boundary(round_end: bool) -> void:
	var label := "round-end" if round_end else "untagged"
	var before := _state([_unit("giant", "giant", Vector2i(1, 1)),
		_unit("target", "healer", Vector2i(2, 1)), _unit("fallen", "friar", Vector2i(5, 2), 1),
		_unit("ally", "harpooner", Vector2i(6, 2), 2)])
	var after := before.duplicate(true)
	after.units[1].hp = 4
	after.units[2].hp = 0
	after.units[3].hp = 4
	var action := {"unit_id": "giant", "ability_id": "fixture_sweep", "source_cell": Vector2i(1, 1),
		"actor_cell": Vector2i(1, 1), "event_count": 2}
	var events := [
		{"type": "sweep", "unit_id": "giant", "resolved_action": action},
		{"type": "damage", "source_id": "giant", "target_id": "target", "amount": 1},
		{"type": "damage", "source_id": "fallen", "target_id": "fallen", "amount": 1,
			"effect_timing": "round_end"},
		{"type": "heal", "unit_id": "fallen", "source_id": "fallen", "target_id": "ally", "amount": 2,
			"effect_timing": "round_end"}]
	if not round_end:
		events[2].erase("effect_timing")
		events[3].erase("effect_timing")
	var cues := Cues.build(before, after, events, true)
	_check(_clips(cues, "fallen", "last_heal").size() == 1 \
		and _clips(cues, "fallen", "defeat").is_empty(),
		"%s loose lethal HP loss with a successful death heal selects one alternate fall" % label)
	var clip := _test_clip()
	var art := Sprites.new()
	art.set("_actors", {"giant": {"sweep": clip}, "friar": {"last_heal": clip, "defeat": clip}})
	var playback := Playback.new()
	playback.enqueue(cues, art)
	var entries: Array = playback.get("_entries")
	var boundaries := entries.filter(func(entry):
		return entry.cue.get("presentation_boundary", false) \
			and entry.cue.get("performance", {}).get("effects", []).any(func(effect):
				return effect.get("kind") == "damage" and effect.get("target_id") == "fallen"))
	var falls := entries.filter(
		func(entry): return entry.cue.get("unit_id") == "fallen" and entry.cue.get("clip") == "last_heal")
	_check(boundaries.size() == 1 and falls.size() == 1,
		"%s playback retains the lethal HP boundary and one last-heal fall" % label)
	if boundaries.size() != 1 or falls.size() != 1:
		return
	var lethal_impact: float = boundaries[0].impact_ms - boundaries[0].elapsed_ms
	var fall_start: float = -falls[0].elapsed_ms
	_check(lethal_impact > 0.0, "Earlier action makes the %s lethal boundary nonzero" % label)
	_check(fall_start >= lethal_impact,
		"%s last heal starts at or after lethal HP impact: start %.1f ms, impact %.1f ms" \
			% [label, fall_start, lethal_impact])


func _stock_risen_strike() -> void:
	# A controlled corpse creates the actual stock risen unit before its attack.
	var before: Dictionary = Rules.open_mission(Catalog.read_default(), "empty_helmets",
		["knight", "healer", "wizard"])
	_check(not before.is_empty(), "Empty Helmets opens for the risen strike")
	if before.is_empty():
		return
	var corpse: Dictionary = Board.entity(before, "bell_soldier_one")
	if corpse.is_empty():
		_check(false, "Empty Helmets contains the bell soldier")
		return
	corpse.hp = 0
	var marks: Array = []
	Combat.mark_corpse_bell(before, corpse, marks)
	_check(marks.size() == 1 and marks[0].get("type") == "corpse_bell_marked",
		"Stock bell marks the staged corpse")
	if marks.size() != 1:
		return
	before.round = before.objective.corpse_bell.due_round
	var rules := Rules.new()
	var rise: Dictionary = rules.preview_round(before)
	var raised: Array = rise.get("events", []).filter(
		func(event): return event.get("type") == "corpse_bell_raised")
	_check(rise.get("valid", false) and raised.size() == 1, "Stock round raises one soldier")
	if not rise.get("valid", false) or raised.size() != 1:
		return
	var id := str(raised[0].get("unit_id", ""))
	var state: Dictionary = rules.commit_round(before, rise)
	var risen: Dictionary = Board.entity(state, id)
	_check(risen.get("character_id") == "road_bell_soldier", "Raised unit is the stock Risen Soldier")
	var rises := _clips(Cues.build(before, state, rise.events, true), id, "bell_rise")
	_check(rises.size() == 1 and rises[0].get("cast_key") == "road_bell_soldier",
		"Actual bell rise retains its own performer clip")
	if risen.is_empty():
		return
	var art := Sprites.new()
	art.load_manifest()
	var strike = art.clip_for("road_bell_soldier", "grunt_strike")
	_check(art.clip_for("road_bell_soldier", "bell_rise") != null \
		and art.clip_for("road_bell_soldier", "wave") != null,
		"Existing bell rise and wave remain packaged")
	_check(strike != null, "Risen Soldier has its packaged grunt_strike clip")
	if strike != null:
		_check(13 in strike.source_frames and is_equal_approx(strike.time_at_source_frame(13), 500.0),
			"Grunt Strike includes contact at source frame 13, 500 ms")
	_stock_risen_move(state, id, rules, art)
	for direction in [-1, 1]:
		var staged: Dictionary = state.duplicate(true)
		var actor: Dictionary = Board.entity(staged, id)
		var target: Dictionary = Board.entity(staged, "knight")
		actor.position = Vector2i(4, 2)
		target.position = Vector2i(4 + direction, 2)
		target.statuses = {}
		for unit: Dictionary in staged.units:
			if unit.id != id and unit.id != "knight" \
					and unit.position in [actor.position, target.position]:
				unit.position = Vector2i(6, 4)
		staged.outcome = "ongoing"
		var plan: Dictionary = rules.preview(staged, id, "grunt_strike", "knight", true)
		_check(plan.get("valid", false), "Risen strike is legal facing %d" % direction)
		if not plan.get("valid", false):
			continue
		var after: Dictionary = rules.apply_plan(staged, plan)
		_check(after == plan.result and Board.entity(after, "knight").hp < target.hp,
			"Committed risen strike damages its target facing %d" % direction)
		var cues: Array = Cues.build(staged, after, plan.events, true)
		var attacks := _clips(cues, id, "grunt_strike")
		_check(attacks.size() == 1, "Exactly one risen grunt_strike clip facing %d" % direction)
		if attacks.size() != 1:
			continue
		var cue: Dictionary = attacks[0]
		_check(cue.get("cast_key") == "road_bell_soldier" \
			and cue.get("source_cell") == actor.position and cue.get("target_cell") == target.position \
			and cue.get("target_id") == "knight" and cue.get("impact_frame") == 13,
			"Strike aims at the actual target and carries contact frame facing %d" % direction)
		_check(cue.get("recipients", []) == [{"id": "knight", "cell": target.position, "kind": "hit"}],
			"Strike has exactly one actual hit recipient facing %d" % direction)
		_check(_clips(cues, id, "wave").is_empty() and _clips(cues, id, "bell_rise").is_empty(),
			"Strike does not borrow wave or replay the rise")
		if strike == null:
			continue
		var playback := Playback.new()
		playback.enqueue([cue], art)
		var entries: Array = playback.get("_entries")
		_check(entries.size() == 1, "Packaged strike queues one playback entry")
		if entries.size() == 1:
			_check(entries[0].clip == strike and is_equal_approx(entries[0].impact_ms, 500.0),
				"Playback uses the packaged strike and applies its hit at 500 ms")


func _stock_risen_move(state: Dictionary, id: String, rules: RefCounted, art: RefCounted) -> void:
	var staged: Dictionary = state.duplicate(true)
	var source := Vector2i(4, 2)
	var destination := Vector2i(5, 2)
	Board.entity(staged, id).position = source
	for unit: Dictionary in staged.units:
		if unit.id != id and unit.position in [source, destination]:
			unit.position = Vector2i(6, 4)
	staged.outcome = "ongoing"
	var plan: Dictionary = rules.preview(staged, id, "move", "5,2", true)
	_check(plan.get("valid", false), "Risen Soldier can make a legal post-rise Move")
	if not plan.get("valid", false):
		return
	var after: Dictionary = rules.apply_plan(staged, plan)
	_check(after == plan.result and Board.entity(after, id).position == destination,
		"Committed Move puts the Risen Soldier at the actual destination")
	var cues: Array = Cues.build(staged, after, plan.events, true)
	var moves := _clips(cues, id, "move")
	_check(moves.size() == 1, "Post-rise Move selects one Risen Soldier move clip")
	var clip = art.clip_for("road_bell_soldier", "move")
	_check(clip != null, "Risen Soldier move clip is packaged")
	if clip != null:
		_check(15 in clip.source_frames and is_equal_approx(clip.time_at_source_frame(15), 583.0),
			"Risen Move final plant is source frame 15 at 583 ms")
	if moves.size() != 1 or clip == null:
		return
	var cue: Dictionary = moves[0]
	var motions: Array = cue.get("motions", [])
	_check(cue.get("cast_key") == "road_bell_soldier" and cue.get("impact_frame") == 15 \
		and cue.get("source_cell") == source and cue.get("actor_cell") == destination,
		"Move cue carries the actual route and F15 arrival marker")
	_check(motions.size() == 1 and motions[0].get("unit_id") == id \
		and motions[0].get("from") == source and motions[0].get("to") == destination \
		and motions[0].get("before_impact", false),
		"Move retains one ordinary translation between the real cells")
	var playback := Playback.new()
	playback.enqueue([cue], art)
	var entries: Array = playback.get("_entries")
	var queued_motions: Array = playback.get("_motions")
	_check(entries.size() == 1 and queued_motions.size() == 1,
		"Move schedules one performer clip and one translation")
	if entries.size() != 1 or queued_motions.size() != 1:
		return
	_check(entries[0].clip == clip and is_equal_approx(entries[0].impact_ms, 583.0) \
		and is_equal_approx(queued_motions[0].duration_ms, 583.0),
		"Movement arrives at the F15 plant, not the earlier fallback duration")
	playback.advance(582.0)
	_check(playback.actor_cell(id, destination) == source \
		and playback.movement_destination(id) == destination \
		and playback.movement_fraction(id) > 0.0 and playback.movement_fraction(id) < 1.0,
		"Risen Soldier is still translating just before the plant")
	playback.advance(1.0)
	_check(playback.actor_cell(id, source) == destination,
		"Translation reaches the destination at 583 ms")
	playback.advance(clip.total_ms + 1.0)
	_check(playback.snapshot().is_empty() and not playback.has_settled_position(id),
		"Move playback drains and releases its temporary settled position")
	var resolved_cell: Vector2i = Board.entity(after, id).position
	_check(playback.actor_cell(id, resolved_cell) == destination,
		"After playback the actor uses the committed destination as its fallback")
	_check(art.clip_for("road_bell_soldier", "ready") != null,
		"Risen Soldier retains a packaged Ready clip after Move")
	playback.clear()
	_check(playback.snapshot().is_empty(), "Clearing completed Move leaves no queued action")


func _check(value: bool, message: String) -> void:
	if not value:
		failures.append(message)
